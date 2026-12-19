# Tokify

Make TikTok yours. Tokify is a clean-built iOS tweak for TikTok: accent
colours, a cleaner feed, creator tools, and a mod menu that falls apart on
request. Version **1.0.0 beta 20**, built by Dieu.

Beta 17 fixes the auto-scroll crash (on-screen/signature/photo
guards, one advance per video, offences reset on update), makes
toasts a readable compact card, and hides the top tab row by
position. Beta 16 fixes "put something on, reopen, crash, everything turns
off": toggles persist to disk immediately, launch groups apply one
at a time with pauses, a crashing group is quarantined for one
launch with its toggles left on (safe mode/update pause no longer
stack on top), a repeat crash disables only the most recently
changed toggle in that group, and Diagnostics gains a one-tap
retry. Beta 15 is a crash overhaul: the scroll/cell/apply machinery was
rebuilt lean (one pending scroll-settle check instead of a block per
frame, no full applies from cell appearance, one shared walk budget
per apply, cached settings reads), dangling gesture/creator targets
fixed, learning/stats memory capped, and About > Diagnostics gains
crash breadcrumbs (last 20 events) plus last apply time. Beta 13 makes Appearance change TikTok itself, not only the menu:
theme pack / accent / saturation tint the tab bar, Following / For
You, right rail, Follow buttons, captions and progress bar on menu
close, with originals restored when switched off/default. Diagnostics
counts the tinting per apply. Beta 11 makes the tweaks land in TikTok itself: rail/caption/top
tabs/tab bar are detected by label + position (not just guessed class
names, and TikTok's custom tab bar is handled), apply re-runs as you
scroll and when new cells load, a 15s watchdog guarantees staging
finishes, and Diagnostics reports what is blocking apply plus
detection counts. Presets no longer overwrite your accent (Minimal
washing it to white made beta 10 monochrome; beta 11 repairs that
once unless Mono is selected).

The menu matches the mockup in `docs/mockup.html`, redone in beta 10:
flat cards (no glow or gradients), sticky header with search across all
112 settings, a Done bar that is always visible, hero with real status
(features on, changed, version, launch stage) and quick links to Presets,
Appearance, Diagnostics and What's New, 2-column section cards with
on-counts, grouped rows with hairlines, seal toggles, picker sheets, a
live Appearance preview, and zero gravity in Fun. Every row description
was rewritten plain and honest (next-launch and detection limits are
stated on the row). Icons only, no emoji in the UI. Saved settings,
keys and defaults are unchanged from beta 9.

There is no floating button (removed in beta 12 at Dieu's request).
Open the menu from inside TikTok's own menus: a Tokify card at the top
of the Settings page and a Tokify row in the profile side drawer
(under "Settings and privacy") open it (toggle: Features > Tokify in
TikTok menus), or use the open gesture (Features > Open Tokify with,
shake by default; two-finger tap / long-press profile tab optional).
Launch is staged for safety (beta 7): menu entries + gestures first,
then tab bar, hierarchy features, then overlay/reminder. On the first
launch after an update, features wait until you open the menu once (or
30 seconds of stable runtime), so the app always opens; a toast says
where the menu is. If a launch ever crashes, the next one runs in
safe mode (Settings/drawer entries + open gesture only) instead of
crash-looping.

## What's New rule

Every new version shows a What's New sheet on first load of that version,
with that update's highlights. Start dismisses it and it never reshows for
the same version. Replay it anytime from the BETA pill or About > What's new
/ Replay setup. Each release adds its entry to the changelog in
`tweak/Sources/TKSettings.m` and to `CHANGELOG.md` — see `AGENTS.md`.

## Build

### CircleCI (like Flytify)

Every push runs the Linux `checks` job. To build an IPA, trigger a
pipeline with your decrypted TikTok IPA link, the same way Flytify does:

1. CircleCI > Tokify > **Trigger Pipeline** > branch **main**.
2. Add parameter **`ipa_url`** (string): a direct link to a decrypted
   TikTok IPA you supply. It is never printed in the log. (Optional:
   **`bundle_id`**, baked in as the app's bundle id — leave it out to
   keep TikTok's.)
3. The `ipa` workflow runs checks, then `build-ipa` on a Mac
   (`m4pro.medium`, Xcode 27.3 — Mac jobs use CircleCI credits): Theos,
   tools, fetch + validate the IPA, `gmake release`, inject.
4. Download **`tokify-1.0.0-beta.20.ipa`** from the `build-ipa` job's
   **Artifacts** tab (under `tokify-ipa/`). Rename `.zip` to `.ipa` if
   your browser did that.

No GitHub release is published (Tokify has no release script yet), and
no `GITHUB_TOKEN` is needed for this build.

### Codemagic

1. In Codemagic, create an environment variable group named **`tokify`**.
2. In that group, add **`IPA_URL`**: a direct link to a decrypted TikTok IPA
   you supply. It stays masked in CI and is never printed. (Optional:
   `BUNDLE_ID`, baked in as the app's bundle id — leave unset to keep
   TikTok's.)
3. Run the **Tokify IPA** workflow. It installs Theos and pyzule-rw, fetches
   and validates the IPA, builds the tweak, injects it, and produces
   `out/tokify-1.0.0-beta.20.ipa` as the build artifact.

### Locally

Needs Theos in `$THEOS`, an iPhoneOS SDK, `gmake`, `ldid`, `dpkg-deb`, and
`cyan` (pyzule-rw). Put a decrypted TikTok IPA in `ipa/`, then:

```sh
make build     # inject into the IPA -> out/tokify-1.0.0-beta.20.ipa
make package   # plain .deb only, no IPA needed (jailbreak install)
```

## Install

Sign and install the built IPA with Feather, SideStore, or AltStore, the
same way as any sideloaded app. On a jailbroken phone, install the `.deb`
from `make package` instead.

## Beta 9: reliability

Apply is batched, debounced, deferred while the menu is open, and
split into named groups with a crash marker: if a group crashes the
app, the next launch auto-disables only that group's toggles and
toasts which ones (About > Diagnostics lists them, plus per-group
fired/skipped counts). All 111 settings keys were script-audited
against the feature layer — no mismatches; App icon style/shape
remain the only stored-only rows (iOS alternate-icon limit).

## Beta 5: what is wired, what is blocked

Honest list. Beta 2 wired the TikTok-internal features through defensive
runtime discovery (`tweak/Sources/TKFeatures.m`): guarded swizzles and
hierarchy scans that silently no-op when a class, label, or view is
absent, so a TikTok update can disable a feature but never crash the app.
Beta 3 wires everything beta 2 left stored-only. Beta 4 adds presets,
menu gestures, watch stats, bookmarks, comment tools, screenshot mode,
profile grid and seek amount. Beta 5 adds theme packs, custom accent,
feed filters, the video info panel, progress bar styles, a clock and
battery overlay, caption backgrounds and speed memory. Nothing below was compile- or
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
  mode on two-finger long-press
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
- Font family across TikTok (feed, comments, inbox, profile,
  settings): system / rounded / mono / serif plus bundled Inter,
  Poppins, Work Sans, Roboto Condensed, JetBrains Mono, Playfair
  Display and Caveat (Regular + Bold, latin subsets, SIL Open Font
  License 1.1 — files in `tweak/Fonts/`, licences in
  `docs/font-licenses/`). IPA builds copy them into the app bundle
  as `TokifyFonts/`; .deb builds install them under
  `/Library/Application Support/Tokify/Fonts`. Only the typeface and
  relative size change — text colour is never touched, so light
  surfaces stay readable. Picker previews each family in itself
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
- Menu gestures (beta 4, button removed beta 12): open Tokify with
  shake (default), two-finger tap, or long-press the profile tab, plus
  the Settings card and side-drawer row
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
  progress bar and bookmark chip; two-finger tap exits,
  and it auto-restores after 30 seconds so it can never stay hidden
- Profile grid (beta 4): 3/4/5 columns and Square/Tall thumbnails on
  profile collection views only, scoped so the full-screen feed layout
  is never touched; original size restored on Default. If TikTok sizes
  cells through its delegate, this no-ops instead of fighting it
- Seek amount (beta 4): double-tap side seek at 5/10/15/30 seconds,
  default 10 (the previous behaviour)
- Theme packs (beta 5): Mint (the original look, default), Larpz Pink,
  Midnight, Sunset, Mono — menu colours, accent and saturation change
  together, feed accent included. A custom accent overrides the pack
  accent until the pack is reapplied; changing pack shows the restart
  banner like presets do
- Custom accent (beta 5): Appearance > Custom accent takes any #RRGGBB
  hex with a live swatch and inline validation (invalid hex is rejected,
  never applied), plus the last 8 colours as recents
  (`tokify.accentRecents`, in export/import)
- Feed filters (beta 5): hide videos under 5/10/15/30 seconds or over
  1/3/5/10 minutes by model duration (a video with no discoverable
  duration is never dropped), a creator blocklist editor
  (`tokify.blockedCreators`, in export/import), and hide already
  watched — which uses a start-of-day snapshot of seen video IDs, so
  videos seen before today are filtered but today's feed never eats
  itself. All default off/empty
- Video info panel (beta 5): Features > Video info panel (default off),
  three-finger tap shows author, caption, upload date, duration, exact
  counts, resolution and fps. Values come only from real feed-model /
  player-track data; anything unavailable says "Unavailable"
- Progress bar styles (beta 5): Thin (default) / Thick / Glow, Bottom
  (default) / Top position, Accent (default) / White colour. Scrubbing
  works in every style
- Clock + battery overlay (beta 5): Fun > Show clock / Show battery
  (default off) — a small draggable accent pill, position persisted,
  updates every 20 seconds, battery monitoring enabled only while the
  battery part shows, hidden in screenshot mode
- Caption background (beta 5): Default / None / Blur / Solid behind
  caption text in the bottom bar, originals restored on Default.
  Caption text size is the existing Appearance > Caption size picker,
  already separate from Feed > Comment text size
- Speed memory (beta 5): Playback toggle (default off) remembers the
  speed you pick while a creator's video is on screen and reapplies it
  on their videos; the global Playback speed row stays the fallback.
  Capped at 200 creators, local-only, Clear speed memory forgets all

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
