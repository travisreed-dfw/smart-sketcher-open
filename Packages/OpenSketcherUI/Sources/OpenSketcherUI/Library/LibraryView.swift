import OpenSketcherCore
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// The Library (SPEC §3.2): everything saved on the device, as a grid or as albums.
struct LibraryView: View {
    private enum Sheet: Identifiable {
        case newText, newDrawing, camera
        case tags([UUID])

        var id: String {
            switch self {
            case .newText: "text"
            case .newDrawing: "drawing"
            case .camera: "camera"
            case .tags(let ids): "tags" + ids.map(\.uuidString).joined()
            }
        }
    }

    let app: AppModel
    let showsCollections: Bool
    @State private var model: LibraryModel
    @State private var sheet: Sheet?
    @State private var isDrawing = false
    @State private var pushed: Route?
    @State private var photoPicks: [PhotosPickerItem] = []
    @State private var isPickingPhotos = false
    @State private var isPickingFiles = false
    @State private var pendingDelete: [Item] = []
    @State private var renaming: Item?
    @State private var renameText = ""
    @State private var isExplainingClipart = false
    @AppStorage("library.layout") private var layoutRaw = LibraryModel.Layout.grid.rawValue
    @AppStorage("hasSeenClipartNote") private var hasSeenClipartNote = false
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(app: AppModel, scope: LibraryScope, showsCollections: Bool) {
        self.app = app
        self.showsCollections = showsCollections
        _model = State(initialValue: LibraryModel(app: app, scope: scope))
    }

    private var layout: LibraryModel.Layout {
        model.offersAlbums && showsCollections ? (LibraryModel.Layout(rawValue: layoutRaw) ?? .grid) : .grid
    }

    private var columns: [GridItem] {
        [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 240 : 150), spacing: 16, alignment: .top)]
    }

    var body: some View {
        let items = model.items
        Group {
            if items.isEmpty, layout == .grid {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 20) {
                        if showsCollections, model.offersSequences {
                            NavigationLink(value: Route.sequences) {
                                Label(tr("Sequences"), systemImage: "list.number")
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 6)
                            }
                            .buttonStyle(.bordered)
                        }
                        if layout == .albums {
                            albums
                        } else {
                            LazyVGrid(columns: columns, spacing: 20) {
                                ForEach(items, id: \.id) { item in
                                    cell(item)
                                }
                            }
                        }
                    }
                    .padding()
                }
            }
        }
        .overlay(alignment: .bottom) {
            if model.isImporting {
                ProgressView(tr("Adding…"))
                    .padding()
                    .background(.regularMaterial, in: .capsule)
                    .padding()
            }
        }
        .navigationTitle(model.title)
        .searchable(text: $model.searchText, prompt: tr("Search names and tags"))
        .toolbar { toolbar }
        .navigationDestination(item: $pushed) { route in
            switch route {
            case .item(let id):
                if let item = app.library.item(id: id) {
                    ItemDetailView(app: app, item: item)
                }
            case .sequenceBuilder(let id):
                if let sequence = app.library.sequences().first(where: { $0.id == id }) {
                    SequenceBuilderView(app: app, sequence: sequence)
                }
            default:
                EmptyView()
            }
        }
        .photosPicker(isPresented: $isPickingPhotos, selection: $photoPicks, matching: .images)
        .onChange(of: photoPicks) { _, picks in
            guard !picks.isEmpty else { return }
            photoPicks = []
            Task {
                var batch: [(data: Data, name: String?)] = []
                for pick in picks {
                    if let data = try? await pick.loadTransferable(type: Data.self) { batch.append((data, nil)) }
                }
                if batch.count < picks.count { app.report(ImportError.decodeFailed) }
                await model.importImages(batch, source: .photos)
            }
        }
        .fileImporter(
            isPresented: $isPickingFiles, allowedContentTypes: [.image, .svg], allowsMultipleSelection: true
        ) { result in
            switch result {
            case .success(let urls): Task { await model.importFiles(urls) }
            case .failure(let error): app.report(error)
            }
        }
        .dropDestination(for: Data.self) { dropped, _ in
            // Dragging one of our own cells carries its id, not an image.
            let images = dropped.filter { $0.count > 64 }
            guard !images.isEmpty else { return false }
            Task { await model.importImages(images.map { ($0, nil) }, source: .dragAndDrop) }
            return true
        }
        #if os(macOS)
        .onPasteCommand(of: [.image, .fileURL]) { _ in paste() }
        #endif
        // The app is moving to the Projector screen; a sheet must not stay on top.
        // Creation tools save before they send, so nothing is lost.
        .onChange(of: app.projectorPrompts) { sheet = nil; isDrawing = false }
        #if os(iOS)
        // A new drawing takes the whole window, like a saved one. In a sheet, Send
        // ended up under the system tool palette on an iPad in landscape, and the
        // sheet's place in the window could not be measured reliably (found on
        // hardware, twice).
        .fullScreenCover(isPresented: $isDrawing) {
            NavigationStack {
                DrawingCanvasView(app: app, item: nil)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(tr("Close")) { isDrawing = false }
                        }
                    }
            }
        }
        #endif
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .newText:
                NavigationStack { TextToolView(app: app, item: nil).toolbar { closeButton } }
                    .creationSheetSize()
            case .newDrawing:
                NavigationStack { DrawingCanvasView(app: app, item: nil).toolbar { closeButton } }
                    .creationSheetSize()
            case .tags(let ids):
                TagsSheet(app: app, items: ids.compactMap(app.library.item(id:)))
            case .camera:
                #if os(iOS)
                CameraPicker { data in
                    Task { await model.importImages([(data, nil)], source: .camera) }
                }
                .ignoresSafeArea()
                #else
                EmptyView()
                #endif
            }
        }
        .confirmationDialog(
            pendingDelete.count == 1
                ? tr("Delete “%@”? This can't be undone.", "\(pendingDelete.first?.name ?? "")")
                : tr("Delete %@ items? This can't be undone.", "\(pendingDelete.count)"),
            isPresented: Binding(get: { !pendingDelete.isEmpty }, set: { if !$0 { pendingDelete = [] } }),
            titleVisibility: .visible
        ) {
            Button(tr("Delete"), role: .destructive) {
                model.delete(pendingDelete)
                pendingDelete = []
            }
        }
        .alert(tr("Rename Item"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(tr("Name"), text: $renameText)
            Button(tr("Cancel"), role: .cancel) { renaming = nil }
            Button(tr("Rename")) {
                if let renaming { model.rename(renaming, to: renameText) }
                renaming = nil
            }
        }
        .alert(tr("Finding Clipart"), isPresented: $isExplainingClipart) {
            Button(tr("Open Browser")) {
                hasSeenClipartNote = true
                openURL(ClipartLink.url)
            }
            Button(tr("Cancel"), role: .cancel) {}
        } message: {
            Text(tr("This opens a website in your browser. Pictures there belong to their creators and are generally for personal use. Save one, then add it here from Photos or Files, or share it to Open Sketcher."))
        }
    }

    private var closeButton: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button(tr("Close")) { sheet = nil }
        }
    }

    // MARK: Cells

    @ViewBuilder
    private func cell(_ item: Item) -> some View {
        let isSelected = model.selection.contains(item.id)
        Group {
            if model.isSelecting {
                Button { model.toggleSelection(item) } label: {
                    LibraryCell(app: app, item: item, isSelecting: true, isSelected: isSelected)
                }
            } else {
                NavigationLink(value: Route.item(item.id)) {
                    LibraryCell(app: app, item: item, isSelecting: false, isSelected: false)
                }
            }
        }
        .buttonStyle(.plain)
        .draggable(item.id.uuidString)
        .contextMenu { itemActions(item) }
        .accessibilityActions { itemActions(item) }
        .accessibilityHint(model.isSelecting ? tr("Selects this item") : tr("Opens this item"))
    }

    /// The same actions for the context menu and for screen-reader custom actions,
    /// so nothing depends on a long press.
    @ViewBuilder
    private func itemActions(_ item: Item) -> some View {
        Button {
            Task { await app.send(item) }
        } label: {
            Label(tr("Send to Projector"), systemImage: "paperplane")
        }
        Button { pushed = .item(item.id) } label: {
            Label(tr("Edit"), systemImage: "slider.horizontal.3")
        }
        Button {
            renameText = item.name
            renaming = item
        } label: {
            Label(tr("Rename"), systemImage: "pencil")
        }
        Button { sheet = .tags([item.id]) } label: {
            Label(tr("Tags…"), systemImage: "tag")
        }
        Button { model.toggleFavourite([item]) } label: {
            Label(item.isFavourite ? tr("Remove from Favourites") : tr("Add to Favourites"),
                  systemImage: item.isFavourite ? "star.slash" : "star")
        }
        Button { model.duplicate(item) } label: {
            Label(tr("Duplicate"), systemImage: "plus.square.on.square")
        }
        Button(role: .destructive) { pendingDelete = [item] } label: {
            Label(tr("Delete"), systemImage: "trash")
        }
    }

    // MARK: Albums

    private var albums: some View {
        LazyVGrid(columns: columns, spacing: 20) {
            ForEach(model.tags, id: \.id) { tag in
                NavigationLink(value: Route.album(.tag(tag.id))) {
                    AlbumCell(app: app, name: tag.name, items: app.library.items(in: tag))
                }
                .buttonStyle(.plain)
                .dropDestination(for: String.self) { ids, _ in
                    let known = ids.compactMap(UUID.init(uuidString:))
                    known.forEach { model.tag($0, withTagID: tag.id) }
                    return !known.isEmpty
                }
            }
            if model.untaggedCount > 0 || model.tags.isEmpty {
                NavigationLink(value: Route.album(.untagged)) {
                    AlbumCell(
                        app: app, name: tr("Untagged"),
                        items: app.library.items(matching: LibraryQuery(scope: .untagged))
                    )
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: Empty

    private var emptyState: some View {
        EmptyState {
            Label(
                model.searchText.isEmpty ? tr("Nothing Here Yet") : tr("No Results"),
                systemImage: model.searchText.isEmpty ? "photo.on.rectangle.angled" : "magnifyingglass"
            )
        } description: {
            Text(model.searchText.isEmpty
                ? tr("Add a picture, type some words or make a drawing, then send it to your projector.")
                : tr("Try a different name or tag."))
        } actions: {
            if model.searchText.isEmpty, !model.favouritesOnly, model.scope != .favourites {
                addActions
                    .buttonStyle(WideButtonStyle())
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if model.isSelecting {
            ToolbarItem(placement: .confirmationAction) {
                Button(tr("Done")) { model.endSelecting() }
            }
            ToolbarItemGroup(placement: .secondaryAction) {
                let chosen = model.selectedItems
                Button { sheet = .tags(chosen.map(\.id)) } label: {
                    Label(tr("Tags…"), systemImage: "tag")
                }
                .disabled(chosen.isEmpty)
                Button { model.toggleFavourite(chosen) } label: {
                    Label(tr("Favourite"), systemImage: "star")
                }
                .disabled(chosen.isEmpty)
                Button(role: .destructive) { pendingDelete = chosen } label: {
                    Label(tr("Delete"), systemImage: "trash")
                }
                .disabled(chosen.isEmpty)
            }
        } else {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    addActions
                } label: {
                    Label(tr("Add"), systemImage: "plus")
                }
                .accessibilityHint(tr("Adds a picture, text, drawing or sequence"))
            }
            ToolbarItemGroup(placement: .secondaryAction) {
                if model.offersAlbums, showsCollections {
                    Picker(tr("View"), selection: $layoutRaw) {
                        Label(tr("Grid"), systemImage: "square.grid.2x2").tag(LibraryModel.Layout.grid.rawValue)
                        Label(tr("Albums"), systemImage: "rectangle.stack").tag(LibraryModel.Layout.albums.rawValue)
                    }
                }
                if model.scope == .all {
                    Toggle(isOn: $model.favouritesOnly) {
                        Label(tr("Favourites Only"), systemImage: "star")
                    }
                }
                Button { model.isSelecting = true } label: {
                    Label(tr("Select"), systemImage: "checkmark.circle")
                }
                Button { sheet = .tags([]) } label: {
                    Label(tr("Manage Tags"), systemImage: "tag")
                }
            }
        }
    }

    /// Every way to add something. Used by the Add menu and by the empty Library.
    @ViewBuilder
    private var addActions: some View {
        Button { isPickingPhotos = true } label: {
            Label(tr("Photos"), systemImage: "photo.on.rectangle")
        }
        Button { isPickingFiles = true } label: {
            Label(tr("Files"), systemImage: "folder")
        }
        .keyboardShortcut("o")
        #if os(iOS)
        if CameraPicker.isAvailable {
            Button { sheet = .camera } label: {
                Label(tr("Camera"), systemImage: "camera")
            }
        }
        #endif
        Button { paste() } label: {
            Label(tr("Paste"), systemImage: "doc.on.clipboard")
        }
        Divider()
        if model.offersText {
            Button { sheet = .newText } label: {
                Label(tr("New Text"), systemImage: "textformat")
            }
        }
        if model.offersDrawing, DrawingAvailability.canCreate {
            Button {
                #if os(iOS)
                isDrawing = true
                #else
                sheet = .newDrawing
                #endif
            } label: {
                Label(tr("New Drawing"), systemImage: "scribble.variable")
            }
        }
        if model.offersSequences {
            Button {
                app.attempt { pushed = .sequenceBuilder(try app.library.createSequence().id) }
            } label: {
                Label(tr("New Sequence"), systemImage: "list.number")
            }
        }
        if model.offersClipartLink {
            Divider()
            Button {
                if hasSeenClipartNote { openURL(ClipartLink.url) } else { isExplainingClipart = true }
            } label: {
                Label(tr("Find Clipart Online"), systemImage: "safari")
            }
            .accessibilityHint(tr("Opens a website in your browser"))
        }
    }

    private func paste() {
        guard let data = Pasteboard.imageData() else {
            app.notice = tr("There's no picture on the clipboard to paste.")
            return
        }
        Task { await model.importImages([(data, nil)], source: .paste) }
    }
}

/// Drawing needs PencilKit's canvas, which the first version has on iPhone and iPad
/// only (SPEC §3.5). The Mac can still open, tag and send drawings.
enum DrawingAvailability {
    static var canCreate: Bool {
        #if os(iOS)
        true
        #else
        false
        #endif
    }
}

/// An album: a tag shown as a cover and a count.
private struct AlbumCell: View {
    let app: AppModel
    let name: String
    let items: [Item]

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let cover = items.first {
                Thumbnail(app: app, item: cover)
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(.background.secondary)
                    .aspectRatio(RenderPipeline.frameAspect, contentMode: .fit)
                    .overlay { Image(systemName: "tag").font(.title).foregroundStyle(Palette.secondaryText) }
                    .accessibilityHidden(true)
            }
            Text(name).font(.subheadline.weight(.semibold)).lineLimit(2)
            Text(tr("Items: %@", "\(items.count)")).font(.footnote).foregroundStyle(Palette.secondaryText)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("Album %@, items: %@", "\(name)", "\(items.count)"))
        .accessibilityAddTraits(.isButton)
    }
}
