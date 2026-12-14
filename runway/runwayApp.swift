import SwiftUI
import UIKit
import UserNotifications

class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationManager.shared
        return true
    }
}

@main
struct runwayApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                // Forces light appearance app-wide regardless of the device's system
                // setting. The design system (colors, gradients, cards) was built
                // entirely for light mode — without this, dark mode would show
                // system controls (keyboards, alerts, share sheets) in dark styling
                // while our custom views stay light, an inconsistent, broken-looking
                // mix. Revisit this if/when a proper adaptive dark palette is built.
                .preferredColorScheme(.light)
        }
    }
}
