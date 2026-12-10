import SwiftUI

/// Speaks status changes to screen-reader users without moving their focus
/// (SPEC §3.6): send started, sent, failed, import finished.
@MainActor
enum Announcer {
    static func say(_ message: String) {
        var text = AttributedString(message)
        text.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(text).post()
    }
}
