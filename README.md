# Tokify

Make TikTok yours. Tokify is a clean-built iOS tweak for TikTok: accent
colours, a cleaner feed, creator tools, and a mod menu that falls apart on
request. Version **1.0.0 beta 1**, built by Dieu.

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
   `out/tokify-1.0.0-beta.1.ipa` as the build artifact.

### Locally

Needs Theos in `$THEOS`, an iPhoneOS SDK, `gmake`, `ldid`, `dpkg-deb`, and
`cyan` (pyzule-rw). Put a decrypted TikTok IPA in `ipa/`, then:

```sh
make build     # inject into the IPA -> out/tokify-1.0.0-beta.1.ipa
make package   # plain .deb only, no IPA needed (jailbreak install)
```

## Install

Sign and install the built IPA with Feather, SideStore, or AltStore, the
same way as any sideloaded app. On a jailbroken phone, install the `.deb`
from `make package` instead.

## Beta 1: what is wired, what is stored-only

Honest list. The full menu, settings persistence, accent system, search,
pickers, preview, What's New, and export/import/share codes are built and
work inside the menu. TikTok-internal features are **stored-only** in beta 1:
their toggles save, but the hooks land after the relevant TikTok classes are
inspected on a real device, so nothing is faked as working.

**Wired in beta 1**

- Floating draggable button (long-press hides until next launch), full mod
  menu matching the mockup, search across all rows, picker sheets
- Accent colours + saturation, applied live to the menu and preview
- What's New per-version sheet, replayable from BETA pill and About
- Export settings JSON, TOKIFY- share codes, import from file or code, reset
- Zero gravity card fall with Reset gravity
- App lock (Face ID / passcode via LocalAuthentication)
- Hide in app switcher and streamer-mode privacy cover on resign-active
- Sleep timer, haptic feedback, reduce motion, bigger tap targets,
  font family/size in the menu, clean-mode button hiding

**Stored-only in beta 1** (toggle saves; hook pending on-device inspection)

- Features: auto-scroll, progress bar, confirm like/follow, copy description,
  open links in Safari, default tab, disable pull-to-refresh, exact counts,
  show upload date (exact counts and upload date already show in the
  Appearance preview)
- Appearance in the real feed: colours in accent, backgrounds in accent,
  capsule tabs, new tab bar, adaptive interface, caption size, button opacity
- Playback: speed, loop, hold for 2x, start muted, seek/volume gestures
- Feed: hide LIVE, hide Shop, hide suggested accounts, keyword filter,
  translucent comments, comment text size
- Avatar shape/outline/ring colour/save profile picture in the real feed
  (shape and outline already show in the preview)
- Confirm share, like animation, motion blur, ProMotion 120Hz
- My name colour/gradient/badge in the real feed (already in the preview)
- Creator: hashtag sets, caption templates, draft notes, upload reminder
- App icon style/shape, hide tabs/rail/caption in the real feed
- Button bounce, follow animation, list stagger
- Captions always on, high contrast text

## Out of scope, on purpose

No ad removal or skipping, no video/music downloading, no watermark
removal, no fake verification or follower counts, no region changing, no
ghost mode, no deleted-message viewing. Tokify is customization only, and
the code is clean-built — no third-party tweak code is copied.
