#import "TKSettings.h"
#import "TKData.h"

NSString *const TKVersion = @"1.0.0-beta.3";

@implementation TKSettings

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
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
}
- (NSString *)stringForKey:(NSString *)key {
  id stored = [self.defaults objectForKey:[self fullKey:key]];
  if ([stored isKindOfClass:NSString.class]) return stored;
  id def = [self defaultForKey:key];
  return [def isKindOfClass:NSString.class] ? def : @"";
}
- (void)setString:(NSString *)value forKey:(NSString *)key {
  [self.defaults setObject:value ?: @"" forKey:[self fullKey:key]];
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
}

- (NSString *)accentHex {
  return [self.defaults stringForKey:@"tokify.accent"] ?: @"#8fe3a8";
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
  NSString *clean = [hex stringByReplacingOccurrencesOfString:@"#" withString:@""];
  [[NSScanner scannerWithString:clean] scanHexInt:&value];
  return [UIColor colorWithRed:((value >> 16) & 0xFF) / 255.0
                         green:((value >> 8) & 0xFF) / 255.0
                          blue:(value & 0xFF) / 255.0 alpha:1];
}
- (UIColor *)accentColor { return [TKSettings colorFromHex:self.accentHex]; }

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
  return @{@"app": @"Tokify", @"version": TKVersion, @"beta": @3,
           @"accent": self.accentHex, @"accentName": self.accentName,
           @"saturation": @(self.saturation), @"toggles": toggles, @"values": values,
           @"keywords": [self.defaults stringForKey:@"tokify.keywords"] ?: @"",
           @"draftNotes": [self.defaults stringForKey:@"tokify.draftNotesList"] ?: @""};
}

- (BOOL)importPayload:(NSDictionary *)payload {
  if (![payload isKindOfClass:NSDictionary.class]) return NO;
  NSDictionary *toggles = payload[@"toggles"];
  NSDictionary *values = payload[@"values"];
  if (![toggles isKindOfClass:NSDictionary.class]) return NO;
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
                          @"tokify.keywords", @"tokify.draftNotesList"])
    [self.defaults removeObjectForKey:key];
  // tokify.whatsNew.seen is deliberately kept: resetting settings is not an update.
}
@end
