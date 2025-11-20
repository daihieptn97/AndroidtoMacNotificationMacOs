import Foundation
import Network
import CryptoKit

protocol SecureNotificationServerDelegate: AnyObject {
    func serverDidStart(port: UInt16, serviceName: String)
    func serverDidStop()
    func server(_ server: SecureNotificationServer, didReceive payload: NotificationPayload, from host: String)
    func server(_ server: SecureNotificationServer, didChangeStatus message: String)
    func server(_ server: SecureNotificationServer, didFail error: Error)
}

final class SecureNotificationServer {
    enum ServerError: Error {
        case invalidAuthorization
        case invalidJSON
        case missingHeader(String)
        case cryptoError
        case unsupportedRequest
    }

    weak var delegate: SecureNotificationServerDelegate?

    private let port: UInt16
    private var listener: NWListener?
    private var pendingData: [ObjectIdentifier: Data] = [:]
    private let queue = DispatchQueue(label: "SecureNotificationServer")
    private let config: BridgeConfig
    private let symmetricKey: SymmetricKey

    init(config: BridgeConfig, port: UInt16 = 8080) {
        self.config = config
        self.symmetricKey = config.symmetricKey
        self.port = port
    }

    func start() throws {
        let nwPort = NWEndpoint.Port(rawValue: port) ?? 8080
        let listener = try NWListener(using: .tcp, on: nwPort)
        listener.service = NWListener.Service(name: "SecureNotifBridge", type: "_securenotif._tcp")
        listener.stateUpdateHandler = { [weak self] newState in
            guard let self = self else { return }
            switch newState {
            case .ready:
                self.delegate?.serverDidStart(port: self.port, serviceName: listener.service?.name ?? "SecureNotifBridge")
                self.delegate?.server(self, didChangeStatus: "Server ready on port \(self.port)")
            case .failed(let error):
                self.delegate?.server(self, didFail: error)
            case .cancelled:
                self.delegate?.serverDidStop()
            default:
                break
            }
        }
        listener.newConnectionHandler = { [weak self] connection in
            self?.handle(connection: connection)
        }
        listener.start(queue: queue)
        self.listener = listener
    }

    func stop() {
        listener?.cancel()
        listener = nil
        pendingData.removeAll()
        delegate?.serverDidStop()
    }

    private func handle(connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        pendingData[id] = Data()
        connection.stateUpdateHandler = { [weak self] newState in
            guard let self = self else { return }
            switch newState {
            case .ready:
                self.delegate?.server(self, didChangeStatus: "Client connected: \(connection.endpoint)" )
                self.receive(on: connection)
            case .failed(let error):
                self.delegate?.server(self, didFail: error)
                self.cleanup(connection: connection)
            case .cancelled:
                self.cleanup(connection: connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
    }

    private func receive(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { return }
            if let data = data, !data.isEmpty {
                let id = ObjectIdentifier(connection)
                var buffer = self.pendingData[id] ?? Data()
                buffer.append(data)
                self.pendingData[id] = buffer
                self.tryProcessBuffer(for: connection)
            }
            if isComplete || error != nil {
                connection.cancel()
            } else {
                self.receive(on: connection)
            }
        }
    }

    private func tryProcessBuffer(for connection: NWConnection) {
        let id = ObjectIdentifier(connection)
        guard let buffer = pendingData[id] else { return }
        let delimiter = Data("\r\n\r\n".utf8)
        guard let headerRange = buffer.range(of: delimiter) else { return }
        let headerData = buffer[..<headerRange.lowerBound]
        guard let headerString = String(data: headerData, encoding: .utf8) else { return }
        let lines = headerString.split(separator: "\r\n", omittingEmptySubsequences: false)
        guard let requestLine = lines.first else { return }
        let requestComponents = requestLine.split(separator: " ")
        guard requestComponents.count >= 3,
              requestComponents[0] == "POST",
              requestComponents[1] == "/notify" else {
            send(responseCode: 405, body: "Method Not Allowed", over: connection)
            return
        }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2 {
                headers[String(parts[0]).lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
            }
        }
        guard let contentLengthString = headers["content-length"],
              let contentLength = Int(contentLengthString) else {
            send(responseCode: 411, body: "Length Required", over: connection)
            return
        }
        let bodyStart = headerRange.upperBound
        let expectedEnd = bodyStart + contentLength
        guard buffer.count >= expectedEnd else { return }
        let bodyData = buffer[bodyStart..<expectedEnd]
        let remaining = buffer.count > expectedEnd ? Data(buffer[expectedEnd...]) : Data()
        pendingData[id] = remaining
        processRequest(headers: headers, body: bodyData, connection: connection)
    }

    private func processRequest(headers: [String: String], body: Data, connection: NWConnection) {
        guard let authorization = headers["authorization"], authorization == "Bearer \(config.apiKey)" else {
            send(responseCode: 401, body: "Unauthorized", over: connection)
            delegate?.server(self, didFail: ServerError.invalidAuthorization)
            return
        }
        guard let jsonObject = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
              let nonceBase64 = jsonObject["nonce"] as? String,
              let ciphertextBase64 = jsonObject["ciphertext"] as? String,
              let tagBase64 = jsonObject["tag"] as? String,
              let nonceData = Data(base64Encoded: nonceBase64),
              let ciphertextData = Data(base64Encoded: ciphertextBase64),
              let tagData = Data(base64Encoded: tagBase64) else {
            send(responseCode: 400, body: "Bad Request", over: connection)
            delegate?.server(self, didFail: ServerError.invalidJSON)
            return
        }
        do {
            let sealedBox = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: nonceData),
                                                  ciphertext: ciphertextData,
                                                  tag: tagData)
            let decryptedData = try AES.GCM.open(sealedBox, using: symmetricKey)
            let payload = try JSONDecoder().decode(NotificationPayload.self, from: decryptedData)
            let hostDescription = hostDescriptionForConnection(connection)
            delegate?.server(self, didReceive: payload, from: hostDescription)
            send(responseCode: 200, body: "OK", over: connection)
        } catch {
            delegate?.server(self, didFail: ServerError.cryptoError)
            send(responseCode: 422, body: "Unprocessable Entity", over: connection)
        }
    }

    private func hostDescriptionForConnection(_ connection: NWConnection) -> String {
        if case let .hostPort(host, _) = connection.endpoint,
           case let .ipv4(addr) = host {
            return addr.debugDescription
        }
        return connection.endpoint.debugDescription
    }

    private func send(responseCode: Int, body: String, over connection: NWConnection) {
        let response = "HTTP/1.1 \(responseCode) \(statusDescription(code: responseCode))\r\nContent-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: response.data(using: .utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func cleanup(connection: NWConnection) {
        pendingData.removeValue(forKey: ObjectIdentifier(connection))
    }

    private func statusDescription(code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 400: return "Bad Request"
        case 401: return "Unauthorized"
        case 405: return "Method Not Allowed"
        case 411: return "Length Required"
        case 422: return "Unprocessable Entity"
        default: return "Error"
        }
    }
}
