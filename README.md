# Tokify

Make TikTok yours. Tokify is a clean-built iOS tweak for TikTok: accent
colours, a cleaner feed, creator tools, and a mod menu that falls apart on
request. Version **1.0.0 beta 4**, built by Dieu.

The menu matches the approved mockup in `docs/mockup.html` — dark green-black,
mint accent, scalloped icon badges, 2-column section cards, seal toggles,
Done pill, 17 sections, search across every setting, picker sheets, a live
Appearance preview, and zero gravity in Fun. Icons only, no emoji in the UI.

Tap the floating Tokify button in TikTok to open the menu. Drag it anywhere;
long-press hides it until the next launch.

## What's New rule

Every new version shows a What's New sheet on first load of that version,
with that update's highlights. Start dismisses it and it never reshows for
the same version. Replay it anytime from the BETA pill or About > What's new
/ Replay setup. Each release adds its entry to the changelog in
`tweak/Sources/TKSettings.m` and to `CHANGELOG.md` — see `AGENTS.md`.

## Build

### Codemagic (the normal route)

1. In Codemagic, create an environment variable group named **`tokify`**.
2. In that group, add **`IPA_URL`**: a direct link to a decrypted TikTok IPA
   you supply. It stays masked in CI and is never printed. (Optional:
   `BUNDLE_ID`, baked in as the app's bundle id — leave unset to keep
   TikTok's.)
3. Run the **Tokify IPA** workflow. It installs Theos and pyzule-rw, fetches
   and validates the IPA, builds the tweak, injects it, and produces
   `out/tokify-1.0.0-beta.4.ipa` as the build artifact.

### Locally

Needs Theos in `$THEOS`, an iPhoneOS SDK, `gmake`, `ldid`, `dpkg-deb`, and
`cyan` (pyzule-rw). Put a decrypted TikTok IPA in `ipa/`, then:

```sh
make build     # inject into the IPA -> out/tokify-1.0.0-beta.4.ipa
make package   # plain .deb only, no IPA needed (jailbreak install)
```

## Install

Sign and install the built IPA with Feather, SideStore, or AltStore, the
same way as any sideloaded app. On a jailbroken phone, install the `.deb`
from `make package` instead.

## Beta 4: what is wired, what is blocked

Honest list. Beta 2 wired the TikTok-internal features through defensive
runtime discovery (`tweak/Sources/TKFeatures.m`): guarded swizzles and
hierarchy scans that silently no-op when a class, label, or view is
absent, so a TikTok update can disable a feature but never crash the app.
Beta 3 wires everything beta 2 left stored-only. Beta 4 adds presets,
menu gestures, watch stats, bookmarks, comment tools, screenshot mode,
profile grid and seek amount. Nothing below was compile- or
device-verified before this release — the first real test is the
Codemagic build on Dieu's phone, and anything that does not fire there
gets fixed from what the device shows.

**Wired** (menu, What's New, export/import, app lock, privacy cover and
sleep timer from beta 1; the beta 2 list below; beta 3/4 additions marked)

- Playback: speed (0.5x-2x, kept across videos), loop, hold for 2x,
  start muted, double-tap side seek (+/-10s, TikTok's like still fires),
  right-edge volume slide
- Auto-scroll to the next video when one ends; accent progress bar with
  scrubbing on every video
- Feed: hide Shop tab (removed and restored cleanly), hide LIVE (model
  filter + top-bar entry), hide suggested-account cards, translucent
  comments, comment text size, default tab (Following / For You /
  Profile), disable pull-to-refresh
- Keyword filter (beta 3): your own word list in Feed > Keyword list,
  capped by the picker (3 words / 10 words / Custom list); videos whose
  caption or author matches are filtered out of the feed models. Empty
  list filters nothing
- Show upload date (beta 3): createTime learned from feed models, shown
  as "3d ago" by the username only when author + caption map to exactly
  one date, so a wrong date is never shown; stripped when turned off
- Capsule feed tabs, new tab bar, adaptive interface (beta 3): the real
  top tabs get a floating pill background, the real tab bar gets the
  floating rounded blur look with accent tint, and adaptive tints both
  from the accent and dark/light mode. Originals are stored and restored
  when turned off; the bar is restyled in place, never moved, so layout
  and hit areas stay put
- Hide interface: right rail, caption, top tabs, button opacity, clean
  mode on two-finger long-press (also hides the floating button)
- Confirm like / follow / share (button taps; double-tap like is not
  intercepted), copy description by long-pressing a caption, open links
  in Safari when the in-app browser's URL is discoverable
- Exact counts: raw counts learned from feed models, labels rewritten
  only when the abbreviated text maps to exactly one raw value
- Appearance in the real feed: rail buttons in accent, tab bar
  background in accent, caption size
- Avatar shape (circle / squircle / hexagon / rounded square), outline,
  accent story ring, save profile picture by long-press (only where
  TikTok already declares photo-add permission)
- My name colour, Tokify badge, and a real gradient name (beta 3:
  accent-to-cyan-to-pink pattern text, regenerated at label size)
- Font family (system / rounded / mono / serif), text size, bold
  captions — TikTok's labels only, never the Tokify menu
- Creator: hashtag sets and caption templates on the keyboard bar of
  caption editors (preset sets, editable after insertion)
- Draft notes (beta 3): a notes list in Creator > My draft notes, kept
  in Tokify and included in export/share codes. TikTok does not expose
  its drafts, so notes live in Tokify, not on the drafts themselves
- Upload reminder (beta 3): a daily local notification at 19:00.
  Permission is requested only when the toggle is turned on; turning it
  off cancels the reminder
- Motion blur (beta 3): a low-alpha blur over the feed while it scrolls
  fast, fading out as it settles; off under Reduce motion
- Follow animation (beta 3): spring scale + accent glow on follow taps,
  without blocking the follow; runs after confirm-follow if that is on
- List stagger (beta 3): table/collection cells fade and slide in on
  first appearance (full-screen feed cells excluded)
- Captions always on (beta 3, defensive): if a caption/subtitle control
  is discoverable and its label says captions are off, Tokify taps it
  once per video. It never taps a control that looks on, and never
  guesses at TikTok's internal caption defaults
- Like animation (cookie / burst / stars), button bounce, haptics off,
  reduce motion, ProMotion 120Hz display-link request, high contrast
  text over video, streamer mode also hides the username
- Presets (beta 4): Clean Feed / Creator / Minimal / Max Fun one-tap
  bundles of existing settings + accent, and Save my preset / My preset
  for your own setup. Applying shows the restart banner when appearance
  keys changed; export/reset make it reversible
- Menu gestures (beta 4): open Tokify with the floating button (default),
  shake, two-finger tap, or long-press the profile tab; choosing a
  gesture hides the floating button. Auto-hide button fades it to the
  edge after 3/5/10 seconds (default Never); tap the faded edge button
  to bring it back
- Watch stats (beta 4): videos watched (distinct videos seen in feed
  models), time in app, likes given, longest session — About > Watch
  stats, resettable, counted on this phone only and never exported
- Bookmarks (beta 4): optional bookmark chip on every video saves the
  video link + author + caption (canonical link built only from real
  model id + author; if not discoverable, author/caption are saved and
  the list says the link is unavailable — never fabricated). Features >
  Bookmarks opens/copies/deletes; included in export/import. Links
  only, no downloading
- Comment tools (beta 4): Highlight comments / Hide comments with word
  lists in Feed; matching comments get an accent background or are
  blanked out, restored when the lists are emptied
- Screenshot mode (beta 4): four-finger tap (toggle in Hide interface)
  or Start screenshot mode hides rail, caption, top tabs, tab bar,
  progress bar, bookmark chip and floating button; two-finger tap exits,
  and it auto-restores after 30 seconds so it can never stay hidden
- Profile grid (beta 4): 3/4/5 columns and Square/Tall thumbnails on
  profile collection views only, scoped so the full-screen feed layout
  is never touched; original size restored on Default. If TikTok sizes
  cells through its delegate, this no-ops instead of fighting it
- Seek amount (beta 4): double-tap side seek at 5/10/15/30 seconds,
  default 10 (the previous behaviour)

**Blocked, honestly** (the row stays, and the menu says why)

- App icon style/shape: iOS only allows alternate icons the app bundle
  already ships, and the shape can never change. Tokify lists whatever
  alternate icons TikTok's bundle declares and switches to them; if it
  declares none, the row opens a note saying so instead of silently
  doing nothing

## Out of scope, on purpose

No ad removal or skipping, no video/music downloading, no watermark
removal, no fake verification or follower counts, no region changing, no
ghost mode, no deleted-message viewing. Tokify is customization only, and
the code is clean-built — no third-party tweak code is copied.
