import SwiftUI
import MessageUI
import UIKit

/// Wraps the native mail compose sheet so testers can send feedback without
/// leaving the app — pre-filled with the recipient, a subject, and some
/// device/app context to make triaging easier.
struct FeedbackMailView: UIViewControllerRepresentable {
    let recipient: String
    let subject: String
    let body: String
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let controller = MFMailComposeViewController()
        controller.mailComposeDelegate = context.coordinator
        controller.setToRecipients([recipient])
        controller.setSubject(subject)
        controller.setMessageBody(body, isHTML: false)
        return controller
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(dismiss: dismiss)
    }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) {
            self.dismiss = dismiss
        }
        func mailComposeController(_ controller: MFMailComposeViewController, didFinishWith result: MFMailComposeResult, error: Error?) {
            dismiss()
        }
    }
}

/// Who feedback goes to and what it says, shared by every place that offers it.
enum FeedbackMail {
    static let recipient = "benjamin.grohe@gmail.com"

    /// Includes app/OS/device context automatically so feedback is easier
    /// to triage without having to ask the tester follow-up questions.
    static var body: String {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "unknown"
        let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "unknown"
        let systemVersion = UIDevice.current.systemVersion
        let deviceModel = UIDevice.current.model

        return """


        ---
        What's working well, what's confusing, or anything that broke — all welcome.

        App version: \(appVersion) (\(buildNumber))
        iOS: \(systemVersion) · \(deviceModel)
        """
    }

    /// Opens the default mail app with a message ready to send. Returns false if there isn't one.
    @discardableResult
    static func open(subject: String) -> Bool {
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? subject
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? body
        guard let url = URL(string: "mailto:\(recipient)?subject=\(encodedSubject)&body=\(encodedBody)"),
              UIApplication.shared.canOpenURL(url) else { return false }
        UIApplication.shared.open(url)
        return true
    }
}

/// The tappable "Send Feedback" row for Profile. Presents the native mail
/// sheet when available; if the device has no mail account configured at
/// all — MFMailComposeViewController.canSendMail() is false, which is
/// always true on the Simulator and increasingly common on real devices
/// too — falls back to a mailto: link instead, which routes through
/// whatever mail app is actually set as default (not necessarily Apple
/// Mail, supported since iOS 14).
struct FeedbackRow: View {
    @State private var showingMailComposer = false
    @State private var showingMailUnavailableAlert = false

    private var subject: String { "Otty Feedback" }

    var body: some View {
        Button {
            if MFMailComposeViewController.canSendMail() {
                showingMailComposer = true
            } else {
                showingMailUnavailableAlert = !FeedbackMail.open(subject: subject)
            }
        } label: {
            HStack {
                Label("Send feedback", systemImage: "envelope")
                    .foregroundStyle(OttyTheme.textPrimary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(OttyTheme.textSecondary.opacity(0.5))
            }
        }
        .sheet(isPresented: $showingMailComposer) {
            FeedbackMailView(recipient: FeedbackMail.recipient, subject: subject, body: FeedbackMail.body)
        }
        .alert("No Mail App Set Up", isPresented: $showingMailUnavailableAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Couldn't find a way to open Mail. You can reach out directly at \(FeedbackMail.recipient).")
        }
    }
}
