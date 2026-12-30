import Accessibility
import SwiftUI

enum Spoken {
    static func say(_ words: String) {
        var announcement = AttributedString(words)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}
