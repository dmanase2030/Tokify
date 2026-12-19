#import "TKSettings.h"
#import "TKData.h"
#import <math.h>
#import <CoreText/CoreText.h>

NSString *const TKVersion = @"1.0.0-beta.26";

@interface TKSettings ()
+ (NSDictionary *)themePacks;
+ (NSString *)normalizedHex:(NSString *)hex;
@end

@implementation TKSettings {
  NSInteger _batchDepth;
  BOOL _batchDirty;
  // Beta 15: hot hooks read settings per label/scroll frame. Cache
  // resolved values; every write through TKSettings invalidates.
  NSMutableDictionary<NSString *, id> *_valueCache;
  NSMutableSet<NSString *> *_seenCache;
  NSInteger _seenPending;
  NSString *_accentCache;
  double _saturationCache;
  BOOL _saturationCached;
}
- (void)postSettingsChanged {
  if (_batchDepth > 0) { _batchDirty = YES; return; }
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
}
- (void)beginBatch { _batchDepth++; }
- (void)persistDefaults {
  // Beta 16: a toggle must survive a crash/swipe immediately after it
  // is flipped. NSUserDefaults writes are only buffered until
  // synchronize; without it, "put something on, reopen, crash" could
  // lose the write and read back the old value. Inside a batch the
  // sync is deferred to endBatch (still before apply runs).
  if (_batchDepth == 0) [self.defaults synchronize];
}
- (void)endBatch {
  if (_batchDepth > 0) _batchDepth--;
  if (_batchDepth == 0) [self.defaults synchronize];
  if (_batchDepth == 0 && _batchDirty) {
    _batchDirty = NO;
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"tokify.settingsChanged" object:nil];
  }
}

+ (instancetype)shared {
  static TKSettings *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ shared = [TKSettings new]; });
  return shared;
}

+ (NSDictionary<NSString *, NSArray<NSDictionary *> *> *)changelog {
  // Every release adds its entry here. The sheet shows the entry whose key
  // matches TKVersion, once, on first load of that version.
  return @{
    @"1.0.0-beta.26": @[
      @{@"icon": @"text.bubble", @"title": @"Font in comments too",
        @"description": @"Your font now applies to comment text, names, timestamps and the comment box — not just captions and menus. Colours stay TikTok's."},
      @{@"icon": @"icloud.and.arrow.down", @"title": @"iCloud fonts install",
        @"description": @"Picking a font that only lives in iCloud (cloud icon in Files) used to fail silently. Tokify downloads it, waits, then installs and selects it — or tells you exactly why not."},
    ],
    @"1.0.0-beta.25": @[
      @{@"icon": @"rectangle.3.group", @"title": @"Menu, remade",
        @"description": @"The approved mockup, built in: compact header with the BETA pill inline, hero clear of search, smaller section cards with clean icons, iOS-style switches and a normal Done bar."},
      @{@"icon": @"sparkles", @"title": @"Animations everywhere",
        @"description": @"Cards stagger in and scale when pressed, switches spring, stats count up, chips and accent dots pop. Turn on Reduce motion (Tokify or iOS) and everything is instant."},
      @{@"icon": @"textformat", @"title": @"Upload your font, fixed",
        @"description": @"Font files were greyed out in Files and failures were silent. Every font type is selectable now, the file is validated from its bytes, and if anything fails the toast and Diagnostics name the reason."},
    ],
    @"1.0.0-beta.24": @[
      @{@"icon": @"shield", @"title": @"Feed-scroll crash fixed",
        @"description": @"Your Diagnostics named it: launch died inside the feed-scroll apply. That group only watches scrolling for motion blur, so it no longer walks TikTok's view tree when motion blur is off, and the walk itself is capped and cached. Auto-scroll is untouched."},
      @{@"icon": @"bolt", @"title": @"Faster launch",
        @"description": @"Feed hooks installed in about two seconds on the main thread. Priority classes hook first, the rest wait until after launch, and Diagnostics shows the timing."},
      @{@"icon": @"stethoscope", @"title": @"Finer breadcrumbs",
        @"description": @"Diagnostics now records each feed-scroll sub-step during launch, so one screenshot names exactly where a launch died."},
    ],
    @"1.0.0-beta.23": @[
      @{@"icon": @"paintpalette", @"title": @"Colour applies instantly",
        @"description": @"Accent, theme pack and saturation recolour TikTok the moment you pick them, like the font does. No more waiting for the menu to close."},
      @{@"icon": @"inbox", @"title": @"Colours on inbox and profile",
        @"description": @"Accent now tints inbox and profile icons and links too, and the selected tab is clearly accent while the rest stay grey — no more all-pale tab bar."},
      @{@"icon": @"arrow.clockwise", @"title": @"Restart pill when it matters",
        @"description": @"The restart pill only appears for Default tab, the one setting that needs it, and it now shows in every section. Toasts are dark cards that read on any background."},
    ],
    @"1.0.0-beta.22": @[
      @{@"icon": @"shield", @"title": @"Launch crash fixed properly",
        @"description": @"Beta 21 could die on the splash screen and safe mode never rescued it. Tokify now installs nothing in the constructor: the safe-mode check runs first, and every hook waits until TikTok has settled. If a launch ever dies, the next one opens with menu entry only."},
      @{@"icon": @"stethoscope", @"title": @"Install breadcrumbs",
        @"description": @"Diagnostics now records each install step, so if a launch ever dies, one screenshot names exactly where."},
    ],
    @"1.0.0-beta.21": @[
      @{@"icon": @"scope", @"title": @"Detection tells the truth",
        @"description": @"Diagnostics now shows the last feed apply separately, so a launch-time snapshot no longer reads rail, caption and top tabs as zero. Tokify also re-applies when the first video plays and retries while the feed loads."},
      @{@"icon": @"bag", @"title": @"Hide Shop explains itself",
        @"description": @"Shop lives in the top row on this TikTok, not the bottom bar. Hide Shop now records exactly what it did in Diagnostics instead of silently skipping."},
      @{@"icon": @"arrow.up.arrow.down", @"title": @"Auto-scroll, round three",
        @"description": @"The crash marker only covers the advance itself now, so an unrelated crash after a video ends no longer blames auto-scroll and turns it off. Diagnostics names the advance method used."},
      @{@"icon": @"textformat", @"title": @"Font, lighter",
        @"description": @"Font settings are cached instead of read for every label, and Diagnostics counts unique labels styled."},
    ],
    @"1.0.0-beta.20": @[
      @{@"icon": @"bubble.left.and.bubble.right", @"title": @"Comments readable again",
        @"description": @"The comment sheet stays light and slightly see-through, with TikTok's own text colours and full-opacity avatars and images. Tokify never darkens comments again."},
      @{@"icon": @"capsule", @"title": @"Subtle top capsule",
        @"description": @"Following / For You sit on a translucent dark pill with an accent border and white labels, instead of a big accent slab with black text."},
      @{@"icon": @"person.crop.circle", @"title": @"Ring stays on avatars",
        @"description": @"The avatar outline no longer rings the Profile tab icon, and the tab bar is translucent dark instead of solid black."},
    ],
    @"1.0.0-beta.19": @[
      @{@"icon": @"textformat", @"title": @"Real fonts, everywhere",
        @"description": @"Inter, Poppins, Work Sans, Condensed, JetBrains Mono, Playfair and Caveat ship with Tokify, plus system rounded/mono/serif. The font now applies across TikTok — feed, comments, inbox, profile, settings — and text colour is never touched, so nothing goes ghost. Preview each family in the picker."},
      @{@"icon": @"square.and.arrow.up", @"title": @"Upload your own font",
        @"description": @"Font > Upload font takes a .ttf or .otf from Files (10MB max). It joins the font list, is selected right away, and stays across launches. Delete it any time in My uploaded fonts."},
      @{@"icon": @"paintpalette", @"title": @"Colours, remade",
        @"description": @"One accent engine for tab bar, top tabs, rail, follow buttons, rings, progress, captions, comments and toasts, with proper contrast on dark feed and light inbox alike. More accent swatches, live preview before you close the menu."},
    ],
    @"1.0.0-beta.18": @[
      @{@"icon": @"dock.rectangle", @"title": @"Tab bar fixed",
        @"description": @"The capsule is the tab bar's own height again, the centre plus button stays TikTok's own, and labels no longer clip or double. Selected tab in your accent, the rest grey."},
      @{@"icon": @"textformat", @"title": @"No more ghost text",
        @"description": @"Caption, font and high-contrast styling only touch the feed now — inbox, profile and settings lists keep TikTok's own text. Comments stay readable on the dark sheet."},
      @{@"icon": @"capsule", @"title": @"Top capsule wraps the tabs",
        @"description": @"Following / For You sit visibly on their pill at the right height. If the pill cannot wrap the labels safely, Tokify does not draw it."},
    ],
    @"1.0.0-beta.17": @[
      @{@"icon": @"shield", @"title": @"Auto-scroll, safely",
        @"description": @"Auto-scroll was the crashing feature. It now checks the feed is on screen, verifies TikTok's advance method, fires once per video, and never advances photo posts. Turn it back on — offences reset with this update."},
      @{@"icon": @"eye.slash", @"title": @"Top tabs hide by position",
        @"description": @"Hide top tabs now finds the whole top row (LIVE, city, Following, Shop, For You) by where it sits, not just exact labels. Hide Shop and Hide LIVE cover their top entries too."},
      @{@"icon": @"stethoscope", @"title": @"Readable toasts",
        @"description": @"Crash and recovery messages are a compact card above the tab bar with the full text wrapped — no more clipped full-width banner."},
    ],
    @"1.0.0-beta.16": @[
      @{@"icon": @"shield", @"title": @"Turning something on sticks",
        @"description": @"Every toggle now saves to disk the moment you flip it, and launch applies one group at a time with pauses between. Reopening TikTok no longer crashes into everything turning off."},
      @{@"icon": @"eye.slash", @"title": @"One crash, one group paused",
        @"description": @"If a launch ever dies inside one feature group, only that group is paused for the next launch. Your toggles stay on, safe mode no longer stacks on top, and the toast names exactly what was paused."},
      @{@"icon": @"arrow.uturn.backward", @"title": @"Retry from Diagnostics",
        @"description": @"About > Diagnostics shows what was paused or turned off after a crash, with a one-tap button to turn it back on and retry."},
    ],
    @"1.0.0-beta.15": @[
      @{@"icon": @"shield", @"title": @"Crash overhaul",
        @"description": @"The heavy machinery was rebuilt lean: scrolling no longer queues thousands of checks, cells no longer trigger full applies, and settings reads are cached instead of scanning every row. Same features, far less work per frame."},
      @{@"icon": @"wrench.and.screwdriver", @"title": @"Dangling targets fixed",
        @"description": @"Gesture and creator-bar targets were being replaced while old buttons still pointed at them. One shared target each now, so taps cannot hit a deallocated object."},
      @{@"icon": @"stethoscope", @"title": @"Crash breadcrumbs",
        @"description": @"About > Diagnostics now shows the last 20 events (launch, stage, menu, apply, background) plus last apply time. If it ever crashes again, one screenshot shows exactly what happened before it."},
    ],
    @"1.0.0-beta.14": @[
      @{@"icon": @"eye.slash", @"title": @"Hide tabs stays hidden",
        @"description": @"Hide top tabs and Hide Shop now re-assert on every apply. TikTok was resetting them as you scroll and Tokify never hid them again. The whole tab control hides, not just its label."},
      @{@"icon": @"shield", @"title": @"Settings stop turning off",
        @"description": @"Backgrounding or swiping TikTok away is no longer read as a crash, and a feature group can only be auto-disabled once per version. Turn something back on and it stays on."},
      @{@"icon": @"arrow.clockwise", @"title": @"Restart now, for real",
        @"description": @"The restart pill is smaller, and Restart now actually closes TikTok after saving. Reopen it and everything applies. No more fake splash."},
    ],
    @"1.0.0-beta.13": @[
      @{@"icon": @"paintpalette", @"title": @"Appearance changes TikTok",
        @"description": @"Theme packs and accent now recolour TikTok itself: tab bar, Following / For You, the right rail, follow buttons, captions and the progress bar. Pick Larpz Pink, close the menu, TikTok is pink."},
      @{@"icon": @"arrow.uturn.backward", @"title": @"Original look comes back",
        @"description": @"Turn colours-in-accent off or back to defaults and TikTok's original icons, labels and backgrounds are restored. No permanent staining."},
      @{@"icon": @"stethoscope", @"title": @"Appearance in Diagnostics",
        @"description": @"About > Diagnostics counts tab, rail, top-tab, caption, avatar and follow tinting from the last apply, so a screenshot proves it landed in TikTok."},
    ],
    @"1.0.0-beta.12": @[
      @{@"icon": @"eye.slash", @"title": @"Floating button removed",
        @"description": @"The pink floating button is gone, as requested. Open Tokify from the card at the top of TikTok Settings, the Tokify row in the profile side drawer, or your open gesture (shake by default)."},
      @{@"icon": @"hand.tap", @"title": @"Gesture opens it now",
        @"description": @"Open Tokify with defaults to Shake. Two-finger tap and long-press profile tab are in Features. Gestures work in safe mode and right after an update too."},
      @{@"icon": @"stethoscope", @"title": @"Entries in Diagnostics",
        @"description": @"About > Diagnostics now counts Settings card and side drawer injections, so a missing entry names itself."},
    ],
    @"1.0.0-beta.11": @[
      @{@"icon": @"bolt", @"title": @"Tweaks work in TikTok now",
        @"description": @"Hide rail, caption, tabs and Shop, tab bar style, accent colours and comments now re-apply as you scroll and when new videos load, not just once."},
      @{@"icon": @"paintpalette", @"title": @"Your colour is back",
        @"description": @"Presets no longer wash your accent to white. If Minimal had done that, beta 11 restores your theme colour once. Mono stays mono."},
      @{@"icon": @"stethoscope", @"title": @"Diagnostics tells the truth",
        @"description": @"About > Diagnostics now says exactly what is blocking apply, which hooks installed, and whether rail, caption, top tabs and tab bar were found."},
      @{@"icon": @"rectangle.3.group", @"title": @"Menu header fixed",
        @"description": @"BETA pill clear of the close button, version fits, quick chips wrap in a grid, and search text is readable."},
    ],
    @"1.0.0-beta.10": @[
      @{@"icon": @"slider.horizontal.3", @"title": @"Settings, redone",
        @"description": @"Every menu screen rebuilt: sticky search, a Done button that is always there, and plainer words on all 111 settings."},
      @{@"icon": @"magnifyingglass", @"title": @"Search that stays put",
        @"description": @"Search all 112 settings from the top bar. The keyboard and your place stay while you type."},
      @{@"icon": @"paintpalette", @"title": @"Flat, in every theme",
        @"description": @"No glow or gradients. Mint, Larpz Pink, Midnight, Sunset, Mono and custom accents all stay readable."},
      @{@"icon": @"stethoscope", @"title": @"Status up front",
        @"description": @"The home screen shows features on, what changed, your version and launch stage. Diagnostics is one tap away."},
    ],
    @"1.0.0-beta.9": @[
      @{@"icon": @"shield", @"title": @"Crash isolation",
        @"description": @"If a tweak ever crashes the app, Tokify turns just that one off next launch and tells you. The rest keep working."},
      @{@"icon": @"bolt", @"title": @"Toggles that stick",
        @"description": @"Settings now apply once, after you close the menu, instead of fighting TikTok while it is open. Presets apply in one pass."},
      @{@"icon": @"stethoscope", @"title": @"Diagnostics, deeper",
        @"description": @"Last applied tweak, auto-disabled tweaks, and per-group fired counts in About > Diagnostics."},
    ],
    @"1.0.0-beta.8": @[
      @{@"icon": @"sidebar.left", @"title": @"Tokify in the side drawer",
        @"description": @"The profile side menu gets a Tokify row under Settings and privacy. The Settings card and floating button still work too."},
      @{@"icon": @"stethoscope", @"title": @"Diagnostics in About",
        @"description": @"See stages, hooks and safe mode at a glance, and copy it in one tap."},
      @{@"icon": @"chevron.right", @"title": @"Menu layout fixed",
        @"description": @"Row chevrons no longer stretch, the Done pill is readable in every theme, and values stop crowding descriptions."},
    ],
    @"1.0.0-beta.7": @[
      @{@"icon": @"gearshape", @"title": @"Tokify card in Settings",
        @"description": @"A proper Tokify card at the top of TikTok Settings opens the mod menu. The floating button still works too."},
      @{@"icon": @"shield", @"title": @"Staged, safer launch",
        @"description": @"Features now start in stages after the feed settles. First launch after an update waits until you open the menu, so the app always opens."},
      @{@"icon": @"wrench.and.screwdriver", @"title": @"Crash fix, redone",
        @"description": @"Stricter tab checks, hook signature checks, and every launch stage logged so any crash names its stage."},
    ],
    @"1.0.0-beta.6": @[
      @{@"icon": @"gearshape", @"title": @"Tokify in TikTok settings",
        @"description": @"A Tokify button inside TikTok's own Settings page opens the mod menu, next to the floating button."},
      @{@"icon": @"shield", @"title": @"Crash-loop safe mode",
        @"description": @"If a launch ever dies early, the next one pauses features and keeps the menu reachable instead of crashing again."},
      @{@"icon": @"wrench.and.screwdriver", @"title": @"Launch crash fixes",
        @"description": @"Tab changes wait out login sheets and transitions, and hierarchy scans are capped and snapshot-safe."},
    ],
    @"1.0.0-beta.5": @[
      @{@"icon": @"paintpalette", @"title": @"Theme packs",
        @"description": @"Larpz Pink, Midnight, Sunset and Mono — menu and feed in one tap, plus any custom hex accent with recents."},
      @{@"icon": @"line.3.horizontal.decrease.circle", @"title": @"Feed filters",
        @"description": @"Hide too-short, too-long and already-watched videos, and keep a local creator blocklist."},
      @{@"icon": @"info.circle", @"title": @"Video info panel",
        @"description": @"Three-finger tap for the real numbers: exact counts, upload date, duration, resolution and fps."},
      @{@"icon": @"gauge", @"title": @"Progress, overlay, speed memory",
        @"description": @"Progress bar styles and position, a clock and battery pill, caption backgrounds, and speed remembered per creator."},
    ],
    @"1.0.0-beta.4": @[
      @{@"icon": @"slider.horizontal.3", @"title": @"Presets",
        @"description": @"Clean Feed, Creator, Minimal and Max Fun in one tap — plus your own saved preset."},
      @{@"icon": @"hand.tap", @"title": @"Open it your way",
        @"description": @"Shake, two-finger tap or long-press the profile tab. The button can auto-hide to the edge."},
      @{@"icon": @"bookmark", @"title": @"Bookmarks and watch stats",
        @"description": @"Save video links with the bookmark chip, and see your numbers — on this phone only."},
      @{@"icon": @"camera", @"title": @"Screenshot mode",
        @"description": @"Four-finger tap hides everything for a clean shot. Comment highlights, profile grid and seek amount join too."},
    ],
    @"1.0.0-beta.3": @[
      @{@"icon": @"line.3.horizontal.decrease.circle", @"title": @"Every toggle works now",
        @"description": @"Upload dates by the username, your own keyword filter, capsule tabs and the floating tab bar."},
      @{@"icon": @"wind", @"title": @"Motion, with feeling",
        @"description": @"Motion blur while scrolling, follow animation, and lists that cascade in."},
      @{@"icon": @"note.text", @"title": @"Creator, finished",
        @"description": @"Draft notes kept in Tokify and a daily upload reminder at 7pm."},
      @{@"icon": @"captions.bubble", @"title": @"Captions and gradient names",
        @"description": @"Captions turn themselves on, and gradient name is a real gradient now."},
    ],
    @"1.0.0-beta.2": @[
      @{@"icon": @"bolt", @"title": @"The tweaks are live",
        @"description": @"Auto-scroll, progress bar, playback speed, loop and hold for 2x now work in the real feed."},
      @{@"icon": @"eye.slash", @"title": @"Cleaner feed",
        @"description": @"Hide Shop, LIVE, the right rail, captions and top tabs. Two-finger long-press for clean mode."},
      @{@"icon": @"person", @"title": @"Avatars and names",
        @"description": @"Avatar shapes, accent rings, name colours and the Tokify badge render in TikTok itself."},
      @{@"icon": @"shield", @"title": @"Confirm before you tap",
        @"description": @"Confirm like, follow and share, copy any caption with a long-press, open links in Safari."},
    ],
    @"1.0.0-beta.1": @[
      @{@"icon": @"paintpalette", @"title": @"Appearance, live",
        @"description": @"Pick an accent and the whole app follows — preview, tab bar, likes and all."},
      @{@"icon": @"pencil", @"title": @"Creator tools",
        @"description": @"Hashtag sets, caption templates and notes on your drafts."},
      @{@"icon": @"sparkles", @"title": @"Fun",
        @"description": @"Zero gravity drops the menu on the floor. Exact counts and a sleep timer join the party."},
      @{@"icon": @"arrow.left.arrow.right", @"title": @"Export and share codes",
        @"description": @"Your whole setup as a file, or one code a friend can paste in."},
    ],
  };
}

+ (NSString *)versionLabel {
  NSRegularExpression *re = [NSRegularExpression regularExpressionWithPattern:@"^([^-]+)-beta\\.(\\d+)$" options:0 error:nil];
  NSTextCheckingResult *m = [re firstMatchInString:TKVersion options:0 range:NSMakeRange(0, TKVersion.length)];
  if (!m) return TKVersion;
  return [NSString stringWithFormat:@"%@ beta %@",
          [TKVersion substringWithRange:[m rangeAtIndex:1]],
          [TKVersion substringWithRange:[m rangeAtIndex:2]]];
}

- (NSUserDefaults *)defaults { return NSUserDefaults.standardUserDefaults; }
- (NSString *)fullKey:(NSString *)key { return [@"tokify." stringByAppendingString:key]; }

- (id)defaultForKey:(NSString *)key {
  // Beta 15: defaults map built once. Before, EVERY bool/string read
  // scanned all 17 sections / 110 rows — and hot hooks read settings
  // for every label and scroll frame in TikTok.
  static NSDictionary<NSString *, id> *defaultsMap;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSMutableDictionary<NSString *, id> *map = [NSMutableDictionary dictionary];
    for (NSDictionary *section in TKData.sections)
      for (NSDictionary *row in section[@"rows"]) {
        NSString *full = [NSString stringWithFormat:@"%@.%@",
            section[@"id"], row[@"key"]];
        if (row[@"default"]) map[full] = row[@"default"];
      }
    defaultsMap = [map copy];
  });
  return key ? defaultsMap[key] : nil;
}
- (id)cachedValueForKey:(NSString *)key {
  @synchronized (self) {
    if (!_valueCache) _valueCache = [NSMutableDictionary dictionary];
    id cached = _valueCache[key ?: @""];
    if (cached) return cached == NSNull.null ? nil : cached;
    id stored = key ? [self.defaults objectForKey:[self fullKey:key]] : nil;
    id value = stored ?: [self defaultForKey:key];
    _valueCache[key ?: @""] = value ?: NSNull.null;
    return value;
  }
}
- (void)invalidateCacheForKey:(NSString *)key {
  @synchronized (self) {
    if (key) [_valueCache removeObjectForKey:key];
    else [_valueCache removeAllObjects];
  }
}

- (BOOL)boolForKey:(NSString *)key {
  id value = [self cachedValueForKey:key];
  return [value isKindOfClass:NSNumber.class] ? [value boolValue] : NO;
}
- (void)setBool:(BOOL)value forKey:(NSString *)key {
  if (!key) return;
  [self.defaults setBool:value forKey:[self fullKey:key]];
  // Remember the most recently flipped toggle: if the next launch
  // dies inside its apply group, recovery can name/disable just this
  // one instead of every toggle in the group.
  [self.defaults setObject:key forKey:@"tokify.lastChangedKey"];
  [self.defaults setDouble:NSDate.date.timeIntervalSince1970
                    forKey:@"tokify.lastChangedAt"];
  [self invalidateCacheForKey:key];
  [self persistDefaults];
  [self postSettingsChanged];
}
- (NSString *)stringForKey:(NSString *)key {
  id value = [self cachedValueForKey:key];
  return [value isKindOfClass:NSString.class] ? value : @"";
}
- (void)setString:(NSString *)value forKey:(NSString *)key {
  if (!key) return;
  [self.defaults setObject:value ?: @"" forKey:[self fullKey:key]];
  [self.defaults setObject:key forKey:@"tokify.lastChangedKey"];
  [self.defaults setDouble:NSDate.date.timeIntervalSince1970
                    forKey:@"tokify.lastChangedAt"];
  [self invalidateCacheForKey:key];
  [self persistDefaults];
  [self postSettingsChanged];
}
- (void)invalidateAllCaches {
  // Recovery paths write defaults directly (no settingsChanged during
  // install); the value cache must not keep serving pre-crash values.
  @synchronized (self) {
    [_valueCache removeAllObjects];
    _accentCache = nil;
    _saturationCached = NO;
  }
}

- (NSString *)accentHex {
  @synchronized (self) { if (_accentCache) return _accentCache; }
  NSString *stored = [self.defaults stringForKey:@"tokify.accent"];
  NSString *clean = [TKSettings normalizedHex:stored];
  if (!clean) {
    @synchronized (self) { _accentCache = @"#8fe3a8"; }
    return @"#8fe3a8"; // never black/white from a bad value
  }
  // Beta 11 one-time repair: the Minimal preset used to overwrite the
  // accent with white (#f4f6f4), washing the whole menu monochrome
  // even on the Mint theme (Dieu's beta 10 screenshot: Appearance
  // 0 of 5 on, white badges/logo/Done). Unless the Mono pack is
  // actually selected, restore the theme pack's accent once. A white
  // accent picked again after this repair is kept.
  if ([clean isEqualToString:@"#f4f6f4"] &&
      ![self.defaults boolForKey:@"tokify.beta11.accentRepair"]) {
    [self.defaults setBool:YES forKey:@"tokify.beta11.accentRepair"];
    NSString *packName = [self stringForKey:@"appearance.themePack"];
    if (![packName isEqualToString:@"Mono"]) {
      NSDictionary *pack = TKSettings.themePacks[packName] ?:
          TKSettings.themePacks[@"Mint"];
      NSString *restored = pack[@"accent"] ?: @"#8fe3a8";
      [self.defaults setObject:restored forKey:@"tokify.accent"];
      [self.defaults setObject:pack[@"accentName"] ?: @"Mint"
                        forKey:@"tokify.accentName"];
      if (self.saturation == 70) self.saturation = 100;
      [self.defaults synchronize];
      NSLog(@"[Tokify] beta11 accent repair: white -> %@", restored);
      @synchronized (self) { _accentCache = restored; }
      return restored;
    }
  }
  @synchronized (self) { _accentCache = clean; }
  return clean;
}
- (void)setAccentHex:(NSString *)accentHex {
  if (![accentHex isKindOfClass:NSString.class]) return;
  [self.defaults setObject:accentHex forKey:@"tokify.accent"];
  @synchronized (self) { _accentCache = nil; }
  [self persistDefaults];
}
- (NSString *)accentName {
  return [self.defaults stringForKey:@"tokify.accentName"] ?: @"Mint";
}
- (void)setAccentName:(NSString *)accentName {
  if (![accentName isKindOfClass:NSString.class]) return;
  [self.defaults setObject:accentName forKey:@"tokify.accentName"];
  [self persistDefaults];
}
- (double)saturation {
  @synchronized (self) {
    if (_saturationCached) return _saturationCache;
    id stored = [self.defaults objectForKey:@"tokify.saturation"];
    _saturationCache =
        [stored isKindOfClass:NSNumber.class] ? [stored doubleValue] : 100;
    _saturationCached = YES;
    return _saturationCache;
  }
}
- (void)setSaturation:(double)saturation {
  double clean = isfinite(saturation) ? MAX(0, MIN(200, saturation)) : 100;
  [self.defaults setDouble:clean forKey:@"tokify.saturation"];
  @synchronized (self) {
    _saturationCache = clean;
    _saturationCached = YES;
  }
  [self persistDefaults];
}

+ (NSArray<NSArray<NSString *> *> *)accents {
  return @[@[@"Mint", @"#8fe3a8"], @[@"Larpz Pink", @"#ff6fb5"],
           @[@"Pink", @"#ff5c8a"], @[@"Cyan", @"#25f4ee"],
           @[@"Blue", @"#4da3ff"], @[@"Purple", @"#b388ff"],
           @[@"Red", @"#fe2c55"], @[@"Orange", @"#ff9a5c"],
           @[@"Amber", @"#ffc24b"], @[@"Lime", @"#c6f16d"],
           @[@"White", @"#f4f6f4"]];
}
+ (UIColor *)colorFromHex:(NSString *)hex {
  unsigned value = 0;
  NSString *clean = [[hex ?: @""
      stringByReplacingOccurrencesOfString:@"#" withString:@""] lowercaseString];
  // Invalid/empty hex used to scan as 0 = black. Fall back to Mint.
  NSCharacterSet *hexDigits = [NSCharacterSet
      characterSetWithCharactersInString:@"0123456789abcdef"];
  if (clean.length != 6 ||
      [clean rangeOfCharacterFromSet:hexDigits.invertedSet].location != NSNotFound)
    clean = @"8fe3a8";
  [[NSScanner scannerWithString:clean] scanHexInt:&value];
  return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                         green:((value >> 8) & 0xFF) / 255.0
                          blue:(value & 0xFF) / 255.0 alpha:1];
}
- (UIColor *)accentColor { return [TKSettings colorFromHex:self.accentHex]; }

// ------------------------------------------------------------ bundled fonts
// Beta 19: real font files ship with the tweak (OFL-licensed, latin
// subsets, Regular+Bold, stored base64 in the repo). IPA builds
// decode them into the app bundle as
// TokifyFonts/ (scripts/pipeline.sh); .deb builds install them under
// /Library/Application Support/Tokify/Fonts (tweak/layout). Register
// once at launch/menu-open, guarded — a missing file just means that
// family falls back to the system design, never a crash.
+ (NSArray<NSString *> *)bundledFontFamilies {
  return @[@"Inter", @"Poppins", @"Work Sans", @"Condensed",
           @"JetBrains Mono", @"Playfair", @"Caveat"];
}
+ (NSDictionary<NSString *, NSArray<NSString *> *> *)bundledFontNames {
  // picker name -> [regular PostScript name, bold PostScript name]
  return @{
    @"Inter": @[@"Inter-Regular", @"Inter-Bold"],
    @"Poppins": @[@"Poppins-Regular", @"Poppins-Bold"],
    @"Work Sans": @[@"WorkSans-Regular", @"WorkSans-Bold"],
    @"Condensed": @[@"RobotoCondensed-Regular", @"RobotoCondensed-Bold"],
    @"JetBrains Mono": @[@"JetBrainsMono-Regular", @"JetBrainsMono-Bold"],
    @"Playfair": @[@"PlayfairDisplay-Regular", @"PlayfairDisplay-Bold"],
    @"Caveat": @[@"Caveat-Regular", @"Caveat-Bold"],
  };
}
+ (void)registerBundledFonts {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    @try {
      NSMutableArray<NSString *> *dirs = [NSMutableArray array];
      NSString *bundleFonts = [NSBundle.mainBundle.resourcePath
          stringByAppendingPathComponent:@"TokifyFonts"];
      if (bundleFonts) [dirs addObject:bundleFonts];
      [dirs addObject:@"/Library/Application Support/Tokify/Fonts"];
      [dirs addObject:[NSHomeDirectory() stringByAppendingPathComponent:
          @"Documents/TokifyFonts"]];
      NSFileManager *fm = NSFileManager.defaultManager;
      NSInteger registered = 0;
      // .deb installs ship .ttf.b64 (repo stores fonts base64);
      // decode those into Documents once, then register from there.
      NSString *cacheDir = [NSHomeDirectory()
          stringByAppendingPathComponent:@"Documents/TokifyFontsCache"];
      [fm createDirectoryAtPath:cacheDir withIntermediateDirectories:YES
                     attributes:nil error:nil];
      for (NSString *dir in dirs) {
        for (NSString *entry in [fm contentsOfDirectoryAtPath:dir error:nil]) {
          NSString *file = entry;
          NSString *path = [dir stringByAppendingPathComponent:file];
          if ([file hasSuffix:@".ttf.b64"] || [file hasSuffix:@".otf.b64"]) {
            NSString *decoded = [cacheDir stringByAppendingPathComponent:
                [file substringToIndex:file.length - 4]];
            if (![fm fileExistsAtPath:decoded]) {
              NSString *b64 = [NSString stringWithContentsOfFile:path
                  encoding:NSUTF8StringEncoding error:nil];
              NSData *data = [[NSData alloc]
                  initWithBase64EncodedString:b64 ?: @""
                  options:NSDataBase64DecodingIgnoreUnknownCharacters];
              [data writeToFile:decoded atomically:YES];
            }
            path = decoded;
            file = decoded.lastPathComponent;
          }
          if (![file.pathExtension.lowercaseString isEqualToString:@"ttf"] &&
              ![file.pathExtension.lowercaseString isEqualToString:@"otf"])
            continue;
          NSURL *url = [NSURL fileURLWithPath:path];
          CFErrorRef error = NULL;
          if (CTFontManagerRegisterFontsForURL(
                  (__bridge CFURLRef)url, kCTFontManagerScopeProcess,
                  &error))
            registered++;
          if (error) CFRelease(error);
        }
        if (registered) break;
      }
      NSLog(@"[Tokify] bundled fonts registered: %ld", (long)registered);
      [TKSettings registerCustomFonts];
    } @catch (NSException *e) {
      NSLog(@"[Tokify] registerBundledFonts: %@", e.reason);
    }
  });
}
+ (NSString *)customFontDirectory {
  NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:
      @"Documents/TokifyFontsCustom"];
  [NSFileManager.defaultManager createDirectoryAtPath:dir
      withIntermediateDirectories:YES attributes:nil error:nil];
  return dir;
}
// family -> [regularPS, boldPS] from the files actually on disk.
+ (NSDictionary<NSString *, NSArray<NSString *> *> *)customFontMap {
  NSMutableDictionary<NSString *, NSMutableArray<NSString *> *> *map =
      [NSMutableDictionary dictionary];
  NSFileManager *fm = NSFileManager.defaultManager;
  for (NSString *file in [fm contentsOfDirectoryAtPath:
           TKSettings.customFontDirectory error:nil]) {
    NSString *ext = file.pathExtension.lowercaseString;
    if (![ext isEqualToString:@"ttf"] && ![ext isEqualToString:@"otf"] &&
        ![ext isEqualToString:@"ttc"])
      continue;
    NSURL *url = [NSURL fileURLWithPath:
        [TKSettings.customFontDirectory stringByAppendingPathComponent:file]];
    CFArrayRef descriptors =
        CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
    if (!descriptors) continue;
    for (id item in (__bridge NSArray *)descriptors) {
      CTFontDescriptorRef desc = (__bridge CTFontDescriptorRef)item;
      NSString *family = CFBridgingRelease(CTFontDescriptorCopyAttribute(
          desc, kCTFontFamilyNameAttribute));
      NSString *ps = CFBridgingRelease(CTFontDescriptorCopyAttribute(
          desc, kCTFontNameAttribute));
      NSDictionary *traits = CFBridgingRelease(CTFontDescriptorCopyAttribute(
          desc, kCTFontTraitsAttribute));
      NSNumber *symbolic = [traits isKindOfClass:NSDictionary.class]
          ? traits[(NSString *)kCTFontSymbolicTrait] : nil;
      BOOL bold = [symbolic isKindOfClass:NSNumber.class] &&
          (symbolic.unsignedIntValue & kCTFontTraitBold);
      if (!family.length || !ps.length) continue;
      NSMutableArray<NSString *> *pair = map[family] ?:
          [NSMutableArray arrayWithObjects:@"", @"", nil];
      pair[bold ? 1 : 0] = ps;
      if (!pair[0].length) pair[0] = ps;
      if (!pair[1].length) pair[1] = ps;
      map[family] = pair;
    }
    CFRelease(descriptors);
  }
  return map;
}
+ (NSArray<NSString *> *)customFontFamilies {
  return [TKSettings.customFontMap.allKeys
      sortedArrayUsingSelector:@selector(compare:)];
}
+ (void)registerCustomFonts {
  @try {
    NSFileManager *fm = NSFileManager.defaultManager;
    for (NSString *file in [fm contentsOfDirectoryAtPath:
             TKSettings.customFontDirectory error:nil]) {
      NSString *ext = file.pathExtension.lowercaseString;
      if (![ext isEqualToString:@"ttf"] && ![ext isEqualToString:@"otf"] &&
          ![ext isEqualToString:@"ttc"])
        continue;
      NSURL *url = [NSURL fileURLWithPath:
          [TKSettings.customFontDirectory stringByAppendingPathComponent:file]];
      CFErrorRef error = NULL;
      CTFontManagerRegisterFontsForURL((__bridge CFURLRef)url,
          kCTFontManagerScopeProcess, &error);
      if (error) CFRelease(error); // already-registered is fine
    }
  } @catch (NSException *e) {
    NSLog(@"[Tokify] registerCustomFonts: %@", e.reason);
  }
}
+ (NSString *)lastCustomFontError {
  return [NSUserDefaults.standardUserDefaults
      stringForKey:@"tokify.font.lastError"];
}
+ (NSString *)installCustomFontAtURL:(NSURL *)url {
  return [TKSettings installCustomFontAtURL:url errorMessage:nil];
}
+ (NSString *)installCustomFontAtURL:(NSURL *)url
                        errorMessage:(NSString **)errorMessage {
  // Beta 25: Dieu could not add a custom font and got no reason.
  // Root candidates: UTTypeFont greying .ttf/.otf out in Files,
  // descriptor validation on a security-scoped URL, copyItem
  // failing on provider URLs, family name missing on some fonts.
  // Every failure now names itself (toast + Diagnostics).
  NSString *fail = nil;
  @try {
    NSString *ext = url.pathExtension.lowercaseString;
    if (![ext isEqualToString:@"ttf"] && ![ext isEqualToString:@"otf"] &&
        ![ext isEqualToString:@"ttc"])
      fail = [NSString stringWithFormat:
          @"%@ is not a .ttf, .otf or .ttc font file",
          url.lastPathComponent ?: @"That file"];
    NSData *data = nil;
    if (!fail) {
      // Beta 26: Dieu's minecraft_font.ttf lived in iCloud (cloud
      // icon in Files). A not-yet-downloaded ubiquitous item reads
      // as empty/placeholder. Kick the download off here; the
      // picker delegate waits and retries, this is the backstop.
      NSNumber *isUbiquitous = nil;
      [url getResourceValue:&isUbiquitous
                     forKey:NSURLIsUbiquitousItemKey error:nil];
      if (isUbiquitous.boolValue) {
        NSString *status = nil;
        [url getResourceValue:&status
            forKey:NSURLUbiquitousItemDownloadingStatusKey error:nil];
        if (status && ![status isEqualToString:
                NSURLUbiquitousItemDownloadingStatusCurrent])
          [NSFileManager.defaultManager
              startDownloadingUbiquitousItemAtURL:url error:nil];
      }
      NSError *readError = nil;
      data = [NSData dataWithContentsOfURL:url options:0 error:&readError];
      if (!data.length)
        fail = [NSString stringWithFormat:
            @"Could not read %@ (%@). If it is in iCloud, Tokify "
            @"started the download — wait a few seconds and pick "
            @"it again",
            url.lastPathComponent ?: @"that file",
            readError.localizedDescription ?: @"no data"];
      else if (data.length > 10 * 1024 * 1024)
        fail = @"That font is over 10MB";
    }
    NSString *family = nil;
    NSString *postScript = nil;
    if (!fail) {
      // Validate from the copied bytes, not the provider URL:
      // descriptors from a security-scoped Files URL can come back
      // empty for perfectly valid fonts.
      NSString *tmp = [NSTemporaryDirectory()
          stringByAppendingPathComponent:
              [NSString stringWithFormat:@"tokify-font-check.%@", ext]];
      [data writeToFile:tmp atomically:YES];
      CFArrayRef descriptors = CTFontManagerCreateFontDescriptorsFromURL(
          (__bridge CFURLRef)[NSURL fileURLWithPath:tmp]);
      if (!descriptors || CFArrayGetCount(descriptors) == 0) {
        fail = [NSString stringWithFormat:
            @"%@ does not parse as a font. Try a plain .ttf or .otf",
            url.lastPathComponent ?: @"That file"];
      } else {
        CTFontDescriptorRef first =
            (CTFontDescriptorRef)CFArrayGetValueAtIndex(descriptors, 0);
        family = CFBridgingRelease(CTFontDescriptorCopyAttribute(
            first, kCTFontFamilyNameAttribute));
        postScript = CFBridgingRelease(CTFontDescriptorCopyAttribute(
            first, kCTFontNameAttribute));
        if (!family.length) family = postScript;
        if (!family.length)
          family = url.lastPathComponent.stringByDeletingPathExtension;
      }
      if (descriptors) CFRelease(descriptors);
      [NSFileManager.defaultManager removeItemAtPath:tmp error:nil];
    }
    if (!fail) {
      NSString *safeName = url.lastPathComponent.length
          ? url.lastPathComponent
          : [family stringByAppendingPathExtension:ext];
      NSString *dest = [TKSettings.customFontDirectory
          stringByAppendingPathComponent:safeName];
      NSError *writeError = nil;
      if (![data writeToFile:dest options:NSDataWritingAtomic
                        error:&writeError])
        fail = [NSString stringWithFormat:@"Could not save the font (%@)",
            writeError.localizedDescription ?: @"write failed"];
      else {
        [TKSettings registerCustomFonts];
        // Verify it really resolves; if the map names the family
        // differently, select the map's name.
        NSDictionary *map = TKSettings.customFontMap;
        if (!map[family] && postScript) {
          for (NSString *key in map)
            if ([map[key] containsObject:postScript]) family = key;
        }
        UIFont *check = [TKSettings bundledFontForFamily:family
                                                    size:16 bold:NO];
        if (!check && postScript)
          check = [UIFont fontWithName:postScript size:16];
        if (!check)
          fail = [NSString stringWithFormat:
              @"%@ saved but iOS would not load it. It stays in My "
              @"uploaded fonts; try another file", family];
      }
    }
    if (fail) {
      [NSUserDefaults.standardUserDefaults setObject:fail
          forKey:@"tokify.font.lastError"];
      [NSUserDefaults.standardUserDefaults synchronize];
      if (errorMessage) *errorMessage = fail;
      NSLog(@"[Tokify] custom font failed: %@", fail);
      return nil;
    }
    [NSUserDefaults.standardUserDefaults
        removeObjectForKey:@"tokify.font.lastError"];
    [NSUserDefaults.standardUserDefaults synchronize];
    NSLog(@"[Tokify] custom font installed: %@", family);
    return family;
  } @catch (NSException *e) {
    NSString *reason = [NSString stringWithFormat:
        @"Font upload failed: %@", e.reason ?: e.name];
    [NSUserDefaults.standardUserDefaults setObject:reason
        forKey:@"tokify.font.lastError"];
    if (errorMessage) *errorMessage = reason;
    NSLog(@"[Tokify] installCustomFont: %@", e.reason);
    return nil;
  }
}
+ (BOOL)deleteCustomFontFamily:(NSString *)family {
  BOOL removed = NO;
  NSFileManager *fm = NSFileManager.defaultManager;
  for (NSString *file in [fm contentsOfDirectoryAtPath:
           TKSettings.customFontDirectory error:nil]) {
    NSURL *url = [NSURL fileURLWithPath:
        [TKSettings.customFontDirectory stringByAppendingPathComponent:file]];
    CFArrayRef descriptors =
        CTFontManagerCreateFontDescriptorsFromURL((__bridge CFURLRef)url);
    if (!descriptors) continue;
    BOOL match = NO;
    for (id item in (__bridge NSArray *)descriptors) {
      NSString *fam = CFBridgingRelease(CTFontDescriptorCopyAttribute(
          (__bridge CTFontDescriptorRef)item, kCTFontFamilyNameAttribute));
      if ([fam isEqualToString:family]) match = YES;
    }
    CFRelease(descriptors);
    if (match && [fm removeItemAtPath:url.path error:nil]) removed = YES;
  }
  return removed;
}
+ (UIFont *)bundledFontForFamily:(NSString *)family
                            size:(CGFloat)size bold:(BOOL)bold {
  NSArray<NSString *> *names = TKSettings.bundledFontNames[family]
      ?: TKSettings.customFontMap[family];
  if (!names) return nil;
  [TKSettings registerBundledFonts];
  UIFont *font = [UIFont fontWithName:names[bold ? 1 : 0] size:size];
  if (!font && bold) font = [UIFont fontWithName:names[0] size:size];
  return font;
}

// ------------------------------------------------------------ theme packs
// Mint is byte-for-byte the original menu palette. A pack sets menu
// colours (read live by TKMenu), accent and saturation together; a
// custom accent afterwards overrides only the accent, and reapplying
// the pack restores the pack accent.
+ (NSDictionary *)themePacks {
  return @{
    @"Mint": @{@"bg": @"#090c0a", @"card": @"#161b17", @"card2": @"#1b211c",
               @"text": @"#f2f5f2", @"muted": @"#9dab9f", @"faint": @"#748174",
               @"ink": @"#0d1a10", @"accent": @"#8fe3a8",
               @"accentName": @"Mint", @"saturation": @100},
    @"Larpz Pink": @{@"bg": @"#0d070a", @"card": @"#1b1016",
                     @"card2": @"#24141d", @"text": @"#f7eef3",
                     @"muted": @"#b79aa8", @"faint": @"#8a7180",
                     @"ink": @"#1a0a12", @"accent": @"#ff6fb5",
                     @"accentName": @"Larpz Pink", @"saturation": @115},
    @"Midnight": @{@"bg": @"#05070d", @"card": @"#0e1320",
                   @"card2": @"#141b2c", @"text": @"#eef2f8",
                   @"muted": @"#9aa7bd", @"faint": @"#6d7a90",
                   @"ink": @"#0a1120", @"accent": @"#7aa2ff",
                   @"accentName": @"Midnight", @"saturation": @90},
    @"Sunset": @{@"bg": @"#120906", @"card": @"#20120c",
                 @"card2": @"#2a1810", @"text": @"#f8f0ea",
                 @"muted": @"#bfa294", @"faint": @"#8f7466",
                 @"ink": @"#1d0f08", @"accent": @"#ff9a5c",
                 @"accentName": @"Sunset", @"saturation": @125},
    @"Mono": @{@"bg": @"#0a0a0a", @"card": @"#171717", @"card2": @"#1f1f1f",
               @"text": @"#f4f4f4", @"muted": @"#a8a8a8", @"faint": @"#7a7a7a",
               @"ink": @"#111111", @"accent": @"#f4f6f4",
               @"accentName": @"White", @"saturation": @0},
  };
}
- (UIColor *)themeColor:(NSString *)role {
  NSString *pack = [self stringForKey:@"appearance.themePack"];
  NSDictionary *colours = TKSettings.themePacks[pack] ?: TKSettings.themePacks[@"Mint"];
  NSString *hex = colours[role] ?: TKSettings.themePacks[@"Mint"][role];
  return [TKSettings colorFromHex:hex ?: @"#090c0a"];
}
- (void)applyThemePack:(NSString *)name {
  if (![name isKindOfClass:NSString.class]) return;
  NSDictionary *pack = TKSettings.themePacks[name];
  if (![pack isKindOfClass:NSDictionary.class]) return;
  [self beginBatch];
  [self setString:name forKey:@"appearance.themePack"];
  self.accentHex = pack[@"accent"];
  self.accentName = pack[@"accentName"];
  self.saturation = [pack[@"saturation"] doubleValue];
  [self postSettingsChanged];
  [self endBatch];
}

// ----------------------------------------------------------- custom accent
+ (NSString *)normalizedHex:(NSString *)hex {
  if (![hex isKindOfClass:NSString.class]) return nil;
  NSString *clean = [[hex stringByTrimmingCharactersInSet:
      NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
  if ([clean hasPrefix:@"#"]) clean = [clean substringFromIndex:1];
  if (clean.length != 6) return nil;
  NSCharacterSet *hexDigits = [NSCharacterSet
      characterSetWithCharactersInString:@"0123456789abcdef"];
  if ([clean rangeOfCharacterFromSet:hexDigits.invertedSet].location != NSNotFound)
    return nil;
  return [@"#" stringByAppendingString:clean];
}
- (NSArray<NSString *> *)accentRecents {
  NSArray *stored = [self.defaults arrayForKey:@"tokify.accentRecents"];
  NSMutableArray *clean = [NSMutableArray array];
  for (id item in stored ?: @[]) {
    NSString *hex = [TKSettings normalizedHex:item];
    if (hex && ![clean containsObject:hex]) [clean addObject:hex];
  }
  return clean;
}
- (BOOL)applyCustomAccentHexPreview:(NSString *)hex {
  return [TKSettings normalizedHex:hex] != nil;
}
- (BOOL)applyCustomAccentHex:(NSString *)hex {
  NSString *clean = [TKSettings normalizedHex:hex];
  if (!clean) return NO;
  self.accentHex = clean;
  self.accentName = clean;
  NSMutableArray *recents = [self.accentRecents mutableCopy];
  [recents removeObject:clean];
  [recents insertObject:clean atIndex:0];
  if (recents.count > 8)
    [recents removeObjectsInRange:NSMakeRange(8, recents.count - 8)];
  [self.defaults setObject:recents forKey:@"tokify.accentRecents"];
  [self postSettingsChanged];
  return YES;
}

- (NSInteger)onCountForSection:(NSDictionary *)section {
  NSInteger n = 0;
  for (NSDictionary *row in section[@"rows"])
    if ([row[@"type"] isEqualToString:@"t"] &&
        [self boolForKey:[NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]]]) n++;
  return n;
}
- (NSInteger)totalOn {
  NSInteger n = 0;
  for (NSDictionary *section in TKData.sections) n += [self onCountForSection:section];
  return n;
}
- (NSInteger)changedCount {
  NSInteger n = 0;
  for (NSDictionary *section in TKData.sections) {
    for (NSDictionary *row in section[@"rows"]) {
      NSString *key = [NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]];
      if ([row[@"type"] isEqualToString:@"t"] &&
          [self boolForKey:key] != [row[@"default"] boolValue]) n++;
      if ([row[@"type"] isEqualToString:@"p"] &&
          ![[self stringForKey:key] isEqualToString:row[@"default"]]) n++;
    }
  }
  if (![self.accentHex isEqualToString:@"#8fe3a8"]) n++;
  if (self.saturation != 100) n++;
  return n;
}


// ---------------------------------------------------------------- presets
// One-tap bundles. Only existing keys, only the keys named. Beta 11:
// presets never touch accent/saturation — Minimal washing the accent
// to white is what made the beta 10 menu monochrome. Banned
// features do not exist in Tokify, so no preset can enable one.
+ (NSDictionary *)presetBundles {
  return @{
    @"cleanFeed": @{
      @"toggles": @{
        @"feed.hideShop": @YES, @"feed.hideLive": @YES,
        @"feed.hideSuggested": @YES, @"hide.hideTabs": @YES,
        @"hide.hideRail": @NO, @"hide.hideCaption": @NO,
        @"appearance.capsuleTabs": @YES, @"appearance.newTabBar": @YES,
        @"appearance.adaptive": @NO, @"feed.translucentComments": @YES,
        @"features.exactCounts": @YES, @"features.showDate": @YES,
        @"features.autoScroll": @YES, @"features.progressBar": @YES,
        @"features.confirmLike": @YES, @"fun.motionBlur": @NO,
      },
      @"values": @{@"appearance.buttonOpacity": @"80%"},
    },
    @"creator": @{
      @"toggles": @{
        @"creator.draftNotes": @YES, @"creator.uploadReminder": @YES,
        @"features.exactCounts": @YES, @"features.showDate": @YES,
        @"features.copyDesc": @YES, @"features.progressBar": @YES,
        @"playback.seekGestures": @YES, @"myname.nameBadge": @YES,
        @"myname.gradientName": @YES, @"feed.hideShop": @YES,
      },
      @"values": @{@"creator.hashtagSets": @"8 sets",
                   @"creator.captionTemplates": @"6 templates"},
    },
    @"minimal": @{
      @"toggles": @{
        @"hide.hideRail": @YES, @"hide.hideCaption": @YES,
        @"hide.hideTabs": @YES, @"appearance.capsuleTabs": @NO,
        @"appearance.newTabBar": @NO, @"appearance.coloursAccent": @NO,
        @"appearance.bgAccent": @NO, @"features.progressBar": @NO,
        @"features.autoScroll": @NO, @"fun.motionBlur": @NO,
        @"animations.listStagger": @NO, @"feed.hideShop": @YES,
      },
      @"values": @{@"appearance.buttonOpacity": @"60%",
                   @"appearance.captionSize": @"Small",
                   @"fun.likeAnim": @"Classic"},
    },
    @"maxFun": @{
      @"toggles": @{
        @"fun.zeroGravity": @YES, @"fun.motionBlur": @YES,
        @"fun.promotion": @YES, @"animations.listStagger": @YES,
        @"animations.followAnim": @YES, @"animations.buttonBounce": @YES,
        @"animations.haptics": @YES, @"myname.gradientName": @YES,
        @"myname.nameBadge": @YES, @"appearance.adaptive": @YES,
        @"appearance.capsuleTabs": @YES, @"appearance.newTabBar": @YES,
        @"features.progressBar": @YES, @"features.autoScroll": @YES,
      },
      @"values": @{@"fun.likeAnim": @"Burst", @"avatar.shape": @"Hexagon"},
    },
  };
}

- (BOOL)applyPreset:(NSString *)name {
  if (![name isKindOfClass:NSString.class]) return NO;
  NSDictionary *bundle = TKSettings.presetBundles[name];
  if (![bundle isKindOfClass:NSDictionary.class]) return NO;
  NSString *oldAccent = self.accentHex;
  double oldSaturation = self.saturation;
  NSMutableDictionary *oldAppearance = [NSMutableDictionary dictionary];
  for (NSDictionary *section in TKData.sections) {
    if (![section[@"id"] isEqualToString:@"appearance"]) continue;
    for (NSDictionary *row in section[@"rows"]) {
      NSString *key = [@"appearance." stringByAppendingString:row[@"key"]];
      oldAppearance[key] = [row[@"type"] isEqualToString:@"t"]
          ? @([self boolForKey:key]) : [self stringForKey:key];
    }
  }
  [self beginBatch];
  NSDictionary *toggles = bundle[@"toggles"];
  for (NSString *key in toggles)
    if ([toggles[key] isKindOfClass:NSNumber.class])
      [self setBool:[toggles[key] boolValue] forKey:key];
  NSDictionary *values = bundle[@"values"];
  for (NSString *key in values)
    if ([values[key] isKindOfClass:NSString.class])
      [self setString:values[key] forKey:key];
  if ([bundle[@"accent"] isKindOfClass:NSString.class])
    self.accentHex = bundle[@"accent"];
  if ([bundle[@"accentName"] isKindOfClass:NSString.class])
    self.accentName = bundle[@"accentName"];
  if ([bundle[@"saturation"] isKindOfClass:NSNumber.class])
    self.saturation = [bundle[@"saturation"] doubleValue];
  [self postSettingsChanged];
  [self endBatch];
  if (![oldAccent isEqualToString:self.accentHex] ||
      oldSaturation != self.saturation) return YES;
  for (NSString *key in oldAppearance) {
    id now = [oldAppearance[key] isKindOfClass:NSNumber.class]
        ? @([self boolForKey:key]) : [self stringForKey:key];
    if (![now isEqual:oldAppearance[key]]) return YES;
  }
  return NO;
}
- (void)saveCustomPreset {
  // Beta 15: strip customPreset from the payload. Storing the whole
  // export nested the previous preset one level deeper every save,
  // growing defaults without bound.
  NSMutableDictionary *payload = [self.exportPayload mutableCopy];
  [payload removeObjectForKey:@"customPreset"];
  [self.defaults setObject:payload forKey:@"tokify.preset.custom"];
}
- (BOOL)hasCustomPreset {
  return [[self.defaults objectForKey:@"tokify.preset.custom"]
      isKindOfClass:NSDictionary.class];
}
- (BOOL)applyCustomPreset {
  id payload = [self.defaults objectForKey:@"tokify.preset.custom"];
  if (![payload isKindOfClass:NSDictionary.class]) return NO;
  NSString *oldAccent = self.accentHex;
  BOOL ok = [self importPayload:payload];
  return ok && ![oldAccent isEqualToString:self.accentHex];
}

// ------------------------------------------------------------ watch stats
// Local-only. Seen IDs are capped so the list cannot grow forever.
- (NSDictionary *)watchStats {
  double total = [self.defaults doubleForKey:@"tokify.stats.totalSeconds"];
  double longest = [self.defaults doubleForKey:@"tokify.stats.longestSeconds"];
  double start = [self.defaults doubleForKey:@"tokify.stats.sessionStart"];
  if (start > 0) {
    double current = MAX(0, NSDate.date.timeIntervalSince1970 - start);
    total += current;
    longest = MAX(longest, current);
  }
  return @{
    @"videos": @([self.defaults integerForKey:@"tokify.stats.videos"]),
    @"totalSeconds": @(total),
    @"likes": @([self.defaults integerForKey:@"tokify.stats.likes"]),
    @"longestSeconds": @(longest),
  };
}
- (void)rolloverSeenSnapshotIfNeeded {
  // Hide-already-watched uses a start-of-day snapshot, so videos seen
  // today never filter themselves out of today's feed.
  NSDateFormatter *formatter = [NSDateFormatter new];
  formatter.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
  formatter.dateFormat = @"yyyy-MM-dd";
  NSString *today = [formatter stringFromDate:NSDate.date];
  if ([[self.defaults stringForKey:@"tokify.stats.seenDay"] isEqualToString:today])
    return;
  NSArray *seen = [self.defaults arrayForKey:@"tokify.stats.seenIDs"] ?: @[];
  [self.defaults setObject:seen forKey:@"tokify.stats.seenBeforeToday"];
  [self.defaults setObject:today forKey:@"tokify.stats.seenDay"];
}
- (NSSet<NSString *> *)previouslySeenVideoIDs {
  [self rolloverSeenSnapshotIfNeeded];
  NSArray *stored = [self.defaults arrayForKey:@"tokify.stats.seenBeforeToday"];
  NSMutableSet *clean = [NSMutableSet set];
  for (id item in stored ?: @[])
    if ([item isKindOfClass:NSString.class]) [clean addObject:item];
  return clean;
}
- (void)recordVideoSeen:(NSString *)videoID {
  if (!videoID.length || videoID.length > 512) return;
  // Beta 15: in-memory set + batched persistence. Before, every new
  // model copied/scanned/rewrote an array of up to 5000 IDs in
  // defaults, on the feed pipeline.
  @synchronized (self) {
    if (!_seenCache) {
      NSArray *stored = [self.defaults arrayForKey:@"tokify.stats.seenIDs"];
      _seenCache = [NSMutableSet set];
      for (id item in stored ?: @[])
        if ([item isKindOfClass:NSString.class]) [_seenCache addObject:item];
    }
    if ([_seenCache containsObject:videoID]) return;
    [_seenCache addObject:videoID];
    if (_seenCache.count > 5000) {
      // Trim arbitrarily to 4000; stats are approximate by design.
      while (_seenCache.count > 4000)
        [_seenCache removeObject:_seenCache.anyObject];
    }
    _seenPending++;
    [self.defaults setInteger:
        [self.defaults integerForKey:@"tokify.stats.videos"] + 1
                       forKey:@"tokify.stats.videos"];
    if (_seenPending >= 25) {
      _seenPending = 0;
      [self rolloverSeenSnapshotIfNeeded];
      [self.defaults setObject:_seenCache.allObjects
                        forKey:@"tokify.stats.seenIDs"];
    }
  }
}
- (void)flushSeenIDs {
  @synchronized (self) {
    if (!_seenCache || _seenPending == 0) return;
    _seenPending = 0;
    [self.defaults setObject:_seenCache.allObjects
                      forKey:@"tokify.stats.seenIDs"];
  }
}
- (void)recordLike {
  [self.defaults setInteger:[self.defaults integerForKey:@"tokify.stats.likes"] + 1
                     forKey:@"tokify.stats.likes"];
}
- (void)statsSessionStarted {
  if ([self.defaults doubleForKey:@"tokify.stats.sessionStart"] <= 0)
    [self.defaults setDouble:NSDate.date.timeIntervalSince1970
                      forKey:@"tokify.stats.sessionStart"];
}
- (void)statsSessionEnded {
  [self flushSeenIDs];
  double start = [self.defaults doubleForKey:@"tokify.stats.sessionStart"];
  if (start <= 0) return;
  double current = MAX(0, NSDate.date.timeIntervalSince1970 - start);
  [self.defaults setDouble:[self.defaults doubleForKey:@"tokify.stats.totalSeconds"] + current
                    forKey:@"tokify.stats.totalSeconds"];
  [self.defaults setDouble:MAX([self.defaults doubleForKey:@"tokify.stats.longestSeconds"], current)
                    forKey:@"tokify.stats.longestSeconds"];
  [self.defaults removeObjectForKey:@"tokify.stats.sessionStart"];
}
- (void)resetStats {
  @synchronized (self) {
    _seenCache = nil;
    _seenPending = 0;
  }
  for (NSString *key in @[@"tokify.stats.videos", @"tokify.stats.totalSeconds",
                          @"tokify.stats.likes", @"tokify.stats.longestSeconds",
                          @"tokify.stats.seenIDs",
                          @"tokify.stats.seenBeforeToday",
                          @"tokify.stats.seenDay"])
    [self.defaults removeObjectForKey:key];
  // A live session keeps its start; only the counters reset.
}

// ------------------------------------------------------------ speed memory
- (NSNumber *)speedForCreator:(NSString *)creator {
  if (!creator.length) return nil;
  NSDictionary *map = [self.defaults dictionaryForKey:@"tokify.speedByCreator"];
  id value = map[creator];
  if (![value isKindOfClass:NSNumber.class]) return nil;
  double speed = [value doubleValue];
  return (isfinite(speed) && speed >= 0.25 && speed <= 3) ? value : nil;
}
- (void)rememberSpeed:(float)speed forCreator:(NSString *)creator {
  if (!creator.length || !isfinite(speed) || speed < 0.25 || speed > 3)
    return;
  NSMutableDictionary *map =
      [[self.defaults dictionaryForKey:@"tokify.speedByCreator"] mutableCopy]
      ?: [NSMutableDictionary dictionary];
  map[creator] = @(speed);
  while (map.count > 200) [map removeObjectForKey:map.allKeys.firstObject];
  [self.defaults setObject:map forKey:@"tokify.speedByCreator"];
}
- (void)clearSpeedMemory {
  [self.defaults removeObjectForKey:@"tokify.speedByCreator"];
}

// -------------------------------------------------------------- bookmarks
- (NSArray<NSDictionary *> *)bookmarks {
  NSArray *stored = [self.defaults arrayForKey:@"tokify.bookmarks"];
  NSMutableArray *clean = [NSMutableArray array];
  for (id item in stored ?: @[]) {
    if (![item isKindOfClass:NSDictionary.class]) continue;
    // Beta 15: sanitize fields like import does. A stored NSNumber
    // author/caption crashed .length / label / URL code in the sheet.
    NSMutableDictionary *bookmark = [NSMutableDictionary dictionary];
    for (NSString *field in @[@"link", @"author", @"caption", @"note"])
      if ([item[field] isKindOfClass:NSString.class] &&
          [item[field] length] <= 2000)
        bookmark[field] = item[field];
    if ([item[@"savedAt"] isKindOfClass:NSNumber.class])
      bookmark[@"savedAt"] = item[@"savedAt"];
    if (bookmark.count) [clean addObject:bookmark];
    if (clean.count >= 500) break;
  }
  return clean;
}
- (void)addBookmark:(NSDictionary *)bookmark {
  if (![bookmark isKindOfClass:NSDictionary.class]) return;
  // Rebuild clean: non-plist values throw in setObject:forKey:.
  NSMutableDictionary *cleanBookmark = [NSMutableDictionary dictionary];
  for (NSString *field in @[@"link", @"author", @"caption", @"note"])
    if ([bookmark[field] isKindOfClass:NSString.class] &&
        [bookmark[field] length] <= 2000)
      cleanBookmark[field] = bookmark[field];
  if ([bookmark[@"savedAt"] isKindOfClass:NSNumber.class])
    cleanBookmark[@"savedAt"] = bookmark[@"savedAt"];
  if (!cleanBookmark.count) return;
  bookmark = cleanBookmark;
  NSMutableArray *all = [self.bookmarks mutableCopy];
  // Same link twice is one bookmark; refresh it to the top instead.
  NSString *link = bookmark[@"link"];
  if ([link isKindOfClass:NSString.class] && link.length)
    for (NSDictionary *old in [all copy])
      if ([old[@"link"] isEqualToString:link]) [all removeObject:old];
  [all insertObject:bookmark atIndex:0];
  if (all.count > 500) [all removeObjectsInRange:NSMakeRange(500, all.count - 500)];
  [self.defaults setObject:all forKey:@"tokify.bookmarks"];
}
- (void)removeBookmarkAtIndex:(NSUInteger)index {
  NSMutableArray *all = [self.bookmarks mutableCopy];
  if (index >= all.count) return;
  [all removeObjectAtIndex:index];
  [self.defaults setObject:all forKey:@"tokify.bookmarks"];
}
- (void)clearBookmarks {
  [self.defaults removeObjectForKey:@"tokify.bookmarks"];
}

- (NSDictionary *)exportPayload {
  NSMutableDictionary *toggles = [NSMutableDictionary dictionary];
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  for (NSDictionary *section in TKData.sections) {
    for (NSDictionary *row in section[@"rows"]) {
      NSString *key = [NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]];
      if ([row[@"type"] isEqualToString:@"t"]) toggles[key] = @([self boolForKey:key]);
      if ([row[@"type"] isEqualToString:@"p"]) values[key] = [self stringForKey:key];
    }
  }
  return @{@"app": @"Tokify", @"version": TKVersion, @"beta": @([[TKVersion componentsSeparatedByString:@"."].lastObject integerValue]),
           @"accent": self.accentHex, @"accentName": self.accentName,
           @"saturation": @(self.saturation), @"toggles": toggles, @"values": values,
           @"keywords": [self.defaults stringForKey:@"tokify.keywords"] ?: @"",
           @"draftNotes": [self.defaults stringForKey:@"tokify.draftNotesList"] ?: @"",
           @"commentKeywords": [self.defaults stringForKey:@"tokify.commentKeywords"] ?: @"",
           @"commentHideWords": [self.defaults stringForKey:@"tokify.commentHideWords"] ?: @"",
           @"blockedCreators": [self.defaults stringForKey:@"tokify.blockedCreators"] ?: @"",
           @"accentRecents": self.accentRecents,
           @"bookmarks": self.bookmarks,
           @"customPreset": [self.defaults objectForKey:@"tokify.preset.custom"] ?: @{}};
}

- (BOOL)importPayload:(NSDictionary *)payload {
  if (![payload isKindOfClass:NSDictionary.class]) return NO;
  [self beginBatch];
  NSDictionary *toggles = payload[@"toggles"];
  NSDictionary *values = payload[@"values"];
  if (![values isKindOfClass:NSDictionary.class]) values = @{};
  if (![toggles isKindOfClass:NSDictionary.class]) {
    [self endBatch];
    return NO;
  }
  // Only known keys are applied; anything else in the file is ignored.
  for (NSDictionary *section in TKData.sections) {
    for (NSDictionary *row in section[@"rows"]) {
      NSString *key = [NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]];
      if ([row[@"type"] isEqualToString:@"t"] && [toggles[key] isKindOfClass:NSNumber.class])
        [self setBool:[toggles[key] boolValue] forKey:key];
      if ([row[@"type"] isEqualToString:@"p"] && [values[key] isKindOfClass:NSString.class] &&
          [row[@"options"] containsObject:values[key]])
        [self setString:values[key] forKey:key];
    }
  }
  if ([payload[@"accent"] isKindOfClass:NSString.class]) self.accentHex = payload[@"accent"];
  if ([payload[@"accentName"] isKindOfClass:NSString.class]) self.accentName = payload[@"accentName"];
  if ([payload[@"saturation"] isKindOfClass:NSNumber.class]) self.saturation = [payload[@"saturation"] doubleValue];
  if ([payload[@"keywords"] isKindOfClass:NSString.class] &&
      [payload[@"keywords"] length] <= 20000)
    [self.defaults setObject:payload[@"keywords"] forKey:@"tokify.keywords"];
  if ([payload[@"draftNotes"] isKindOfClass:NSString.class] &&
      [payload[@"draftNotes"] length] <= 20000)
    [self.defaults setObject:payload[@"draftNotes"] forKey:@"tokify.draftNotesList"];
  if ([payload[@"commentKeywords"] isKindOfClass:NSString.class] &&
      [payload[@"commentKeywords"] length] <= 20000)
    [self.defaults setObject:payload[@"commentKeywords"] forKey:@"tokify.commentKeywords"];
  if ([payload[@"commentHideWords"] isKindOfClass:NSString.class] &&
      [payload[@"commentHideWords"] length] <= 20000)
    [self.defaults setObject:payload[@"commentHideWords"] forKey:@"tokify.commentHideWords"];
  if ([payload[@"blockedCreators"] isKindOfClass:NSString.class])
    [self.defaults setObject:payload[@"blockedCreators"]
                      forKey:@"tokify.blockedCreators"];
  if ([payload[@"accentRecents"] isKindOfClass:NSArray.class]) {
    NSMutableArray *clean = [NSMutableArray array];
    for (id item in payload[@"accentRecents"]) {
      NSString *hex = [TKSettings normalizedHex:item];
      if (hex && ![clean containsObject:hex]) [clean addObject:hex];
      if (clean.count >= 8) break;
    }
    [self.defaults setObject:clean forKey:@"tokify.accentRecents"];
  }
  if ([payload[@"bookmarks"] isKindOfClass:NSArray.class]) {
    NSMutableArray *clean = [NSMutableArray array];
    for (id item in payload[@"bookmarks"]) {
      if (![item isKindOfClass:NSDictionary.class]) continue;
      NSMutableDictionary *bookmark = [NSMutableDictionary dictionary];
      for (NSString *field in @[@"link", @"author", @"caption", @"note"])
        if ([item[field] isKindOfClass:NSString.class] &&
            [item[field] length] <= 2000)
          bookmark[field] = item[field];
      if ([item[@"savedAt"] isKindOfClass:NSNumber.class])
        bookmark[@"savedAt"] = item[@"savedAt"];
      if (bookmark.count) [clean addObject:bookmark];
      if (clean.count >= 500) break;
    }
    [self.defaults setObject:clean forKey:@"tokify.bookmarks"];
  }
  if ([payload[@"customPreset"] isKindOfClass:NSDictionary.class]) {
    // Rebuild from known shapes only: arbitrary nested JSON must
    // never reach defaults (non-plist values crash setObject:).
    NSDictionary *preset = payload[@"customPreset"];
    NSMutableDictionary *cleanPreset = [NSMutableDictionary dictionary];
    if ([preset[@"toggles"] isKindOfClass:NSDictionary.class]) {
      NSMutableDictionary *t = [NSMutableDictionary dictionary];
      for (id k in preset[@"toggles"])
        if ([k isKindOfClass:NSString.class] &&
            [preset[@"toggles"][k] isKindOfClass:NSNumber.class])
          t[k] = preset[@"toggles"][k];
      cleanPreset[@"toggles"] = t;
    }
    if ([preset[@"values"] isKindOfClass:NSDictionary.class]) {
      NSMutableDictionary *v = [NSMutableDictionary dictionary];
      for (id k in preset[@"values"])
        if ([k isKindOfClass:NSString.class] &&
            [preset[@"values"][k] isKindOfClass:NSString.class] &&
            [preset[@"values"][k] length] <= 200)
          v[k] = preset[@"values"][k];
      cleanPreset[@"values"] = v;
    }
    if (cleanPreset.count)
      [self.defaults setObject:cleanPreset forKey:@"tokify.preset.custom"];
  }
  [self invalidateCacheForKey:nil];
  @synchronized (self) {
    _accentCache = nil;
    _saturationCached = NO;
  }
  [self postSettingsChanged];
  [self endBatch];
  return YES;
}

- (NSString *)shareCode {
  NSData *data = [NSJSONSerialization dataWithJSONObject:self.exportPayload options:0 error:nil];
  if (!data) return @"";
  return [@"TOKIFY-" stringByAppendingString:[data base64EncodedStringWithOptions:0]];
}
- (BOOL)importShareCode:(NSString *)code {
  if (![code isKindOfClass:NSString.class] || code.length > 2000000)
    return NO;
  NSString *clean = [code stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if ([clean.uppercaseString hasPrefix:@"TOKIFY-"]) clean = [clean substringFromIndex:7];
  NSData *data = [[NSData alloc] initWithBase64EncodedString:clean options:0];
  if (!data) return NO;
  id payload = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
  return [self importPayload:payload];
}

- (void)resetAll {
  for (NSDictionary *section in TKData.sections)
    for (NSDictionary *row in section[@"rows"])
      [self.defaults removeObjectForKey:[self fullKey:[NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]]]];
  for (NSString *key in @[@"tokify.accent", @"tokify.accentName", @"tokify.saturation",
                          @"tokify.keywords", @"tokify.draftNotesList",
                          @"tokify.commentKeywords", @"tokify.commentHideWords",
                          @"tokify.blockedCreators", @"tokify.accentRecents",
                          @"tokify.speedByCreator", @"tokify.overlayPosition",
                          @"tokify.preset.custom"])
    [self.defaults removeObjectForKey:key];
  [self invalidateCacheForKey:nil];
  @synchronized (self) {
    _accentCache = nil;
    _saturationCached = NO;
  }
  [self postSettingsChanged];
  // tokify.whatsNew.seen is deliberately kept: resetting settings is not an update.
  // Bookmarks and watch stats are user data, not settings; they survive a
  // reset (About > Reset watch stats clears the counters).
}
@end
