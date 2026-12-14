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

/// The tappable "Send Feedback" row for Profile. Presents the native mail
/// sheet when available; if the device has no mail account configured at
/// all — MFMailComposeViewController.canSendMail() is false, which is
/// always true on the Simulator and increasingly common on real devices
/// too — falls back to a mailto: link instead, which routes through
/// whatever mail app is actually set as default (not necessarily Apple
/// Mail, supported since iOS 14).
struct FeedbackRow: View {
    private let recipient = "benjamin.grohe@gmail.com"
    @State private var showingMailComposer = false
    @State private var showingMailUnavailableAlert = false

    private var subject: String { "Otty Feedback" }

    /// Includes app/OS/device context automatically so feedback is easier
    /// to triage without having to ask the tester follow-up questions.
    private var feedbackBodyTemplate: String {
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

    var body: some View {
        Button {
            if MFMailComposeViewController.canSendMail() {
                showingMailComposer = true
            } else {
                openMailtoFallback()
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
            FeedbackMailView(recipient: recipient, subject: subject, body: feedbackBodyTemplate)
        }
        .alert("No Mail App Set Up", isPresented: $showingMailUnavailableAlert) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Couldn't find a way to open Mail. You can reach out directly at \(recipient).")
        }
    }

    private func openMailtoFallback() {
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? subject
        let encodedBody = feedbackBodyTemplate.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? feedbackBodyTemplate
        guard let url = URL(string: "mailto:\(recipient)?subject=\(encodedSubject)&body=\(encodedBody)"),
              UIApplication.shared.canOpenURL(url) else {
            showingMailUnavailableAlert = true
            return
        }
        UIApplication.shared.open(url)
    }
}
