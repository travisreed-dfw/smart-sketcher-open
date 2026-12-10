import OpenSketcherCore
import SwiftUI

/// Tags for one or more items, and the place tags are made, renamed and deleted.
/// Deleting a tag never deletes items (SPEC §3.2).
struct TagsSheet: View {
    let app: AppModel
    let items: [Item]
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var renaming: OpenSketcherCore.Tag?
    @State private var renameText = ""
    @State private var deleting: OpenSketcherCore.Tag?

    private var tags: [OpenSketcherCore.Tag] {
        _ = app.library.revision
        return app.library.tags()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        TextField(tr("New Tag"), text: $newName)
                            .onSubmit(addTag)
                        Button(tr("Add"), action: addTag)
                            .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                if !tags.isEmpty {
                    Section {
                        ForEach(tags, id: \.id) { tag in
                            row(tag)
                        }
                    } footer: {
                        Text(tr("Tags show up as albums. Deleting a tag keeps its items.")).footnoteStyle()
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(items.isEmpty ? tr("Tags") : tr("Tags for Selected Items"))
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Done")) { dismiss() }
                }
            }
            .alert(tr("Rename Tag"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
                TextField(tr("Name"), text: $renameText)
                Button(tr("Cancel"), role: .cancel) {}
                Button(tr("Rename")) {
                    if let renaming { app.attempt { try app.library.rename(renaming, to: renameText) } }
                }
            }
            .confirmationDialog(
                tr("Delete this tag? Its items stay in your Library."),
                isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                titleVisibility: .visible
            ) {
                Button(tr("Delete Tag"), role: .destructive) {
                    if let deleting { app.attempt { try app.library.delete(deleting) } }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 380, minHeight: 360)
        #endif
    }

    private func row(_ tag: OpenSketcherCore.Tag) -> some View {
        let applied = !items.isEmpty && items.allSatisfy { item in item.tags.contains { $0.id == tag.id } }
        return Button {
            guard !items.isEmpty else { return }
            app.attempt {
                if applied { try app.library.remove(tag, from: items) } else { try app.library.add(tag, to: items) }
            }
        } label: {
            HStack {
                Label(tag.name, systemImage: "tag")
                    .foregroundStyle(.primary)
                Spacer()
                if applied {
                    Image(systemName: "checkmark")
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(applied ? .isSelected : [])
        .accessibilityHint(items.isEmpty ? "" : (applied ? tr("Removes this tag") : tr("Adds this tag")))
        .contextMenu { tagActions(tag) }
        .accessibilityActions { tagActions(tag) }
        .swipeActions {
            Button(tr("Delete"), role: .destructive) { deleting = tag }
            Button(tr("Rename")) { beginRename(tag) }
        }
    }

    @ViewBuilder
    private func tagActions(_ tag: OpenSketcherCore.Tag) -> some View {
        Button(tr("Rename")) { beginRename(tag) }
        Button(tr("Delete Tag"), role: .destructive) { deleting = tag }
    }

    private func beginRename(_ tag: OpenSketcherCore.Tag) {
        renameText = tag.name
        renaming = tag
    }

    private func addTag() {
        let name = newName
        app.attempt {
            let tag = try app.library.createTag(named: name)
            if !items.isEmpty { try app.library.add(tag, to: items) }
            newName = ""
        }
    }
}
