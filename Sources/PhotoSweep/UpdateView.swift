import SwiftUI
import SweepCore

struct UpdateView: View {
    @Bindable var updater: Updater
    let beforeQuit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            switch updater.state {
            case .idle, .checking:
                ProgressView("Looking for updates…").frame(maxWidth: .infinity)
            case .upToDate:
                title("Photo Sweep is up to date")
                Text("You have version \(updater.current?.description ?? "?").").foregroundStyle(.secondary)
            case .available(let release):
                title("Version \(release.version.description) is available")
                Text("You have version \(updater.current?.description ?? "?").").foregroundStyle(.secondary)
                ScrollView {
                    Text(Self.formatted(release.notes))
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 220)
            case .downloading:
                ProgressView("Downloading the update…").frame(maxWidth: .infinity)
            case .restarting:
                ProgressView("Restarting…").frame(maxWidth: .infinity)
            case .failed(let message):
                title("The update did not work")
                Text(message)
                Link("Open the download page", destination: Updater.page)
            }
            UpdateSchedulePicker(updater: updater)
                .disabled(updater.state == .downloading || updater.state == .restarting)
            HStack {
                Spacer()
                Button("Close") { updater.showsWindow = false }.keyboardShortcut(.cancelAction)
                if case .available(let release) = updater.state {
                    Button("Install and Restart") {
                        Task { await updater.install(release, beforeQuit: beforeQuit) }
                    }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                }
            }
            .disabled(updater.state == .downloading || updater.state == .restarting)
        }
        .padding(20)
        .frame(width: 440)
        .interactiveDismissDisabled(updater.state == .downloading || updater.state == .restarting)
    }

    /// Headings and lists of the changelog, which SwiftUI does not show by itself.
    static func formatted(_ notes: String) -> AttributedString {
        let lines = notes.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: .newlines)
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return lines.reduce(into: AttributedString()) { result, line in
            var text = line
            let isHeading = text.hasPrefix("#")
            if isHeading { text = String(text.drop { $0 == "#" || $0 == " " }) }
            if text.hasPrefix("- ") { text = "• " + text.dropFirst(2) }
            var part = (try? AttributedString(markdown: text, options: options)) ?? AttributedString(text)
            if isHeading { part.font = .headline }
            result += part + AttributedString("\n")
        }
    }

    private func title(_ text: LocalizedStringKey) -> some View { Text(text).font(.title3).bold() }
}
