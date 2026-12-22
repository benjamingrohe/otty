import AppIntents
import WidgetKit

// The widget's buttons. They run without opening Otty: log an amount, or undo the last tap.

nonisolated struct LogSpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "Log spending"
    static let description = IntentDescription("Adds an amount to this week's spending in Otty.")

    @Parameter(title: "Amount")
    var amount: Int

    init() {}

    init(amount: Int) {
        self.amount = amount
    }

    func perform() async throws -> some IntentResult {
        OttySharedStore.addEntry(amount: Double(amount))
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

nonisolated struct UndoLastSpendingIntent: AppIntent {
    static let title: LocalizedStringResource = "Undo last spending"
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        OttySharedStore.undoLast()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}

/// Links the widget opens in the app.
nonisolated enum OttyLink {
    static let week = URL(string: "otty://week")!
    static let plan = URL(string: "otty://plan")!
}
