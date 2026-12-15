import UIKit

/// Subtle scanner haptics: tick while holding, thump on lock, success buzz
/// when a vehicle lands in the garage.
enum Haptics {
    static func tick() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6)
    }
    static func lock() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }
    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}
