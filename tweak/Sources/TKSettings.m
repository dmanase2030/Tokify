#import "TKSettings.h"
#import "TKData.h"

NSString *const TKVersion = @"1.0.0-beta.14";

@interface TKSettings ()
+ (NSDictionary *)themePacks;
+ (NSString *)normalizedHex:(NSString *)hex;
@end

@implementation TKSettings {
  NSInteger _batchDepth;
  BOOL _batchDirty;
}
- (void)postSettingsChanged {
  if (_batchDepth > 0) { _batchDirty = YES; return; }
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
}
- (void)beginBatch { _batchDepth++; }
- (void)endBatch {
  if (_batchDepth > 0) _batchDepth--;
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
        @"description": @"Search all 111 settings from the top bar. The keyboard and your place stay while you type."},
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
  NSArray<NSString *> *parts = [key componentsSeparatedByString:@"."];
  if (parts.count != 2) return nil;
  for (NSDictionary *section in TKData.sections) {
    if (![section[@"id"] isEqualToString:parts[0]]) continue;
    for (NSDictionary *row in section[@"rows"])
      if ([row[@"key"] isEqualToString:parts[1]]) return row[@"default"];
  }
  return nil;
}

- (BOOL)boolForKey:(NSString *)key {
  id stored = [self.defaults objectForKey:[self fullKey:key]];
  if ([stored isKindOfClass:NSNumber.class]) return [stored boolValue];
  id def = [self defaultForKey:key];
  return [def isKindOfClass:NSNumber.class] ? [def boolValue] : NO;
}
- (void)setBool:(BOOL)value forKey:(NSString *)key {
  [self.defaults setBool:value forKey:[self fullKey:key]];
  [self postSettingsChanged];
}
- (NSString *)stringForKey:(NSString *)key {
  id stored = [self.defaults objectForKey:[self fullKey:key]];
  if ([stored isKindOfClass:NSString.class]) return stored;
  id def = [self defaultForKey:key];
  return [def isKindOfClass:NSString.class] ? def : @"";
}
- (void)setString:(NSString *)value forKey:(NSString *)key {
  [self.defaults setObject:value ?: @"" forKey:[self fullKey:key]];
  [self postSettingsChanged];
}

- (NSString *)accentHex {
  NSString *stored = [self.defaults stringForKey:@"tokify.accent"];
  NSString *clean = [TKSettings normalizedHex:stored];
  if (!clean) return @"#8fe3a8"; // never black/white from a bad value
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
      return restored;
    }
  }
  return clean;
}
- (void)setAccentHex:(NSString *)accentHex {
  [self.defaults setObject:accentHex forKey:@"tokify.accent"];
}
- (NSString *)accentName {
  return [self.defaults stringForKey:@"tokify.accentName"] ?: @"Mint";
}
- (void)setAccentName:(NSString *)accentName {
  [self.defaults setObject:accentName forKey:@"tokify.accentName"];
}
- (double)saturation {
  id stored = [self.defaults objectForKey:@"tokify.saturation"];
  return [stored isKindOfClass:NSNumber.class] ? [stored doubleValue] : 100;
}
- (void)setSaturation:(double)saturation {
  [self.defaults setDouble:MAX(0, MIN(200, saturation)) forKey:@"tokify.saturation"];
}

+ (NSArray<NSArray<NSString *> *> *)accents {
  return @[@[@"Mint", @"#8fe3a8"], @[@"Pink", @"#ff5c8a"], @[@"Cyan", @"#25f4ee"],
           @[@"Red", @"#fe2c55"], @[@"Purple", @"#b388ff"], @[@"Amber", @"#ffc24b"],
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
  [self.defaults setObject:self.exportPayload forKey:@"tokify.preset.custom"];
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
  [self postSettingsChanged];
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
  if (!videoID.length) return;
  [self rolloverSeenSnapshotIfNeeded];
  NSMutableArray *seen = [[self.defaults arrayForKey:@"tokify.stats.seenIDs"]
      mutableCopy] ?: [NSMutableArray array];
  if ([seen containsObject:videoID]) return;
  [seen addObject:videoID];
  if (seen.count > 5000)
    [seen removeObjectsInRange:NSMakeRange(0, seen.count - 4000)];
  [self.defaults setObject:seen forKey:@"tokify.stats.seenIDs"];
  [self.defaults setInteger:[self.defaults integerForKey:@"tokify.stats.videos"] + 1
                     forKey:@"tokify.stats.videos"];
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
  for (NSString *key in @[@"tokify.stats.videos", @"tokify.stats.totalSeconds",
                          @"tokify.stats.likes", @"tokify.stats.longestSeconds",
                          @"tokify.stats.seenIDs"])
    [self.defaults removeObjectForKey:key];
  // A live session keeps its start; only the counters reset.
}

// ------------------------------------------------------------ speed memory
- (NSNumber *)speedForCreator:(NSString *)creator {
  if (!creator.length) return nil;
  NSDictionary *map = [self.defaults dictionaryForKey:@"tokify.speedByCreator"];
  id value = map[creator];
  return [value isKindOfClass:NSNumber.class] ? value : nil;
}
- (void)rememberSpeed:(float)speed forCreator:(NSString *)creator {
  if (!creator.length || speed <= 0) return;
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
  for (id item in stored ?: @[])
    if ([item isKindOfClass:NSDictionary.class]) [clean addObject:item];
  return clean;
}
- (void)addBookmark:(NSDictionary *)bookmark {
  if (![bookmark isKindOfClass:NSDictionary.class]) return;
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
  if ([payload[@"keywords"] isKindOfClass:NSString.class])
    [self.defaults setObject:payload[@"keywords"] forKey:@"tokify.keywords"];
  if ([payload[@"draftNotes"] isKindOfClass:NSString.class])
    [self.defaults setObject:payload[@"draftNotes"] forKey:@"tokify.draftNotesList"];
  if ([payload[@"commentKeywords"] isKindOfClass:NSString.class])
    [self.defaults setObject:payload[@"commentKeywords"] forKey:@"tokify.commentKeywords"];
  if ([payload[@"commentHideWords"] isKindOfClass:NSString.class])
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
        if ([item[field] isKindOfClass:NSString.class])
          bookmark[field] = item[field];
      if ([item[@"savedAt"] isKindOfClass:NSNumber.class])
        bookmark[@"savedAt"] = item[@"savedAt"];
      if (bookmark.count) [clean addObject:bookmark];
    }
    [self.defaults setObject:clean forKey:@"tokify.bookmarks"];
  }
  if ([payload[@"customPreset"] isKindOfClass:NSDictionary.class] &&
      [payload[@"customPreset"] count])
    [self.defaults setObject:payload[@"customPreset"] forKey:@"tokify.preset.custom"];
  [self postSettingsChanged];
  [self endBatch];
  return YES;
}

- (NSString *)shareCode {
  NSData *data = [NSJSONSerialization dataWithJSONObject:self.exportPayload options:0 error:nil];
  return [@"TOKIFY-" stringByAppendingString:[data base64EncodedStringWithOptions:0]];
}
- (BOOL)importShareCode:(NSString *)code {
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
  // tokify.whatsNew.seen is deliberately kept: resetting settings is not an update.
  // Bookmarks and watch stats are user data, not settings; they survive a
  // reset (About > Reset watch stats clears the counters).
}
@end
