import SwiftUI
import SweepCore

struct Sidebar: View {
    @Bindable var model: LibraryModel

    var body: some View {
        List(selection: Binding(get: { model.groupID }, set: { if let id = $0 { model.show(id) } })) {
            ForEach(model.visible) { group in
                row(group).tag(group.id)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            Picker("Show", selection: $model.filter.status) {
                Text("To Review").tag(GroupFilter.Status.toReview)
                Text("Done").tag(GroupFilter.Status.done)
                Text("All").tag(GroupFilter.Status.all)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 2) {
                let doomed = model.photosToDelete
                Text("\(model.visible.count) of \(model.review.groups.count) stacks")
                Text([String(localized: "\(doomed.count) photos to delete"), model.size(of: doomed)]
                    .compactMap { $0 }.joined(separator: " · "))
                if model.unreadable > 0 {
                    Text("\(model.unreadable) photos could not be compared")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity)
            .padding(8)
        }
    }

    private func row(_ group: PhotoGroup) -> some View {
        HStack(spacing: 10) {
            PhotoImage(source: model.source, id: group.id, sizes: [120], fill: true)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(group.photos[0].date, format: .dateTime.day().month().year())
                Text("\(group.photos[0].date, format: .dateTime.hour().minute()) · \(group.photos.count) photos")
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
        .padding(.vertical, 3)
    }
}
