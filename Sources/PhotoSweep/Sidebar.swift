import SwiftUI
import SweepCore

struct Sidebar: View {
    @Bindable var model: LibraryModel

    var body: some View {
        List(selection: Binding(get: { model.groupID }, set: { if let id = $0 { model.show(id) } })) {
            ForEach(model.review.groups) { group in
                row(group).tag(group.id)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { settings }
        .navigationTitle("Photo Sweep")
    }

    private func row(_ group: PhotoGroup) -> some View {
        HStack(spacing: 10) {
            PhotoImage(source: model.source, id: group.id, sizes: [120], fill: true)
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6))
            VStack(alignment: .leading, spacing: 2) {
                Text(group.photos[0].date, format: .dateTime.day().month().year())
                Text("\(group.photos.count) photos · keep \(model.review.count(.keep, in: group))")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            switch model.review.state(group.id) {
            case .open: EmptyView()
            case .confirmed:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).help("Confirmed")
            case .skipped:
                Image(systemName: "arrow.uturn.right.circle").foregroundStyle(.secondary).help("Skipped")
            }
        }
        .padding(.vertical, 2)
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 6) {
            Divider()
            Group {
                Text("Longest pause: \(Int(model.settings.maxGap)) s")
                Slider(value: $model.settings.maxGap, in: 5...300, step: 5) { editing in
                    if !editing { model.settingsChanged() }
                }
                Text("Difference allowed: \(model.settings.maxDistance, format: .number.precision(.fractionLength(2)))")
                Slider(value: $model.settings.maxDistance, in: 0.1...1.2, step: 0.05) { editing in
                    if !editing { model.settingsChanged() }
                }
                Text(summary).foregroundStyle(.secondary)
                if model.unreadable > 0 {
                    Text("\(model.unreadable) photos could not be compared.").foregroundStyle(.orange)
                }
            }
            .font(.caption)
            .padding(.horizontal, 12)
        }
        .padding(.bottom, 10)
        .background(.bar)
    }

    private var summary: String {
        "\(model.review.groups.count) groups, \(model.review.openCount) open · "
            + "\(model.review.confirmedDeletions.count) marked to delete"
    }
}
