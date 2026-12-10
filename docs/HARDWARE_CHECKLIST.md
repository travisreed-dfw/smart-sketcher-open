# Hardware checklists

Bluetooth to the real projector cannot be automated in CI, so these checks are done by
hand. There are two lists:

1. **M0 confirmation** — done once, the first time the code meets a real projector.
2. **Per-release checklist** — copied into every release pull request and ticked off.

Record what you actually saw; an honest "did not work" is more useful than a tick.

## First session: 9 December 2026, Mac app (owner's notes, not the full M0 list)

An informal first run with the Mac app from across a room. The items below were seen;
everything else on this page is still to do, including any run on iPhone or iPad.

- The projector is found by scanning (advertised as `smART_sketcher2.0`) and connects.
- Pictures arrive. Orientation is correct for where the person sits to use the toy,
  and colours look right. The test pattern itself had not been sent.
- A full picture takes about 10 to 12 seconds, drawn top to bottom, starting about
  1 second after Send.
- Clear to white takes about 10 seconds; clear to black about 14 seconds.
- The projector's brightness slider has a strong effect and changes the picture
  already showing almost at once; nothing needs sending again. (An earlier note here
  said the opposite. That was a misreading: the remark about sending again was about
  the brightness adjustment in the image editor, which changes the picture itself.)
- The System Version readout showed `UserInterrupted_BR_99`. That was the projector's
  unasked status line, not a version; the real reply is `OK_09_07_79_02_00_00`
  (docs/PROTOCOL.md §5). Fixed the same evening.
- Test pattern, from a photo of the projection: the F reads correctly (no flip or
  mirroring); the red, green and blue corner squares are in the right corners; the
  eight colour bars are in order and the right colours; the row ticks are visible.
  The circle looks round in a photo taken square-on, so projected pixels are close
  to square. Black parts of the pattern (the border and the bottom-right corner
  square) could not be seen, because black is simply no light; the border is now
  magenta and that corner yellow. Re-sent the same evening: the yellow corner shows,
  and the magenta line is clear along the top and right edges in a photo; the left
  and bottom edges are too faint in the photo to call. By eye: barely visible along
  the bottom, not visible on the left. A 1-pixel line is too faint to settle it, so
  the pattern gained blue edge steps (1 to 4 pixels thick, with a comparison line) in
  the middle of each side. From a photo of those: the top shows all four steps; on
  the left the comparison line is visible but the thinnest step is not, which
  suggests the first column is lost (or masked by the toy's optics); the right and
  bottom are too blurred in the photo to count. To be confirmed by eye.
- Same evening, iPad mini (A20 Pro, iPadOS 27.2): finds the projector, connects, reads
  the versions (7.79.2 / 0.5) and sends the test pattern. A finger drawing on the
  PencilKit canvas works. Two faults found and fixed: the Bluetooth permission prompt
  appeared at launch instead of when looking for a projector, and the system tool
  palette covered the Send button.
- Text looked much heavier on the projector (and in the app's preview) than the fonts
  themselves, and the dotted fonts came out as solid lines. Cause: the downsample that
  keeps thin lines in pictures. Text now uses a coverage downsample instead; not yet
  seen on hardware.
- Cancelling a send and sending again quite quickly drew the new picture starting
  where the cancelled one had stopped. Waiting a moment before sending again gave a
  correct picture. So the projector waits a while for the rest of an unfinished
  picture, even across a disconnect, then gives up. The app now holds off for 4
  seconds (a guess; the real figure is not timed) after a send is cut short; not yet
  confirmed on hardware.
- A drawing made with a fine pen projected with lines about three pixels thick, for
  the same reason type had looked bold. Drawings now shrink the way text does; not
  yet confirmed on hardware.
- Probed from the Mac with a throwaway tool outside the repository: the built-in
  lesson commands work (start lesson, next, previous, replay, where am I), the card
  holds 66 lessons, and Reset SD Card (sent twice at the owner's choice) answered
  `OK_21` and changed nothing measurable. Service FFE0 is the only service; the Mac's
  maximum write length was 381.
- Sharpness: raising the projector about 2 inches (5 cm) off the drawing surface gave
  a much clearer picture. The toy's own lens focus control did not help.
- After the fix the Projector screen reads System Version 7.79.2 and Display Version
  0.5, and the brightness slider starts from the projector's own value (99).
- The projector reports its physical buttons: each press sends `UserInterrupted_…`
  with a code (docs/PROTOCOL.md §5).

---

## 1. M0 confirmation (SPEC §4.4)

Goal: the test pattern (corner markers, colour bars, row numbers, a circle) shown
correctly on a real projector. Work through the items in order; the earlier ones are
the bigger risks.

Record for the session:

- Date: ____________  Tester: ____________
- Projector (label / any version shown): ____________
- Test device and OS version: ____________
- App commit: ____________

### 1. CoreBluetooth connects, discovers FFE3, subscribes and writes (SPEC §4.1)

- [ ] The projector appears in an unfiltered scan. Advertised name as seen: ____________
- [ ] The app connects.
- [ ] The service is found. Service UUID as seen (is it FFE0?): ____________
- [ ] Characteristic FFE3 is discovered by the specific-UUID request.
- [ ] If not: is it discovered by the generic fallback? ____________
- [ ] Subscribing to notifications succeeds.
- [ ] A command write succeeds and a reply (`OK_nn`) arrives.
- [ ] System version and LCD version are read. Values: ____________

### 2. Negotiated write length, and split rows

- [ ] `maximumWriteValueLength(for: .withoutResponse)` noted: ______ bytes
- [ ] Packet size therefore used: ______ bytes
- [ ] The test pattern displays correctly with rows split into packets.
- [ ] Notifications seen during a transfer (`OK`, `OKOK`, `Done`?): ____________

### 3. Orientation, rows and colours

- [ ] The image is the right way up (corner markers in the right corners).
- [ ] The image is not mirrored.
- [ ] All 128 rows are present (row numbers visible top to bottom).
- [ ] The colour bars show the right colours (red, green and blue not swapped).

### 4. Pixel shape

- [ ] Is the circle round? ______ If not, measured width : height = ____________
      (This decides the Editor's crop aspect ratio.)

### 5. Brightness, persistence, cancel, advertising

- [ ] Brightness: lowest value that has an effect ______, highest ______, value read
      back with Get Brightness ______
- [ ] Does the image persist after the app disconnects? ______
- [ ] After a cancelled transfer: what does the projector show, and does the next send
      work without a power cycle? ____________
- [ ] Does the toy still advertise while connected (check from a second device)? ______

### Also note

- [ ] Transfer time in Normal: ______ s. In Careful: ______ s.
- [ ] Any failure the device reported, or did it fail only by silence? ____________
- [ ] Anything unexpected: ____________

After M0, update `docs/PROTOCOL.md` and SPEC §4 with what was learned, changing
**[inferred]** and **[unknown]** labels where the hardware settled the question.

---

## 2. Per-release checklist

Copy this section into the release pull request. Every box is ticked, or the release
notes say why not. Command 0x15 (SD-card reset) is never sent, in testing or otherwise.

Release: ______  Commit: ______  Tester: ______  Date: ______
Projector: ______  Devices and OS versions: ____________

### Connect

- [ ] iPhone: first Connect shows the explanation, then the Bluetooth permission prompt.
- [ ] iPhone: the projector is found, connects, and shows as connected.
- [ ] iPad: the same.
- [ ] Mac: the same.
- [ ] Version readout appears on the Projector screen.
- [ ] Projector switched off: the app shows the "not found" help, and does not hang.
- [ ] Bluetooth switched off: the app says so plainly.
- [ ] Bluetooth permission denied: the app says so plainly and points to Settings.

### Send

- [ ] A photo sends and is displayed the right way up, with the right colours.
- [ ] What is projected matches the app's "as projected" preview.
- [ ] Progress advances steadily and reaches the end.
- [ ] Normal speed works. Time: ______ s
- [ ] Careful speed works. Time: ______ s
- [ ] Cancel mid-transfer: the app recovers, and the next send works.
- [ ] Resend shows the last image again.
- [ ] Clear projector blanks the image.
- [ ] Three sends in a row without reconnecting all succeed.

### Each kind of item

- [ ] An image (edited: cropped, rotated, adjusted).
- [ ] A Trace mode image; lines are visible and traceable.
- [ ] A text item; legible at the size the app says is readable.
- [ ] A drawing; strokes survive the downscale.
- [ ] A sequence: Next, Back and Restart each project the right step.
- [ ] An SVG import.

### Brightness

- [ ] The slider changes the projector's brightness across its range.
- [ ] The setting is still right after reconnecting.

### Lifecycle

- [ ] Send the app to the background: it disconnects, and the toy is free for another
      device.
- [ ] Return to the app: it reconnects to the remembered projector.
- [ ] Walk out of range mid-transfer: the app reports the stall and recovers.
- [ ] Projector powered off mid-transfer: the same.
- [ ] Forget this projector: the app no longer reconnects to it.

### Cartridges (flag `cartridges`)

- [ ] With a cartridge in: Cartridges offers "Add This Cartridge"; after naming it,
      the folder shows the right number of lessons.
- [ ] Open a lesson: the projector starts it, and the screen shows "Step 1 of N".
- [ ] Next, Previous, Replay and a tap on a far step number all end on the step shown.
- [ ] Take a cover photo for a lesson and for the cartridge; retake one; remove one.
- [ ] After taking a photo in the app (Library and cover photo), the iPad's own
      Camera app still works. (With the system photo picker it did not: every camera
      went black until a restart, iPadOS 27.2. The app now has its own camera screen.)
- [ ] The camera preview is upright in every orientation, the photo comes out the
      right way up, and Switch Camera works.
- [ ] The camera shows a square picture, and the photo kept is that same square
      (nothing extra at the edges, nothing cut off), in the Library and as a cover.
- [ ] "Count Steps in Every Lesson" finishes, and Stop stops it.
- [ ] Take the cartridge out, then Check Projector: the lesson controls are disabled
      and the screen says why. Put it back: they work again.
- [ ] From inside a lesson, pick another screen in the sidebar (iPad) and come back.
      (This once stopped the app.)
- [ ] The step buttons are readable in light and in dark appearance.

Done on 10 December 2026 (iPad, one cartridge): adding, lesson count, opening a
lesson, stepping, cover photos with the app's own camera (the iPad's Camera app
still worked afterwards), Count Steps in Every Lesson (several runs), and the step
buttons in light and dark appearance. The rest is still to do.

### Without hardware

- [ ] Demo mode ("Try without a projector") reaches every screen and shows sent frames.
- [ ] Share extension: an image shared from Safari and from Photos lands in the Library
      (iPhone, iPad, Mac).

### Notes

Anything that behaved differently from the last release: ____________
