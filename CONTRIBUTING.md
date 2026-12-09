# Contributing to Open Sketcher

Thank you for helping. This page restates the project's working rules for
contributors. The same rules bind AI tools and are kept in [AGENTS.md](AGENTS.md); if
the two ever differ, AGENTS.md and [SPEC.md](SPEC.md) win.

## The spec decides

`SPEC.md` says what the app is and does. If code and spec disagree, the spec wins, or
the spec is changed first, deliberately. Please do not add features the spec does not
describe; open an issue to discuss a spec change instead.

## Where things live

| Path | What it is |
|---|---|
| `Packages/SketcherKit` | The projector protocol: constants, frames, commands, transports, send session. No UI, no persistence. |
| `Packages/OpenSketcherCore` | App logic without views: feature flags, Library model, import, rendering, Pro. |
| `Packages/OpenSketcherUI` | All SwiftUI views. |
| `App/` | The thin app target. No logic. |
| `ShareExtension/` | Drops a shared image in the app-group inbox. Nothing else. |
| `project.yml` | XcodeGen definition. The `.xcodeproj` is generated and not committed. |

Dependencies point one way: App → UI → Core → SketcherKit.

## The rules

1. **Don't repeat yourself.** There is one render pipeline to a `Frame`; protocol facts
   (UUIDs, command IDs, 160, 128, 80, timings) live only in `SketcherProtocol`; one Pro
   check (`Entitlements`); one flag registry (`FeatureFlag`); one import path. Remove
   duplication when two pieces of code change for the same reason, not merely because
   they look alike.
2. **Tests ship with the code,** in the same change, using Swift Testing
   (`import Testing`). A bug fix starts with a test that fails. `swift test` must pass
   in every package you touch.
3. **Every user-facing feature sits behind a `FeatureFlag`,** checked at its entry
   point. A flag that is off leaves no trace in the UI: no menu item, no empty screen,
   no dead button. Test both positions.
4. **No third-party dependencies and no network requests from the app.** No analytics,
   no telemetry. This is what the privacy policy promises.
5. **Swift 6 with strict concurrency,** minimum iOS / iPadOS / macOS 26. Use system
   components and semantic colours before anything custom.
6. **Never send protocol command 0x15** (SD-card reset). It is untested and
   destructive.
7. **All user-visible text is localisable** through a String Catalog.

## Building and testing

You need Xcode 26 or newer and XcodeGen (`brew install xcodegen`).

```sh
make project      # generate OpenSketcher.xcodeproj
make test         # every package, three ways (see below)
make build-mac    # unsigned macOS build
make build-ios    # unsigned iOS Simulator build
make lint         # SwiftLint + SwiftFormat checks on App/ and ShareExtension/
```

### Running the tests both flag ways

Every flag must work on and off, so the suite is run with the default flags, with every
flag forced on, and with every flag forced off. `make test` does all three. By hand, in
a package folder:

```sh
cd Packages/OpenSketcherCore
swift test                                  # default flags
OPEN_SKETCHER_FLAGS=all-on  swift test      # every flag on
OPEN_SKETCHER_FLAGS=all-off swift test      # every flag off
```

Repeat for `Packages/SketcherKit` and `Packages/OpenSketcherUI`. CI runs the same
three passes and must be green before a change is merged.

Bluetooth to the real projector cannot be automated. Changes that touch the protocol,
transport or send session need the manual checklist in
[docs/HARDWARE_CHECKLIST.md](docs/HARDWARE_CHECKLIST.md) before release.

## Translations

English is the source language. Spanish, French and German were drafted by AI and need
review by native speakers; those entries are marked "needs review" in the catalogs.

Text lives in String Catalogs (`.xcstrings` files), which are JSON files Xcode shows
as a table:

- `App/InfoPlist.xcstrings` — the Bluetooth and camera permission messages.
- `ShareExtension/Localizable.xcstrings` — the Share extension's messages.
- `Localizable.xcstrings` files under `Packages/*/Sources/*/Resources/` — the app's own
  text.

**To correct a translation:** open the catalog in Xcode, choose the language, edit the
text, and set the entry's state to "Reviewed" (in the file, `"state" : "translated"`).
You can also edit the JSON directly; change only the `value` and `state` of the entry
you are fixing. Keep placeholders such as `%@` and `%lld` exactly as they are.

**To add a language:** in Xcode, open a catalog, press **+** at the bottom of the
language list and pick the language; repeat for each catalog. Translate the entries,
then build and run the app in that language (Product → Scheme → Edit Scheme → Run →
Options → App Language) to check nothing is cut off.

Please say in your pull request whether you are a native or fluent speaker, so the
"needs native review" note in the README can be updated honestly.

## Commits and pull requests

- Keep changes focused; describe what changed and why.
- **No `Co-Authored-By` or "Generated with" trailers** in commits or pull requests.
  AI-assisted development is disclosed once, at the repository level, in AGENTS.md.
- Do not use trademarked names or imagery in artwork, screenshots or sample content.
- Release pull requests tick off the per-release hardware checklist.

## Licence

By contributing you agree that your contribution is licensed under the MIT licence
(see [LICENSE](LICENSE)).
