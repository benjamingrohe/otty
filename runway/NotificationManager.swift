import Foundation
import UserNotifications

/// Handles the monthly check-in reminder: requesting permission, scheduling/canceling
/// the local notification, and detecting when the person taps it so the app can jump
/// straight into the check-in flow.
@Observable
class NotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationManager()

    /// Set to true when the person taps the reminder notification (from foreground,
    /// background, or a cold launch). HomeView watches this to force-open the
    /// check-in flow, then resets it.
    var didRequestCheckInFromNotification = false

    private let reminderIdentifier = "otty.monthlyCheckInReminder"
    private let testIdentifier = "otty.testNotification"

    func requestAuthorization(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }

    /// Schedules a repeating reminder on the 1st of every month at 10am.
    func scheduleMonthlyReminder() {
        let content = UNMutableNotificationContent()
        content.title = "Monthly Check-In"
        content.body = "Take a minute to update your plan — how'd this month go?"
        content.sound = .default

        var dateComponents = DateComponents()
        dateComponents.day = 1
        dateComponents.hour = 10
        dateComponents.minute = 0

        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)
        let request = UNNotificationRequest(identifier: reminderIdentifier, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request)
    }

    func cancelMonthlyReminder() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [reminderIdentifier])
    }

    /// Fires a one-time notification a few seconds out — lets someone verify the
    /// whole pipeline (permission, delivery, tap-to-open-check-in) actually
    /// works, without waiting for the real monthly trigger. Uses its own
    /// identifier so it never replaces or cancels the real scheduled reminder.
    func sendTestNotification() {
        let content = UNMutableNotificationContent()
        content.title = "Test: Monthly Check-In"
        content.body = "This is a test — if you're seeing this, delivery is working correctly."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(identifier: testIdentifier, content: content, trigger: trigger)

        UNUserNotificationCenter.current().add(request)
    }

    /// Checks the system's actual authorization status (in case it was revoked via
    /// the Settings app rather than in-app), calling back on the main thread.
    func checkAuthorizationStatus(completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                completion(settings.authorizationStatus == .authorized)
            }
        }
    }

    // Show the banner even if the app is already open when it fires.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound])
    }

    // Fires when the person taps the notification — from foreground, background,
    // or a fully terminated app relaunching into this.
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier = response.notification.request.identifier
        if identifier == reminderIdentifier || identifier == testIdentifier {
            didRequestCheckInFromNotification = true
        }
        completionHandler()
    }
}
