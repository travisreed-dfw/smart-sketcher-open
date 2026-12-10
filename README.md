# Open Sketcher

Open Sketcher is an open-source, native Swift app for iPhone, iPad and Mac that sends
images to the smART Sketcher 2.0 projector over Bluetooth LE. It is free, works
entirely on the device, and has no accounts and no telemetry.

smART Sketcher® is a trademark of its respective owner. Open Sketcher is an
independent project and is not affiliated with or endorsed by them.

## Status

**Pre-release. First tested on a real projector on 9 December 2026, from a Mac and an iPad mini.**

The app is under construction and nothing has been released. The protocol code follows
several independent write-ups of the device (see [docs/PROTOCOL.md](docs/PROTOCOL.md)).
In the first hardware session the Mac app found the projector, connected, and sent
pictures that arrived the right way up and in the right colours; an iPad mini did the
same later that evening. iPhone has not been tried on hardware yet, and the full
checklist in
[docs/HARDWARE_CHECKLIST.md](docs/HARDWARE_CHECKLIST.md) has not been worked through.
[SPEC.md](SPEC.md) is the source of truth for what the app is meant to do; the list
below describes the plan, not a finished product.

Want to talk to the projector from your own code? [docs/TINKERING.md](docs/TINKERING.md)
is a short guide to the commands, the replies and the lessons learned.

## Planned features

Everything that sends an image to the projector is free and always will be.

- **Send any image** to the projector from iOS, iPadOS or macOS, with progress and
  Cancel. A send takes several seconds.
- **Bring images in** from Photos, Files, the camera (iPhone and iPad), paste,
  drag-and-drop, or the system share sheet (a Share extension). PNG, JPEG, HEIC, WebP,
  GIF (first frame), BMP, TIFF and SVG. PDF is not supported.
- **Editor:** crop, pan and zoom to the projector's shape, rotate, flip, fit or fill,
  background colour, brightness, contrast, invert, and a live preview at the
  projector's real resolution (160 × 128).
- **Trace mode:** turns a photo into line art so it can be traced.
- **Text tool:** type a name or short phrase and project it, filled or outline-only.
  Fifteen open-licensed fonts are included (handwriting-practice, dotted, friendly and
  easy-to-read faces), every font on the device can be used, and fonts can be marked
  as favourites.
- **Drawing canvas** on iPhone and iPad (PencilKit). The Mac can view, tag and send
  drawings but not edit them in the first version.
- **Step-by-step sequences:** an ordered set of items stepped through one at a time,
  like a drawing lesson, with a helper that builds steps from a drawing's stroke order.
- **Library** organised by tags, shown as a flat grid or as albums, with favourites
  and search.
- **Projector screen:** connect and disconnect, brightness, clear the projector,
  resend the last image, version readout.
- **Demo mode:** "Try without a projector" sends to an on-screen virtual projector.
- **Find clipart online:** opens clipart-library.com in your own browser. The app has
  no built-in browser and ships with no images of its own.
- **Languages:** English, plus Spanish, French and German (see below).

### Pro (optional, $4.99 once)

Pro is a thank-you purchase that unlocks cosmetic extras only: an appearance picker
(System, Always Light, Always Dark), alternate app icons, and a Pro badge in Settings.
Free users get a light-mode app that does everything the hardware can do. Because the
source is open, anyone who builds the app themselves can unlock Pro; that is accepted.

### Not planned for the first version

Android, Windows or web versions; an in-app browser; bundled clipart; cloud sync or
accounts; the vendor's SD-card drawing lessons; anything that modifies the toy.

## Translations

English is the source language. **The Spanish, French and German text was drafted by
AI and has not yet been reviewed by native speakers.** Corrections are very welcome;
[CONTRIBUTING.md](CONTRIBUTING.md) explains how to fix or add a translation.

## Privacy

- No data is collected. No analytics, no crash-reporting SDK, no ads, no accounts.
- The app makes no network requests of its own. The only network traffic from the app
  is Apple's StoreKit, for the optional Pro purchase.
- "Find clipart online" opens your own browser; the app never loads web pages itself.
- Your images stay on your device.

The full policy is in [PRIVACY.md](PRIVACY.md).

## Building

Requirements: a Mac with Xcode 26 or newer (the app targets iOS 26, iPadOS 26 and
macOS 26) and [XcodeGen](https://github.com/yonaskolb/XcodeGen)
(`brew install xcodegen`). There are no third-party code dependencies in the app; the
only third-party assets are the bundled fonts credited below.

```sh
make project      # generates OpenSketcher.xcodeproj from project.yml
open OpenSketcher.xcodeproj
```

The Xcode project is generated and is not committed; edit `project.yml`, not the
project. Other useful targets:

```sh
make test         # swift test in each package: default flags, all on, all off
make ui-test      # walks the app in demo mode on an iOS Simulator, with an accessibility audit
make build-mac    # unsigned macOS build of the app and Share extension
make build-ios    # unsigned iOS Simulator build
make lint         # SwiftLint and SwiftFormat checks (brew install swiftlint swiftformat)
```

### Before you run it on a device

1. Open `Config/Base.xcconfig` and change `BUNDLE_ID_PREFIX` from the project's
   `dev.travisreed` to your own reverse-DNS prefix (you cannot sign with someone
   else's). The app id, the Share extension id and the App Group id all follow from
   that one line.
2. Choose your development team in Xcode (Signing & Capabilities) for both targets, or
   set `DEVELOPMENT_TEAM` in an untracked `Config/Local.xcconfig`.
3. The App Group (`group.<your prefix>.opensketcher`) must exist in your developer
   account; Xcode's automatic signing can create it.

Bluetooth does not work in the iOS Simulator. Use demo mode there, or run on a real
iPhone, iPad or Mac.

The build has three configurations: **Debug**, **TestFlight** and **Release**. Debug
and TestFlight builds can override feature flags at run time; Release builds cannot.
The scheme uses `App/Store.storekit` so the Pro purchase can be tried locally without
the App Store.

### Repository layout

| Path | What it is |
|---|---|
| `Packages/SketcherKit` | The projector protocol, transports and send session. No UI. |
| `Packages/OpenSketcherCore` | App logic without views: flags, Library, import, rendering, Pro. |
| `Packages/OpenSketcherUI` | All SwiftUI views. |
| `App/` | The thin app target: entry point, Info.plist, entitlements, assets. |
| `ShareExtension/` | Receives a shared image and drops it in the app's inbox. |
| `Config/` | Build settings, including the bundle id prefix. |
| `Design/AppIcons` | Icon sources (SVG), renders (PNG) and the script that installs them into the asset catalog. |
| `docs/` | Protocol write-up, hardware checklists, App Review notes. |

The app icons are generated from one template in `Design/AppIcons` (`make icons`):
the default icon and seven alternates, each in light, dark and tinted appearances.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). This project is developed with AI assistance;
[AGENTS.md](AGENTS.md) is the disclosure of that and holds the working rules.

## Acknowledgements

**Thanks & Credits**

Open Sketcher is an independent, from-scratch Swift app, but it stands on
reverse-engineering and prior work generously shared by others. Our thanks to:

- **[megakode/smart-sketcher-tools](https://github.com/megakode/smart-sketcher-tools)** —
  the original BLE protocol specification and reference Python tool. The foundation
  everything here builds on.
- **[davidrxchester/smart-sketcher-upload](https://github.com/davidrxchester/smart-sketcher-upload)** —
  the CVE-2026-0842 writeup and a second reference implementation of the image upload.
- **[AndyLV/iOSApp](https://github.com/AndyLV/iOSApp)** — a Swift/CoreBluetooth port
  that showed the protocol works through CoreBluetooth and surfaced a characteristic-
  discovery quirk specific to this device.
- **[CodekExplor/-Web-smART-Sketcher-2.0-](https://github.com/CodekExplor/-Web-smART-Sketcher-2.0-)** —
  a Web Bluetooth port whose image-preparation approach informed our editor.

These were our inspiration and jumping-off point. Open Sketcher is not affiliated with
any of them, and no code from them is copied into this app.

**Fonts.** The fonts that come with the app are the generous work of their designers,
shared under open licences: Playwrite (The Playwrite Project Authors, TypeTogether),
Raleway Dots (Matt McInerney, Pablo Impallari and Brenda Gallo), Codystar and
Schoolbell (Font Diner), Patrick Hand (Patrick Wagesreiter), Fredoka (The Fredoka
Project Authors), Baloo 2 (The Baloo 2 Project Authors, Ek Type), Atkinson
Hyperlegible (Braille Institute of America), Lexend (The Lexend Project Authors) and
OpenDyslexic (Abbie Gonzalez). All are under the SIL Open Font License 1.1 except
Schoolbell (Apache License 2.0). Each font's licence file sits beside it in
`Packages/OpenSketcherCore/Sources/OpenSketcherCore/Resources/Fonts`.

smART Sketcher® is a trademark of its respective owner. Open Sketcher is an
independent project and is not affiliated with or endorsed by them.

## Licence

MIT. See [LICENSE](LICENSE). The bundled fonts keep their own licences (see
Acknowledgements).
