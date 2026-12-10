# App Review notes (draft)

This is a draft of the text for the "Notes" field in App Store Connect, plus a
checklist of things to have ready before submitting. Items in [square brackets] are
still to be filled in. Nothing here has been submitted.

---

## Notes for the reviewer

Open Sketcher sends images over Bluetooth LE to a toy projector, the smART Sketcher
2.0, so a child can trace them. It is a companion app for hardware you probably do not
have, so the app includes a demo mode that makes every screen usable without it.

**How to review without the projector**

1. Open the app and go to **Projector**.
2. Tap **Try Without a Projector**. This connects the app to an on-screen virtual
   projector.
3. Go to **Library**, tap **Add** (the + button), and choose **Photos**, **New Text**
   or **New Drawing**.
4. Open the item and tap **Send to Projector**. The transfer runs exactly as it would
   to the real device, with progress and Cancel, and the virtual projector shows the
   image the hardware would receive, at its real resolution (160 × 128).

Everything else (the editor, tags and albums, sequences, settings) works the same in
demo mode.

**Video of the app with the real hardware**

[Link to a short video showing the app connecting to a real projector and sending an
image — to be recorded before submission.]

**No account is needed.** There is no sign-in, so there are no demo credentials.

**Bluetooth permission.** The app asks for Bluetooth only when you first tap Connect,
after a one-line explanation. It is used solely to find the projector and send images
to it. Demo mode does not need it.

**Camera permission (iPhone and iPad).** Asked only if you choose Camera in the Add
menu, to take a photo to trace.

**"Find clipart online."** This row opens a website in Safari (or the user's default
browser). The app contains no web view and does not fetch, host or redistribute any
content from that site. Images reach the app only when the user saves one and imports
it, or shares it to the app from the share sheet.

**In-app purchase.** There is one non-consumable, "Pro" (`pro.lifetime`), with Family
Sharing. It unlocks cosmetic extras only: an appearance picker (System, Always Light,
Always Dark), alternate app icons, and a Pro badge in Settings. Every feature that
sends images to the projector is free. The purchase and **Restore Purchases** are in
**Settings**, and nowhere else. Free users see a light-mode app regardless of the
system appearance; this is intentional and is the feature Pro unlocks.

**Privacy.** The app collects no data and makes no network requests of its own; the
only network traffic is StoreKit for the purchase above. Privacy policy:
https://github.com/travisreed-dfw/smart-sketcher-open/blob/main/PRIVACY.md

**Not affiliated.** Open Sketcher is an independent, open-source project. It is not
affiliated with or endorsed by Flycatcher, the maker of the smART Sketcher. smART
Sketcher® is a trademark of its respective owner; the name is used only to say which
hardware the app works with. Source code:
https://github.com/travisreed-dfw/smart-sketcher-open

**Encryption.** The app uses no encryption of its own
(`ITSAppUsesNonExemptEncryption` is `NO`).

---

## Before submitting

- [ ] Record the hardware video and put its link in the notes above.
- [ ] Confirm the demo-mode steps above match the shipped UI word for word.
- [ ] `demoMode` feature flag is on in the Release configuration.
- [x] Bundle id prefix set to `dev.travisreed` (`Config/Base.xcconfig`).
- [ ] App Group `group.dev.travisreed.opensketcher` registered.
- [x] Icon artwork approved by the owner (`Design/AppIcons`).
- [ ] "Open Sketcher" reserved as the app name in App Store Connect.
- [ ] `pro.lifetime` created in App Store Connect: non-consumable, $4.99, Family
      Sharing on, submitted with the build.
- [ ] Purchase, restore and refund tested in the sandbox on iPhone, iPad and Mac.
- [ ] Privacy label set to **Data Not Collected**.
- [ ] Category **Entertainment**, secondary **Graphics & Design**. Kids Category: not
      opted in.
- [ ] Age-rating questionnaire answered honestly; the app has no in-app web content.
- [ ] Support URL: https://github.com/travisreed-dfw/smart-sketcher-open/issues
- [ ] Description says "works with the smART Sketcher 2.0" and carries the
      "not affiliated with or endorsed by Flycatcher" line.
- [ ] Spanish, French and German text reviewed, or still described as AI-drafted in the
      README.
- [ ] Manual accessibility pass (SPEC §3.6): VoiceOver, largest text size, Increase
      Contrast, keyboard only, on iPhone, iPad and Mac.
- [ ] Per-release hardware checklist (docs/HARDWARE_CHECKLIST.md) ticked off in the
      release pull request.
