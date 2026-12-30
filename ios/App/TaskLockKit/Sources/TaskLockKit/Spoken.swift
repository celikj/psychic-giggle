import Accessibility
import SwiftUI

enum Spoken {
    static func say(_ words: String, queued: Bool = false) {
        var announcement = AttributedString(words)
        announcement.accessibilitySpeechAnnouncementPriority = queued ? .low : .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}
