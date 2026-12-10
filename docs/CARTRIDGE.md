# The lesson cartridge

What is inside a smART Sketcher 2.0 cartridge and how its card is laid out. Read from
one cartridge (the one sold with the projector; id 41, 66 lessons) on 9 December 2026,
from a write-protected copy of its card.

**This is reference only.** Open Sketcher does not read, copy or ship anything from a
cartridge (SPEC, Non-goals); its Cartridges screen only asks the projector to show
lessons (SPEC §3.7, [TINKERING.md](TINKERING.md)). Reading cards, and one day writing
cards of your own drawings, is a separate project outside this repository. The
drawings on a cartridge belong to the toy's maker: no card image or extracted picture
belongs in this repository.

Labels: **[seen]** observed in that copy, **[matches]** also agrees with what the
projector reports over Bluetooth, **[guess]**, **[unknown]**.

## The hardware

- The cartridge shell holds a small carrier board marked "MltCard v1.009, FlyCatcher"
  with a standard microSD socket, and an ordinary microSD card. [seen]
- The maker sells an "Extender" that takes the original projector's SD cards, so the
  1.0 cards are probably related. [unknown]

## The card

- No partition table and no file system: raw 512-byte blocks. Ours is 125,829,120
  bytes (245,760 blocks). Data ends at block 244,480; the rest is `FF`. [seen]
- Multi-byte numbers are big-endian. [seen]

### Block 0

| Bytes | Value on ours | Meaning |
|---|---|---|
| 2–3 | `00 42` | Lesson count, 66. [matches] |
| 4–5 | `00 29` | Cartridge id, 41: the projector's Get SD Id answers `00_41`. [matches] |
| 6–17 | `87 65 43 21` three times | Looks like a marker. [guess] |
| 18–20 | `bf 82 02` | [unknown] Length, checksum? |
| 256–259 | `de ad ca fe` | Marker. [guess] |

Everything else in block 0 is zero.

### A lesson

Lessons follow one another from block 1.

1. **Header block:** byte 0 is zero, byte 1 is the step count, the rest zero. The count
   is the one the projector reports for the lesson. [matches]
2. **Steps:** each is a whole 160 × 128 picture taking 128 blocks, one row per block:
   bytes 0–1 zero, bytes 2–321 the row as 160 RGB565 pixels (high byte first, the same
   as the Bluetooth Send Image format), bytes 322–511 zero. Top row first. No
   compression, no encryption. [seen]
3. **Step 1** is a small preview of the drawing with the number of drawing steps
   under it. The middle steps are black line art with the new lines in red. The last
   one or two steps are the coloured picture. [seen]
4. **Animation records** sit before the final picture: runs of 2–3 blocks separated
   by empty blocks, each starting like `00 15 00 78 00 00 00 94 00 07` followed by
   RGB565-looking data. Probably small rectangles drawn in turn (the projector animates
   its final step). Not decoded. [unknown]

### Past the last lesson

After lesson 66 there are four more lessons with ordinary headers (23, 30, 33 and 14
steps). Lesson numbers on the projector wrap at 66, so they cannot be started by
number. What they are for is [unknown].

## How to read a card

1. Open the cartridge (two screws) and take out the microSD card.
2. Put it in an SD adapter with the lock switch on, so the computer cannot write to
   it, then in a card reader. macOS says the disk is not readable; choose Ignore.
3. Find it with `diskutil list external`, then copy it (replace `N`):
   `sudo dd if=/dev/rdiskN of=cartridge.img bs=1m`
4. Work on the copy. Put the card back.

## Not yet known

- Whether the projector accepts an exact copy on a different microSD card.
- Whether anything is checksummed (block 0 bytes 18–20), that is, whether a changed
  picture is still shown.
- The animation records, and the four lessons past the count.
- Whether other titles, and the original projector's cards, use the same layout.
- A first decoder found one picture fewer than the step count in lessons 4, 18 and
  57, and more pictures than steps in lesson 66. Not investigated; an all-black row
  is an all-zero block and is easy to mistake for a gap.
