# Changelog

Every release gets an entry here and in `+changelog`
(`tweak/Sources/TKSettings.m`); the What's New sheet shows it on first load
of that version.

## 1.0.0-beta.2

- **The tweaks are live** — auto-scroll, progress bar, playback speed, loop
  and hold for 2x now work in the real feed.
- **Cleaner feed** — hide Shop, LIVE, the right rail, captions and top
  tabs. Two-finger long-press for clean mode.
- **Avatars and names** — avatar shapes, accent rings, name colours and
  the Tokify badge render in TikTok itself.
- **Confirm before you tap** — confirm like, follow and share, copy any
  caption with a long-press, open links in Safari.

Beta 2 wires the TikTok-internal features beta 1 stored, through defensive
runtime discovery: guarded swizzles and hierarchy scans that silently
no-op when a class or label is absent, so a TikTok update can disable a
feature but never crash the app. Static-checked only; first compile and
device test is the Codemagic build. See the README for what is wired and
what is still stored-only, with reasons.

## 1.0.0-beta.1

- **Appearance, live** — pick an accent and the whole app follows: preview,
  tab bar, likes and all.
- **Creator tools** — hashtag sets, caption templates and notes on your
  drafts.
- **Fun** — zero gravity drops the menu on the floor. Exact counts and a
  sleep timer join the party.
- **Export and share codes** — your whole setup as a file, or one code a
  friend can paste in.

First beta: the full 16-section mod menu matching the mockup, floating
button entry, app lock, privacy cover, and settings that persist. TikTok-
internal feature hooks are stored-only pending on-device inspection; see
the README for the honest wired vs stored-only list.
