# smART Sketcher 2.0 Bluetooth protocol

This is the device protocol as Open Sketcher understands it, written up from
[SPEC.md §4](../SPEC.md). It was written before this project had a projector; the
first hardware sessions (9 December 2026) confirmed image transfer, brightness and the
version queries, and are described in [HARDWARE_CHECKLIST.md](HARDWARE_CHECKLIST.md).
The labels below still describe what the reference code says. For a shorter guide that
marks what has been seen on hardware, read [TINKERING.md](TINKERING.md).

Each statement carries one of three labels:

- **[verified]** — read directly from the reference code.
- **[inferred]** — our reading of that code.
- **[unknown]** — must be tested on hardware.

In the app, every value on this page lives in one file, `SketcherProtocol` in
`Packages/SketcherKit`. Nothing else may hard-code them.

## Sources

Four independent implementations, in rough order of weight:

- **[megakode/smart-sketcher-tools](https://github.com/megakode/smart-sketcher-tools)**
  — the original protocol notes and `sketcher.py` (Python, bleak).
- **[AndyLV/iOSApp](https://github.com/AndyLV/iOSApp)** — a Swift/CoreBluetooth port of
  the above (`App/SketcherService.swift`). Closest to what Open Sketcher is; see the
  discovery caveat below.
- **[CodekExplor/-Web-smART-Sketcher-2.0-](https://github.com/CodekExplor/-Web-smART-Sketcher-2.0-)**
  — a Web Bluetooth (JavaScript) port with `protocol.js` and `imageProcessor.js`.
- **[davidrxchester/smart-sketcher-upload](https://github.com/davidrxchester/smart-sketcher-upload)**
  — the CVE-2026-0842 writeup and `smartsketch-upload.py`. The outlier on image format;
  see "The outlier" below.

The first three are called "the three faithful ports" on this page. No code from any of
them is copied into Open Sketcher.

## 1. Discovery and connection

- **Advertised name:** `smART_sketcher2.0`. Capitalisation differs between sources, so
  match case-insensitively on "smart" + "sketch". **[verified, 3 sources]**
- **Service:** `0000FFE0-0000-1000-8000-00805F9B34FB`.
  **Characteristic:** `0000FFE3-…`, the single characteristic used for both writes and
  notifications. **[verified for FFE3; FFE0 inferred]** The FFE0 parent service is a
  reasonable hypothesis (CodekExplor labels it as such) but not firmly confirmed, so
  scan unfiltered to be safe.
- **No pairing, bonding or authentication.** **[verified]** This is CVE-2026-0842
  (see "Security" below).
- **CoreBluetooth discovery caveat [reported by the AndyLV port, unconfirmed]:** that
  port asks for the specific UUID first —
  `discoverCharacteristics([CBUUID(0xFFE3)], for: service)` — and only falls back to
  generic discovery if that comes back empty, on the theory that this firmware may not
  answer the generic request. Open Sketcher does the same. The port's own error text
  suggests its author had discovery trouble on iOS, and nothing in that repository
  shows it working on hardware. The vendor's own iOS app proves CoreBluetooth can talk
  to the toy, but "does our CoreBluetooth code connect, discover FFE3 and write" is the
  first and biggest risk of the first hardware session.
- **Busy projector [unknown]:** the toy is expected to accept one connection at a time
  and to stop advertising while connected. If another device holds it, it will simply
  not be seen.
- **Identity:** Apple platforms do not expose the MAC address. The projector is
  remembered by `CBPeripheral.identifier` and reconnected with
  `retrievePeripherals(withIdentifiers:)`.

## 2. Command frame

Every command is **8 bytes**: a 2-byte little-endian command ID, then 6 parameter
bytes; unused bytes are zero. Replies are ASCII notifications of the form `OK_nn`,
where `nn` is the decimal command ID. **[verified]**

| ID | Command | Use in Open Sketcher v1 |
|---|---|---|
| 0x01 | Send Image | yes |
| 0x0F / 0x10 | Set / Get Brightness (16-bit little-endian value in bytes 6–7) | yes |
| 0x09, 0x20 | Get System Version / LCD Version | yes (display only) |
| 0x17 | Send Partial Image (x, y, w, h) | later (faster updates) |
| 0x02, 0x05–0x07, 0x0A–0x0C, 0x08 | Exercises, step navigation, animation speed, SD id | later |
| 0x15 | Reset SD Card | **never sent** — untested and destructive |

## 3. Image transfer

All three faithful ports do the same thing, so this is the implementation target.

1. **Write the Send Image command** exactly: `01 00 00 00 50 00 01 00` (size byte
   `0x50`, mode byte `0x01`). **[verified, 3 sources]**
2. **Wait about 50 ms** (megakode, CodekExplor), or for an `OK` notification.
3. **Stream one 160 × 128 RGB565 frame,** top row first, left to right, row by row:
   320 bytes per row, 40,960 bytes in all. High byte first. **[verified, 3 sources]**

   ```
   byte0 = (r & 0xF8) | (g >> 5)
   byte1 = ((g & 0x1C) << 3) | (b >> 3)   // note: blue, not green
   ```

   This is the form all three faithful ports share. megakode's own `sketcher.py` has a
   bug on the second line (it builds the low byte from green twice instead of using
   blue); that line must not be ported.
4. **Packetisation (specific to CoreBluetooth).** The desktop and web ports hand a whole
   320-byte row to their BLE stack. CoreBluetooth does not split a
   write-without-response: data longer than
   `maximumWriteValueLength(for: .withoutResponse)` is not delivered intact. So each row
   is split into packets of `min(80, that limit)` bytes, in order. 80 matches the vendor
   app, which per megakode's notes sends 80-byte packets (the `0x50` size byte), four
   per row, then waits for `OK`. On a minimum 23-byte MTU the packets are 20 bytes
   (CodekExplor ships the same fallback). **[inferred]** that the device treats the
   characteristic as a byte stream, so packet boundaries inside a row do not matter.
5. **Pacing.** Between packets, honour `canSendWriteWithoutResponse` /
   `peripheralIsReady(toSendWriteWithoutResponse:)`. Between rows, a fixed delay: 50 ms
   in Normal, 150 ms in Careful. Notifications (`OK`, sometimes coalesced as `OKOK`;
   `Done` at the end) are logged as diagnostics and not used for pacing, because they
   arrive unreliably.
6. **Expected duration:** roughly 7 s (Normal) to 20 s (Careful) per image.

## 4. The outlier

`smartsketch-upload.py` (davidrxchester) differs from the other three. The differences
are explained rather than open, and Open Sketcher follows the three-source consensus.

| Question | Three faithful ports | davidrxchester | Resolution |
|---|---|---|---|
| Frame height | **128 rows** | 120 rows | 128. Its own README notes it often never receives `Done`, which is what a device still waiting for 8 missing rows would do |
| Byte order | high byte first | low byte first, then the whole buffer reversed | Reversing a low-byte-first buffer yields high-byte-first on the wire: the same bytes, but also a 180° pixel flip |
| Pixel order | top row first | whole buffer reversed → **180° rotation** | Top-first is the correct orientation; its own comment admits reversing "will just flip image" |
| Packet size | 320 (one row, split by their BLE stack) | 80 | Rows are split into packets of at most 80 bytes (step 4 above) |
| Mode byte | **0x01** | 0x02 | 0x01 |

Also noted, and not to be ported: that README's brightness example shows command byte
`0x02` where `0x0F` is meant.

**Confidence:** high that 128 rows / top-first / high-byte-first / mode 0x01 / full-row
writes is correct, because a from-scratch Swift port and a from-scratch JavaScript port
independently arrived there, and the one disagreeing script carries a symptom (`Done`
never arrives) consistent with being wrong. Hardware testing is therefore expected to
be a confirmation step, not a discovery step. A first session on 9 December 2026 (see
docs/HARDWARE_CHECKLIST.md) bore that out for image transfer from macOS.

## 5. Open questions [unknown]

- The brightness value range (the one parameter still genuinely unknown). Seen on
  hardware: a new brightness changes the picture already showing, almost at once.

Seen on hardware, 9 December 2026 **[verified, one projector]**:

- On connecting, the projector sends a status line unasked:
  `UserInterrupted_BR_99OK_SD_1_00_41`. `BR_99` is presumably the brightness, which
  would put the top of the range at 99 or 100; `OK_SD_…` presumably the SD card. The
  app must not read this as the answer to anything.
- While connected, the projector sends `UserInterrupted_00_nn` when one of its own
  buttons is pressed (codes seen: 01, 02, 08, 10, 20, and `UserInterrupted_AN_01`),
  and a bare `UserInterrupted` about every six seconds for a while afterwards. Which
  button gives which code has not been mapped. The app ignores these today; they
  could later let the toy's buttons step through a sequence.
- Get LCD Version (0x20) answers `OK_32_00_05_00_00_00` (shown as "0.5") and Get
  Brightness (0x10) answers `OK_16_99_00_00_00_00`: the value is the first field. All
  three queries were answered within about a quarter of a second of connecting.
- Get System Version (0x09) answers `OK_09_07_79_02_00_00`: the command id, then the
  version's fields. The app shows this as "7.79.2" (trailing zeros dropped; how the
  maker writes the version is not known).
- Whether the device reports failure in any way, or only by silence.
- What happens if a transfer is abandoned midway. **Answered on hardware (9 December 2026):** for a moment the projector
  goes on waiting for the rest of an unfinished picture, even after a disconnect, and
  takes whatever is written next (the next Send Image command and its pixels) as the
  missing bytes, so a picture sent straight away starts drawing where the old one
  stopped. Left alone for a moment it gives up, and the next picture is fine. How
  long that takes has not been timed. No reset command is known. The app therefore
  writes nothing for a few seconds (4, a guess) after a picture is
  cut short.
- The exercise / SD-card content format. The lessons themselves can be driven without
  it: seen on hardware (9 December 2026), Exercise (0x02) starts lesson N and answers
  `OK_02_<lesson>_<step>`; Next (0x05), Previous (0x06) and Replay (0x07) answer the
  same way; Where Am I (0x0C) reports lesson and step; Get SD Id (0x08) answers
  `OK_08_00_41`; Get Animation Speed (0x0B) answers `OK_11_00`. Lesson numbers wrap
  at 66 on our card. Details in TINKERING.md.
- Reset SD Card (0x15) was sent twice, at the owner's choice, from a tool outside the
  app. It answered `OK_21`; card id, lesson count and current position were
  unchanged. Its purpose is still unknown. The app still never sends it.
- Whether the toy advertises while connected, and whether the image persists after
  disconnect.
- Whether projected pixels are square.

## 6. Security: the open interface (CVE-2026-0842)

CVE-2026-0842 (CWE-306) describes the projector's BLE interface accepting commands from
anyone in range, with no pairing or authentication. That is not something an app can
fix, and it is exactly what lets a third-party app talk to the toy at all. The toy has
no firmware-update path, so the behaviour is fixed for the life of the device.

What Open Sketcher does about it is ordinary good behaviour:

- It connects only to a projector the user explicitly picked, remembers that
  identifier, and reconnects to it. It does not auto-connect to arbitrary nearby
  devices advertising the name.
- It never sends the SD-card reset command (0x15).
- It treats everything received from the device as untrusted input (a length-checked
  ASCII parse), so a malformed reply cannot crash the app.
