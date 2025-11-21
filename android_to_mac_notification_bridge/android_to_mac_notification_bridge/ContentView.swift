//
//  ContentView.swift
//  android_to_mac_notification_bridge
//
//  Created by Hiep on 20/11/25.
//

import SwiftUI

struct ContentView: View {
    @ObservedObject var viewModel: ServerViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                statusSection
                connectionSection
                qrSection
                controlSection
            }
            .padding(32)
        }
        .textSelection(.enabled)
        .frame(minWidth: 520, minHeight: 520)
        .onAppear {
            viewModel.requestNotificationPermission()
        }
    }

    private var statusSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Mac Server Status")
                .font(.title2)
                .fontWeight(.semibold)
            HStack(spacing: 12) {
                Circle()
                    .fill(viewModel.isServerRunning ? Color.green : Color.red)
                    .frame(width: 16, height: 16)
                VStack(alignment: .leading) {
                    Text(viewModel.status.rawValue)
                        .font(.headline)
                    Text(viewModel.statusMessage)
                        .foregroundColor(.secondary)
                        .font(.subheadline)
                }
            }

            if !viewModel.serverURL.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Server URL")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(viewModel.serverURL)
                        .font(.body.monospaced())
                        .textSelection(.enabled)
                }
            }

            HStack {
                statCard(title: "Thông báo", value: "\(viewModel.notificationsCount)")
                Spacer()
            }
        }
    }

    private var connectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Thiết bị Android kết nối")
                .font(.title3)
                .fontWeight(.semibold)

            if viewModel.connectedDevices.isEmpty {
                Text("Chưa có thiết bị kết nối")
                    .foregroundColor(.secondary)
            } else {
                VStack(spacing: 8) {
                    ForEach(viewModel.connectedDevices) { device in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading) {
                                Text(device.packageName)
                                    .font(.headline)
                                Text(device.ipAddress)
                                    .foregroundColor(.secondary)
                                    .font(.subheadline)
                                HStack(spacing: 8) {
                                    Text("Lần cuối:")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text(device.lastSeen, style: .relative)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Text("\(device.notificationsCount)")
                                        .font(.caption)
                                        .fontWeight(.semibold)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color(nsColor: .controlBackgroundColor)))
                                }
                            }
                            Spacer()
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(nsColor: .windowBackgroundColor)))
                    }
                }
            }
        }
    }

    private var qrSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Quét QR trên Android")
                .font(.title3)
                .fontWeight(.semibold)
            if let image = viewModel.qrImage {
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 220, height: 220)
                    .padding()
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color(nsColor: .windowBackgroundColor)))
            } else {
                Text("Không thể tạo QR code")
                    .foregroundColor(.secondary)
            }
        }
    }

    private var controlSection: some View {
        HStack(spacing: 12) {
            Button(action: viewModel.isServerRunning ? viewModel.stopServer : viewModel.startServer) {
                Label(viewModel.isServerRunning ? "Stop Server" : "Start Server",
                      systemImage: viewModel.isServerRunning ? "stop.circle" : "play.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button(action: viewModel.regenerateKeys) {
                Label("Regenerate Keys", systemImage: "key.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
    }

    private func statCard(title: String, value: String) -> some View {
        VStack(alignment: .leading) {
            Text(title.uppercased())
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(.title)
                .fontWeight(.bold)
        }
        .padding()
        .frame(maxWidth: 160, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color(nsColor: .controlBackgroundColor)))
    }
}

#Preview {
    ContentView(viewModel: ServerViewModel())
}
