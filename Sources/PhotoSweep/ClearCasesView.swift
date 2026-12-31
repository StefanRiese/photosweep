import SwiftUI
import SweepCore

/// A quick look at all clear stacks, to confirm them together.
struct ClearCasesView: View {
    @Bindable var model: LibraryModel
    /// As they were when the window opened, so that nothing moves under the mouse.
    @State private var groups: [PhotoGroup]
    @State private var excluded: Set<String> = []

    init(model: LibraryModel) {
        self.model = model
        _groups = State(initialValue: model.clearCases)
    }

    var body: some View {
        // A stack of which nothing is kept is not confirmed here, that needs its own question.
        let chosen = groups.filter { !excluded.contains($0.id) && model.review.count(.keep, in: $0) > 0 }
        VStack(spacing: 0) {
            VStack(spacing: 4) {
                Text("Clear stacks").font(.title2).bold()
                Text("One shot is clearly better here, or the shots look the same. Uncheck what you want to see yourself.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(20)
            List(groups) { group in
                HStack(spacing: 12) {
                    Toggle("Confirm", isOn: Binding(
                        get: { !excluded.contains(group.id) },
                        set: { if $0 { excluded.remove(group.id) } else { excluded.insert(group.id) } }))
                        .labelsHidden()
                    ScrollView(.horizontal) {
                        LazyHStack(spacing: 6) {
                            ForEach(group.photos) { photo in thumbnail(photo) }
                        }
                    }
                    .scrollIndicators(.never)
                    .frame(height: 80)
                }
                .opacity(excluded.contains(group.id) ? 0.5 : 1)
            }
            HStack {
                Text("Nothing is deleted yet. Click a photo to switch between keep and delete.")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Not Now", role: .cancel) { model.showsClearCases = false }
                    .keyboardShortcut(.cancelAction)
                Button("Confirm \(chosen.count) Stacks") { model.confirmAll(chosen.map(\.id)) }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen.isEmpty)
            }
            .padding(20)
        }
        .frame(width: 820, height: 620)
    }

    private func thumbnail(_ photo: Photo) -> some View {
        let deleted = model.review.mark(photo.id) == .delete
        return Button { model.toggle(photo.id) } label: {
            PhotoImage(source: model.source, id: photo.id, sizes: [300], fill: true)
                .frame(width: 100, height: 80)
                .opacity(deleted ? 0.35 : 1)
                .overlay(alignment: .topLeading) {
                    Image(systemName: deleted ? "xmark.circle.fill" : "checkmark.circle.fill")
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, deleted ? .red : .green)
                        .padding(4)
                }
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(deleted ? "Delete" : "Keep")
    }
}
