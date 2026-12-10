import OpenSketcherCore
import SwiftUI

/// Builds a sequence (SPEC §3.5): name it, add Library items as steps, reorder and
/// remove them. Steps can be dragged, and every row also has Move Up, Move Down and
/// Remove in a menu and as screen-reader actions (SPEC §3.6).
struct SequenceBuilderView: View {
    let app: AppModel
    @State private var model: SequenceBuilderModel
    @State private var isAddingSteps = false

    init(app: AppModel, sequence: StepSequence) {
        self.app = app
        _model = State(initialValue: SequenceBuilderModel(app: app, sequence: sequence))
    }

    var body: some View {
        if model.isAvailable {
            content
        }
    }

    private var content: some View {
        @Bindable var model = model
        return List {
            Section {
                TextField(tr("Sequence Name"), text: $model.name)
                    #if os(macOS)
                    // A plain Mac text field in a list looks like a label; the border
                    // shows it can be typed in.
                    .textFieldStyle(.roundedBorder)
                    #endif
                    .onSubmit { model.commitName() }
                    .accessibilityLabel(tr("Sequence Name"))
            } header: {
                Text(tr("Name")).accessibilityAddTraits(.isHeader)
            }
            Section {
                if model.steps.isEmpty {
                    Text(tr("No steps yet. Add pictures, text or drawings from your Library."))
                        .foregroundStyle(Palette.secondaryText)
                }
                ForEach(Array(model.steps.enumerated()), id: \.offset) { position, item in
                    stepRow(position: position, item: item)
                }
                .onMove { model.move(fromOffsets: $0, toOffset: $1) }
                .onDelete { model.remove(atOffsets: $0) }
                Button { isAddingSteps = true } label: {
                    Label(tr("Add Steps"), systemImage: "plus")
                }
            } header: {
                Text(tr("Steps")).accessibilityAddTraits(.isHeader)
            }
        }
        .navigationTitle(model.sequence.name)
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                NavigationLink(value: Route.sequencePlayer(model.sequence.id)) {
                    Label(tr("Play"), systemImage: "play.fill")
                }
                .disabled(!model.canPlay)
                .accessibilityHint(tr("Steps through the sequence on the projector."))
            }
            #if !os(macOS)
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            #endif
        }
        .sheet(isPresented: $isAddingSteps) {
            StepPickerSheet(app: app) { model.add($0) }
        }
        .onChange(of: app.library.revision) { model.reload() }
        .onDisappear { model.commitName() }
    }

    private func stepRow(position: Int, item: Item) -> some View {
        HStack(spacing: 12) {
            Thumbnail(app: app, item: item).frame(width: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Step %@", "\(position + 1)")).font(.subheadline).foregroundStyle(Palette.secondaryText)
                Text(item.name)
            }
            Spacer(minLength: 0)
            Menu {
                Button(tr("Move Up"), systemImage: "arrow.up") { model.moveUp(position) }
                    .disabled(!model.canMoveUp(position))
                Button(tr("Move Down"), systemImage: "arrow.down") { model.moveDown(position) }
                    .disabled(!model.canMoveDown(position))
                Button(tr("Remove Step"), systemImage: "minus.circle", role: .destructive) { model.remove(at: position) }
            } label: {
                Label(tr("Step %@ options", "\(position + 1)"), systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Step %@ of %@: %@", "\(position + 1)", "\(model.steps.count)", "\(item.name)"))
        .accessibilityActions {
            if model.canMoveUp(position) { Button(tr("Move Up")) { model.moveUp(position) } }
            if model.canMoveDown(position) { Button(tr("Move Down")) { model.moveDown(position) } }
            Button(tr("Remove Step"), role: .destructive) { model.remove(at: position) }
        }
    }
}

/// Pick Library items to add as steps, in the order they are ticked.
struct StepPickerSheet: View {
    let app: AppModel
    let onAdd: ([Item]) -> Void
    @State private var chosen: [UUID] = []
    @State private var searchText = ""
    @Environment(\.dismiss) private var dismiss

    private var items: [Item] {
        app.library.items(matching: LibraryQuery(scope: .all, searchText: searchText))
    }

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    EmptyState(
                        tr("Nothing to Add"), systemImage: "photo.on.rectangle",
                        description: Text(tr("Add pictures, text or drawings to your Library first."))
                    )
                } else {
                    List(items) { item in
                        let order = chosen.firstIndex(of: item.id)
                        Button { toggle(item) } label: {
                            HStack(spacing: 12) {
                                Thumbnail(app: app, item: item).frame(width: 64)
                                Text(item.name).foregroundStyle(.primary)
                                Spacer(minLength: 0)
                                if let order {
                                    Label(tr("Step %@", "\(order + 1)"), systemImage: "checkmark.circle.fill")
                                        .labelStyle(.titleAndIcon)
                                        .font(.subheadline)
                                }
                            }
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(item.name)
                        .accessibilityValue(order == nil ? tr("Not chosen") : tr("Chosen"))
                        .accessibilityAddTraits(order == nil ? .isButton : [.isButton, .isSelected])
                    }
                }
            }
            .searchable(text: $searchText)
            .navigationTitle(tr("Add Steps"))
            #if !os(macOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Add")) {
                        onAdd(chosen.compactMap { app.library.item(id: $0) })
                        dismiss()
                    }
                    .disabled(chosen.isEmpty)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }

    private func toggle(_ item: Item) {
        if let index = chosen.firstIndex(of: item.id) {
            chosen.remove(at: index)
        } else {
            chosen.append(item.id)
        }
    }
}
