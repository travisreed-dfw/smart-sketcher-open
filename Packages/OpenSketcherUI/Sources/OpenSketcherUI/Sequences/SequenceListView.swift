import OpenSketcherCore
import SwiftUI

/// Every step-by-step sequence (SPEC §3.5).
struct SequenceListView: View {
    let app: AppModel
    @State private var path: StepSequence?
    @State private var pendingDelete: StepSequence?

    private var sequences: [StepSequence] {
        _ = app.library.revision
        return app.library.sequences()
    }

    var body: some View {
        if app.flags[.sequences] {
            content
        }
    }

    private var content: some View {
        Group {
            if sequences.isEmpty {
                ContentUnavailableView {
                    Label(tr("No Sequences Yet"), systemImage: "list.number")
                } description: {
                    Text(tr("A sequence is a set of pictures you step through one at a time, like a drawing lesson."))
                } actions: {
                    Button(tr("New Sequence")) { create() }
                        .buttonStyle(.borderedProminent)
                }
            } else {
                List {
                    ForEach(sequences) { sequence in
                        NavigationLink(value: Route.sequenceBuilder(sequence.id)) {
                            row(sequence)
                        }
                        .swipeActions {
                            Button(tr("Delete"), role: .destructive) { pendingDelete = sequence }
                        }
                        .contextMenu {
                            Button(tr("Delete"), systemImage: "trash", role: .destructive) { pendingDelete = sequence }
                        }
                        .accessibilityAction(named: tr("Delete")) { pendingDelete = sequence }
                    }
                }
            }
        }
        .navigationTitle(tr("Sequences"))
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { create() } label: { Label(tr("New Sequence"), systemImage: "plus") }
            }
        }
        .navigationDestination(item: $path) { sequence in
            SequenceBuilderView(app: app, sequence: sequence)
        }
        .confirmationDialog(
            tr("Delete this sequence?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { sequence in
            Button(tr("Delete Sequence"), role: .destructive) {
                app.attempt { try app.library.delete(sequence) }
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: { _ in
            Text(tr("The pictures in it stay in your Library."))
        }
    }

    private func row(_ sequence: StepSequence) -> some View {
        HStack(spacing: 12) {
            if let first = sequence.items.first {
                Thumbnail(app: app, item: first).frame(width: 64)
            } else {
                Image(systemName: "list.number")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                    .frame(width: 64)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(sequence.name)
                Text(tr("Steps: %@", "\(sequence.stepCount)")).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func create() {
        app.attempt { path = try app.library.createSequence() }
    }
}
