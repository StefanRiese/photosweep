import SwiftUI
import SweepCore

struct Sidebar: View {
    @Bindable var model: LibraryModel

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { scroll in
                List(selection: Binding(get: { model.groupID }, set: { if let id = $0 { model.show(id) } })) {
                    ForEach(model.visible) { group in
                        row(group).tag(group.id)
                    }
                }
                // The keys and Confirm select a stack without the list knowing. Only scrolls if it is out of view.
                .onChange(of: model.groupID) { _, id in
                    if let id { withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(id) } }
                }
            }
            .safeAreaInset(edge: .top, spacing: 0) {
                VStack(spacing: 8) {
                    Picker("Category", selection: $model.filter.category) {
                        Text("Sequences").tag(GroupFilter.Category.sequences)
                        Text("Clutter").tag(GroupFilter.Category.clutter)
                    }
                    Picker("Show", selection: $model.filter.status) {
                        Text("To Review").tag(GroupFilter.Status.toReview)
                        Text("Decided").tag(GroupFilter.Status.decided)
                        Text("Cleaned").tag(GroupFilter.Status.cleaned)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
            }
            footer
        }
    }

    /// Below the list and not on top of it, so that no stack shows through.
    private var footer: some View {
        VStack(spacing: 2) {
            action.padding(.bottom, 6)
            let doomed = model.photosToDelete
            Text("\(model.visible.count) of \(total) stacks")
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

    private var total: Int {
        model.review.groups.filter { ($0.topic == nil) == (model.filter.category == .sequences) }.count
    }

    /// What helps to get on faster in this category.
    @ViewBuilder private var action: some View {
        let clear = model.clearCases.count
        if model.filter.category == .sequences, clear > 0 {
            Button("Confirm \(clear) clear stacks…") { model.showsClearCases = true }
        } else if model.filter.category == .clutter, !model.settings.findsDocuments {
            Button("Find Receipts and Documents") {
                model.settings.findsDocuments = true
                model.settingsChanged()
            }
            .help("Looks at every photo of the library once. This can take a while.")
        }
    }

    private func row(_ group: PhotoGroup) -> some View {
        HStack(spacing: 10) {
            PhotoImage(source: model.source, id: group.id, sizes: [120], fill: true)
                .frame(width: 44, height: 44)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                if let topic = group.topic {
                    Text(topic.title)
                    Text("\(group.photos[0].date, format: .dateTime.month(.wide).year()) · \(group.photos.count) photos")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Text(group.photos[0].date, format: .dateTime.day().month().year())
                    Text("\(group.photos[0].date, format: .dateTime.hour().minute()) · \(group.photos.count) photos")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
            switch model.review.state(group.id) {
            case .open:
                if model.review.isClear(group.id) {
                    Image(systemName: "sparkles").foregroundStyle(.secondary).help("Clear case")
                }
            case .confirmed:
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green).help("Confirmed")
            case .skipped:
                Image(systemName: "arrow.uturn.right.circle").foregroundStyle(.secondary).help("Skipped")
            case .cleaned:
                Image(systemName: "checkmark").foregroundStyle(.secondary).help("Cleaned")
            }
        }
        .padding(.vertical, 3)
    }
}
