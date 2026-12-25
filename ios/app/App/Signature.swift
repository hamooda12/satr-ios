import Foundation
import UserNotifications

/// An app from outside the store stops the day its signature runs out: after 7 days with a free Apple ID, a year with a paid one.
enum Signature {
    /// Nil when the app carries no profile (simulator, App Store).
    static var expires: Date? {
        Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision").flatMap { try? Data(contentsOf: $0) }.flatMap(expiry)
    }

    /// The profile is a signed envelope around a plain XML property list.
    static func expiry(in profile: Data) -> Date? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
              let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex) else { return nil }
        let list = try? PropertyListSerialization.propertyList(from: profile.subdata(in: start.lowerBound..<end.upperBound), format: nil)
        return (list as? [String: Any])?["ExpirationDate"] as? Date
    }

    /// One reminder a day ahead. It says "check", because the computer may have renewed the app since it was last opened.
    static func scheduleReminder() {
        guard let expires, expires.timeIntervalSinceNow > 86_460 else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { allowed, _ in
            guard allowed else { return }
            let content = UNMutableNotificationContent()
            content.title = String(localized: "remind")
            content.body = String(localized: "remind_text")
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: expires.timeIntervalSinceNow - 86_400, repeats: false)
            center.add(UNNotificationRequest(identifier: "expiry", content: content, trigger: trigger))  // the same id replaces the last one
        }
    }
}
