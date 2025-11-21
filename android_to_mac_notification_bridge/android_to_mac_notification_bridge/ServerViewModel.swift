import Foundation
import SwiftUI

struct ConnectedDevice: Identifiable, Equatable {
    let id: UUID
    var packageName: String
    var ipAddress: String
    var lastSeen: Date
    var notificationsCount: Int
}

@MainActor
final class ServerViewModel: ObservableObject {
    enum ServerStatus: String {
        case idle = "Idle"
        case starting = "Starting"
        case running = "Running"
        case error = "Error"
    }

    @Published var status: ServerStatus = .idle
    @Published var statusMessage: String = ""
    @Published var isServerRunning: Bool = false
    @Published var serverURL: String = ""
    @Published var qrImage: NSImage?
    @Published var connectedDevices: [ConnectedDevice] = []
    @Published var connectedDeviceName: String = "Chưa có"
    @Published var connectedIPAddress: String = "—"
    @Published var notificationsCount: Int = 0

    private var config: BridgeConfig
    private var server: SecureNotificationServer?
    private let qrGenerator = QRCodeGenerator()
    private let port: UInt16 = 8080

    init() {
        do {
            let config = try BridgeConfigManager.shared.currentConfig()
            self.config = config
            prepareQRCode(for: config)
        } catch {
            fatalError("Unable to initialize config: \(error)")
        }
    }

    func startServer() {
        guard !isServerRunning else { return }
        status = .starting
        statusMessage = "Đang khởi động server..."
        do {
            let server = SecureNotificationServer(config: config, port: port)
            server.delegate = self
            try server.start()
            self.server = server
            isServerRunning = true
        } catch {
            status = .error
            statusMessage = error.localizedDescription
        }
    }

    func stopServer() {
        server?.stop()
        server = nil
        isServerRunning = false
        status = .idle
        statusMessage = "Đã dừng server"
    }

    func regenerateKeys() {
        do {
            stopServer()
            config = try BridgeConfigManager.shared.regenerateConfig()
            prepareQRCode(for: config)
            statusMessage = "Đã tạo khóa mới"
        } catch {
            status = .error
            statusMessage = "Không thể tạo khóa mới: \(error.localizedDescription)"
        }
    }

    func requestNotificationPermission() {
        NotificationDispatcher.shared.requestAuthorizationIfNeeded()
    }

    private func prepareQRCode(for config: BridgeConfig) {
        let dict = config.qrPayloadDict(port: port)
        if let jsonData = try? JSONSerialization.data(withJSONObject: dict, options: [.sortedKeys]),
           let jsonString = String(data: jsonData, encoding: .utf8) {
            qrImage = qrGenerator.image(from: jsonString)
        }
    }
}

extension ServerViewModel: SecureNotificationServerDelegate {
    func serverDidStart(port: UInt16, serviceName: String) {
        Task { @MainActor in
            status = .running
            statusMessage = "Đang chạy trên port \(port)"
            let ip = NetworkUtils.primaryIPv4Address() ?? "0.0.0.0"
            serverURL = "http://\(ip):\(port)/notify"
        }
    }

    func serverDidStop() {
        Task { @MainActor in
            status = .idle
            isServerRunning = false
            statusMessage = "Đã dừng server"
        }
    }

    func server(_ server: SecureNotificationServer, didReceive payload: NotificationPayload, from host: String) {
        Task { @MainActor in
            // Update or add the device in the connectedDevices list
            if let index = connectedDevices.firstIndex(where: { $0.packageName == payload.packageName && $0.ipAddress == host }) {
                // update existing
                connectedDevices[index].lastSeen = Date()
                connectedDevices[index].notificationsCount += 1
            } else {
                let device = ConnectedDevice(id: UUID(), packageName: payload.packageName, ipAddress: host, lastSeen: Date(), notificationsCount: 1)
                connectedDevices.append(device)
            }

            // Keep the older single-device fields for compatibility
            connectedDeviceName = payload.packageName
            connectedIPAddress = host
            notificationsCount += 1
            statusMessage = "Nhận thông báo từ \(payload.packageName)"
            NotificationDispatcher.shared.deliver(payload)
        }
    }

    func server(_ server: SecureNotificationServer, didChangeStatus message: String) {
        Task { @MainActor in
            statusMessage = message
        }
    }

    func server(_ server: SecureNotificationServer, didFail error: Error) {
        Task { @MainActor in
            status = .error
            statusMessage = error.localizedDescription
        }
    }
}
