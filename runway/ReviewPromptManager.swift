import Foundation

/// Tracks state for deciding WHEN to ask for an App Store rating. This
/// governs the app's own decision to CALL the system prompt — Apple's
/// StoreKit itself separately caps how often the actual UI can display
/// (at most a handful of times per year, regardless of how often
/// requestReview() is called), so this is about being thoughtful at our
/// end, not about controlling the final outcome.
///
/// The core principles this follows:
/// - Ask after a genuinely positive moment (a completed check-in), never
///   right after a stressful one (an off-track/red status).
/// - Give the person time to form a habit and see real value before ever
///   asking — not on their very first use.
/// - Space out repeat asks generously rather than nagging, since a
///   rejected or ignored prompt is a worse outcome than not asking at all.
enum ReviewPromptManager {
    private static let checkInCountKey = "reviewPrompt.checkInCount"
    private static let lastPromptedDateKey = "reviewPrompt.lastPromptedDate"

    /// The check-in count at which we first consider asking — well past
    /// onboarding, so the person has had a real chance to feel the app's
    /// value (the habit of checking in, watching the plan update) before
    /// being asked to rate it.
    private static let minimumCheckInsBeforeFirstAsk = 3
    /// After any ask, wait a generous stretch before ever considering
    /// asking again — a rating prompt is not something to repeat often.
    private static let minimumDaysBetweenAsks = 120

    /// Call this every time a check-in completes, regardless of whether a
    /// review prompt ends up being shown — this just keeps the count
    /// accurate for the next time shouldRequestReview is checked.
    static func recordCheckInCompleted() {
        let count = UserDefaults.standard.integer(forKey: checkInCountKey) + 1
        UserDefaults.standard.set(count, forKey: checkInCountKey)
    }

    /// Call this right after a positive moment — e.g. a freshly completed
    /// (not re-done) check-in — to decide whether THIS app should ask.
    /// Apple's system still separately decides whether the prompt actually
    /// displays.
    static func shouldRequestReview(currentStatus: RunwayStatus) -> Bool {
        // Never ask right after seeing an off-track status — that's a
        // stressful moment for the person, not a good one to ask in.
        guard currentStatus != .red else { return false }

        let checkInCount = UserDefaults.standard.integer(forKey: checkInCountKey)
        guard checkInCount >= minimumCheckInsBeforeFirstAsk else { return false }

        if let lastPrompted = UserDefaults.standard.object(forKey: lastPromptedDateKey) as? Date {
            let daysSince = Calendar.current.dateComponents([.day], from: lastPrompted, to: Date()).day ?? 0
            guard daysSince >= minimumDaysBetweenAsks else { return false }
        }

        return true
    }

    /// Call this immediately after actually invoking the system review
    /// request, so the next check runs against an up-to-date "last asked"
    /// date.
    static func recordPromptShown() {
        UserDefaults.standard.set(Date(), forKey: lastPromptedDateKey)
    }
}
