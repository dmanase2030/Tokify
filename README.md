# Tokify

Make TikTok yours. Tokify is a clean-built iOS tweak for TikTok: accent
colours, a cleaner feed, creator tools, and a mod menu that falls apart on
request. Version **1.0.0 beta 2**, built by Dieu.

The menu matches the approved mockup in `docs/mockup.html` — dark green-black,
mint accent, scalloped icon badges, 2-column section cards, seal toggles,
Done pill, 16 sections, search across every setting, picker sheets, a live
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
   `out/tokify-1.0.0-beta.2.ipa` as the build artifact.

### Locally

Needs Theos in `$THEOS`, an iPhoneOS SDK, `gmake`, `ldid`, `dpkg-deb`, and
`cyan` (pyzule-rw). Put a decrypted TikTok IPA in `ipa/`, then:

```sh
make build     # inject into the IPA -> out/tokify-1.0.0-beta.2.ipa
make package   # plain .deb only, no IPA needed (jailbreak install)
```

## Install

Sign and install the built IPA with Feather, SideStore, or AltStore, the
same way as any sideloaded app. On a jailbroken phone, install the `.deb`
from `make package` instead.

## Beta 2: what is wired, what is stored-only

Honest list. Beta 2 wires the TikTok-internal features through defensive
runtime discovery (`tweak/Sources/TKFeatures.m`): guarded swizzles and
hierarchy scans that silently no-op when a class, label, or view is
absent, so a TikTok update can disable a feature but never crash the app.
Nothing below was compile- or device-verified before this release — the
first real test is the Codemagic build on Dieu's phone, and anything that
does not fire there gets fixed from what the device shows.

**Wired in beta 2** (on top of everything from beta 1: menu, What's New,
export/import, app lock, privacy cover, sleep timer)

- Playback: speed (0.5x-2x, kept across videos), loop, hold for 2x,
  start muted, double-tap side seek (+/-10s, TikTok's like still fires),
  right-edge volume slide
- Auto-scroll to the next video when one ends; accent progress bar with
  scrubbing on every video
- Feed: hide Shop tab (removed and restored cleanly), hide LIVE (model
  filter + top-bar entry), hide suggested-account cards, translucent
  comments, comment text size, default tab (Following / For You /
  Profile), disable pull-to-refresh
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
- My name colour and Tokify badge on the username in the feed
  (gradient renders as the accent colour for now)
- Font family (system / rounded / mono / serif), text size, bold
  captions — TikTok's labels only, never the Tokify menu
- Creator: hashtag sets and caption templates on the keyboard bar of
  caption editors (preset sets, editable after insertion)
- Like animation (cookie / burst / stars), button bounce, haptics off,
  reduce motion, ProMotion 120Hz display-link request, high contrast
  text over video, streamer mode also hides the username

**Still stored-only in beta 2** (toggle saves; reason named)

- Show upload date: the date is in the model, but mapping it to the
  on-screen username reliably needs on-device inspection
- Keyword filter: no word-list editor in the menu yet, so there is
  nothing to filter with
- Capsule feed tabs, new tab bar, adaptive interface: layout work that
  needs the real tab bar in hand
- Motion blur, follow animation, list stagger: need TikTok's own
  animation hooks
- Draft notes, upload reminder: no safe access to TikTok's drafts yet
- App icon style/shape: iOS only allows alternate icons the app bundle
  already ships, and the shape cannot change
- Captions always on: TikTok's caption toggle is internal; guessing at
  it could turn captions off instead

## Out of scope, on purpose

No ad removal or skipping, no video/music downloading, no watermark
removal, no fake verification or follower counts, no region changing, no
ghost mode, no deleted-message viewing. Tokify is customization only, and
the code is clean-built — no third-party tweak code is copied.
