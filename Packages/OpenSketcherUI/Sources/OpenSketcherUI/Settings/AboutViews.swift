import OpenSketcherCore
import SwiftUI

/// The privacy statement (SPEC §8), in plain words.
struct PrivacyView: View {
    var body: some View {
        Form {
            Section {
                point("eye.slash", tr("No data is collected. There are no analytics, no ads and no accounts."))
                point("wifi.slash", tr("The app makes no network requests of its own. The only network traffic is Apple's App Store, for the optional Pro purchase."))
                point("internaldrive", tr("Your pictures, text and drawings stay on this device."))
                point("safari", tr("“Find Clipart Online” opens your own browser. The app never loads web pages itself."))
                point("dot.radiowaves.left.and.right", tr("Bluetooth is used only to find your projector and send pictures to it."))
            }
            Section {
                Link(tr("Read the Full Privacy Policy"), destination: ProjectLinks.privacy)
                    .accessibilityHint(tr("Opens a website in your browser"))
            }
        }
        .formStyle(.grouped)
        .navigationTitle(tr("Privacy"))
    }

    private func point(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol)
    }
}

/// Thanks & Credits. The wording is fixed by SPEC §7.1.
struct CreditsView: View {
    private struct Credit: Identifiable {
        let name: String
        let url: URL
        let text: String
        var id: String { name }
    }

    private var credits: [Credit] {
        [
            Credit(
                name: "megakode/smart-sketcher-tools",
                url: URL(string: "https://github.com/megakode/smart-sketcher-tools")!,
                text: tr("The original BLE protocol specification and reference Python tool. The foundation everything here builds on.")
            ),
            Credit(
                name: "davidrxchester/smart-sketcher-upload",
                url: URL(string: "https://github.com/davidrxchester/smart-sketcher-upload")!,
                text: tr("The CVE-2026-0842 writeup and a second reference implementation of the image upload.")
            ),
            Credit(
                name: "AndyLV/iOSApp",
                url: URL(string: "https://github.com/AndyLV/iOSApp")!,
                text: tr("A Swift/CoreBluetooth port that showed the protocol works through CoreBluetooth and surfaced a characteristic-discovery quirk specific to this device.")
            ),
            Credit(
                name: "CodekExplor/-Web-smART-Sketcher-2.0-",
                url: URL(string: "https://github.com/CodekExplor/-Web-smART-Sketcher-2.0-")!,
                text: tr("A Web Bluetooth port whose image-preparation approach informed our editor.")
            ),
        ]
    }

    var body: some View {
        Form {
            Section {
                Text(tr("Open Sketcher is an independent, from-scratch Swift app, but it stands on reverse-engineering and prior work generously shared by others. Our thanks to:"))
            }
            Section {
                ForEach(credits) { credit in
                    Link(destination: credit.url) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(credit.name).font(.headline)
                            Text(credit.text).font(.subheadline).foregroundStyle(Palette.secondaryText)
                        }
                        .multilineTextAlignment(.leading)
                    }
                    .accessibilityHint(tr("Opens a website in your browser"))
                }
            }
            Section {
                Text(tr("The fonts that come with the app are the generous work of their designers, shared under open licences:"))
                ForEach(FontCatalog.included) { font in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(font.family).font(.headline)
                        Text(font.author).font(.subheadline).foregroundStyle(Palette.secondaryText)
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text(tr("Fonts"))
            }
            Section {
                Text(tr("These were our inspiration and jumping-off point. Open Sketcher is not affiliated with any of them, and no code from them is copied into this app."))
                Text(tr("smART Sketcher® is a trademark of its respective owner. Open Sketcher is an independent project and is not affiliated with or endorsed by them."))
            }
            .font(.subheadline)
        }
        .formStyle(.grouped)
        .navigationTitle(tr("Thanks & Credits"))
    }
}

/// The app's own licence, and the licences of the fonts that ship with it.
struct LicenceView: View {
    var body: some View {
        Form {
            Section {
                NavigationLink(tr("Open Sketcher (MIT Licence)")) {
                    LicenceTextView(title: tr("Open Sketcher"), text: Self.mit)
                }
            } footer: {
                Text(tr("Open Sketcher is open source. It includes no third-party code.")).footnoteStyle()
            }
            Section {
                ForEach(FontCatalog.included) { font in
                    NavigationLink {
                        LicenceTextView(title: font.family, text: FontCatalog.licenceText(for: font) ?? font.licence.rawValue)
                    } label: {
                        InfoRow(font.family, value: font.licence.rawValue)
                    }
                }
            } header: {
                Text(tr("Fonts"))
            }
        }
        .formStyle(.grouped)
        .navigationTitle(tr("Licence"))
    }

    static let mit = """
    MIT License

    Permission is hereby granted, free of charge, to any person obtaining a copy of this \
    software and associated documentation files (the "Software"), to deal in the Software \
    without restriction, including without limitation the rights to use, copy, modify, merge, \
    publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons \
    to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or \
    substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, \
    INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR \
    PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE \
    FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR \
    OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER \
    DEALINGS IN THE SOFTWARE.
    """
}

/// A licence's full text. Legal text is shown as written, not translated.
struct LicenceTextView: View {
    let title: String
    let text: String

    var body: some View {
        ScrollView {
            Text(verbatim: text)
                .font(.footnote)
                .textSelection(.enabled)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle(title)
    }
}
