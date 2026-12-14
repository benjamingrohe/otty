import SwiftUI

/// Fetches and displays the privacy policy from its hosted gist. This is
/// deliberately the ONE network request anywhere in the app — everything
/// else stays fully on-device — but hosting the policy externally means it
/// can be updated later without shipping a new build, and no user data is
/// ever sent as part of the request (it's a plain GET for public text).
///
/// The source is a plain-text markdown file (no HTML/CSS), so rendering it
/// with a bare Text view would show literal "#" and "**" characters. This
/// uses a small, line-by-line parser instead — good enough for the
/// headers/bold/bullets this specific document actually uses, not a
/// general-purpose markdown renderer.
struct PrivacyPolicyView: View {
    private let policyURL = URL(string: "https://gist.githubusercontent.com/benjamingrohe/63054dfbb24c0de369915c9d3d4f16b2/raw/fa5c6056ee7c3ae9d6a02e7dfb562cef3707b3bc/gistfile1.txt")!

    @State private var rawText: String?
    @State private var loadFailed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let rawText {
                    ForEach(Array(parsedLines(rawText).enumerated()), id: \.offset) { _, line in
                        lineView(line)
                    }
                } else if loadFailed {
                    VStack(spacing: 12) {
                        Text("Couldn't load the privacy policy. Check your connection and try again.")
                            .font(.subheadline)
                            .foregroundStyle(OttyTheme.textSecondary)
                            .multilineTextAlignment(.center)
                        Button("Try Again") {
                            Task { await load() }
                        }
                        .buttonStyle(.ottyPrimary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 60)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 60)
                }
            }
            .padding(20)
        }
        .ottyBackground()
        .navigationTitle("Privacy Policy")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if rawText == nil {
                await load()
            }
        }
    }

    private func load() async {
        loadFailed = false
        do {
            let (data, _) = try await URLSession.shared.data(from: policyURL)
            if let text = String(data: data, encoding: .utf8) {
                rawText = text
            } else {
                loadFailed = true
            }
        } catch {
            loadFailed = true
        }
    }

    // MARK: - Lightweight markdown-aware line rendering

    private enum LineKind {
        case h1(String)
        case h2(String)
        case bullet(String)
        case boldLine(String)   // an entire line wrapped in "**...**"
        case body(String)
        case blank
    }

    private func parsedLines(_ text: String) -> [LineKind] {
        text.components(separatedBy: "\n").map { rawLine in
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                return .blank
            } else if line.hasPrefix("# ") {
                return .h1(String(line.dropFirst(2)))
            } else if line.hasPrefix("## ") {
                return .h2(String(line.dropFirst(3)))
            } else if line.hasPrefix("- ") {
                return .bullet(String(line.dropFirst(2)))
            } else if line.hasPrefix("**"), line.hasSuffix("**"), line.count > 4 {
                return .boldLine(String(line.dropFirst(2).dropLast(2)))
            } else {
                return .body(line)
            }
        }
    }

    @ViewBuilder
    private func lineView(_ line: LineKind) -> some View {
        switch line {
        case .h1(let text):
            Text(text)
                .font(.system(size: 22, weight: .bold, design: .serif))
                .foregroundStyle(OttyTheme.textPrimary)
                .padding(.top, 4)
        case .h2(let text):
            Text(text)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(OttyTheme.textPrimary)
                .padding(.top, 10)
        case .bullet(let text):
            HStack(alignment: .top, spacing: 8) {
                Text("•")
                Text(text)
            }
            .font(.system(size: 15))
            .foregroundStyle(OttyTheme.textSecondary)
        case .boldLine(let text):
            Text(text)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(OttyTheme.textPrimary)
        case .body(let text):
            Text(text)
                .font(.system(size: 15))
                .foregroundStyle(OttyTheme.textSecondary)
        case .blank:
            Spacer().frame(height: 2)
        }
    }
}
