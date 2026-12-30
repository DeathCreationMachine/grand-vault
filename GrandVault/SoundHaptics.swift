import UIKit
import UserNotifications

/// Subtle scanner haptics: tick while holding, thump on lock, success
/// buzz when a vehicle lands in the garage. Off switch in Settings.
enum Haptics {
    static var enabled: Bool {
        UserDefaults.standard.object(forKey: "hapticsEnabled") == nil
            || UserDefaults.standard.bool(forKey: "hapticsEnabled")
    }
    static func tick() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
    }
    static func lock() {
        guard enabled else { return }
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        guard enabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

/// Optional daily reminder that new Daily Bounties are up.
/// Off by default; enabling it asks for notification permission.
enum BountyReminder {
    private static let id = "gv.dailyBounties"

    static func setEnabled(_ enabled: Bool) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        guard enabled else { return }
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = tr("Daily Bounties are up")
            content.body = tr("Three new bounties today. Scan a car and claim the credit.")
            content.sound = .default
            var when = DateComponents()
            when.hour = 19
            when.minute = 0
            let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
        }
    }
}
