import OpenSketcherCore
import SwiftUI

/// Where the project lives. One place, so a fork can point these elsewhere.
public enum ProjectLinks {
    public static let source = URL(string: "https://github.com/travisreed-dfw/smart-sketcher-open")!
    public static let issues = URL(string: "https://github.com/travisreed-dfw/smart-sketcher-open/issues")!
    public static let privacy = URL(string: "https://github.com/travisreed-dfw/smart-sketcher-open/blob/main/PRIVACY.md")!
}

/// Settings (SPEC §3.2). The only place the Pro purchase appears.
public struct SettingsView: View {
    @Bindable var app: AppModel
    @State private var isConfirmingDelete = false
    @State private var isFindingProjector = false
    @State private var renaming: RememberedProjector?
    @State private var renameText = ""
    @State private var versionTaps = 0
    @State private var showsDeveloper = false

    public init(app: AppModel) {
        self.app = app
    }

    public var body: some View {
        Form {
            projectorsSection
            sendingSection
            AppearanceSection(app: app)
            #if os(iOS)
            if app.pro.showsIconPicker {
                IconPickerSection(app: app)
            }
            #endif
            ProSection(app: app)
            aboutSection
            dataSection
        }
        .formStyle(.grouped)
        .navigationTitle(tr("Settings"))
        .sheet(isPresented: $isFindingProjector) {
            FindProjectorSheet(model: app.projector)
        }
        .navigationDestination(isPresented: $showsDeveloper) {
            DeveloperFlagsView(flags: app.flags)
        }
        .alert(
            tr("Rename Projector"),
            isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })
        ) {
            TextField(tr("Name"), text: $renameText)
            Button(tr("Cancel"), role: .cancel) {}
            Button(tr("Rename")) {
                if let renaming { app.projectors.rename(renaming.id, to: renameText) }
            }
        } message: {
            Text(tr("The name is only used in this app."))
        }
        .confirmationDialog(
            tr("Delete everything in your Library? Pictures, text, drawings, sequences and tags are removed from this device. This can't be undone."),
            isPresented: $isConfirmingDelete, titleVisibility: .visible
        ) {
            Button(tr("Delete All Data"), role: .destructive) {
                app.attempt { try app.library.deleteAllData() }
                Announcer.say(tr("All data deleted."))
            }
        }
    }

    // MARK: Projectors

    private var projectorsSection: some View {
        Section {
            ForEach(app.projectors.projectors) { projector in
                let isActive = projector.id == app.projectors.activeID
                Button {
                    app.projectors.setActive(projector.id)
                } label: {
                    HStack {
                        Label(projector.name, systemImage: "videoprojector")
                            .foregroundStyle(.primary)
                        Spacer()
                        if isActive {
                            Text(tr("Active")).foregroundStyle(Palette.secondaryText)
                            Image(systemName: "checkmark")
                                .fontWeight(.semibold)
                                .foregroundStyle(Palette.accent)
                                .accessibilityHidden(true)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isActive ? .isSelected : [])
                .accessibilityHint(isActive ? "" : tr("Makes this the projector the app sends to"))
                .contextMenu { projectorActions(projector) }
                .accessibilityActions { projectorActions(projector) }
                .swipeActions {
                    Button(tr("Forget"), role: .destructive) { app.projectors.forget(projector.id) }
                    Button(tr("Rename")) { beginRename(projector) }
                }
            }
            Button {
                isFindingProjector = true
            } label: {
                Label(app.projectors.projectors.isEmpty ? tr("Find My Projector") : tr("Add Another Projector"),
                      systemImage: "plus")
            }
        } header: {
            Text(tr("Projectors"))
        } footer: {
            Text(tr("The app sends to one projector at a time. Forgetting a projector only removes it from this list.")).footnoteStyle()
        }
    }

    @ViewBuilder
    private func projectorActions(_ projector: RememberedProjector) -> some View {
        Button(tr("Rename")) { beginRename(projector) }
        Button(tr("Forget This Projector"), role: .destructive) { app.projectors.forget(projector.id) }
    }

    private func beginRename(_ projector: RememberedProjector) {
        renameText = projector.name
        renaming = projector
    }

    // MARK: Sending

    private var sendingSection: some View {
        @Bindable var settings = app.settings
        return Section {
            Picker(tr("New Pictures"), selection: $settings.defaultFitMode) {
                Text(tr("Fit Whole Picture")).tag(FitMode.fit)
                Text(tr("Fill the Frame")).tag(FitMode.fill)
            }
            Picker(tr("Transfer Speed"), selection: $settings.transferSpeed) {
                Text(tr("Normal")).tag(TransferSpeed.normal)
                Text(tr("Careful")).tag(TransferSpeed.careful)
            }
        } header: {
            Text(tr("Sending"))
        } footer: {
            Text(tr("Careful is slower but can help if pictures arrive scrambled or transfers stall.")).footnoteStyle()
        }
    }

    // MARK: About

    private var aboutSection: some View {
        Section {
            NavigationLink {
                PrivacyView()
            } label: {
                Label(tr("Privacy"), systemImage: "hand.raised")
            }
            NavigationLink {
                CreditsView()
            } label: {
                Label(tr("Thanks & Credits"), systemImage: "heart")
            }
            NavigationLink {
                LicenceView()
            } label: {
                Label(tr("Licence"), systemImage: "doc.text")
            }
            Link(destination: ProjectLinks.source) {
                Label(tr("Source Code"), systemImage: "chevron.left.forwardslash.chevron.right")
            }
            .accessibilityHint(tr("Opens a website in your browser"))
            Link(destination: ProjectLinks.issues) {
                Label(tr("Report a Problem"), systemImage: "ladybug")
            }
            .accessibilityHint(tr("Opens a website in your browser"))
            if app.flags[.findClipartLink] {
                Link(destination: ClipartLink.url) {
                    Label(tr("Find Clipart Online"), systemImage: "safari")
                }
                .accessibilityHint(tr("Opens a website in your browser"))
            }
            InfoRow(tr("Version"), value: Self.version)
                .contentShape(.rect)
                .onTapGesture {
                    // The hidden Developer screen (SPEC §11.3); never in App Store builds.
                    guard app.flags.configuration.allowsRuntimeOverrides else { return }
                    versionTaps += 1
                    if versionTaps >= 7 {
                        versionTaps = 0
                        showsDeveloper = true
                    }
                }
        } header: {
            Text(tr("About"))
        }
    }

    static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "–"
        let build = info?["CFBundleVersion"] as? String ?? "–"
        return "\(short) (\(build))"
    }

    // MARK: Data

    private var dataSection: some View {
        Section {
            Button(tr("Delete All Data"), role: .destructive) { isConfirmingDelete = true }
        } footer: {
            Text(tr("Everything is stored only on this device. Deleting the app also deletes it.")).footnoteStyle()
        }
    }
}

// MARK: - Appearance

/// Appearance (SPEC §7). Pro users choose; free users see the light theme and one
/// quiet line saying Pro adds the choice.
struct AppearanceSection: View {
    let app: AppModel

    var body: some View {
        if app.pro.canChooseAppearance {
            Section(tr("Appearance")) {
                Picker(tr("Appearance"), selection: Binding(
                    get: { app.pro.appearanceSetting }, set: { app.pro.setAppearance($0) }
                )) {
                    Text(tr("Match Device")).tag(AppearanceSetting.system)
                    Text(tr("Always Light")).tag(AppearanceSetting.light)
                    Text(tr("Always Dark")).tag(AppearanceSetting.dark)
                }
            }
        } else if app.pro.showsProOffer, app.flags[.appearanceLock] {
            Section {
                InfoRow(tr("Appearance"), value: tr("Light"))
            } header: {
                Text(tr("Appearance"))
            } footer: {
                Text(tr("Pro adds Dark and Match Device.")).footnoteStyle()
            }
        }
    }
}

// MARK: - App icon

#if os(iOS)
/// The alternate-icon picker (SPEC §7). Free users can look; Pro users can choose.
struct IconPickerSection: View {
    let app: AppModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var choices: [String?] { [nil] + app.pro.alternateIconNames.map(Optional.some) }

    var body: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: dynamicTypeSize.isAccessibilitySize ? 120 : 76))], spacing: 16) {
                ForEach(choices, id: \.self) { name in
                    iconButton(name)
                }
            }
            .padding(.vertical, 6)
        } header: {
            Text(tr("App Icon"))
        } footer: {
            if !app.pro.canChooseIcon {
                Text(tr("Pro lets you choose any of these."))
            }
        }
    }

    private func iconButton(_ name: String?) -> some View {
        let isSelected = app.pro.activeIconName == name
        let title = IconNames.displayName(name)
        return Button {
            app.pro.selectIcon(name)
            IconApplier.apply(app.pro.activeIconName)
        } label: {
            VStack(spacing: 6) {
                Image(IconNames.previewAsset(name), bundle: .main)
                    .resizable()
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.separator),
                                          lineWidth: isSelected ? 3 : 1)
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, .tint)
                                .font(.title3)
                                .offset(x: 4, y: 4)
                        }
                    }
                Text(title).font(.caption).foregroundStyle(.primary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tr("%@ icon", "\(title)"))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityHint(app.pro.canChooseIcon ? "" : tr("Needs Pro"))
    }
}

@MainActor
enum IconApplier {
    /// Puts the chosen icon on the Home Screen; nil is the standard icon.
    static func apply(_ name: String?) {
        let application = UIApplication.shared
        guard application.supportsAlternateIcons, application.alternateIconName != name else { return }
        application.setAlternateIconName(name)
    }
}
#endif

/// Asset names follow one pattern, set by `Design/AppIcons/install.py`.
public enum IconNames {
    static let prefix = "AppIcon-"

    static func previewAsset(_ name: String?) -> String {
        "IconPreview-" + (name.map { String($0.dropFirst(prefix.count)) } ?? "Default")
    }

    static func displayName(_ name: String?) -> String {
        switch name.map({ String($0.dropFirst(prefix.count)) }) {
        case nil: tr("Default")
        case "Sunset": tr("Sunset")
        case "Lagoon": tr("Lagoon")
        case "Grape": tr("Grape")
        case "Bubblegum": tr("Bubblegum")
        case "Midnight": tr("Midnight")
        case "Ocean": tr("Ocean")
        case "Gold": tr("Gold")
        case let other?: other
        }
    }
}
