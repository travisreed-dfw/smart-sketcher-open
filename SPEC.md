# Open Sketcher — Product & Technical Spec

Status: **Draft 6** (2026-12-09) · License: MIT · Nothing here is implemented yet.

**Open Sketcher** is an open-source, native Swift app for iPhone, iPad and Mac that
sends images to the smART Sketcher 2.0 projector over Bluetooth LE. Free forever, fully
on-device, no accounts, no telemetry.

Legend used below: **[verified]** = read directly from the reference code,
**[inferred]** = my reading of that code, **[unknown]** = must be tested on hardware.

---

## 1. Goals and non-goals

### Goals
1. Send any image to the projector in a few taps, on iOS, iPadOS and macOS.
2. Feel like an Apple-made app: system controls, system navigation, system materials.
3. Get an image in from anywhere the system already offers: Photos, Files, camera,
   drag-and-drop, paste, and a Share extension (so an image saved from Safari — e.g.
   from clipart-library.com — comes straight into the app).
4. Zero data collection. No analytics, crash SDKs, accounts or servers of our own. The
   app makes **no network requests of its own at all** (StoreKit aside) — see §6.
5. **Every feature that sends images to the projector is free forever** — the whole
   point of the app (import, edit, trace, text, drawing, sequences, tags, connect,
   send, brightness) costs nothing and never will. An optional $4.99 one-time "Pro" purchase unlocks cosmetic extras only:
   appearance control (dark mode), alternate app icons, and a Pro badge (§7). Free
   users get a polished light-mode app that does everything the hardware can do.

### Non-goals (v1)
- Android, Windows, web.
- An in-app web browser. Clipart browsing is handed off to the system browser (§6);
  the app itself never embeds or manages third-party web content.
- Reading, copying or bundling the drawings on the toy's cartridges. They are the
  maker's artwork and the projector does not hand them over. The app can only ask
  the projector to show them (§3.7); any picture of a lesson in the app is one the
  user took.
- Bundled clipart. The app ships with no images of its own.
- Cloud sync, sharing galleries, user accounts.
- Firmware modification or anything beyond the documented BLE commands.

---

## 2. Platforms and tooling

| Item | Choice | Reason |
|---|---|---|
| UI | SwiftUI, one multiplatform target (iOS / iPadOS / macOS native, not Catalyst) | One codebase, native Mac menus and windows |
| Minimum OS | iOS 26, iPadOS 26, macOS 26 (Tahoe) | 2025 releases and newer; lets the app adopt Liquid Glass and current APIs without back-compat branches |
| Language | Swift 6, strict concurrency | BLE callbacks are a classic data-race source |
| Dependencies | None (Apple frameworks only). One possible exception: an SVG renderer, only if the WebKit approach fails (§3.4) | Supports the no-telemetry claim; easy to audit |
| Build | Xcode project + local Swift package `SketcherKit` | Protocol code is testable without the app |
| CI | GitHub Actions: `swift test` on the package, `xcodebuild` for both platforms | |

Because the floor is OS 26, the app is built against the current SDK and adopts the
system Liquid Glass look directly; no custom chrome that would fight it, and no legacy
appearance branch to maintain.

---

## 3. User experience

### 3.1 Navigation
- **iPhone:** `TabView` — Library · Cartridges · Projector · Settings.
- **iPad / Mac:** `NavigationSplitView` with the same four items in the sidebar.
  Cartridges (§3.7) is there only while its feature flag is on.
- **Mac extras:** menu bar commands with keyboard shortcuts (⌘O import, ⌘V paste,
  ⌘↩ send), Settings window via `Settings` scene, drag-and-drop onto the Dock icon.

### 3.2 Screens

**Library** — everything saved on device: images, text items, drawings and sequences
(§3.5). Add button offers Photos (`PhotosPicker`, no permission prompt), Files
(`fileImporter`), Camera (iOS/iPadOS), Paste, **New Text**, **New Drawing**,
**New Sequence**, and a **"Find clipart online"** row that opens clipart-library.com in
the system browser (§6). Accepts drag-and-drop and images arriving via the Share
extension. Sending when no projector has been chosen sends nothing: the app moves to
the Projector screen and says so there. Context menu: Send, Edit, Rename, Tags…,
Favourite, Duplicate, Delete. Rename changes only the name shown in the app; an empty
name is refused.

The camera is the app's own screen (iOS/iPadOS): a square live picture, a shutter and
a button to switch between the front and back cameras. It takes square photos: the
middle of what the camera sees, exactly as shown. A square photo is fitted to the
projector's picture like any other image and can be cropped in the editor.

Organisation is by **tags**, with a view switch:
- **Grid view** (default): one flat grid, newest first, with filters for All /
  Favourites and search by name or tag.
- **Albums view:** each user-created tag appears as an album (cover + count); opening
  one shows its items. Albums *are* tags, so an item can sit in several, and there is
  nothing to keep in sync. Untagged items appear under "Untagged".
- Tags are created, renamed and deleted by the user; deleting a tag never deletes
  items. Multi-select supports tagging in bulk; dragging an item onto an album tags it.
- On iPad/Mac the sidebar lists Library, Favourites and each tag.

**Editor** — opened for any image before sending.
- Crop/pan/zoom to the projector's aspect ratio, rotate 90°, flip.
- Fit vs. fill, background colour for letterboxing (default white).
- Adjustments: brightness, contrast, invert.
- **Trace mode:** converts a photo to line art (Core Image edges + threshold) so a
  child can trace it. This is the feature that makes photo import useful on a tracing
  toy.
- Live "as projected" preview at the real 160-pixel-wide resolution.
- Primary button: **Send to Projector**, with determinate progress and Cancel.

**Projector** — the one active projector: connection status, scan/connect/disconnect, brightness slider
(the projector changes the picture already showing, almost at once), a tip that raising the projector about 2 inches (5 cm) off
the paper sharpens the picture, **Send Test Pattern** (colour bars, corner markers and a
circle, for checking colour, orientation and edges),
system/LCD version readout (display only — the toy has no firmware-update path),
"Forget this projector". Empty state explains how to power on the device.

**Settings** — Projectors (§3.4), Appearance (Pro, §7), app icon (Pro), default fit mode, transfer speed
(Normal / Careful), Pro section with Restore Purchases, privacy statement,
**Thanks & Credits** (§7.1), licences, link to source and issue tracker, Delete All
Data, app version.

### 3.4 Behaviour details

- **First run:** a short welcome (what the app does, "not affiliated" line), then the
  Bluetooth permission is requested only when the user first taps Connect, preceded by
  a one-line explanation. No images are bundled, so the empty Library shows a friendly
  empty state with the Add options front and centre (import, text, drawing, find
  clipart) rather than a blank grid.
- **Demo mode:** with no projector, the Projector screen offers "Try without a
  projector", which sends to an on-screen virtual projector (the `MockTransport`
  rendering the received frame). Needed for App Review, who will not have the toy, and
  useful for anyone curious before buying one.
- **Connection lifecycle:** connect on demand (first send or opening the Projector
  screen), stay connected while the app is in the foreground so repeat sends and the
  brightness slider are instant, disconnect on backgrounding so the toy is free for
  other devices. Auto-reconnect to the remembered projector on return.
- **One projector by default:** most people own one, so the Projector screen deals only
  with the single active projector. Managing more than one lives in
  **Settings → Projectors**: a list of remembered projectors, pick the active one, add
  another, rename (local to the app) or forget.
- **Clear projector:** a button that sends a plain white (or black) frame.
- **Resend:** the last-sent image is one tap away on the Projector screen.
- **Formats in:** anything ImageIO decodes — PNG, JPEG, HEIC, WebP, GIF (first frame),
  BMP, TIFF — **and SVG**. Transparency is flattened onto the chosen background. PDF is
  not supported and not planned.
- **SVG import (v1):** an SVG is rasterised once at import to a 2048 px PNG and from
  then on behaves like any other image. ImageIO does not decode SVG, so the plan is:
  1. **iOS and iPadOS:** render in an offscreen `WKWebView` with JavaScript disabled
     and every remote load blocked, then snapshot. It loads only the local data, so the
     "no network requests" promise holds.
  2. **macOS:** render with AppKit's built-in SVG support (`NSImage`). The spike found
     that a `WKWebView` in the Mac App Sandbox cannot start its content process without
     the `network.client` entitlement, even for local data, and the app does not take
     that entitlement. AppKit's renderer needs no entitlement and no dependency; it
     covers a subset of SVG (shapes, paths, gradients, CSS classes, text, transforms,
     opacity verified; filters not verified).
  A third-party renderer remains the fallback if either proves inadequate. SVGs are
  treated as untrusted on both: no scripts run, no external references are fetched
  (tested against a local listener), entity declarations are refused, the file must be
  well-formed with an `<svg>` root, and size is capped at 5 MB. Transparency is
  flattened to white at import.
- **Storage:** originals are downscaled on import to at most 2048 px on the long side
  and stored with a thumbnail; edits are a saved recipe applied to the original, so
  they can always be undone. Undo/redo inside the Editor.
- **Export:** any edited image can be shared out or saved as PNG via the share sheet.
- **Mac/iPad niceties that come free from the system:** Continuity Camera import on
  Mac, multiple windows, drag-and-drop between apps, keyboard navigation.
- **No parental gate.** The app is for a general audience; purchases and web access for
  child accounts are left to Apple's Ask to Buy and Screen Time.
- **Languages at launch:** English, plus Spanish, French and German drafted by AI. The
  drafted languages are marked in the README as needing native review, and
  CONTRIBUTING explains how to correct or add a translation.

### 3.5 Creation tools (all free, all v1)

**Text tool** — type letters, a name or a short phrase and project it for tracing.
- Size, weight, alignment, multi-line.
- **Fonts** come from three places, chosen in one searchable list. Each row shows the
  font's name and, beneath it, the text the person has typed so far drawn in that font
  (the font's name again while nothing has been typed):
  1. **Styles:** seven built-in styles drawn with system fonts (Standard, Rounded,
     Serif, Typewriter, Handwriting, Chalkboard, Marker).
  2. **Included fonts:** open-licensed fonts that ship with the app, grouped by what
     they are for. *Handwriting practice:* Playwrite (US Trad, US Modern, GB S, ES,
     FR Trad, DE Grund). *Dotted, for tracing over:* Raleway Dots, Codystar.
     *Friendly:* Patrick Hand, Schoolbell, Fredoka, Baloo 2. *Easy to read:* Atkinson
     Hyperlegible, Lexend, OpenDyslexic. All are under the SIL Open Font License except
     Schoolbell (Apache 2.0); each font's licence file ships with it and is shown in
     Settings → Licence, and the designers are credited in Thanks & Credits (§7.1).
     These are assets, not code: the "no third-party dependencies" rule still holds.
  3. **On this device:** every font family installed on the device.
- **Favourites and recently used:** any font can be starred; favourites and the six
  most recently used fonts sit at the top of the list. Both are stored on the device.
  A font counts as used when text is saved or sent with it. If a device font is later
  removed, it drops out of the lists and text that used it is drawn in Rounded.
- Style: **filled** letters (the default) or outline-only, offered in that order. New
  text starts at Regular weight. Both defaults are the owner's choice after seeing
  them on the projector: filled, regular type is closest to the font as drawn.
- Live preview at projector resolution, with a warning when text is too small to read
  at 160 × 128. Saved as an editable Library item, not a flattened image.

**Drawing canvas** — draw something and project it.
- iPhone/iPad: PencilKit canvas with the system tool picker, finger or Apple Pencil,
  undo/redo, on a canvas fixed to the projector's aspect ratio.
- Optional: draw over a faded imported image (trace-to-simplify), then project only
  the strokes.
- Mac: `PKCanvasView` is not available to a native Mac app, so in v1 the Mac can view,
  tag and send drawings made on iPhone/iPad but not edit them. A Mac canvas is a later
  item. (Confirm against the current SDK at build time.)
- Saved as an editable drawing; strokes are thickened as needed so they survive the
  downscale (§4.6).

**Step-by-step sequences** — an ordered set of Library items stepped through one at a
time, like a drawing lesson.
- Build by picking and reordering items; each step can be any image, text or drawing.
- Each sequence has a name the person chooses, set in the builder or with Rename in
  the list of sequences. An empty name is refused.
- **Build-up helper:** from a drawing, auto-create steps by stroke order (step 1 shows
  the first strokes, each later step adds more), so one drawing becomes a lesson.
- Player: big Next / Back / Restart controls and a step counter; each step is a normal
  full-frame send, so expect several seconds per step (§4.3). Partial-image updates
  (command 0x17) could make steps much faster later.
- This is app-side only. It does not use the toy's SD-card exercise commands.

### 3.3 Design rules
- Follow the Human Interface Guidelines; system components before custom ones.
- SF Symbols, system fonts, semantic colours. Build the UI with semantic colours so it
  renders correctly in **both** appearances; the app then pins itself to light for free
  users and honours the Pro appearance choice for Pro users (§7). Everything is authored
  dark-mode-ready from day one — Pro only flips the switch, it is not a separate theme to
  maintain.
- Accessibility is a requirement, not a pass at the end: see §3.6.
- All strings in a String Catalog from day one (English first).
- Kid-proofing: destructive actions confirm; purchase UI lives only in Settings.

### 3.7 Cartridges (free)

The toy takes cartridges of step-by-step drawing lessons, and the projector can be
told which lesson and step to show (§4.5; commands in docs/TINKERING.md). This
screen is a remote control for them. Nothing here is a Pro feature. Built, behind
the `cartridges` flag. First used on hardware from the app on 10 December 2026 (an
iPad and the owner's cartridge): adding the cartridge, opening a lesson and stepping
through it worked, as did cover photos and Count Steps in Every Lesson (run several
times). A second cartridge has not been tried.

- **Folders, one per cartridge.** A cartridge is recognised by the id the projector
  reports for it (Get SD Id; `00_41` on the owner's). When a cartridge the app has
  not seen is in the projector, the screen offers to add it. The user gives the
  folder a name and, if they like, a cover photo of the cartridge. With no cartridge
  in, the id is `00_00`, and a cartridge can be swapped with the projector on (both
  seen on hardware), so the app asks for the id whenever a cartridge screen is
  opened. *Open: the id has been seen for one cartridge only. Whether two different
  cartridges always report different ids must be checked before this is relied on.*
- **Inside a folder: a grid of lessons,** numbered, each with its step count once
  known. The app learns both from the projector: starting lesson 0 gives the last
  lesson, so its number is the lesson count; Previous Step from a lesson's first step
  lands on its last, so its number is the step count.
- **Lessons are measured as they are opened,** which adds a few seconds the first
  time only. The folder's menu also offers **Count Steps in Every Lesson**, which
  measures all the rest in one go (a few seconds a lesson, with progress and Stop).
- **Covers are the user's own.** A lesson has no picture until the user takes one
  with the camera (typically of the finished drawing on the paper) and can retake or
  remove it at any time. Covers are shown square, as the camera takes them (§3.2); a
  chosen picture of another shape fills the square. They may also name the lesson. The app never reads, bundles
  or downloads the maker's artwork.
- **Inside a lesson: a step controller.** Previous, Replay and Next, "Step 4 of 15"
  as the projector reports it, and a numbered grid to jump to a step (the app steps
  there the short way round, one step at a time). Opening a lesson starts it on the
  projector.
- **The lesson controls work only while that cartridge is in the projector.**
  Otherwise the folders and covers can still be browsed, and the screen says what is
  missing.
- **Stored locally** like everything else: names, covers and counts, keyed by
  cartridge id. Removing a folder deletes its photos; the cartridge is not changed.
- **Camera** is asked for only when the user first chooses to take a cover photo.
  Without a camera (Mac, Simulator): choose a picture file instead.
- **Never sends 0x15.** Feature flag: `cartridges`, on in every build since it was
  used on hardware from the app (10 December 2026).

### 3.6 Accessibility

The target is WCAG 2.2 level AA and Apple's accessibility guidance, on all three
platforms. Every screen is built to these rules and none ships without them.

- **Contrast.** The app uses Apple's stock system colours as they are (decided by the
  owner, who prefers the standard look to custom, darker shades). Primary text meets
  4.5:1 everywhere. Two stock colours fall short of that for body-size text in the
  light theme, at roughly 3.5:1 on white: the system blue used for links and buttons,
  and the grey used for supporting text. Both pass the 3:1 threshold for large text and
  controls, both pass comfortably in the dark theme, and both become high-contrast
  automatically when the person turns on Increase Contrast. Nothing essential is
  conveyed only in the grey. No custom colours are used; if one is ever added, a unit
  test must check its ratio.
- **Colour is never the only signal.** Status (connected, sending, failed), selection
  and favourites always carry a symbol or text as well as a colour. Differentiate
  Without Colour is honoured.
- **Screen readers (VoiceOver).** Every control has a label; controls whose effect is
  not obvious have a hint; values (sliders, progress, step n of m) are spoken. Images in
  the Library are announced by their name, kind and tags. Decorative images are hidden.
  Related elements are grouped so a Library cell or a settings row is one stop. Send
  progress, completion, failures and import results are announced without moving focus.
  Custom actions (favourite, tag, delete, send) are offered on Library cells so nothing
  depends on a long-press or a drag. Headings are marked so the rotor can jump between
  sections.
- **Every gesture has an alternative.** Crop, pan and zoom in the Editor can be done
  with buttons and adjustable sliders as well as by dragging and pinching. Reordering
  sequence steps has Move Up / Move Down actions as well as drag. Drag-and-drop import
  always has a menu equivalent.
- **Dynamic Type** up to the largest accessibility sizes: layouts reflow (rows stack,
  grids drop columns), nothing is truncated to an unreadable stub, and no text is drawn
  at a fixed size.
- **Targets** are at least 44 × 44 pt on iOS and iPadOS.
- **Reduce Motion** replaces movement with cross-fades or nothing; **Reduce
  Transparency** replaces translucent materials with solid ones.
- **Keyboard, Switch Control, Voice Control and Full Keyboard Access:** every action is
  reachable without touch; focus order follows reading order; on the Mac every command
  is in the menu bar with a shortcut where one is conventional. Voice Control names
  match the visible labels.
- **Time.** Nothing times out on the user. The step player advances only when asked.
- **Language.** Plain words, no jargon in errors, and every error says what to do next.
- **Drawing canvas.** Drawing is inherently visual and motor; the canvas labels its
  tools and offers Undo, Redo and Clear as buttons, but the app does not pretend a
  freehand drawing can be made by screen reader. The Text tool is the accessible route
  to making something to project.
- **Dark mode is Pro-only, with no accessibility exception.** Decided by the owner:
  free users get the light theme whatever the device is set to, and people who find it
  bright can lower the device's brightness. Smart Invert and Classic Invert still work
  because they are system features.

Testing: contrast and label presence are unit-tested where they can be; each release
also gets a manual pass with VoiceOver, the largest text size, Increase Contrast and
keyboard-only use on iPhone, iPad and Mac, recorded in the release checklist.

---

## 4. Device protocol

Sources — four independent implementations, in rough order of weight:
- **megakode/smart-sketcher-tools** — the original protocol notes + `sketcher.py` (Python/bleak).
- **AndyLV/iOSApp** — a **Swift/CoreBluetooth** port of the above (`App/SketcherService.swift`). Closest to what we are building; see the discovery caveat in §4.1.
- **CodekExplor/-Web-smART-Sketcher-2.0-** — a Web Bluetooth (JS) port with clean, tested `protocol.js` / `imageProcessor.js` and notable image-prep code.
- **davidrxchester/smart-sketcher-upload** — the CVE-2026-0842 writeup + `smartsketch-upload.py`. The **outlier** on image format; see §4.4.

### 4.1 Discovery and connection
- Advertised name `smART_sketcher2.0`; capitalisation differs between sources, so match
  case-insensitively on "smart" + "sketch". **[verified, 3 sources]**
- Service `0000FFE0-0000-1000-8000-00805F9B34FB`, single characteristic
  `0000FFE3-…` used for writes and notifications. The FFE0 parent service is a
  reasonable hypothesis (CodekExplor labels it as such) but not firmly confirmed; scan
  unfiltered to be safe. **[verified for FFE3; FFE0 inferred]**
- No pairing, bonding or authentication. **[verified]** (this is CVE-2026-0842)
- **CoreBluetooth discovery caveat [reported by the AndyLV port, unconfirmed]:** that
  port requests the specific UUID first —
  `discoverCharacteristics([CBUUID(0xFFE3)], for: service)` — and only falls back to
  generic discovery if that comes back empty, on the theory that this firmware may not
  answer the generic request. We do the same. Note the port's own error text suggests
  its author had discovery trouble on iOS, and nothing in that repo shows it working on
  hardware. The vendor's own iOS app proves CoreBluetooth *can* talk to the toy, but
  **"does our CoreBluetooth code connect, discover FFE3 and write" is M0's first and
  biggest risk**, ahead of anything about image format.
- **Busy projector:** the toy is expected to accept one connection at a time and stop
  advertising while connected **[unknown]**. If the vendor app or another device holds
  it, we will simply not see it; the "not found" help text says so.
- Apple platforms do not expose the MAC address. Remember the projector by
  `CBPeripheral.identifier` and reconnect with `retrievePeripherals(withIdentifiers:)`
  (both the AndyLV port and this spec do this).

### 4.2 Command frame
8 bytes: 2-byte little-endian command ID, 6 parameter bytes, unused bytes zero.
Replies are ASCII notifications, `OK_nn` with the decimal command ID. **[verified]**

| ID | Command | v1 use |
|---|---|---|
| 0x01 | Send Image | yes |
| 0x0F / 0x10 | Set / Get Brightness (16-bit LE value in bytes 6–7) | yes |
| 0x09, 0x20 | Get System Version / LCD Version | yes (display only) |
| 0x17 | Send Partial Image (x, y, w, h) | later (faster updates) |
| 0x02, 0x05–0x07, 0x0A–0x0C, 0x08 | Exercises, step navigation, animation speed, SD id | later |
| 0x15 | Reset SD Card | **never sent** — untested and destructive |

### 4.3 Image transfer — the agreed recipe

All three faithful ports (megakode, AndyLV, CodekExplor) do the **same** thing, so this
is the implementation target:

1. Write the Send Image command `01 00 00 00 50 00 01 00` exactly (size byte `0x50`,
   mode byte `0x01`). **[verified, 3 sources]**
2. Wait ~50 ms (megakode/CodekExplor) — or for an `OK` notification.
3. Stream a **160 × 128** RGB565 frame, **top row first**, left-to-right, row by row
   (320 bytes per row, 40,960 bytes in all). **High byte first:**
   `byte0 = (r & 0xF8) | (g >> 5)`, `byte1 = ((g & 0x1C) << 3) | (b >> 3)`.
   **[verified, 3 sources]**
4. **Packetisation (CoreBluetooth-specific — do not copy the ports here).** The desktop
   and web ports hand a whole 320-byte row to their BLE stack. CoreBluetooth does not
   split a write-without-response: data longer than
   `maximumWriteValueLength(for: .withoutResponse)` is not delivered intact. So
   `BLETransport` splits each row into packets of `min(80, that limit)` bytes, in order.
   80 matches the vendor app, which per megakode's notes sends 80-byte packets (the
   `0x50` size byte), four per row, then waits for `OK`. On a minimum 23-byte MTU the
   packets are 20 bytes (CodekExplor ships the same fallback). **[inferred]** that the
   device treats the characteristic as a byte stream, so packet boundaries inside a row
   do not matter; M0 confirms.
5. **Pacing.** Between packets, honour `canSendWriteWithoutResponse` /
   `peripheralIsReady(toSendWriteWithoutResponse:)`. Between rows, a fixed delay:
   50 ms in Normal, 150 ms in Careful. Notifications (`OK`, sometimes coalesced `OKOK`;
   `Done` at the end) are logged as diagnostics, not used for pacing, because they
   arrive unreliably.
6. **Expected duration:** roughly 7 s (Normal) to 20 s (Careful) per image. The UI
   always shows determinate progress and a Cancel button; a faster ack-driven mode is a
   later optimisation once hardware behaviour is known.

**RGB565 encoder — use this, it is the correct form that all three faithful ports share
(megakode's own `sketcher.py` has a bug: it builds the low byte from green twice instead
of using blue — do not port that line):**
```
byte0 = (r & 0xF8) | (g >> 5)
byte1 = ((g & 0x1C) << 3) | (b >> 3)   // note: blue, not green
```

### 4.4 The davidrxchester outlier — resolved, not a real conflict

`smartsketch-upload.py` differs from the other three, and the differences are now
explained rather than open. We follow the three-source consensus (§4.3) and do **not**
port its approach.

| Question | 3 faithful ports | davidrxchester | Resolution |
|---|---|---|---|
| Frame height | **128 rows** | 120 rows | 128. Its own README notes it often never receives `Done` — exactly what a device still waiting for 8 missing rows would do |
| Byte order | high byte first | low byte first then whole buffer reversed | Reversing a low-byte-first buffer yields high-byte-first on the wire — i.e. the same bytes, but also a 180° pixel flip |
| Pixel order | top row first | whole buffer reversed → **180° rotation** | Top-first is correct orientation; its own comment admits reversing "will just flip image" |
| Packet size | 320 (one row, split by their BLE stack) | 80 | We split rows ourselves into ≤ 80-byte packets (§4.3 step 4) |
| Mode byte | **0x01** | 0x02 | 0x01 |

Also noted (do not port): the README's brightness example shows command byte `0x02`
where `0x0F` is meant.

**Confidence:** high that 128 / top-first / high-byte-first / mode 0x01 / full-row
writes is correct, because a from-scratch Swift port and a from-scratch JS port
independently arrived there and the one disagreeing script carries a symptom (`Done`
never arrives) consistent with being wrong. Hardware verification is now a **confirmation
step, not a discovery step.**

**M0 deliverable (confirmation):** a test-pattern image (corner markers, colour bars,
row numbers, a circle) on a real projector. The M0 checklist, in order:
1. CoreBluetooth connects, discovers FFE3, subscribes and writes (§4.1).
2. Negotiated `maximumWriteValueLength`, and that split rows display correctly.
3. Orientation and all 128 rows present; colours correct.
4. Whether projected pixels are square (is the circle round?) — decides the crop aspect.
5. Brightness range; whether the image persists after disconnect; what happens after a
   cancelled transfer; whether the toy advertises while connected.

### 4.5 Open protocol questions
- Brightness value range (the one parameter still genuinely unknown).
- Whether the device reports failure in any way, or only by silence.
- Behaviour if a transfer is abandoned midway. **Answered on hardware (9 December 2026):** for a moment the projector
  goes on waiting for the rest of an unfinished picture, even after a disconnect, and
  takes whatever is written next (the next Send Image command and its pixels) as the
  missing bytes, so a picture sent straight away starts drawing where the old one
  stopped. Left alone for a moment it gives up, and the next picture is fine. How
  long that takes has not been timed. No reset command is known. The app therefore
  writes nothing for a few seconds (4, a guess) after a picture is
  cut short.
- Exercise/SD-card content format. (Seen on hardware, 9 December 2026: the lesson
  commands work without it. See docs/TINKERING.md, "The built-in lessons". Reset SD
  Card was tried by the owner from outside the app and changed nothing measurable;
  the app still never sends it.)

### 4.6 Image-prep reference for the Editor
The CodekExplor web port already solved a problem specific to this toy: downscaling
detailed art to 160 × 128 for a *tracing* device, where thin dark lines must survive the
downscale instead of being averaged away into grey. Techniques worth reimplementing (in
Core Image / vImage) for our Editor and Trace mode:
- **Line-preserving downsample:** render at 4× then downsample, but for near-neutral
  regions keep the darkest sub-pixel instead of the box average, so strokes stay crisp.
  Used for pictures. **Text and drawings are the exception:** keeping the darkest
  sub-pixel turns every pixel a stroke touches black, which on hardware made all type
  look bold, dotted fonts lose their dots, and a fine pen line come out about three
  pixels thick. Text and drawings are instead downsampled by coverage (the share of
  each pixel that is ink), so letters keep the weight their font gave them and pen
  lines the width they were drawn. For text the share is doubled, so a hairline
  still shows as grey. For drawings it is not: every stroke is first widened to at
  least 1.5 projector pixels, so none can vanish.
- **Line-thickness adjust** via iterative min/max neighbourhood passes (grow/shrink
  strokes).
- **Tone (contrast/brightness)** and a **quantize-to-RGB565 preview** so the on-screen
  preview matches what the projector will actually show.

These are algorithms to learn from, not code to copy; our implementation is native and
independent.

---

## 5. Architecture

```
SketcherKit (Swift package, no UI)
├── Protocol     Command encoding, reply parsing            pure, unit-tested
├── Imaging      Resize/crop → RGB565 frame buffer          pure, unit-tested
├── Transport    protocol SketcherTransport
│   ├── BLETransport     CoreBluetooth, wrapped in an actor
│   └── MockTransport    records writes, scripted replies
└── Session      Connect / send / progress / cancel state machine (AsyncStream)

App (SwiftUI)
├── Library      SwiftData index (items, tags, sequences) + files in a shared
│                app-group container; grid and albums views
├── Editor       Core Image pipeline
├── Create       Text tool, Drawing canvas (PencilKit, iOS/iPadOS), Sequence builder
│                and player
├── Projector    Session UI, demo mode (virtual projector on MockTransport)
├── Store        StoreKit 2
└── Settings

ShareExtension   Receives public.image from the system share sheet, writes into the
                 shared app-group container; also the macOS Services entry
```

- `MockTransport` matters: Bluetooth does not work in the iOS Simulator, so previews,
  UI tests and CI all run against the mock, which also renders received frames back to
  an image for golden-file tests.
- Images are stored as files in a shared app-group container (so the Share extension
  and the app see the same Library); SwiftData holds only metadata (date, source, edit
  recipe).
- **Data model:** `Item` (kind: image / text / drawing; file reference; edit recipe;
  favourite; name), `Tag` (many-to-many with Item), `Sequence` (ordered list of Item
  references). Every kind renders to the same 160 × 128 frame through one pipeline, so
  the Session and Projector code never care what an item is.
- Errors surface as plain-language states: Bluetooth off, permission denied, projector
  not found, transfer stalled (auto-retry once, then offer Careful mode).
- **Share extension hand-off:** the extension only validates the image and drops a file
  into an `Inbox` folder in the app group; the main app ingests the inbox on launch or
  foreground. Only the main app ever opens the SwiftData store, which avoids two
  processes writing one database.
- **Build settings:** `ITSAppUsesNonExemptEncryption = NO` (the app uses no encryption
  of its own). `PrivacyInfo.xcprivacy` declares the required-reason APIs actually used
  (UserDefaults, file timestamps) and no tracking.

### Permissions and entitlements
| Key | Where | Why |
|---|---|---|
| `NSBluetoothAlwaysUsageDescription` | all | talk to the projector |
| `NSCameraUsageDescription` | iOS/iPadOS | take a photo to trace, or a cover photo for a cartridge or lesson (§3.7) |
| App Sandbox + `device.bluetooth`, `files.user-selected.read-only` | macOS | Mac App Store |
| App Group (app + Share extension) | all | shared Library container |

No photo-library permission (system picker), no location, no local-network, no
background modes, and **no `network.client` entitlement** — the app itself makes no
network connections. Transfers run in the foreground only.

---

## 6. Getting clipart (no in-app web view)

The app embeds no browser. Finding images on the web is handed entirely to the system,
which keeps Open Sketcher simple, keeps third-party web content and its trackers out of
our process, and sidesteps the App Store "unrestricted web access" rating.

Flow:
1. **Find clipart online** (a row in Library's Add menu, and a link in Settings) calls
   `openURL` / `UIApplication.open` / `NSWorkspace.open` on
   `https://clipart-library.com/`. It opens in Safari (or the user's default browser),
   where they search and navigate freely — their session, their cookies, nothing we
   manage.
2. The user saves an image there the normal way: **Save to Photos** or **Save to Files**
   on iOS/iPadOS, download on Mac.
3. They bring it into Open Sketcher by either:
   - **Share extension** — from Safari's share sheet, "Open Sketcher" receives the
     image and it lands in the Library (and optionally opens straight into the Editor);
     or
   - importing from Photos / Files via the normal Add menu.

Design notes:
- The clipart URL is a single constant so a fork can point the "Find clipart online"
  action elsewhere.
- **Share extension** target accepts `public.image` (and image URLs). It validates and
  copies the image into the app's own storage via the shared app group; decoding uses
  ImageIO with pixel-dimension and byte-size caps (e.g. 20 MB). On macOS the same job is
  done by a Services menu entry / drag-and-drop in addition to the share extension.
- Because the app never fetches the page or its images itself, it never sees the site's
  IP traffic — the browser does. The privacy statement can therefore say plainly that
  the app makes no network requests of its own.

Honesty for users:
- Images on clipart-library.com belong to their creators and are generally offered for
  personal use. The app neither hosts nor redistributes them; it just projects a file
  the user already saved. A one-line note on first import states this.
- We have no affiliation or agreement with the site. Since we only open a link, a layout
  change on their end can't break the app, and there is nothing for us to maintain.

---

## 7. Pro ($4.99, one time)

- StoreKit 2 non-consumable, product id `pro.lifetime`, Family Sharing on.
- Entitlement read from `Transaction.currentEntitlements` on device; no receipt server.
- **Unlocks (all cosmetic):**
  1. **Appearance / dark mode.** Free users get a light-only app that ignores the system
     setting. Pro unlocks an appearance picker: **System · Always Light · Always Dark**
     (and headroom for tinted themes later).
  2. **Alternate app icons** (6–8 at launch).
  3. **Pro badge/card** in Settings.
- Restore Purchases button; `.storekit` configuration file in the repo for testing.
- **Family Sharing** is part of the offer and is called out in three places:
  1. **App Store Connect:** Family Sharing is switched on for the `pro.lifetime`
     product. Apple does not allow it to be switched off again once enabled.
  2. **In the app:** the Pro section says "Includes Family Sharing" next to the price,
     and a family member who has it through sharing sees "Shared with you by a family
     member" in place of the buy button.
  3. **Store listing:** the in-app purchase description mentions it.
  In code nothing extra is bought or checked: `Transaction.currentEntitlements` already
  includes family-shared purchases. If sharing stops (the buyer leaves the family or
  turns sharing off), the entitlement is revoked and the app returns to defaults like
  any other revocation.
- **Edge cases:** a refund or revocation (seen via `Transaction.updates`) returns the
  app to the light theme and default icon. Ask to Buy shows a "waiting for approval"
  state. Purchase failures and cancellations are quiet, never nagging.

### Implementation
- Appearance is applied by setting the window/scene's `preferredColorScheme` (iOS) /
  `NSApp.appearance` (macOS) from a single stored enum: `.locked` (light, free) vs the
  Pro choice. The whole UI is authored with semantic colours so both schemes already
  work — Pro only chooses which one is shown (§3.3).
- `setAlternateIconName` exists on iOS/iPadOS only. On macOS the Dock icon can change
  while the app runs (`NSApplication.applicationIconImage`), but Finder and Launchpad
  keep the default. Labelled honestly in the UI.
- Because the source is open, anyone building from source can unlock Pro. Accepted; Pro
  is a thank-you.

### Framing rules (honesty + App Store)
- The promise is "**every feature that sends images to the projector is free forever**,"
  not "every feature is free." Dark mode and icons are presented as *cosmetic extras*,
  never as removed or crippled core functionality.
- Dark-mode gating is unusual, so handle it gracefully: the free light theme must be a
  genuinely good, high-contrast light theme (not a nagged-at placeholder), and the Pro
  upsell for appearance is shown **only** in Settings, never as an interstitial or a
  dimmed control elsewhere.
- **No accessibility exception (decided).** A user whose whole device is in dark mode
  still sees a light app until they buy Pro; the owner considered and declined an
  exception for light-sensitive users, who can lower the device's brightness. The free
  light theme therefore has to be good on its own: it follows §3.6 and honours Increase Contrast and Reduce Transparency. The `appearanceLock` flag
  remains only as a switch for App Store review trouble, not as a planned change.

### 7.1 Credits / acknowledgements

All four projects below are credited, with links, in **both** places: a "Thanks &
Credits" section in Settings and an "Acknowledgements" section in the repo README. The
list is not gated behind Pro — it is part of the free app.

The finished copy to use verbatim (adjust links/handles if any change):

> **Thanks & Credits**
>
> Open Sketcher is an independent, from-scratch Swift app, but it stands on
> reverse-engineering and prior work generously shared by others. Our thanks to:
>
> - **[megakode/smart-sketcher-tools](https://github.com/megakode/smart-sketcher-tools)** —
>   the original BLE protocol specification and reference Python tool. The foundation
>   everything here builds on.
> - **[davidrxchester/smart-sketcher-upload](https://github.com/davidrxchester/smart-sketcher-upload)** —
>   the CVE-2026-0842 writeup and a second reference implementation of the image upload.
> - **[AndyLV/iOSApp](https://github.com/AndyLV/iOSApp)** — a Swift/CoreBluetooth port
>   that showed the protocol works through CoreBluetooth and surfaced a characteristic-
>   discovery quirk specific to this device.
> - **[CodekExplor/-Web-smART-Sketcher-2.0-](https://github.com/CodekExplor/-Web-smART-Sketcher-2.0-)** —
>   a Web Bluetooth port whose image-preparation approach informed our editor.
>
> These were our inspiration and jumping-off point. Open Sketcher is not affiliated with
> any of them, and no code from them is copied into this app.
>
> **Fonts.** The fonts that come with the app are the generous work of their designers,
> shared under open licences: Playwrite (The Playwrite Project Authors, TypeTogether),
> Raleway Dots (Matt McInerney, Pablo Impallari and Brenda Gallo), Codystar and
> Schoolbell (Font Diner), Patrick Hand (Patrick Wagesreiter), Fredoka (The Fredoka
> Project Authors), Baloo 2 (The Baloo 2 Project Authors, Ek Type), Atkinson
> Hyperlegible (Braille Institute of America), Lexend (The Lexend Project Authors) and
> OpenDyslexic (Abbie Gonzalez).
>
> smART Sketcher® is a trademark of its respective owner. Open Sketcher is an
> independent project and is not affiliated with or endorsed by them.

Before release: confirm each repo's licence permits the acknowledgement as written
(crediting and linking is fine regardless), and keep this list in sync if more sources
are used. None of their source is copied; these are credits for ideas and protocol
knowledge, not bundled code.

---

## 8. Privacy and security

### Privacy
- No analytics, crash reporting, ads, accounts, or first-party network calls.
- App Store privacy label: **Data Not Collected**. `PrivacyInfo.xcprivacy` included,
  declaring no tracking and only required-reason APIs actually used.
- The app makes **no network requests of its own.** Web browsing happens in the user's
  own browser (§6); the only network traffic the app process generates is Apple's
  StoreKit for the optional Pro purchase.
- In-app privacy page in plain language; `PRIVACY.md` in the repo.
- Stated plainly on that page: Apple may collect crash and usage reports from users who
  opted in to sharing with developers at the system level. That is Apple's collection
  under the user's own setting, not ours, and the app adds nothing to it.

### The open BLE interface (CVE-2026-0842)
CVE-2026-0842 (CWE-306) describes the **projector's** BLE interface accepting commands
from anyone in range with no pairing or authentication. This is not a bug we work
around — it is exactly what lets a third-party app talk to the toy at all. Open
Sketcher, like megakode's and davidrxchester's Python tools and the vendor's own app,
connects to the open interface and sends the documented commands. The toy has no
firmware-update path, so this behaviour is fixed for the life of the device; there is
no authenticated mode to prefer even if we wanted one.

Deliberate choices that are just good app behaviour (not attempts to "secure" the toy):
- Connects only to a projector the user explicitly picked, then remembers that
  identifier and reconnects to it — it does not auto-connect to arbitrary nearby
  devices advertising the name.
- Never sends the SD-card reset command (0x15): untested and destructive, no user value.
- Treats everything received from the device as untrusted input (length-checked ASCII
  parse) so a malformed reply can't crash the app.

### App-side hardening
- Image decoding through ImageIO only, with pixel-dimension and byte-size caps —
  applies equally to Photos/Files imports and to images arriving via the Share
  extension.
- macOS sandboxed with the minimum entitlements in §5 (notably no network client).

---

## 9. App Store considerations

| Risk | Plan |
|---|---|
| Trademark — "smART Sketcher" belongs to Flycatcher | Name is **Open Sketcher**, which does not lead with the mark. Description says "works with the smART Sketcher 2.0" plus an "unaffiliated / not endorsed by Flycatcher" disclaimer |
| Kids Category | Do **not** opt in: it forbids third-party web content and has stricter purchase rules. General audience app instead |
| Age rating | No in-app web content at all (clipart opens in the system browser), so the "unrestricted web access" rating does not apply; answer the questionnaire honestly |
| Third-party content (guideline 5.2) | The app never fetches, scrapes or hosts clipart — it opens a link in the user's browser and projects a file the user saved. Nothing to flag |
| IAP review | Pro unlocks real cosmetic value (dark mode/appearance, alternate icons, badge); restore works; no external purchase links. Core projector functionality is entirely free, which keeps the IAP firmly "extra," not "paywall" |

| Reviewers have no projector (guideline 2.1) | Demo mode (§3.4) makes every screen reachable without hardware; review notes include a short video of the app driving a real projector |
| Listing metadata | Category: **Entertainment** (secondary: Graphics & Design). Support URL: the GitHub issue tracker. Privacy policy URL: `PRIVACY.md` rendered on GitHub. No account, so no demo login needed |

A TestFlight build goes to review early (end of M3) to surface any trademark objection
before polish work.

### Repository conventions
- **AI-assisted development is disclosed at the repo level**, via an `AGENTS.md` (and/or
  `CLAUDE.md`) documenting that AI tooling was used and how the codebase is organised.
  That is the whole of the disclosure. The same file carries the engineering principles
  in §11 and names this spec as the source of truth.
- **No per-commit co-author trailers.** Commits and PRs do not carry
  `Co-Authored-By` / "Generated with" attribution lines; the repo-level doc covers it.

---

## 10. Milestones

| | Scope | Done when |
|---|---|---|
| **M0** | `SketcherKit` protocol + imaging + mock; throwaway debug app; hardware **confirmation** of §4.3 recipe | Test pattern displays right-way-up with all 128 rows on a real projector; brightness range noted |
| **M1** | Session state machine, Projector screen, Photos/Files import, basic fit/fill, send | Photo → projector on iPhone and Mac |
| **M2** | Library persistence with tags, grid/albums views, Editor (crop, rotate, adjust, Trace mode), SVG import spike and implementation, iPad/Mac layouts | Full offline flow, VoiceOver pass |
| **M3** | Share extension (+ macOS Services/drag-drop), "Find clipart online" link, demo mode, first TestFlight review | Image saved from Safari → shared into app → projector |
| **M4** | Creation tools: Text tool, Drawing canvas, Sequences with build-up helper and player | A typed name, a drawing and a 5-step sequence each reach the projector |
| **M5** | Pro purchase, appearance lock/picker, alternate icons, Settings, privacy page, onboarding | Sandbox purchase, restore and refund on all platforms |
| **M6** | Polish, ES/FR/DE drafts, README/CONTRIBUTING/protocol doc, review video, App Store submission | Released |
| Later | Partial-image updates, ack-driven fast transfer, compressed transfer, Shortcuts/App Intents ("Send image to projector"), widgets, exercises | |

Each milestone is done only when its tests are written and green and its new features
sit behind flags (§11).

---

## 11. Engineering principles

These three rules apply to every milestone and are repeated in `AGENTS.md` so that
human and AI contributors follow them alike.

### 11.1 DRY — one source of truth for each thing

- **One render pipeline.** Images, text, drawings and sequence steps all become a
  160 × 128 frame through the same code path. The on-screen preview, the demo-mode
  virtual projector and the real send all use that one path, so what the user sees is
  by construction what the projector gets.
- **One place for protocol facts.** UUIDs, command IDs, frame size, packet size and
  timings live in a single constants file in `SketcherKit`. Nothing else in the app
  hard-codes 160, 128, 80 or a UUID.
- **One Pro check.** A single `Entitlements` object answers "is Pro active?"; views
  never query StoreKit directly.
- **One flag registry** (§11.3), **one import path** (Photos, Files, camera, paste,
  drag-and-drop and the Share extension all end in the same validate-downscale-store
  function), **one error-to-message mapping**.
- **Shared UI, not per-platform copies.** Views are written once; platform differences
  are small, named adaptations rather than parallel iOS and Mac screens.
- **Applied with judgement.** Duplication is removed when two pieces of code change for
  the same reason. Code that merely looks similar today is left alone until a third
  use appears; a wrong abstraction costs more than a little repetition.

### 11.2 Tests

- **Tests are written with the code, in the same change.** A feature without tests is
  not finished; a bug fix starts with a test that fails.
- **Unit (SketcherKit, runs on every push):** command encoding, RGB565 conversion
  against golden bytes, row packetisation at several MTU sizes, reply parser including
  coalesced `OKOK`, image fitting/cropping maths, tag and sequence model logic.
- **Golden-image tests:** the render pipeline's output for fixed inputs (a photo, a
  text item, a drawing, an SVG) is compared against stored reference frames, so any
  change to what the projector would show is caught and must be approved deliberately.
- **Integration:** the Session state machine against `MockTransport` — normal send,
  stall, disconnect mid-transfer, cancel, reconnect, busy projector.
- **Store:** StoreKit tests with the local configuration — purchase, restore, refund,
  Ask to Buy pending.
- **Flags:** every flag is tested in both positions (§11.3); CI runs the suite once
  with all flags on and once with all off.
- **UI tests:** the main journeys (import → edit → send in demo mode; tag and browse
  albums; build and play a sequence) on iPhone, iPad and Mac.
- **Manual hardware checklist** per release, because Bluetooth to the real toy cannot
  be automated in CI. The checklist lives in the repo and is ticked off in the release
  PR.
- CI must be green to merge. Coverage is tracked for `SketcherKit` with a target of
  90 %; the app target is judged by journeys covered rather than a percentage.

### 11.3 Feature flags

**What they are for:** when something breaks, switch the feature off, ship or keep
working, and investigate later — instead of unpicking commits.

**How they work here:** the app makes no network requests (§8), so there is **no
remote kill switch**; that is a direct consequence of the privacy promise. Flags are:
- declared in one registry (`FeatureFlags`), each with a name, a default and a
  one-line description;
- **compile-time defaults** set per build configuration (Debug, TestFlight, Release),
  so turning a feature off for users means changing one line and shipping a build;
- **overridable at runtime** from a hidden Developer screen in Debug and TestFlight
  builds, so a tester or the owner can switch a feature off on their own device on the
  spot. Release builds have no override UI.

**Rules:**
- Every new user-facing feature lands behind a flag, default off until its milestone's
  tests pass, then default on.
- A flag that is off must leave no trace: no menu item, no empty screen, no dead
  button. Both positions are tested.
- Flags guard features at their entry points (is the menu item shown, is the route
  reachable), not scattered through the code. A flag checked in more than two or three
  places is a sign the feature is not cleanly separated.
- Flags are temporary unless marked permanent. Once a feature has shipped stable for a
  full release, its flag is removed. Permanent flags are the ones we may genuinely need
  to pull, marked ★ below.

**Initial registry:**

| Flag | Guards | Notes |
|---|---|---|
| `textTool` | Text tool | |
| `fontLibrary` | Included and device fonts, favourites, recents | off = the seven built-in styles only |
| `drawingCanvas` | Drawing canvas | |
| `sequences` | Sequence builder and player | |
| `sequenceBuildUp` | Auto-steps from stroke order | depends on `sequences` |
| `traceMode` | Photo-to-line-art in the Editor | |
| `svgImport` | SVG rasterisation | ★ riskiest import path |
| `shareExtensionIngest` | Reading the Share extension inbox | |
| `albumsView` | Tag-as-album view | grid view is always available |
| `findClipartLink` | "Find clipart online" row | ★ in case of a store or site objection |
| `proPurchase` | The Pro purchase UI | ★ off hides the offer entirely |
| `appearanceLock` | Light-only for free users | ★ off = everyone follows the system; this is the §7 fallback, ready to flip |
| `alternateIcons` | Icon picker | |
| `demoMode` | Virtual projector | ★ must stay on for App Review |
| `brightnessControl` | Brightness slider | until the range is known from M0 |
| `testPattern` | Send Test Pattern button on the Projector screen | |
| `autoReconnect` | Reconnect on foreground | |
| `ackDrivenTransfer` | Faster ack-paced sends | later; default off |
| `cartridges` | Cartridges tab: remote control for the toy's lessons (§3.7) | on, Release included, since it was used on hardware |

Core sending (connect, encode, send) is deliberately not flagged: it is the app.
Transfer speed (Normal / Careful) is a user setting, not a flag.

---

## 12. Decisions — resolved

1. **App name.** ✅ **Open Sketcher.** Does not lead with the trademark.
2. **Minimum OS.** ✅ **iOS 26 / iPadOS 26 / macOS 26** (2025 releases and newer).
3. **Clipart browsing.** ✅ **Open clipart-library.com in the system browser**; no
   in-app web view. No ads/trackers to manage, nothing to maintain.
4. **Distribution.** ✅ **Apple App Stores only**, via the owner's developer account.
   No GitHub binary releases (source still public).
5. **AI disclosure.** ✅ Repo-level `AGENTS.md`/`CLAUDE.md`; **no commit co-authors.**
6. **Attribution.** ✅ Credit all four reference repos in Settings and the README (§7.1).
7. **Pro.** ✅ $4.99 one-time; unlocks dark mode/appearance, alternate icons, badge.
   Free users are light-only.

8. **Creation tools in v1.** ✅ Text tool, drawing canvas, step-by-step sequences. No
   bundled images.
9. **Library.** ✅ Tags, with a switch between a flat grid (All/Favourites) and an
   albums view where each tag is an album.
10. **Parental gate.** ✅ None.
11. **Languages.** ✅ English, plus AI-drafted Spanish, French and German flagged for
    native review.
12. **Engineering principles.** ✅ DRY, tests written with the code, and every feature
    behind a flag (§11).

### Still open (owner to supply; none block M0)
- **Bundle identifier** prefix and the App Group id that follows from it.
- **App Store name:** the owner's store search found nothing called Open Sketch, Open
  Sketcher, OpenSketch or OpenSketcher. Still to do: reserve "Open Sketcher" in App
  Store Connect (the only real confirmation), and settle the subtitle wording (a
  subtitle that names the toy helps search but leans on the trademark).
- **Icon artwork:** the main icon and the 6–8 alternates need a designer or a decision
  on who draws them.
- **Review video** of the app driving the real projector, recorded before submission.
- **Hardware coverage.** One projector is on hand. Per the owner's research the toy has
  not had a significant hardware revision in ~10 years and supports no firmware updates,
  so a single unit is treated as representative for M0 testing. (If a second unit ever
  turns up, re-run the M0 test pattern on it — cheap insurance, not a blocker.)
