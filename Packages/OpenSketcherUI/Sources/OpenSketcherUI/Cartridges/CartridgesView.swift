import OpenSketcherCore
import SketcherKit
import SwiftUI

enum CartridgeRoute: Hashable {
    case folder(CartridgeID)
    case lesson(CartridgeID, Int)
}

/// The Cartridges screen (SPEC §3.7): what is in the projector now, and the user's
/// folders, one per cartridge.
struct CartridgesView: View {
    let app: AppModel
    /// Type-erased on purpose. When the sidebar swaps this screen for another, SwiftUI
    /// hands this stack the other screen's path for a moment; a typed array cannot
    /// hold those values and the app stopped (seen on an iPad).
    @State private var path = NavigationPath()
    @State private var isNaming = false
    @State private var newName = ""

    private var model: CartridgesModel { app.cartridges }

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    slotRow
                    if let failure = model.failure {
                        Label(failure, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(Palette.secondaryText)
                    }
                } header: {
                    Text(tr("In the Projector")).accessibilityAddTraits(.isHeader)
                }
                Section {
                    if model.store.folders.isEmpty {
                        Text(tr("Cartridges you add appear here. Put one in the projector to add it."))
                            .foregroundStyle(Palette.secondaryText)
                    }
                    ForEach(model.store.folders) { folder in
                        NavigationLink(value: CartridgeRoute.folder(folder.id)) { FolderRow(model: model, folder: folder) }
                    }
                } header: {
                    Text(tr("Your Cartridges")).accessibilityAddTraits(.isHeader)
                } footer: {
                    Text(tr("Open Sketcher can't see the drawings on a cartridge. It asks the projector to show them, and any cover pictures are photos you take yourself."))
                        .footnoteStyle()
                }
            }
            .navigationTitle(tr("Cartridges"))
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await model.refresh() } } label: {
                        Label(tr("Check Projector"), systemImage: "arrow.clockwise")
                    }
                    .disabled(model.isWorking || !model.hasProjector)
                }
            }
            .navigationDestination(for: CartridgeRoute.self) { route in
                switch route {
                case .folder(let id): CartridgeFolderView(app: app, id: id)
                case .lesson(let id, let lesson): LessonView(app: app, id: id, lesson: lesson)
                }
            }
            .task { if model.hasProjector { await model.refresh() } }
            .alert(tr("Name This Cartridge"), isPresented: $isNaming) {
                TextField(tr("Name"), text: $newName)
                Button(tr("Add")) {
                    Task {
                        if let id = await model.addInserted(name: newName) { path.append(CartridgeRoute.folder(id)) }
                    }
                }
                Button(tr("Cancel"), role: .cancel) {}
            } message: {
                Text(tr("Use whatever name helps you recognise it. You can add a photo of it afterwards."))
            }
        }
    }

    @ViewBuilder private var slotRow: some View {
        if !model.hasProjector {
            Text(tr("Choose a projector on the Projector screen first."))
                .foregroundStyle(Palette.secondaryText)
        } else {
            switch model.slot {
            case .unknown:
                Button { Task { await model.refresh() } } label: {
                    Label(tr("Connect and Check"), systemImage: "videoprojector")
                }
                .disabled(model.isWorking)
            case .empty:
                Label(tr("No cartridge in the projector."), systemImage: "eject")
                    .foregroundStyle(Palette.secondaryText)
            case .cartridge(let id):
                if let folder = model.store.folder(id) {
                    NavigationLink(value: CartridgeRoute.folder(id)) {
                        Label(folder.name, systemImage: "checkmark.circle")
                    }
                } else {
                    Button {
                        newName = ""
                        isNaming = true
                    } label: {
                        Label(tr("Add This Cartridge"), systemImage: "plus.circle")
                    }
                    .disabled(model.isWorking)
                }
            }
        }
    }
}

private struct FolderRow: View {
    let model: CartridgesModel
    let folder: CartridgeFolder

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: model.store.coverURL(for: folder)) {
                Image(systemName: "rectangle.stack").font(.title2).foregroundStyle(Palette.secondaryText)
            }
            .frame(width: 72)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                if let count = folder.lessonCount {
                    Text(tr("%@ lessons", "\(count)")).font(.subheadline).foregroundStyle(Palette.secondaryText)
                }
                if model.isInserted(folder.id) {
                    Text(tr("In the projector now")).font(.subheadline).foregroundStyle(Palette.secondaryText)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
