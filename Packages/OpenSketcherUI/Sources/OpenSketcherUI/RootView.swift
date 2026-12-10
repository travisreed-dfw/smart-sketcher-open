import OpenSketcherCore
import SwiftUI

/// Where a navigation stack can go. One enum so every screen pushes the same way.
enum Route: Hashable {
    case item(UUID)
    case album(LibraryScope)
    case sequences
    case sequenceBuilder(UUID)
    case sequencePlayer(UUID)
}

/// A hashable twin of `LibraryQuery.Scope`, for navigation and sidebar selection.
enum LibraryScope: Hashable {
    case all, favourites, untagged
    case tag(UUID)

    var query: LibraryQuery.Scope {
        switch self {
        case .all: .all
        case .favourites: .favourites
        case .untagged: .untagged
        case .tag(let id): .tag(id)
        }
    }
}

enum SidebarItem: Hashable {
    case library(LibraryScope)
    case sequences
    case cartridges
    case projector
    case settings
}

/// The app's root view (SPEC §3.1): tabs on iPhone, a sidebar on iPad and Mac.
public struct RootView: View {
    @Bindable var app: AppModel
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = SidebarItem.library(.all)
    @State private var sidebar: SidebarItem? = .library(.all)
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        Group {
            if sizeClass == .compact {
                tabs
            } else {
                split
            }
        }
        .preferredColorScheme(app.pro.resolvedAppearance.colorScheme)
        // Sending with no projector chosen: go to the Projector screen, where the
        // message that follows makes sense.
        .onChange(of: app.projectorPrompts) {
            tab = .projector
            sidebar = .projector
        }
        .alert(
            app.noticeTitle ?? tr("Something Went Wrong"),
            isPresented: Binding(get: { app.notice != nil }, set: { if !$0 { app.notice = nil; app.noticeTitle = nil } }),
            presenting: app.notice
        ) { _ in
            Button(tr("OK")) { app.notice = nil }
        } message: { message in
            Text(message)
        }
        .sheet(isPresented: Binding(get: { !hasSeenWelcome }, set: { hasSeenWelcome = !$0 })) {
            WelcomeView { hasSeenWelcome = true }
        }
        .onOpenURL { url in
            Task { await app.open([url]) }
        }
        .task {
            app.start()
            #if os(iOS)
            IconApplier.apply(app.pro.activeIconName)
            #endif
            await app.ingestInbox()
        }
        #if os(iOS)
        // A refund or revocation puts the standard icon back (SPEC §7).
        .onChange(of: app.pro.activeIconName) { _, name in IconApplier.apply(name) }
        #endif
        #if os(macOS)
        // A Mac window does not reliably change scene phase when the app comes back
        // to the front, so pictures shared while it was running are picked up here.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await app.ingestInbox() }
        }
        #endif
        .onChange(of: scenePhase) { _, phase in
            Task {
                switch phase {
                case .active:
                    await app.projector.appDidBecomeActive()
                    await app.ingestInbox()
                case .background:
                    await app.projector.appDidEnterBackground()
                default:
                    break
                }
            }
        }
    }

    // MARK: iPhone

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab(tr("Library"), systemImage: "photo.on.rectangle", value: SidebarItem.library(.all)) {
                LibraryStack(app: app, scope: .all, showsCollections: true)
            }
            if app.offersCartridges {
                Tab(tr("Cartridges"), systemImage: "rectangle.stack", value: SidebarItem.cartridges) {
                    CartridgesView(app: app)
                }
            }
            Tab(tr("Projector"), systemImage: "videoprojector", value: SidebarItem.projector) {
                NavigationStack { ProjectorView(model: app.projector) }
            }
            Tab(tr("Settings"), systemImage: "gear", value: SidebarItem.settings) {
                NavigationStack { SettingsView(app: app) }
            }
        }
    }

    // MARK: iPad and Mac

    private var split: some View {
        NavigationSplitView {
            List(selection: $sidebar) {
                Section(tr("Library")) {
                    Label(tr("All Items"), systemImage: "photo.on.rectangle")
                        .tag(SidebarItem.library(.all))
                    Label(tr("Favourites"), systemImage: "star")
                        .tag(SidebarItem.library(.favourites))
                    if app.flags[.sequences] {
                        Label(tr("Sequences"), systemImage: "list.number")
                            .tag(SidebarItem.sequences)
                    }
                }
                let tags = sidebarTags
                if !tags.isEmpty {
                    Section(tr("Tags")) {
                        ForEach(tags, id: \.id) { tag in
                            Label(tag.name, systemImage: "tag")
                                .tag(SidebarItem.library(.tag(tag.id)))
                                .dropDestination(for: String.self) { ids, _ in
                                    // Dragging an item onto a tag tags it (SPEC §3.2).
                                    let items = ids.compactMap(UUID.init(uuidString:)).compactMap(app.library.item(id:))
                                    app.attempt { try app.library.add(tag, to: items) }
                                    return !items.isEmpty
                                }
                        }
                        Label(tr("Untagged"), systemImage: "tray")
                            .tag(SidebarItem.library(.untagged))
                    }
                }
                Section {
                    if app.offersCartridges {
                        Label(tr("Cartridges"), systemImage: "rectangle.stack")
                            .tag(SidebarItem.cartridges)
                    }
                    Label(tr("Projector"), systemImage: "videoprojector")
                        .tag(SidebarItem.projector)
                    #if !os(macOS)
                    Label(tr("Settings"), systemImage: "gear")
                        .tag(SidebarItem.settings)
                    #endif
                }
            }
            .navigationTitle(tr("Open Sketcher"))
        } detail: {
            switch sidebar ?? .library(.all) {
            case .library(let scope):
                LibraryStack(app: app, scope: scope, showsCollections: false)
                    .id(scope)
            case .sequences:
                NavigationStack {
                    SequenceListView(app: app)
                        .routes(app: app)
                }
            case .cartridges:
                CartridgesView(app: app)
            case .projector:
                NavigationStack { ProjectorView(model: app.projector) }
            case .settings:
                NavigationStack { SettingsView(app: app) }
            }
        }
    }

    private var sidebarTags: [OpenSketcherCore.Tag] {
        _ = app.library.revision
        return app.library.tags()
    }
}

extension ResolvedAppearance {
    /// nil lets SwiftUI follow the device.
    var colorScheme: ColorScheme? {
        switch self {
        case .followSystem: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension View {
    /// Registers the app's routes on the enclosing navigation stack.
    func routes(app: AppModel) -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .item(let id):
                if let item = app.library.item(id: id) {
                    ItemDetailView(app: app, item: item)
                } else {
                    MissingView()
                }
            case .album(let scope):
                LibraryView(app: app, scope: scope, showsCollections: false)
            case .sequences:
                SequenceListView(app: app)
            case .sequenceBuilder(let id):
                if let sequence = app.library.sequences().first(where: { $0.id == id }) {
                    SequenceBuilderView(app: app, sequence: sequence)
                } else {
                    MissingView()
                }
            case .sequencePlayer(let id):
                if let sequence = app.library.sequences().first(where: { $0.id == id }) {
                    SequencePlayerView(app: app, sequence: sequence)
                } else {
                    MissingView()
                }
            }
        }
    }
}

/// Shown if something was deleted while a link to it was still on screen.
private struct MissingView: View {
    var body: some View {
        EmptyState(
            tr("No Longer Here"), systemImage: "questionmark.folder",
            description: Text(tr("This item was deleted."))
        )
    }
}

/// A Library screen inside its own navigation stack.
struct LibraryStack: View {
    let app: AppModel
    let scope: LibraryScope
    let showsCollections: Bool

    var body: some View {
        NavigationStack {
            LibraryView(app: app, scope: scope, showsCollections: showsCollections)
                .routes(app: app)
        }
    }
}
