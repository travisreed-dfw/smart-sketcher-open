import SwiftUI

/// A full-screen "nothing here" message. Built from plain text styles rather than
/// `ContentUnavailableView` so it scales to every Dynamic Type size, and never
/// clips.
struct EmptyState<Title: View, Description: View, Actions: View>: View {
    private let title: Title
    private let description: Description
    private let actions: Actions

    init(
        @ViewBuilder _ title: () -> Title, @ViewBuilder description: () -> Description,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title()
        self.description = description()
        self.actions = actions()
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                title
                    .labelStyle(EmptyStateLabelStyle())
                description
                    .font(.body)
                    .foregroundStyle(Palette.secondaryText)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: 12) {
                    actions
                }
                .padding(.top, 12)
            }
            .padding(24)
            .frame(maxWidth: 460)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .defaultScrollAnchor(.center)
    }
}

extension EmptyState where Actions == EmptyView {
    init(@ViewBuilder _ title: () -> Title, @ViewBuilder description: () -> Description) {
        self.init(title, description: description, actions: { EmptyView() })
    }
}

extension EmptyState where Title == Label<Text, Image>, Description == Text, Actions == EmptyView {
    init(_ title: String, systemImage: String, description: Text) {
        self.init({ Label(title, systemImage: systemImage) }, description: { description }, actions: { EmptyView() })
    }
}

private struct EmptyStateLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(spacing: 12) {
            configuration.icon
                .font(.largeTitle)
                .imageScale(.large)
                .foregroundStyle(Palette.secondaryText)
                .accessibilityHidden(true)
            configuration.title
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// A name and its value, as in Settings. Stacks at the largest text sizes.
struct InfoRow: View {
    let title: String
    let value: String
    var systemImage: String?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(_ title: String, value: String, systemImage: String? = nil) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout())
        layout {
            Text(title)
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: 12) }
            Group {
                if let systemImage { Label(value, systemImage: systemImage) } else { Text(value) }
            }
                .foregroundStyle(Palette.secondaryText)
                .multilineTextAlignment(dynamicTypeSize.isAccessibilitySize ? .leading : .trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The main button of a screen, with a full-size touch target.
    func primaryButton() -> some View {
        buttonStyle(.borderedProminent)
            .tint(Palette.prominentFill)
            .controlSize(.large)
    }

    /// A secondary button with a full-size touch target.
    func secondaryButton() -> some View {
        buttonStyle(.bordered)
            .controlSize(.large)
    }

    /// Supporting text under a form section.
    /// Always wraps: on the Mac a list's footer would otherwise be cut to one line.
    func footnoteStyle() -> some View {
        foregroundStyle(Palette.secondaryText)
            .lineLimit(nil)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A full-width row button with a 44-point target: the Add choices on the empty
/// Library, and links that sit above a grid.
struct WideButtonStyle: ButtonStyle {
    static let fillOpacity = 0.1
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(Palette.accent)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Palette.accent.opacity(Self.fillOpacity), in: .rect(cornerRadius: 12))
            .contentShape(.rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.6 : (isEnabled ? 1 : 0.5))
    }
}

extension View {
    /// A Mac sheet takes the size of its content, and a list pushed inside it (the
    /// font list, say) has no size of its own, so the sheet would collapse to a
    /// sliver. This keeps the sheet a steady, roomy size. iOS sheets size themselves.
    func creationSheetSize() -> some View {
        #if os(macOS)
        frame(minWidth: 520, idealWidth: 560, minHeight: 600, idealHeight: 640)
        #else
        self
        #endif
    }
}
