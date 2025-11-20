//
//  android_to_mac_notification_bridgeApp.swift
//  android_to_mac_notification_bridge
//
//  Created by Hiep on 20/11/25.
//

import SwiftUI

@main
struct android_to_mac_notification_bridgeApp: App {
    @StateObject private var viewModel = ServerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView(viewModel: viewModel)
        }
    }
}
