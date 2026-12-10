import OpenSketcherCore
import SketcherKit
import SwiftUI

/// One cartridge's folder: a grid of its lessons, each with the user's own cover
/// photo if they have taken one.
struct CartridgeFolderView: View {
    let app: AppModel
    let id: CartridgeID
    @Environment(\.dismiss) private var dismiss
    @State private var isRenaming = false
    @State private var name = ""
    @State private var isTakingCover = false
    @State private var isDeleting = false

    private var model: CartridgesModel { app.cartridges }
    private let columns = [GridItem(.adaptive(minimum: 130, maximum: 220), spacing: 12)]

    var body: some View {
        if let folder = model.store.folder(id) {
            content(folder)
        } else {
            EmptyState(
                tr("No Longer Here"), systemImage: "questionmark.folder",
                description: Text(tr("This cartridge was removed from your list."))
            )
        }
    }

    private func content(_ folder: CartridgeFolder) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                notices(folder)
                if let count = folder.lessonCount {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(1...count, id: \.self) { lesson in
                            NavigationLink(value: CartridgeRoute.lesson(id, lesson)) {
                                LessonTile(model: model, folder: folder, lesson: lesson)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding()
        }
        .navigationTitle(folder.name)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button {
                        name = folder.name
                        isRenaming = true
                    } label: { Label(tr("Rename"), systemImage: "pencil") }
                    Button { isTakingCover = true } label: { Label(CoverPhoto.actionTitle, systemImage: "camera") }
                    if !folder.unmeasuredLessons.isEmpty {
                        Button { model.scanAll(in: id) } label: {
                            Label(tr("Count Steps in Every Lesson"), systemImage: "list.number")
                        }
                        .disabled(!model.isInserted(id) || model.isWorking)
                    }
                    Divider()
                    Button(role: .destructive) { isDeleting = true } label: {
                        Label(tr("Remove Cartridge"), systemImage: "trash")
                    }
                } label: {
                    Label(tr("More"), systemImage: "ellipsis.circle")
                }
            }
        }
        .task { if model.hasProjector { await model.refresh() } }
        .alert(tr("Rename Cartridge"), isPresented: $isRenaming) {
            TextField(tr("Name"), text: $name)
            Button(tr("Save")) { app.attempt { try model.store.rename(id, to: name) } }
            Button(tr("Cancel"), role: .cancel) {}
        }
        .confirmationDialog(tr("Remove this cartridge from your list?"), isPresented: $isDeleting, titleVisibility: .visible) {
            Button(tr("Remove Cartridge"), role: .destructive) {
                app.attempt { try model.store.delete(id) }
                dismiss()
            }
        } message: {
            Text(tr("Its name and the cover photos you took are deleted. The cartridge itself is not changed."))
        }
        .coverPhotoPicker(isPresented: $isTakingCover) { data in
            app.attempt { try model.store.setCover(data, for: id) }
        } failed: { app.report($0) }
    }

    @ViewBuilder private func notices(_ folder: CartridgeFolder) -> some View {
        if let scan = model.scan {
            HStack(spacing: 12) {
                ProgressView(value: Double(scan.done), total: Double(max(scan.total, 1)))
                    .accessibilityLabel(tr("Counting steps"))
                    .accessibilityValue(tr("%@ of %@", "\(scan.done)", "\(scan.total)"))
                Button(tr("Stop")) { model.cancelScan() }
            }
        } else if !model.isInserted(id) {
            Label(
                model.hasProjector
                    ? tr("Put this cartridge in the projector to use its lessons.")
                    : tr("Choose a projector on the Projector screen first."),
                systemImage: "info.circle"
            )
            .foregroundStyle(Palette.secondaryText)
            if model.hasProjector {
                Button { Task { await model.refresh() } } label: {
                    Label(tr("Check Projector"), systemImage: "arrow.clockwise")
                }
                .secondaryButton()
                .disabled(model.isWorking)
            }
        } else if folder.lessonCount == nil {
            Button { Task { await model.countLessons(in: id) } } label: {
                Label(tr("Count the Lessons"), systemImage: "number")
            }
            .secondaryButton()
            .disabled(model.isWorking)
        }
        if let failure = model.failure {
            Label(failure, systemImage: "exclamationmark.triangle").foregroundStyle(Palette.secondaryText)
        }
    }
}

private struct LessonTile: View {
    let model: CartridgesModel
    let folder: CartridgeFolder
    let lesson: Int

    var body: some View {
        let info = folder.lesson(lesson)
        VStack(alignment: .leading, spacing: 6) {
            CoverImage(url: model.store.coverURL(lesson: lesson, in: folder)) {
                Text("\(lesson)").font(.largeTitle.bold()).foregroundStyle(Palette.secondaryText)
            }
            Text(info.name ?? tr("Lesson %@", "\(lesson)"))
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if let steps = info.stepCount {
                Text(tr("%@ steps", "\(steps)")).font(.footnote).foregroundStyle(Palette.secondaryText)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}
