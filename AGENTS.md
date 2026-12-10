# AGENTS.md

Guidance for anyone, human or AI, working in this repository. Open Sketcher is
developed with AI assistance; this file is the project's disclosure of that and the
place its working rules live.

## Source of truth

`SPEC.md` decides what the app is and does. If code and spec disagree, the spec wins
or the spec is changed first, deliberately. Do not add features the spec does not
describe.

## Layout

| Path | What it is |
|---|---|
| `Packages/SketcherKit` | The projector protocol: constants, RGB565 `Frame`, commands, transports (BLE and mock), send session. No UI, no persistence. |
| `Packages/OpenSketcherCore` | App logic without views: feature flags, Library model, import pipeline, rendering items to a `Frame`, Pro entitlement. Depends on SketcherKit. |
| `Packages/OpenSketcherUI` | All SwiftUI views. Depends on both packages above. |
| `App/` | The thin app target: entry point, Info.plist, entitlements, assets. No logic. |
| `ShareExtension/` | Validates a shared image and drops it in the app-group inbox. Nothing else. |
| `project.yml` | XcodeGen project definition. Run `xcodegen generate`; the `.xcodeproj` is not committed. |

Dependencies point one way: App → UI → Core → SketcherKit.

## Rules (SPEC §11)

1. **DRY.** One render pipeline to a `Frame`; protocol facts only in
   `SketcherProtocol`; one Pro check (`Entitlements`); one flag registry
   (`FeatureFlag`); one import path. Remove duplication when two pieces of code change
   for the same reason, not merely because they look alike.
2. **Tests ship with the code.** Same change, Swift Testing (`import Testing`). A bug
   fix starts with a failing test. `swift test` must pass in every package you touch.
3. **Every user-facing feature sits behind a `FeatureFlag`,** checked at its entry
   point. A flag that is off leaves no trace in the UI. Test both positions.
4. **No third-party dependencies** and **no network requests** from the app. No
   analytics, no telemetry. The bundled fonts (SPEC §3.5) are the only third-party
   assets; adding one means adding its licence file and its credit.
5. **Swift 6 strict concurrency,** minimum iOS / iPadOS / macOS 26. System components
   and semantic colours before anything custom.
6. **Never send protocol command 0x15** (SD-card reset).
7. All user-visible text is localisable (String Catalog).

## Commits

No `Co-Authored-By` or "Generated with" trailers. This file is the AI disclosure.

## Commands

```sh
(cd Packages/SketcherKit && swift test)
(cd Packages/OpenSketcherCore && swift test)
(cd Packages/OpenSketcherUI && swift test)
OPEN_SKETCHER_FLAGS=all-off swift test   # and all-on: both must pass
xcodegen generate                         # then build the OpenSketcher scheme
```
