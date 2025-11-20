import Foundation

struct NotificationPayload: Codable {
    let packageName: String
    let title: String
    let text: String
    let category: String
    let channelId: String
    let ongoing: Bool
    let timestamp: TimeInterval

    var displayTitle: String {
        title.isEmpty ? packageName : title
    }

    var displayBody: String {
        text.isEmpty ? packageName : text
    }
}
