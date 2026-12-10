# Tinkering with the smART Sketcher 2.0

A field guide for anyone who wants to talk to this projector from their own code: what
it is, every command we know of, how to put a picture on it, and what we learned the
hard way. It is distilled from building Open Sketcher and from the first sessions with
a real projector.

It is short on purpose. The longer reasoning, and the comparison of the earlier
projects' code, is in [PROTOCOL.md](PROTOCOL.md).

## How far to trust this page

Each fact is marked with where it comes from:

- **[seen]** — we saw it ourselves, on one projector (system version 7.79.2, display
  version 0.5), from a Mac and an iPad mini, on 9 December 2026. One unit is not many.
- **[others]** — read in the earlier projects' code or notes (credited at the end);
  we have not tried it.
- **[unknown]** — nobody we know of has an answer.

## The device in one paragraph

A toy projector with a small LCD, 160 pixels wide and 128 tall, that shines a picture
down onto paper for tracing. It speaks Bluetooth Low Energy. It has no pairing and no
password: anything in range can connect and send it a picture. It also has its own
buttons and an SD card of built-in drawings, neither of which you need.

## Connecting

| What | Value | |
|---|---|---|
| Advertised name | `smART_sketcher2.0` | [seen] |
| Service | `0000FFE0-0000-1000-8000-00805F9B34FB` (the only one) | [seen] |
| Characteristic | `0000FFE3-0000-1000-8000-00805F9B34FB` | [seen] working |
| Pairing / bonding | none | [seen] |

- **One characteristic does everything.** You write commands and picture data to
  `FFE3`, and you subscribe to notifications on the same characteristic for replies.
- **Scan without a service filter** and match on the name. Other sources spell the
  name with different capitals, so compare case-insensitively ("smart" and "sketch").
- **One connection at a time.** [seen] We always disconnected one device before
  connecting another. Whether the toy still advertises while connected is [unknown];
  if you cannot find it, check that no other app is holding it.
- **Characteristic discovery.** One earlier Swift port reported that the firmware may
  not answer a generic "list all characteristics" request, and asks for `FFE3` by
  UUID first. Open Sketcher does the same, with the generic request as a fallback,
  and it works. A plain "list everything" request from a Mac also worked: it found
  `FFE0` and, in it, `FFE3` (read, write without response, notify). [seen]
- **Write type.** Write without response, if the characteristic offers it.
- **Range** is good: it worked from across a room. [seen]

## Commands

Every command is exactly **8 bytes**: a 2-byte command number (low byte first), then
six parameter bytes. Unused bytes are zero.

| No. | Command | Bytes to write | |
|---|---|---|---|
| `0x01` | Send Image | `01 00 00 00 50 00 01 00`, then the picture | [seen] |
| `0x09` | Get System Version | `09 00 00 00 00 00 00 00` | [seen] |
| `0x0F` | Set Brightness | `0F 00 00 00 00 00 LL HH` (value, low byte first) | [seen] |
| `0x10` | Get Brightness | `10 00 00 00 00 00 00 00` | [seen] |
| `0x20` | Get Display (LCD) Version | `20 00 00 00 00 00 00 00` | [seen] |
| `0x02` | Start built-in lesson N | `02 00 00 00 00 00 LL HH` (lesson number, low byte first) | [seen] |
| `0x05` | Next Step | `05 00 00 00 00 00 00 00` | [seen] |
| `0x06` | Previous Step | `06 00 00 00 00 00 00 00` | [seen] |
| `0x07` | Replay Steps | `07 00 00 00 00 00 00 00` | [seen] |
| `0x08` | Get SD Id | `08 00 00 00 00 00 00 00` | [seen] |
| `0x0B` | Get Animation Speed | `0B 00 00 00 00 00 00 00` | [seen] |
| `0x0C` | Where Am I | `0C 00 00 00 00 00 00 00` | [seen] |
| `0x0A` | Animation Speed Toggle | — | [others] |
| `0x17` | Send Partial Image (x, y, width, height) | parameters not worked out by us | [others] |
| `0x15` | Reset SD Card. See below before sending. | `15 00 00 00 00 00 00 00` | [seen] |

In Send Image, `0x50` is 80, the packet size the maker's own app is reported to use,
and the `0x01` in the seventh byte is a mode. One earlier script uses mode `0x02` with
120 rows and has trouble finishing; mode `0x01` with 128 rows works. [seen]

**About `0x15`:** the earlier notes list it as "Reset SD Card (not tested! clone your
SD card before testing!)". The owner of our projector chose to try it, twice. It
answered `OK_21` and nothing we could measure changed: the card id, the number of
lessons (66) and even the current lesson and step were the same afterwards, and
lessons still started and stepped. Nothing changed on the paper either. So on
our unit it did not wipe the card, but what it is for is still [unknown], one unit is
not many, and the card is a proprietary cartridge that is not easy to copy first.
Open Sketcher still never sends it and its code cannot construct it.

## The built-in lessons

The cartridge in the projector holds step-by-step drawing lessons, and the projector
can be told to show them. All of this is [seen], from a Mac, on our one unit:

| You send | It says | Meaning |
|---|---|---|
| Start lesson 1 | `OK_02_01_01_00_00_00` | Lesson 1, step 1 |
| Next Step | `OK_05_01_02_00_00_00` | Lesson 1, step 2 |
| Previous Step (from step 3) | `OK_06_01_02_00_00_00` | Back to step 2 |
| Replay Steps | `OK_07_01_02_00_00_00` | Lesson and step unchanged |
| Where Am I | `OK_12_01_02_00_00_00` | Current lesson and step (`00_00` before any lesson) |
| Get SD Id | `OK_08_00_41_00_00_00` | Matches the `SD_1_00_41` in the status line |
| Get Animation Speed | `OK_11_00_00_00_00_00` | Speed 0 on our unit |

- **Lesson numbers wrap around.** Our card has 66: asking for 100 gave lesson 34, 999
  gave 9, and 0 gave 66.
- Replies to these take about half a second, longer than the questions.
- You do not need to know the card's file format: the projector reads its own card.
- **With no cartridge in, Get SD Id answers `OK_08_00_00_00_00_00`** instead of
  `00_41`, so the id belongs to the cartridge. Starting lesson 1 is still answered
  `OK_02_01_01`, but Next Step stays at step 1: a lesson with one step means there is
  nothing to show. Whether two different cartridges report different ids is [unknown];
  we have one.
- **Cartridges can be swapped with the projector on.** Pulled out and put back
  without switching off, the id went `00_41` → `00_00` → `00_41` and lessons played
  again at once. Where Am I can be stale after a swap (it answered lesson 1, step 2
  before any lesson was started), so trust the id, not the position.
- **Steps wrap at both ends.** After the last step, Next Step goes to step 1; from
  step 1, Previous Step goes to the last step (and takes about 2.5 seconds). So one
  Previous Step after starting a lesson tells you how many steps it has, and shows
  the finished drawing. Our card has 1,248 steps across its 66 lessons, from 11 to
  30 a lesson. In lesson order: 14 12 12 13 13 11 14 15 15 15 15 15 16 16 16 16 18 17
  17 17 17 17 17 17 17 17 17 18 18 18 18 18 18 18 19 19 19 19 20 20 20 20 20 20 21 21
  21 21 21 21 22 23 23 22 24 25 26 28 29 30 18 26 26 15 22 25.
- A step change is answered in about three quarters of a second.
- No command we know of reads a picture or a file back from the card. [unknown]
- **Inside the cartridge is an ordinary microSD card** in a socket on a small carrier
  board marked "MltCard v1.009, FlyCatcher"; two screws open the shell. [seen]
- **The card has no file system.** A computer calls it unreadable; it is raw 512-byte
  blocks (ours: 125.8 MB), read here from a write-protected copy. [seen, one card]
  - Block 0: bytes 2–3 are the lesson count (`00 42` = 66) and bytes 4–5 the id
    (`00 29` = 41, the `00_41` that Get SD Id reports). So the id is written by the
    maker and names the title, not the individual card.
  - Each lesson starts with a block whose second byte is its step count, the same
    number the projector reports.
  - Each step is a whole 160 × 128 picture: 128 blocks, one row each, two zero bytes
    then 320 bytes of RGB565, high byte first, the same pixel format as Send Image.
    Nothing is compressed or encrypted.
  - Step 1 is a small preview with the number of drawing steps; the last steps are
    the coloured, finished picture.
  - Before the last picture sit short records starting `00 15 00 78 …`, presumably
    the pieces of its animation. Not decoded. [unknown]
  - After lesson 66 the card holds four more lessons (23, 30, 33 and 14 steps) that
    the projector does not reach by number. [seen]
  - The drawings are the maker's. Open Sketcher does not read, copy or ship them
    (SPEC, Non-goals). If you read your own card, write-protect it first (an SD
    adapter's lock switch) so your computer does not add hidden files.

## What the projector says back

Replies are plain text (ASCII) notifications. All of these are [seen]:

| You do | It says | Meaning |
|---|---|---|
| Connect (nothing asked) | `UserInterrupted_BR_99OK_SD_1_00_41` | A status line. `BR_99` matches the brightness; `SD_…` is presumably the card. |
| Get System Version | `OK_09_07_79_02_00_00` | Command 9, then the version fields: 7.79.2 |
| Get Display Version | `OK_32_00_05_00_00_00` | Command 32 (`0x20`), then 0.5 |
| Get Brightness | `OK_16_99_00_00_00_00` | Command 16 (`0x10`), then the value: 99 |
| Send picture data | `OK` after each row, `Done` at the end | |
| Press a button on the toy | `UserInterrupted_00_nn` | `nn` seen: 01, 02, 08, 10, 20. Also `UserInterrupted_AN_01`. |
| Nothing, after a button press | `UserInterrupted` | Repeats about every six seconds for a while |

Things to know when reading replies:

- **The number after `OK_` is the command number in decimal,** not hex. `0x20` comes
  back as `32`.
- **Replies run together.** The status line above is two messages in one
  notification, and row acknowledgements can arrive as `OKOK`. Split on the words,
  not on notification boundaries.
- **Match the reply to your question.** The status line arrives around the time of
  your first question. Our first version took "the next text that arrives" as the
  system version and proudly displayed `UserInterrupted_BR_99`. Wait for the `OK_nn`
  whose number matches the command you sent.
- **Which button sends which code** has not been mapped. [unknown] It could let the
  toy's own buttons drive your program (next step, previous step).
- All three questions were answered within about a quarter of a second of connecting.

## Putting a picture on it

1. Write the Send Image command: `01 00 00 00 50 00 01 00`.
2. Wait about 50 ms.
3. Write the picture: 128 rows, top row first, each row 160 pixels left to right,
   each pixel 2 bytes. That is 320 bytes a row and 40,960 bytes in all.
4. Pause about 50 ms after each row.
5. The projector answers `OK` per row and `Done` when it has the whole picture.

**Pixel format** is RGB565, high byte first. From 8-bit red, green and blue:

```
byte0 = (r & 0xF8) | (g >> 5)
byte1 = ((g & 0x1C) << 3) | (b >> 3)
```

The second line uses **blue**. One of the earlier scripts uses green there by mistake,
which gives wrong colours; do not copy that line.

**Packet size.** Do not hand a 320-byte row to your Bluetooth library and hope. Some
libraries split a long write for you; Apple's CoreBluetooth does not, and the data is
lost. Cut each row into packets of at most 80 bytes, or fewer if your link's maximum
write length is smaller (20 on the smallest links). The projector treats what arrives
as one stream of bytes, so where you cut does not matter. [seen] with rows cut into
packets. A Mac negotiated a maximum write length of 381 bytes.

**Pacing.** We pause a fixed time between rows and do not wait for each `OK`. The
earlier projects found the acknowledgements unreliable; on our projector they did
arrive. Driving the transfer from the acknowledgements might be faster. [unknown]

### What it looks like in practice [seen]

- The picture appears **top to bottom as it arrives**, starting about 1 second after
  you send, and takes **10 to 12 seconds** in all. That is slower than the 50 ms
  pauses alone would give (about 6.5 seconds), so the link or the toy is the limit.
- Sending a plain white picture took about 10 seconds; plain black about 14.
- Orientation is right for the person sitting at the toy: row 0 is the top, column 0
  the left, nothing mirrored.
- Colours are right: red, green and blue are not swapped, and the usual eight
  colour bars come out as expected.
- Pixels are close to square: a circle looks round.

## Brightness

- Set Brightness takes effect **almost at once, on the picture already showing.** You
  do not need to send the picture again. [seen]
- Our projector reported 99, and the status line said `BR_99`, so the top of the
  range is probably 99 or 100. The bottom of the useful range is [unknown].

## Lessons learned

**Black is not a colour here.** A projector makes black by sending no light, so black
lines on the picture are simply paper. For tracing this is what you want: dark lines on
a white picture show up as shadow lines on a lit page. But a black border or marker
in a test image cannot be seen at all. Use a colour.

**The picture is soft, and the lens focus does not fix it.** It is a cheap toy.
Raising the whole projector about 2 inches (5 cm) off the paper, on a book or a box,
made the picture much sharper. The toy's own focus control did not help.

**Thin lines at the very edge are unreliable.** A 1-pixel line along the edge of the
picture was hard or impossible to see, and looks like colour fringing where it shows.
From a photo of a test picture with steps of 1 to 4 pixels at each edge, the left
edge appears to lose its first column; the top does not; the right and bottom could
not be judged. Treat the outer pixel or two as untrustworthy and keep anything that
matters away from the edge.

**After a half-sent picture, wait before sending again.** If you stop a transfer
early, the projector goes on waiting for the rest for a moment, even if you
disconnect. Anything you write in that time, including your next Send Image command,
is taken as the missing pixels, and your new picture starts drawing from where the old
one stopped. Leave it alone for a moment and it gives up; the next picture is then
fine. [seen] How long "a moment" is has not been timed: sending "quite quickly" went
wrong, and Open Sketcher waits 4 seconds. We know of no reset command.

**Design for 160 × 128.** That is very few pixels. Bold shapes and thick lines survive;
fine detail and small text do not. Photos need turning into line art to be traceable.

**A test picture saves an evening.** Ours has: a letter F (catches any flip or
rotation at a glance), a different colour in each corner (orientation and colour
order), eight colour bars, a circle (are pixels square?), tick marks every 16 rows,
and stepped blocks at each edge (is anything cut off?). The code is in
`Packages/SketcherKit/Sources/SketcherKit/Imaging/TestPattern.swift`.

**Log every byte the projector sends you.** Everything in the reply table above was
found by writing each notification to a log and reading it afterwards, not by
guessing. The button messages were a surprise.

**Build a pretend projector first.** Open Sketcher has a software stand-in that
accepts the same commands and shows the picture row by row. It let nearly everything
be built and tested before the real toy was switched on, and the first real session
then mostly confirmed things. It also means the app can be tried by someone who does
not own the toy.

**On Apple devices** you never see the projector's Bluetooth address. Remember the
identifier the system gives you for it and ask for that again later. The iOS
Simulator has no Bluetooth, so real testing needs a real device or a Mac.

**Free the toy when you are done.** Since it takes one connection at a time,
disconnect when your program goes idle, or the next person cannot use it.

## Still unknown

Good places to start if you want to find something new:

- Which toy button sends which `UserInterrupted` code.
- Partial-image updates (`0x17`): the exact parameters, and how much faster they are.
  This would make step-by-step drawings far quicker than a full picture each time.
- Whether a transfer driven by the `OK` acknowledgements beats fixed pauses.
- Exactly how long the projector waits before giving up on a half-sent picture (see
  the lesson above), and whether disconnecting shortens it.
- Whether the picture stays up after you disconnect.
- The lowest useful brightness value.
- What Reset SD Card (`0x15`) is actually for, and what Animation Speed Toggle does.
- The cartridge's contents and format, and whether anything can be read back from it.
- Whether the projector ever reports an error, or only goes quiet.
- Whether other units, or other firmware versions, behave the same.

If you find an answer, an issue or pull request on this repository is welcome.

## Be a good neighbour

The lack of pairing is a known weakness of this toy (CVE-2026-0842): anyone in range
can put a picture on it. That is also the only reason third-party software can work
with it at all, and the toy cannot be updated to change it. So: connect only to a
projector that is yours or that you have been asked to use, never send `0x15`, and
remember it is a children's toy when choosing what to project.

## Credit

This builds on other people's work. No code from these projects is in Open Sketcher,
but their notes are why any of this was possible:

- [megakode/smart-sketcher-tools](https://github.com/megakode/smart-sketcher-tools) —
  the original protocol notes and a Python tool.
- [AndyLV/iOSApp](https://github.com/AndyLV/iOSApp) — a Swift port.
- [CodekExplor/-Web-smART-Sketcher-2.0-](https://github.com/CodekExplor/-Web-smART-Sketcher-2.0-)
  — a Web Bluetooth port.
- [davidrxchester/smart-sketcher-upload](https://github.com/davidrxchester/smart-sketcher-upload)
  — the CVE write-up and an upload script.

Open Sketcher is an independent project, not affiliated with or endorsed by the maker
of the smART Sketcher.
