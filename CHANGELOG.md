# Changelog

Every release gets an entry here and in `+changelog`
(`tweak/Sources/TKSettings.m`); the What's New sheet shows it on first load
of that version.

## 1.0.0-beta.26

- **Font in comments** — comment text, names, timestamps and the
  comment input (incl. placeholder) now take the chosen font family
  and comment size. Attributed-string runs are transformed in place,
  colours/links preserved; comment cells re-apply on reuse and when
  the sheet opens. Changing family re-transforms reused labels from
  their original size instead of sticking on the old font.
- **iCloud custom fonts** — picking a not-yet-downloaded iCloud font
  (Dieu's minecraft_font.ttf) starts the download, waits up to ~30s,
  then installs/selects it; every failure toasts the exact reason.
  .ttc fonts register on launch too.

## 1.0.0-beta.25

- **Menu redesign (Dieu approved the mockup: "Build it like this")** —
  compact header with BETA pill inline beside the title, one-line
  subtitle, hero unclipped below search with stats/quick chips,
  smaller 2-column section cards with clean line icons on soft accent
  tiles, iOS-style spring switches, grouped subpage rows, normal
  48pt Done bar.
- **Animations** — entrance stagger, card/chip press scale, switch
  spring, hero stats count-up, accent-dot press pop; page push/pop
  stays navigation-animated. Instant under Tokify or iOS reduced
  motion.
- **Custom font upload fix (Dieu: "I still can't add my custom
  font")** — UTTypeFont alone greyed .ttf/.otf out in Files; picker
  now names ttf/otf/ttc types explicitly plus a data fallback.
  Install reads the security-scoped file to bytes, validates
  descriptors from a temp copy (provider URLs can parse empty),
  falls back to PostScript/filename when family is missing, writes
  atomically, registers, and verifies the font resolves. Every
  failure carries a human reason to the toast and Diagnostics
  (custom fonts list + last upload error). Cancel resets state.

## 1.0.0-beta.24

- **Feed-scroll apply crash (Dieu's beta 22 Diagnostics breadcrumbs:
  launch died at "group feedScroll start" 20:10:23, never done;
  relaunch safe mode worked)** — the feedScroll apply was
  `TKWatchFeedScroll` -> `TKFeedScrollView`: an unbounded recursive
  walk (depth 14, no node budget, descending into every feed cell,
  reading contentSize on every scroll view) running on every apply
  even though the watcher only serves motion blur (default off) and
  auto-scroll finds the feed at advance time. Now: group skips
  entirely when motion blur is off/reduce-motion on, defers until a
  player has been seen, sub-step breadcrumbs during launch
  sequencing, each sub-step guarded; the walk is iterative with a
  2000-node budget, never descends into a scroll view's cells,
  skips hidden/Tokify subtrees, finite-geometry checks, weak cache
  revalidated cheaply. Player audit: periodic time observer
  balanced (removed from its own player, token nilled, add
  guarded, block checks observed == current), video-ended
  notification object type-checked and main-thread, advance
  fallback finite-offset checks. No KVC added on unknown objects.
- **Feed-hook install leaner** — took ~2s main-thread (20:10:20 to
  20:10:22). Own-method check via class_copyMethodList, priority
  bucket (AwemeList/FeedData/FeedList) hooked immediately, long
  tail deferred 3s, cap 16 to 12, timing breadcrumb.

## 1.0.0-beta.23

- **Instant colour (Dieu: "make the color apply faster like the font
  do")** — accent/theme/saturation changes recolour the tab bar and
  progress immediately on selection, even with the menu open
  (appearance objects only, no hierarchy walk under the menu);
  menu-close apply is next-runloop instead of 0.35s; schedule
  debounce 0.35s to 0.05s; viewDidAppear re-apply throttle 1.5s to
  0.4s; accent cached by hex+saturation signature.
- **Colours on inbox/profile + selected tab** — small icon buttons
  and link labels on non-feed screens tint accent-on-light
  (darkened, readable on white), restored on feed/off; badges and
  centre create untouched. Selected tab is contrast-safe accent,
  unselected plain grey (real UITabBar and geometry items) instead
  of all-pale faded accent with no visible selected state.
  Diagnostics counts inbox/profile tinted.
- **Restart pill** — audit: Default tab is the only restart-required
  setting. Pill now exists in every section (it only lived in
  Presets/Appearance, so Default tab in Features showed nothing),
  pending state survives rebuilds, import shows it only if Default
  tab changed, and instant settings (colour/theme/presets/toggles)
  no longer show it. Toasts are dark cards with white text and an
  accent border (Midnight toast was white-on-white on profile).

## 1.0.0-beta.22

- **Launch crash / safe mode (Dieu's beta 21 video: splash ~2s, back
  to App Library, "not even safe mode")** — root cause: everything
  installed synchronously in the constructor (font registration,
  recovery, update check, 19 core swizzles, beta 21's feed scan
  retaining every runtime class with NSStringFromClass twice per
  class and up to 24 setAwemeList: hooks, reference hooks), while
  the safe-mode launch flag was only armed on first
  didBecomeActive. A ctor death repeated every launch and never
  armed safe mode. Beta 22: ctor is minimal (breadcrumb, safe-mode
  check+arm, lifecycle observers); ALL hook installs deferred to
  staged launch after first didBecomeActive (menu-entry hooks,
  core hooks +3s/+6s on update, fonts/feed-scan/reference +2s
  later); previous-launch death installs nothing except menu-entry
  hooks/gestures. Feed scan lean (C-string matching, candidates
  only, cap 16, generic DataController no longer priority);
  setAwemeList: passes non-arrays and safe mode straight through,
  probe exception-guarded. Breadcrumb ring 20 to 40 with a crumb
  per install step.

## 1.0.0-beta.21

- **Detection snapshot (Dieu's beta 19 Diagnostics)** — last apply ran
  during launch sequencing before feed chrome existed, then menu-open
  deferred everything, so rail/caption/top-tabs read 0 with the feed
  on screen. Diagnostics now keeps the last FEED apply as its own
  snapshot with time, plus last-apply screen. Re-apply on first
  playing video and capped settle retries when an apply finds no
  feed chrome. Rail detection no longer requires UIControl (48.1
  rail is element-based); top-row count recorded even when not
  hiding; captions style when a player is seen even if rail/top
  detection misses. walkStyle counted in groups fired.
- **Hide Shop reason** — toggle on, Shop still there, no reason.
  Bottom bar on 48.1 is Home/Friends/+/Inbox/Profile; Shop is a
  top-row entry hidden by the geometry pass. Bottom-tab path relaxed
  (any non-selected tab, titles from tabBarItem/VC/tabBar items) and
  every outcome records a Diagnostics reason with the tab titles.
- **Feed-list probe** — 12 classes hooked, 0 lists seen. Hook cap
  12 to 24 with feed-data-controller-like names first; Diagnostics
  shows lists by class and models seen.
- **Auto-scroll round 3** — crashed twice again after beta 17 guards.
  The 1.5s crash-marker window blamed feedScroll for any death after
  a video ended; marker now covers only the advance (+0.5s, clears
  only if still ours), selector return type verified void, every
  advance breadcrumbs its method, Diagnostics shows advance count
  and last method. Offences reset on update as before.
- **Font perf** — 2079 transforms: settings cached 1s in the setFont
  hook, ancestor walks only when context settings are on, unique
  labels counted.
- **Settings card retry** — injected 0 with no retry (drawer had
  one). Retries at 0.6s/1.6s; Diagnostics shows last Settings
  screen seen.

## 1.0.0-beta.20

- **Comments readable again** — beta 18 darkened any sheet-sized
  Comment* view to near-black and whitened labels found in the same
  walk; on device the matched view could be a foreground dim/overlay
  sibling (dark background drawn over cells: text, avatars and images
  all dimmed) or cells arrived after the walk, leaving black text on
  a black sheet (Dieu's beta 19 screenshot). Comments are never
  darkened now: light translucent sheet (pale accent wash with
  Backgrounds in accent), only a view provably containing the comment
  list is styled, sibling overlays restore, content alpha repairs to
  1 and original text colours restore.
- **Subtle top capsule** — accent-fill pill (0.24-0.38 alpha) over a
  light video was a huge pale-green slab with black labels. Now
  translucent dark pill, accent border only, white labels (selected
  full white, rest softened), both geometry and class paths.
- **Avatar ring scope** — geometry avatar detection matched the
  Profile tab icon (bottom-right, near-square) and ringed it in
  accent. Tab-zone images are never avatars, geometry-only matches
  need rail-avatar size (>=36), previously ringed tab icons restore.
- **Tab bar** — translucent dark over blur instead of solid black.

## 1.0.0-beta.19

- **Font remake** — family + text size now apply across TikTok
  (feed, comments, inbox, profile, settings), not captions only.
  Only typeface/relative size change; text colour/shadow/background
  are never touched by the font hook, so light surfaces cannot go
  ghost (beta 17/18 lesson). Scale capped 0.8-1.45 relative to each
  label, transformed fonts never re-scale, caption size/bold stay
  caption-only, comment size comment-only. Picker previews every
  family in its own typeface with a TikTok-style sample.
- **Bundled fonts** — Inter, Poppins, Work Sans, Roboto Condensed,
  JetBrains Mono, Playfair Display, Caveat (Regular + Bold, latin
  subsets, ~808KB total), SIL Open Font License 1.1, licences in
  `docs/font-licenses/`. Stored base64 in `tweak/Fonts/*.ttf.b64`
  (text-only upload paths); pipeline decodes them into the IPA app
  bundle as `TokifyFonts/`, .deb installs them under
  `/Library/Application Support/Tokify/Fonts` and the tweak decodes
  to Documents on first launch. Registered via
  CTFontManagerRegisterFontsForURL, guarded.
- **Upload your own font** — Font > Upload font opens Files for
  .ttf/.otf (multiple allowed, 10MB cap each), validates by parsing
  font descriptors (corrupt files rejected with a toast), copies to
  Documents/TokifyFontsCustom, registers, selects it, and lists it
  in the font picker with preview across launches. Font > My
  uploaded fonts deletes; deleting the selected family resets to
  System. 112 settings now.
- **Colour remake** — one accent source (theme pack / custom hex,
  saturation-scaled) with named variants (alpha, on-light darkened,
  on-dark brightened) and WCAG-contrast ink for text on accent.
  Accent swatches expanded (11). Diagnostics gains colour-engine
  and font lines (family, size, labels styled).

## 1.0.0-beta.18

- **Tab bar capsule height** — custom-bar container detection took
  the widest ancestor up to 130pt, drawing a ~2x-height capsule
  with empty space below labels (feed + inbox screenshots). Now
  smallest bottom-anchored container, capped at real tab-bar
  height (<=96 incl. safe area), no frame mutation, no clipping
  (clipping cut Profile icon top), and no container restyle when
  a real UITabBar is already styled.
- **Centre create button** — template-tinting turned the
  multicolour + pill into a solid accent blob. Create item is
  excluded from tinting and restored; it stays TikTok's own.
- **Tab labels** — unique items collected and sorted, selected
  state detected (trait / tab controller / bold label): selected
  in accent, unselected grey (faded accent only with
  colours-in-accent). One label per item coloured; duplicate
  ghost labels restore to original.
- **Inbox ghost text** — high-contrast/caption/font styling was
  position-based and leaked into inbox/profile/settings lists
  (white text on white, missing names). Caption candidates now
  style only when the screen proves to be the feed (rail/top
  tabs detected); font family/size hook scoped to caption +
  comment ancestors; stained labels restore (restore was
  previously skipped whenever originals were stored).
- **Comments readable** — translucent/backgrounds-in-accent
  darkened the sheet but left black text on black. Sheet-sized
  containers get a dark scrim and light label/button text
  (originals stored, restored when off).
- **Top capsule** — pill background could land on a sibling
  view and cover Following/For You as a huge empty teal pill.
  Now common ancestor of the actual labels, fitted to the label
  row, labels brought to front with readable ink, no clipping;
  guard failure draws no capsule and restores.

## 1.0.0-beta.17

- **Auto-scroll crash fixed** — beta 16 video evidence: feedScroll
  group quarantined, then `features.autoScroll` auto-disabled after
  two crashes (recovery worked as designed; auto-scroll was the
  culprit). Advance now: main thread, app active, menu closed, real
  video item with finite duration (photo/carousel/live never
  advance), one advance per item with 2.5s cooldown, feed VC alive
  and on screen, `scrollToNextVideo` signature verified (exact
  no-argument), paging fallback only when not dragging/decelerating,
  marker + breadcrumb around the advance. Group offences reset on
  version update so a fixed feature can be turned back on cleanly.
- **Toast redesign** — compact rounded card above the tab bar,
  accent background with readable ink, full text wrapped (old
  single-line banner clipped long recovery messages at both edges).
  All toasts use it; one at a time; long messages stay up longer.
- **Hide top tabs / Shop / LIVE by position** — TikTok 48.1.0 top
  bar (LIVE | city | Following | Shop | For You) is detected as a
  row by baseline + Following/For You presence, city tab included
  whatever its name; Shop/LIVE top entries obey Hide Shop / Hide
  LIVE when Hide top tabs is off. Restore on toggle-off unchanged.

## 1.0.0-beta.16

- **Launch crash + everything turning off, fixed** — Dieu: "Crashes
  after putting something on re opening the app and then it crashes
  and then everything turn off". Causes found: (1) settings writes
  were never synchronized, so a toggle flipped right before a
  crash/swipe could read back old; every toggle/picker/accent write
  now persists immediately (batches sync at end, before apply), and
  the most recently changed setting is remembered. (2) One crash
  flipped up to six toggles off (broad apply groups) AND whole-app
  safe mode paused everything else, and update pause could stack
  too — successive group crashes turned off six more each time.
  Now first offence quarantines only the crashing group for one
  launch with toggles left ON; safe mode and update pause never
  stack on a recovered group; a second launch crash in the same
  group disables just the most recently changed toggle in it, and
  the toast names exactly what was paused/turned off.
- **Launch sequencing** — stages/groups run one at a time with real
  pauses between (launch, menu-open, menu-close and watchdog paths),
  each group marker-written before and cleared after, breadcrumbs
  record group start/done/quarantined during launch. Apply never
  walks under a login/onboarding sheet (retries after).
- **Recovery retry** — About > Diagnostics shows quarantined group,
  recovery message and last changed setting, with a one-tap
  "Turn paused group back on" button that re-enables, lifts the
  quarantine, clears offences and re-applies.

## 1.0.0-beta.15

- **Crash overhaul, lean rebuild** — Dieu: "The app keep crashing
  fix that and all crash and other that may crash". Suspect
  machinery rebuilt rather than patched: `setContentOffset:` no
  longer schedules a dispatch block per scroll frame (one pending
  settle check, dragging/decelerating re-checked); cell
  `didMoveToWindow` no longer triggers full applies (scroll-settle
  + viewDidAppear + menu-close cover it); one shared 3500-node
  walk budget per apply (nested walks used to reset it to 6000,
  effectively unbounded), hidden subtrees skipped, per-node
  exception guard; settings reads cached (every read used to scan
  all 110 rows, in hot hooks); label font hook early-outs when no
  font feature is on; motion blur throttled; re-apply throttled to
  2.5s with one trailing apply and never while dragging,
  backgrounding or menu-open; injection detection throttled per
  view controller with a single 1500-node drawer label pass (was
  six 6000-node searches per appearing VC).
- **Dangling targets** — creator-bar and gesture targets were
  replaced statics: previous instances deallocated while buttons /
  recognizers still pointed at them. One shared target each.
- **Memory caps** — learning dictionaries capped, model learning
  only when a consuming feature is on, feed filter early-outs,
  watch-stats seen-set in memory with batched persistence (was
  copy/scan/rewrite of up to 5000 IDs per new model).
- **Menu/import hardening** — search rebuild debounced, rebuild
  reentrancy guard, import file/share-code size caps, malformed
  import shapes rejected (non-dict values, arbitrary custom
  preset, oversized bookmarks/fields), text editor cap.
- **Crash breadcrumbs** — persisted ring of the last 20 events
  (launch, stage, menu open/close, settings change, apply,
  background, safe mode, auto-disable, guarded failures) in
  Documents, shown in About > Diagnostics with last apply time
  and stage. Written only on significant events, never per frame.

## 1.0.0-beta.14

- **Hide tabs stays hidden** — Dieu: "The hide tab don't work".
  Root cause: `TKSetHiddenByTokify` stored the original alpha once
  and then skipped re-hiding, so when TikTok's layout reset alpha
  to 1 on scroll/reuse the tabs came back and never hid again. Now
  alpha 0 is re-asserted on every apply while the toggle is on,
  restore only on toggle-off. Geometry detection widened (top
  190pt, Explore included) and hides the whole tab-control
  container, not just the Following / For You label. Diagnostics
  gains a "Hidden last apply" line with toggle state.
- **Settings stop turning themselves off** — Dieu: "it keep on
  crushing so everything just turning off". The apply-crash marker
  is now cleared on resign-active, background and will-terminate,
  so a normal kill is never read as a crash; each group clears its
  own marker when it finishes; the broad hierarchyWalk group split
  into hideChrome / walkStyle; a group can be auto-disabled at
  most once per version, so re-enabling deliberately stands.
  Diagnostics records the last auto-disable group + time. Crash
  hunt: applies can no longer stack (reentrancy guard), scroll
  re-apply throttled 0.8s -> 1.6s, geometry pass skips views not
  in the app window.
- **Restart now, smaller and real** — compact one-row pill instead
  of the full-width banner. Tap -> confirm -> settings saved,
  crash markers cleared (deliberate exit is not a crash, no safe
  mode/auto-disable next launch) -> `exit(0)`. iOS has no public
  self-relaunch; reopening TikTok applies. The old fake splash is
  gone.

## 1.0.0-beta.13

- **Appearance changes TikTok, not only the menu** — Dieu: "When I
  add appearance it only change the app". Root cause: accent was set
  as `tintColor` on buttons, but TikTok's icons are original-rendering
  images and its labels carry explicit colours, and the tab bar only
  restyled under new-tab-bar/adaptive/backgrounds. Now theme pack /
  accent / saturation tint TikTok itself on menu close: tab bar
  (selected + faded unselected, real `UITabBar` appearance and the
  custom geometry bar), Following / For You text + capsule, right
  rail icons (template rendering) + count labels, Follow buttons,
  story rings/avatar outline, caption background, progress bar,
  Tokify's Settings card / side drawer badge. Saturation scales the
  accent TikTok sees.
- **Restore** — every recoloured view stores its original
  tint/text/image/font/background/alpha once; colours-in-accent off,
  opacity 100%, caption Default, high contrast off, new tab bar off
  and capsule off restore TikTok's original look.
- **Caption/avatar/profile** — caption size/bold/font/high-contrast
  apply to geometry-detected caption labels (not only class-matched
  bars); avatar detection adds label + geometry; profile grid adds a
  thumbnail-grid fallback when a non-default choice is set.
- **Honesty** — Appearance no longer shows the restart banner (it
  applies on menu close); Adaptive description corrected (blurred
  accent tint, not video-sampled colour).
- **Diagnostics** — Appearance in TikTok counts per last apply.
- Static-checked only until Dieu's device test.

## 1.0.0-beta.12

- **Floating button removed** — Dieu sent the pink button and said
  "Remove this". The button window, drag, long-press hide and
  auto-hide are deleted, along with the Features > Auto-hide button
  row (110 settings now; its stored key is harmless if present).
  Button opacity stays: that row fades the right rail, not this.
- **Menu access without it** — Tokify card at the top of TikTok
  Settings, Tokify row in the profile side drawer, and the open
  gesture (Features > Open Tokify with, now Shake by default;
  a stored "Floating button" choice migrates to Shake). Gestures
  install at stage 1, so they work in safe mode and during the
  first-launch-of-update pause; Settings/drawer injection was
  already ungated. Toasts name the Settings/drawer route.
- **Diagnostics** — Settings card / side drawer injection counts
  and current opener.
- Static-checked only until Dieu's device test.

## 1.0.0-beta.11

- **Tweaks work in TikTok, not just the menu** — Dieu: "the tweaks
  don't work they only work in the menu". Root causes: hierarchy
  apply was one-shot (new feed cells after scrolling were unstyled),
  detection relied on guessed TikTok class-name fragments, and tab
  features assumed a `UITabBarController` TikTok may not use. Beta 11
  adds label+geometry detection (right rail Like/Comment/Share, top
  Following/For You, bottom-left caption labels, bottom tab row
  incl. custom tab bar with Hide Shop + restyle), re-apply on cell
  appearance and feed scroll settle, runtime discovery of feed
  `setAwemeList:` classes and AVPlayer subclasses, and wider
  comment/suggested fragments.
- **Apply can no longer sit blocked** — menu close always applies and
  finishes staging; a 15s watchdog completes stages; screenshot mode
  started from the menu and menu-present failures no longer leave
  apply deferred forever; `tkCloseMenu` declared in `TKMenu.h`.
- **Accent colour back** — presets no longer overwrite accent/
  saturation (Minimal set white, washing beta 10 monochrome);
  one-time repair restores the theme accent if white was stored and
  Mono is not selected; invalid hex falls back to Mint, not black.
- **Menu header** — BETA pill clear of the close chevron, version
  stat fits ("b11"), quick chips in a 2x2 grid, search placeholder
  readable.
- **Diagnostics** — "Apply blocked by", accent/theme, last-apply
  detection counts (rail/caption/top tabs/tab items/Shop hidden),
  and per-hook installed/skipped list.
- Static-checked only until Dieu's device test.

## 1.0.0-beta.10

- **Settings, redone** — every menu surface rebuilt at Dieu's request
  ("make the setting better and good and re do all of them"), UI/UX
  only: all 111 rows, keys, defaults and features kept, saved settings
  survive. Flat cards, no glow/gradient anywhere.
- **Home** — sticky header (logo, version, BETA pill) and sticky search
  across all 111 settings (keyboard/caret survive typing, clear button,
  empty state with clear action); hero with real status (safe mode /
  update pause / stage), stats (features on, changed, sections,
  version) and quick chips to Presets, Appearance, Diagnostics and
  What's New; section cards show "x of y on" footers; sticky Done bar
  closes the menu.
- **Sections** — compact left-aligned header (badge, title, subtitle,
  on-count), grouped rows with hairline separators, fixed-size
  chevrons/seals, values that truncate instead of crowding at large
  Dynamic Type (menu fonts now follow Dynamic Type, capped), sticky
  Done bar back to sections, apply-on-close note.
- **Row text audit** — all 111 descriptions and 17 section subtitles
  rewritten plain and accurate in `TKData.m` and `docs/mockup.html`
  together, including honest limits (Default tab from next launch,
  exact counts/upload date/captions where TikTok exposes them, app
  icon iOS limits). Stale "beta 5" About text fixed.
- **Sheets** — picker (selected tint, Default label), theme/accent,
  keyword/draft/comment/blocklist editors (placeholder is a hint,
  never saved), bookmarks, diagnostics, watch stats, What's New,
  export/import/share/reset all on the flat theme-aware language;
  destructive actions confirm (reset, reset stats, clear bookmarks,
  clear speed memory). Toast wraps and sits above the Done bar.
- **Mockup** — `docs/mockup.html` redone to match (sticky chrome, hero,
  cards, sheets, theme packs actually apply, beta 2-4 What's New
  entries restored).
- Beta 9 reliability is unchanged: staged launch, safe mode,
  per-group crash isolation, debounced menu-close apply.

Static-checked only until Dieu's device test.

## 1.0.0-beta.9

- **Crash isolation** — Dieu reported the app crashing when putting
  tweaks on, and about half the tweaks not firing. Apply is now split
  into named groups (tab bar, hierarchy walk, progress, overlay,
  gestures, reminder, feed scroll); before a group runs its name is
  written to a marker file and cleared when the whole apply survives.
  If the app dies mid-apply, the next launch turns only that group's
  toggles off and toasts which ones — no crash loop, no whole-app
  safe mode for a single bad tweak.
- **Apply no longer fights the menu** — settings changes are batched
  (presets/imports/theme packs post one notification, not one per
  key), debounced 0.35s, main-queue only, and hierarchy-affecting
  apply is deferred until the menu closes. Cheap updates (player
  rate, progress bar) still happen live.
- **Feature firing audit** — all 111 row keys script-checked both
  directions against TKData/TKFeatures/TKMenu/Tweak: no mismatches;
  the only stored-only rows remain App icon style/shape (iOS limit,
  noted in the menu). Detection fragments widened for rail, caption
  bar, top tabs, comments, avatars, suggested cards and LIVE, with
  per-group fired/skipped counters.
- **Diagnostics, deeper** — last applied group, menu-open deferral
  state, auto-disabled tweaks, and per-group fired/skipped counts.
- Hot-path hooks (label text/font, feed list) now bypass in safe
  mode and off the main thread; the captions-always tap fires on the
  next runloop, never mid-walk.

Static-checked only until Dieu's device test.

## 1.0.0-beta.8

- **Tokify in the side drawer** — the profile hamburger menu (Balance,
  Activity center, Settings and privacy) gets a Tokify row under
  "Settings and privacy" that opens the mod menu, detected by its row
  labels and injected into the drawer scroll content. The Settings
  header card and floating button stay. One toggle controls both:
  Features > Tokify in TikTok menus (default on).
- **Diagnostics in About** — stage reached, safe mode, update pause,
  hooks installed/skipped, feed/player seen, tab bar and Shop tab
  state, with a copy button, so firing state is screenshot-able
  without console access.
- **Menu layout fixes** (from Dieu's beta 7 screenshots) — row
  chevrons/accessories are fixed-size with required hugging so stack
  views can never stretch them; Done and other accent pills use
  configuration-based fills with contrast-computed text in every theme
  pack and for custom accents; row values are right-aligned single
  line and descriptions truncate instead of crowding.

Static-checked only until Dieu's device test.

## 1.0.0-beta.7

- **Tokify card in TikTok Settings (redone)** — a proper card at the top
  of TikTok's Settings page (original header preserved below it), with
  broader settings detection and the bottom pill as fallback only.
  Toggle: Features > Tokify in TikTok settings (default on).
- **Crash fix (redone)** — staged launch (button, tab bar, hierarchy,
  gestures/overlay), first launch after an update pauses features until
  the menu is opened or 30s stable, stricter hide-Shop/tab-restyle
  shape checks, hook type-encoding checks with installed/skipped logs,
  label/scroll reentrancy guards, overlay timer invalidated on resign.

Static-checked only until Dieu's device test; if it still crashes, the
stage timing and toasts identify the stage.

## 1.0.0-beta.6

- **Tokify in TikTok settings** — a Tokify pill inside TikTok's own
  Settings page opens the mod menu, in addition to the floating
  button. Toggle: Features > Tokify in TikTok settings (default on).
- **Launch crash fixes (rounds 1-2)** — hierarchy work waits out the
  splash, tab surgery skips login sheets/transitions and runs on the
  next runloop with re-checks, hierarchy walks are capped and
  snapshot-safe, and a crash-loop safe mode pauses features for one
  launch (button + menu only, with a toast) if the previous launch
  died inside the launch window.

Beta 6 is the first build Dieu runs after the beta 5 launch crashes;
static-checked only until his device test.

## 1.0.0-beta.5

- **Theme packs** — Mint (the original look), Larpz Pink, Midnight,
  Sunset and Mono change menu colours, accent and saturation together;
  a custom #RRGGBB accent with recents overrides the pack accent until
  the pack is reapplied.
- **Feed filters** — hide videos under/over a length by model duration,
  hide already watched (start-of-day snapshot, so today's feed never
  eats itself), and a local creator blocklist.
- **Video info panel** — three-finger tap shows author, caption, upload
  date, duration, exact counts, resolution and fps from real model /
  player data; unavailable fields say so.
- **Progress, overlay, speed memory** — progress bar style/position/
  colour, a draggable clock and battery pill, caption backgrounds, and
  playback speed remembered per creator.

Beta 5 adds the eight round-two features Dieu picked, with the same
defensive rules and defaults that preserve beta 4 behaviour (17
sections, 109 rows, mockup/TKData updated together). Static-checked
only; first compile and device test is the Codemagic build.

## 1.0.0-beta.4

- **Presets** — Clean Feed, Creator, Minimal and Max Fun in one tap, plus
  Save my preset / My preset for your own setup.
- **Open it your way** — shake, two-finger tap or long-press the profile
  tab instead of the floating button, which can now auto-hide to the edge.
- **Bookmarks and watch stats** — a bookmark chip saves video links
  (links only, never downloads); watch stats count videos, time, likes
  and longest session on this phone only.
- **Screenshot mode** — four-finger tap (or Hide interface > Start
  screenshot mode) hides everything for a clean shot; two-finger tap or
  30 seconds brings it back. Comment highlight/hide words, profile grid
  columns/thumbnail shape and a seek amount picker join too.

Beta 4 adds the eight features Dieu picked from suggestions, with the
same defensive rules: guarded swizzles and hierarchy scans that silently
no-op when a class or label is absent, defaults that do not change
existing behaviour, and the mockup/TKData updated together (17 sections).
Static-checked only; first compile and device test is the Codemagic build.

## 1.0.0-beta.3

- **Every toggle works now** — upload dates by the username, your own
  keyword filter with a word-list editor, capsule feed tabs, the floating
  tab bar and the adaptive interface.
- **Motion, with feeling** — motion blur while scrolling fast, follow
  animation, and lists that cascade in.
- **Creator, finished** — draft notes kept in Tokify and a daily upload
  reminder at 7pm.
- **Captions and gradient names** — captions turn themselves on when the
  control says they are off, and gradient name is a real gradient.

Beta 3 wires everything beta 2 left stored-only, with the same defensive
rules: guarded swizzles and hierarchy scans that silently no-op when a
class or label is absent. Two honest limits remain, both iOS/TikTok
walls, named in the README: app icon style/shape (iOS only allows
alternate icons the bundle ships, shape never changes) and draft notes
living in Tokify rather than on TikTok's drafts. Static-checked only;
first compile and device test is the Codemagic build.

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
