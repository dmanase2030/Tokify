#import "TKFeatures.h"
#import "TKSettings.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#import <Photos/Photos.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <string.h>
#import <stdlib.h>
#import <math.h>

static void TKFeaturesScheduleApply(void);
static void TKReapplyThrottled(void);

// ---------------------------------------------------------------- settings

static void TKToast(NSString *message);
static BOOL TKOn(NSString *key) { return [TKSettings.shared boolForKey:key]; }

// Launch safety (beta 5 crash fix): nothing Tokify does at launch may
// take TikTok down. Every install step and hot-path hook is wrapped so
// an exception is logged and swallowed, and view-hierarchy surgery
// waits until the app has been active for a couple of seconds (the
// splash screen is not the time to remove tab bar controllers).
static NSTimeInterval TKFirstActiveTime;
static BOOL TKLaunchSettled(void) {
  return TKFirstActiveTime > 0 &&
         NSDate.date.timeIntervalSince1970 - TKFirstActiveTime > 2.0;
}
static void TKCrumb(NSString *event);
static void TKGuarded(NSString *step, void (^work)(void)) {
  @try { work(); }
  @catch (NSException *e) {
    NSLog(@"[Tokify] %@ failed: %@ %@", step, e.name, e.reason);
    TKCrumb([NSString stringWithFormat:@"guarded %@ failed: %@", step, e.name]);
  }
}
static NSString *TKPick(NSString *key) { return [TKSettings.shared stringForKey:key]; }

// Beta 15 crash forensics: a persisted ring of the last 40 significant
// events (launch, stage, menu, settings change, apply, background).
// Written only on those events, never per scroll/frame, capped and
// @try-guarded so forensics can never be the crash. After a crash the
// ring survives in Documents and shows in About > Diagnostics.
static NSMutableArray<NSString *> *TKBreadcrumbs;
static NSTimeInterval TKLastApplyTime;
static NSString *TKBreadcrumbPath(void) {
  return [NSHomeDirectory() stringByAppendingPathComponent:
      @"Documents/tokify-breadcrumbs.txt"];
}
static void TKCrumb(NSString *event) {
  if (!event.length) return;
  @synchronized (TKSettings.shared) {
    @try {
      if (!TKBreadcrumbs) {
        NSString *old = [NSString stringWithContentsOfFile:TKBreadcrumbPath()
            encoding:NSUTF8StringEncoding error:nil];
        TKBreadcrumbs = old.length
            ? [[old componentsSeparatedByString:@"\n"] mutableCopy]
            : [NSMutableArray array];
        [TKBreadcrumbs removeObject:@""];
      }
      NSDateFormatter *fmt = [NSDateFormatter new];
      fmt.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
      fmt.dateFormat = @"HH:mm:ss";
      [TKBreadcrumbs addObject:[NSString stringWithFormat:@"%@ %@",
          [fmt stringFromDate:NSDate.date], event]];
      while (TKBreadcrumbs.count > 40)
        [TKBreadcrumbs removeObjectAtIndex:0];
      [[TKBreadcrumbs componentsJoinedByString:@"\n"]
          writeToFile:TKBreadcrumbPath() atomically:YES
             encoding:NSUTF8StringEncoding error:nil];
    } @catch (NSException *e) { /* forensics must never crash */ }
  }
}
// Beta 13: the accent TikTok sees. Saturation scales the accent's HSB
// saturation, so the Saturation slider and theme packs change TikTok's
// tinted UI too, not only the menu preview.
static UIColor *TKAppearanceAccent(void) {
  // Beta 23: cached by hex+saturation signature. Colour apply is
  // instant now (fast path on selection, no menu-close debounce),
  // and this is read by every tinted surface on every apply.
  static UIColor *cached;
  static NSString *cachedSig;
  NSString *sig = [NSString stringWithFormat:@"%@|%.1f",
      TKSettings.shared.accentHex, TKSettings.shared.saturation];
  if (cached && [cachedSig isEqualToString:sig]) return cached;
  UIColor *accent = TKSettings.shared.accentColor;
  double saturation = TKSettings.shared.saturation;
  UIColor *result = accent;
  if (saturation != 100) {
    CGFloat hue = 0, sat = 0, bright = 0, alpha = 0;
    if ([accent getHue:&hue saturation:&sat brightness:&bright alpha:&alpha]) {
      sat = MAX(0, MIN(1, sat * saturation / 100.0));
      result = [UIColor colorWithHue:hue saturation:sat
                          brightness:bright alpha:alpha];
    }
  }
  cached = result;
  cachedSig = sig;
  return result;
}
static UIColor *TKOnAccentInk(UIColor *accent) {
  CGFloat r = 0, g = 0, b = 0, a = 0;
  [accent getRed:&r green:&g blue:&b alpha:&a];
  // WCAG relative luminance, not a rough average: mid-luminance
  // accents (pink/blue) were getting white ink that washed out.
  double lin[3] = {r, g, b};
  for (int i = 0; i < 3; i++)
    lin[i] = lin[i] <= 0.03928 ? lin[i] / 12.92
                               : pow((lin[i] + 0.055) / 1.055, 2.4);
  double lum = 0.2126 * lin[0] + 0.7152 * lin[1] + 0.0722 * lin[2];
  double onWhite = 1.05 / (lum + 0.05);
  double onBlack = (lum + 0.05) / 0.05;
  return onBlack >= onWhite ? [UIColor colorWithWhite:0.05 alpha:1]
                            : UIColor.whiteColor;
}
// Beta 19 colour engine: ONE accent source (theme pack / custom hex,
// saturation-scaled) and named variants, so every surface — tab bar,
// top tabs, rail, follow, rings, progress, caption, comment sheet,
// Tokify entries, toast — derives from the same colour with the same
// contrast rules on dark feed and light inbox/settings alike.
static UIColor *TKAccentAlpha(CGFloat alpha) {
  return [TKAppearanceAccent() colorWithAlphaComponent:alpha];
}
static UIColor *TKAccentOnLight(void) {
  // Accent as text/icon on a light surface (inbox, settings): darken
  // until it reads, instead of pastel-on-white.
  UIColor *accent = TKAppearanceAccent();
  CGFloat h = 0, s = 0, b = 0, a = 0;
  if (![accent getHue:&h saturation:&s brightness:&b alpha:&a])
    return accent;
  return [UIColor colorWithHue:h saturation:MAX(s, 0.68)
                    brightness:MIN(b, 0.50) alpha:1];
}
static UIColor *TKAccentOnDark(void) {
  UIColor *accent = TKAppearanceAccent();
  CGFloat h = 0, s = 0, b = 0, a = 0;
  if (![accent getHue:&h saturation:&s brightness:&b alpha:&a])
    return accent;
  return [UIColor colorWithHue:h saturation:s
                    brightness:MAX(b, 0.72) alpha:1];
}

// Beta 9 reliability: per-group apply with crash isolation. Before a
// risky apply group runs, its name is written to a marker file; the
// marker is cleared when the whole apply finishes. If the app dies
// mid-apply (EXC_BAD_ACCESS / UIKit abort, which @try cannot catch),
// the next launch finds the marker, turns ONLY that group's toggles
// off, and toasts which one — instead of crashing every time Dieu
// flips a switch, or pausing every feature in whole-app safe mode.
static NSMutableDictionary<NSString *, NSNumber *> *TKGroupFired;
static NSMutableDictionary<NSString *, NSNumber *> *TKGroupSkipped;
static NSString *TKLastAppliedGroup;
static NSMutableArray<NSString *> *TKAutoDisabled;
// Beta 16: first offence quarantines ONLY the crashing group for one
// launch (toggles stay on); a second launch crash in the same group
// disables just the most recently changed toggle in it. Whole-app
// safe mode no longer stacks on top of a recovered group.
static NSMutableSet<NSString *> *TKQuarantinedGroups;
static NSString *TKRecoveredGroup;
static NSString *TKRecoveryMessage;
static BOOL TKLaunchSequencing = YES;
static BOOL TKMenuPresented;
static BOOL TKApplyPending;
static NSInteger TKScheduleGeneration;
static void TKCountGroup(NSMutableDictionary *table, NSString *group) {
  if (!table || !group) return;
  table[group] = @([(NSNumber *)table[group] integerValue] + 1);
}
static NSString *TKMarkerPath(void) {
  return [NSHomeDirectory() stringByAppendingPathComponent:
      @"Documents/tokify-apply-marker.txt"];
}
static void TKMarkerWrite(NSString *group) {
  NSString *body = [NSString stringWithFormat:@"%@\n%f", group,
      NSDate.date.timeIntervalSince1970];
  [body writeToFile:TKMarkerPath() atomically:YES
           encoding:NSUTF8StringEncoding error:nil];
}
static void TKMarkerClear(void) {
  [NSFileManager.defaultManager removeItemAtPath:TKMarkerPath() error:nil];
}
// Group -> toggles auto-disabled if that group crashed the app.
static NSDictionary<NSString *, NSArray<NSString *> *> *TKGroupKeys(void) {
  return @{
    @"tabBar": @[@"feed.hideShop", @"appearance.capsuleTabs",
                 @"appearance.newTabBar", @"appearance.adaptive",
                 @"appearance.bgAccent", @"appearance.coloursAccent"],
    // Beta 14: split so one crash cannot turn off every hide toggle.
    @"hideChrome": @[@"hide.hideRail", @"hide.hideCaption",
                     @"hide.hideTabs", @"feed.hideLive",
                     @"feed.hideSuggested"],
    @"walkStyle": @[@"feed.translucentComments",
                    @"accessibility.highContrast",
                    @"appearance.captionBackground"],
    @"progress": @[@"features.progressBar", @"features.bookmarkChip"],
    @"overlay": @[@"fun.showClock", @"fun.showBattery"],
    @"gestures": @[@"playback.holdSpeed", @"playback.seekGestures",
                   @"playback.volumeGesture", @"hide.cleanMode",
                   @"features.videoInfo", @"hide.screenshotMode"],
    @"reminder": @[@"creator.uploadReminder"],
    @"feedScroll": @[@"fun.motionBlur", @"features.autoScroll"],
  };
}
static void TKRecoverFromApplyCrash(void) {
  NSString *body = [NSString stringWithContentsOfFile:TKMarkerPath()
      encoding:NSUTF8StringEncoding error:nil];
  if (!body.length) return;
  TKMarkerClear();
  NSArray<NSString *> *lines = [body componentsSeparatedByString:@"\n"];
  NSString *group = lines.firstObject ?: @"";
  NSTimeInterval at = lines.count > 1 ? lines[1].doubleValue : 0;
  if (!group.length || !TKGroupKeys()[group]) return;
  // Beta 16: a leftover marker means the previous process died inside
  // this exact group (clean resign/background/terminate clear it, and
  // each group clears its own marker when it finishes) — whenever
  // Dieu reopens, not only within 10 minutes. First offence: pause
  // ONLY this group for this launch, toggles stay ON. That is the
  // fix for "everything turn off": previously one crash flipped up
  // to six toggles off AND safe mode paused the rest, and the next
  // group to crash flipped six more. Second launch crash in the
  // same group: turn off just the most recently changed toggle in
  // it (the one Dieu just put on), or its on-toggles if unknown.
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  NSString *offenceKey = [@"tokify.groupOffence." stringByAppendingString:group];
  NSInteger offences = [defaults integerForKey:offenceKey] + 1;
  [defaults setInteger:offences forKey:offenceKey];
  TKRecoveredGroup = group;
  if (!TKQuarantinedGroups) TKQuarantinedGroups = [NSMutableSet set];
  [TKQuarantinedGroups addObject:group];
  if (!TKAutoDisabled) TKAutoDisabled = [NSMutableArray array];
  if (offences >= 2) {
    NSString *lastChanged = [defaults stringForKey:@"tokify.lastChangedKey"];
    NSTimeInterval changedAt = [defaults doubleForKey:@"tokify.lastChangedAt"];
    NSArray<NSString *> *keys = TKGroupKeys()[group] ?: @[];
    BOOL targeted = lastChanged && [keys containsObject:lastChanged] &&
        at - changedAt < 86400 && [TKSettings.shared boolForKey:lastChanged];
    for (NSString *key in keys) {
      if (targeted && ![key isEqualToString:lastChanged]) continue;
      if ([TKSettings.shared boolForKey:key]) {
        [defaults setBool:NO
                   forKey:[@"tokify." stringByAppendingString:key]];
        [TKAutoDisabled addObject:key];
      }
    }
    [defaults setObject:[NSString stringWithFormat:@"%@ at %@",
        group, [NSDateFormatter localizedStringFromDate:
            [NSDate dateWithTimeIntervalSince1970:at]
            dateStyle:NSDateFormatterShortStyle
            timeStyle:NSDateFormatterShortStyle]]
                 forKey:@"tokify.lastAutoDisable"];
    TKRecoveryMessage = [NSString stringWithFormat:
        @"Tokify turned off %@ after it crashed twice. "
        @"Everything else stayed on. Retry in About > Diagnostics.",
        TKAutoDisabled.count
            ? [TKAutoDisabled componentsJoinedByString:@", "] : group];
  } else {
    TKRecoveryMessage = [NSString stringWithFormat:
        @"Tokify paused the %@ group this launch after a crash. "
        @"Your toggles stayed on.", group];
  }
  [defaults synchronize];
  [TKSettings.shared invalidateAllCaches];
  NSLog(@"[Tokify] apply crash recovered: group %@ offence %ld "
        @"quarantined, auto-disabled %@",
        group, (long)offences, TKAutoDisabled);
  TKCrumb([NSString stringWithFormat:
      @"recovered group %@ offence %ld disabled %@",
      group, (long)offences,
      TKAutoDisabled.count
          ? [TKAutoDisabled componentsJoinedByString:@","]
          : @"none"]);
}
BOOL TKFeaturesHasRecovery(void) {
  return TKQuarantinedGroups.count > 0 || TKAutoDisabled.count > 0;
}
void TKFeaturesRetryRecovery(void) {
  // One-tap retry from Diagnostics: re-enable what recovery turned
  // off, lift the quarantine, clear offences, apply again.
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  for (NSString *key in TKAutoDisabled ?: @[])
    [defaults setBool:YES forKey:[@"tokify." stringByAppendingString:key]];
  for (NSString *group in TKQuarantinedGroups ?: @[])
    [defaults removeObjectForKey:
        [@"tokify.groupOffence." stringByAppendingString:group]];
  [defaults synchronize];
  [TKSettings.shared invalidateAllCaches];
  TKAutoDisabled = [NSMutableArray array];
  TKQuarantinedGroups = [NSMutableSet set];
  TKRecoveredGroup = nil;
  TKRecoveryMessage = nil;
  TKCrumb(@"recovery retry tapped");
  TKToast(@"Tokify: paused group retried, settings back on");
  TKFeaturesScheduleApply();
}
static void TKApplyGroup(NSString *group, void (^work)(void)) {
  TKLastAppliedGroup = group;
  if ([TKQuarantinedGroups containsObject:group]) {
    if (!TKGroupSkipped) TKGroupSkipped = [NSMutableDictionary dictionary];
    TKCountGroup(TKGroupSkipped, group);
    if (TKLaunchSequencing)
      TKCrumb([NSString stringWithFormat:@"group %@ quarantined, skipped", group]);
    NSLog(@"[Tokify] apply group %@ quarantined this launch, skipped", group);
    return;
  }
  if (TKLaunchSequencing)
    TKCrumb([NSString stringWithFormat:@"group %@ start", group]);
  @try {
    TKMarkerWrite(group);
    work();
    if (!TKGroupFired) TKGroupFired = [NSMutableDictionary dictionary];
    TKCountGroup(TKGroupFired, group);
    // Survived a launch apply: the group is proven, forget offences.
    if (TKLaunchSequencing)
      [NSUserDefaults.standardUserDefaults removeObjectForKey:
          [@"tokify.groupOffence." stringByAppendingString:group]];
  } @catch (NSException *e) {
    if (!TKGroupSkipped) TKGroupSkipped = [NSMutableDictionary dictionary];
    TKCountGroup(TKGroupSkipped, group);
    NSLog(@"[Tokify] apply group %@ failed: %@ %@", group, e.name, e.reason);
    TKCrumb([NSString stringWithFormat:@"group %@ failed %@", group, e.name]);
  }
  TKMarkerClear();
  if (TKLaunchSequencing)
    TKCrumb([NSString stringWithFormat:@"group %@ done", group]);
}

// Crash-loop safe mode (beta 5, redone beta 22): @try/@catch cannot
// catch EXC_BAD_ACCESS, stack overflow or UIKit inconsistency
// aborts, so a launch that dies inside the launch window must not
// repeat the same work next time. Beta 22: the persisted flag is
// checked and armed in the constructor BEFORE any hook installs
// (beta 21 armed it on didBecomeActive, after ctor hook installs,
// so a splash crash never triggered safe mode — Dieu: "not even
// safe mode"). A launch that finds the flag set installs nothing
// except menu-entry hooks/gestures. 15s stable after first active
// (or a clean resign/background) clears it, so safe mode never
// persists past one surviving launch.
static BOOL TKSafeMode;
static BOOL TKSafeModeAnnounced;
BOOL TKFeaturesSafeMode(void) { return TKSafeMode; }

// Beta 7 staged launch (crash fix redo): launch work no longer fires in
// one block. Stage 1 = menu entries + gestures (Tweak.x), stage 2 = tab
// bar, stage 3 = hierarchy walks/hide, stage 4 = gestures/overlay/
// reminder. Each stage is logged, so the timing of any crash names the
// stage. First launch of a new Tokify version pauses stages 2-4 until
// the menu is opened once or 30s of stable runtime, whichever first.
static NSInteger TKStage;
static NSMutableArray<NSString *> *TKHookLog;
static NSInteger TKDetectRail, TKDetectCaption, TKDetectTopTabs;
static NSInteger TKHideTopTabsHidden, TKHideRailHidden, TKHideCaptionHidden;
static NSInteger TKDetectTabBar, TKDetectCustomTabBar, TKDetectShopHidden;
// Beta 21 (Dieu's beta 19 Diagnostics): last apply ran during launch
// sequencing, before feed chrome existed, then menu-open deferred
// everything — so rail/caption/top-tabs read 0 even though the feed
// screenshot showed them. Keep the last FEED apply as its own
// snapshot; a non-feed/menu apply never overwrites it with zeros.
static NSInteger TKFeedSnapRail, TKFeedSnapCaption, TKFeedSnapTopTabs;
static NSInteger TKFeedSnapTabItems, TKFeedSnapShopHidden;
static NSTimeInterval TKFeedSnapTime;
static BOOL TKLastApplyWasFeed;
static NSString *TKShopReason;
static NSMutableDictionary<NSString *, NSNumber *> *TKFeedListByClass;
static NSInteger TKModelsSeen;
static NSInteger TKAutoAdvanceCount;
static NSString *TKAutoAdvanceMethod;
static NSString *TKSettingsSeen;
static NSInteger TKEntrySettingsInjected, TKEntryDrawerInjected;
// Beta 13 appearance counters: proof in Diagnostics that Appearance
// landed in TikTok itself, not only in Tokify's menu.
static NSInteger TKAppearTabTinted, TKAppearRailTinted, TKAppearTopTinted;
static NSInteger TKAppearLightTinted;
static NSInteger TKAppearCaptions, TKAppearAvatars, TKAppearFollow;
static NSInteger TKAppearProfileGrids;
static void TKLogHook(NSString *entry) {
  if (!TKHookLog) TKHookLog = [NSMutableArray array];
  if (TKHookLog.count < 40) [TKHookLog addObject:entry];
}
static NSInteger TKHooksInstalled;
static NSInteger TKHooksSkipped;
static NSInteger TKFeedListsSeen;
static NSInteger TKApplyCount;
static BOOL TKPlayerSeen;
static BOOL TKUpdateLaunch;
static BOOL TKUpdatePaused;
static BOOL TKUpdateAnnounced;
NSInteger TKFeaturesStage(void) { return TKStage; }
BOOL TKFeaturesUpdatePaused(void) { return TKUpdatePaused; }
static void TKApplyTabBar(void);
static void TKInstallGestures(void);
static void TKApplyUploadReminder(BOOL mayRequestPermission);
static void TKAdvanceStage(NSInteger stage);
static void TKDetectUpdateLaunch(void) {
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  NSString *last = [defaults stringForKey:@"tokify.lastVersion"];
  if (![last isEqualToString:TKVersion]) {
    TKUpdateLaunch = YES;
    // Beta 17: a new version may fix the crashing group (auto-scroll
    // in beta 16), so offences do not carry across updates. Dieu can
    // turn the feature back on and it gets a clean first offence;
    // quarantine/auto-disable within this version still protect him.
    for (NSString *group in TKGroupKeys())
      [defaults removeObjectForKey:
          [@"tokify.groupOffence." stringByAppendingString:group]];
    // Beta 16: never stack update pause on a recovered crash group —
    // quarantine already isolates the suspect; pausing everything
    // else is what read as "everything turn off".
    TKUpdatePaused = TKRecoveredGroup == nil;
    [defaults setObject:TKVersion forKey:@"tokify.lastVersion"];
    [defaults synchronize];
    NSLog(@"[Tokify] first launch of %@ (was %@): stages 2-4 paused "
          @"until menu opened or 30s stable", TKVersion, last ?: @"none");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(30 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      if (!TKUpdatePaused) return;
      TKUpdatePaused = NO;
      NSLog(@"[Tokify] update pause cleared (30s stable)");
      TKAdvanceStage(2);
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(),
          ^{ TKAdvanceStage(3); });
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(4 * NSEC_PER_SEC)), dispatch_get_main_queue(),
          ^{ TKAdvanceStage(4); });
    });
  }
}
void TKFeaturesMenuOpened(void) {
  TKMenuPresented = YES;
  TKCrumb(@"menu opened");
  if (!TKUpdatePaused) return;
  TKUpdatePaused = NO;
  NSLog(@"[Tokify] update pause cleared (menu opened)");
  // Beta 16: one stage at a time with real pauses between, even on
  // the menu-open fast path — back-to-back stages meant a crash
  // could not be attributed and groups piled onto a settling feed.
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(2); });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(3); });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(5.5 * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(4); });
}
void TKFeaturesMenuClosed(void) {
  TKMenuPresented = NO;
  TKCrumb(@"menu closed");
  NSLog(@"[Tokify] menu closed");
  TKApplyPending = NO;
  // Beta 11: ALWAYS apply on menu close, not only when a change was
  // marked pending — toggles flipped in the menu must land in TikTok
  // even if some path forgot to mark pending. Also guarantee stages
  // finish: menu open cleared the update pause, so advance any stage
  // that has not run yet, then apply once the menu window is gone.
  if (!TKSafeMode && TKStage < 4) {
    // Spaced, not all at once (beta 16 launch sequencing).
    if (TKStage < 2) TKAdvanceStage(2);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(3); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(4); });
  }
  // Beta 23: colour (and everything else) lands the moment the
  // menu closes — next runloop, no 0.35s debounce. Font felt
  // instant; colour now does too.
  dispatch_async(dispatch_get_main_queue(), ^{
    TKGuarded(@"applyAfterMenuClose", ^{ TKFeaturesApply(); });
  });
  if (TKRecoveryMessage) TKToast(TKRecoveryMessage);
}
static void TKLaunchFlagClear(NSString *why) {
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  if (![defaults boolForKey:@"tokify.launch.inProgress"]) return;
  [defaults setBool:NO forKey:@"tokify.launch.inProgress"];
  [defaults synchronize];
  NSLog(@"[Tokify] launch flag cleared (%@)", why);
}
// Beta 22: checked and armed in the CONSTRUCTOR, before any hook,
// font or settings work. Beta 21 armed this on first didBecomeActive
// — after every hook was already installed in the ctor — so a splash
// crash (Dieu's beta 21 video, ~2s) never armed it, safe mode never
// triggered, and every relaunch repeated the crash. Now: a launch
// that finds the flag set installs NOTHING except menu-entry hooks;
// every launch arms it first, so any death before the stable clear
// is caught next time.
static void TKLaunchFlagCheckAndArm(void) {
  NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  BOOL wasArmed = [defaults boolForKey:@"tokify.launch.inProgress"];
  if (wasArmed) {
    TKSafeMode = YES;
    TKUpdatePaused = NO; // never stack update pause on safe mode
    NSLog(@"[Tokify] SAFE MODE: previous launch died before stable "
          @"clear; installing menu entry only");
    TKCrumb(@"safe mode entered (previous launch died)");
  }
  // First launch of a new version: extra-cautious delays, decided
  // from one cheap defaults read. TKDetectUpdateLaunch (deferred)
  // does the bookkeeping later.
  NSString *last = [defaults stringForKey:@"tokify.lastVersion"];
  if (![last isEqualToString:TKVersion]) {
    TKUpdateLaunch = YES;
    if (!TKSafeMode) TKUpdatePaused = YES;
  }
  [defaults setBool:YES forKey:@"tokify.launch.inProgress"];
  [defaults setDouble:now forKey:@"tokify.launch.timestamp"];
  [defaults synchronize];
  TKCrumb([NSString stringWithFormat:
      @"launch flag armed (safe mode %@, update %@)",
      TKSafeMode ? @"ON" : @"off", TKUpdateLaunch ? @"yes" : @"no"]);
}
static void TKLaunchFlagScheduleStableClear(void) {
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    TKLaunchFlagClear(@"15s stable");
    TKCrumb(@"launch stable, flag cleared");
  });
}

// Last seen global playback-speed picker value (speed memory watches for
// deliberate changes). Declared here: first assigned in TKRememberDate.
static NSString *TKLastGlobalSpeed;

// Screenshot mode session (beta 4): hides rail/caption/tabs/top bar/tab
// bar/progress until two-finger tap or the 30s safety
// auto-restore. Distinct from clean mode; reuses the same hide machinery.
static BOOL TKScreenshotOn;
static NSInteger TKScreenshotToken;
static void TKSetScreenshotMode(BOOL on);
static void TKBookmarkCurrent(void);
static void TKRefreshCurrentVideo(void);
static void TKUpdateOverlay(void);
static void TKInstallProfileTabPress(void);
static void TKInjectSettingsEntry(UIViewController *vc);

static void TKInjectSideDrawerEntry(UIViewController *vc);
// Entry associated-object keys, declared early for viewDidAppear gating.
static const void *TKSettingsEntryKey = &TKSettingsEntryKey;
static const void *TKDrawerEntryKey = &TKDrawerEntryKey;

static BOOL TKIsTokifyView(UIView *view) {
  // Our own windows sit above UIWindowLevelNormal; never restyle them.
  // Beta 15: this runs in hot hooks, so keep it O(1)-ish: window level
  // first (covers menu/progress/overlay), then a short ancestor check.
  if (!view) return NO;
  if (view.window && view.window.windowLevel > UIWindowLevelNormal) return YES;
  int hops = 0;
  for (UIView *v = view; v && hops < 5; v = v.superview, hops++)
    if ([NSStringFromClass(v.class) hasPrefix:@"TK"]) return YES;
  return NO;
}

static UIWindow *TKAppWindow(void) {
  for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
    if (![scene isKindOfClass:UIWindowScene.class]) continue;
    for (UIWindow *window in ((UIWindowScene *)scene).windows)
      if (window.windowLevel == UIWindowLevelNormal && !window.hidden) return window;
  }
  return nil;
}

static void TKToast(NSString *message) {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKToast(message); });
    return;
  }
  UIWindow *window = TKAppWindow();
  if (!window || !message.length) return;
  // Beta 17: compact rounded card above the tab bar, not the old
  // full-width single-line banner (sizeToFit made long recovery
  // messages wider than the screen, clipped at both edges in Dieu's
  // beta 16 video). Text wraps fully; one toast at a time.
  for (UIView *old in [window.subviews copy])
    if (old.tag == 0x544B54) [old removeFromSuperview];
  UIColor *accent = TKAppearanceAccent();
  UIView *card = [UIView new];
  card.tag = 0x544B54;
  // Beta 23: dark card, white text, accent border. Accent-fill with
  // computed ink washed out on light surfaces (Midnight pale blue
  // toast was white-on-white over Dieu's profile screenshot).
  card.backgroundColor = [UIColor colorWithWhite:0.07 alpha:0.94];
  card.layer.borderWidth = 1;
  card.layer.borderColor = [accent colorWithAlphaComponent:0.65].CGColor;
  card.layer.cornerRadius = 18;
  card.layer.cornerCurve = kCACornerCurveContinuous;
  card.layer.shadowColor = UIColor.blackColor.CGColor;
  card.layer.shadowOpacity = 0.35;
  card.layer.shadowRadius = 12;
  card.layer.shadowOffset = CGSizeMake(0, 4);
  card.userInteractionEnabled = NO;
  card.translatesAutoresizingMaskIntoConstraints = NO;
  UILabel *label = [UILabel new];
  label.text = message;
  label.font = [UIFont systemFontOfSize:13.5 weight:UIFontWeightSemibold];
  label.textColor = UIColor.whiteColor;
  label.textAlignment = NSTextAlignmentCenter;
  label.numberOfLines = 0;
  label.lineBreakMode = NSLineBreakByWordWrapping;
  label.translatesAutoresizingMaskIntoConstraints = NO;
  [card addSubview:label];
  [window addSubview:card];
  [NSLayoutConstraint activateConstraints:@[
    [card.centerXAnchor constraintEqualToAnchor:window.centerXAnchor],
    [card.leadingAnchor constraintGreaterThanOrEqualToAnchor:
        window.leadingAnchor constant:24],
    [card.trailingAnchor constraintLessThanOrEqualToAnchor:
        window.trailingAnchor constant:-24],
    [card.widthAnchor constraintLessThanOrEqualToConstant:340],
    [card.bottomAnchor constraintEqualToAnchor:
        window.safeAreaLayoutGuide.bottomAnchor constant:-92],
    [label.leadingAnchor constraintEqualToAnchor:card.leadingAnchor
                                        constant:16],
    [label.trailingAnchor constraintEqualToAnchor:card.trailingAnchor
                                         constant:-16],
    [label.topAnchor constraintEqualToAnchor:card.topAnchor constant:11],
    [label.bottomAnchor constraintEqualToAnchor:card.bottomAnchor
                                       constant:-11],
  ]];
  card.alpha = 0;
  card.transform = CGAffineTransformMakeTranslation(0, 8);
  // Long messages stay up long enough to read.
  NSTimeInterval hold = MIN(5.0, MAX(2.2, message.length / 28.0));
  [UIView animateWithDuration:0.25 animations:^{
    card.alpha = 1;
    card.transform = CGAffineTransformIdentity;
  } completion:^(BOOL done) {
    [UIView animateWithDuration:0.3 delay:hold options:0 animations:^{
      card.alpha = 0;
    } completion:^(BOOL done2) { [card removeFromSuperview]; }];
  }];
}

void TKFeaturesAnnounceSafeMode(void) {
  if (!TKSafeMode || TKSafeModeAnnounced) return;
  TKSafeModeAnnounced = YES;
  NSLog(@"[Tokify] safe mode toast shown");
  TKToast(@"Tokify safe mode: features paused. Menu is in "
          @"TikTok Settings / side drawer");
}

void TKFeaturesAnnounceUpdatePause(void) {
  if (!TKUpdatePaused || TKUpdateAnnounced || TKSafeMode) return;
  TKUpdateAnnounced = YES;
  NSLog(@"[Tokify] update-pause toast shown");
  TKToast(@"Tokify updated: open the menu in TikTok Settings "
          @"or the side drawer to start features");
}

static void TKAdvanceStage(NSInteger stage) {
  if (TKSafeMode || TKStage >= stage) return;
  if (UIApplication.sharedApplication.applicationState ==
      UIApplicationStateBackground) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(stage); });
    return;
  }
  if (TKUpdatePaused && stage >= 2) {
    // Wait for menu-open / 30s-stable to clear the pause, then retry.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(stage); });
    return;
  }
  TKStage = stage;
  NSLog(@"[Tokify] stage %ld", (long)stage);
  TKCrumb([NSString stringWithFormat:@"stage %ld", (long)stage]);
  // Beta 16: groups run one at a time with pauses between during
  // launch, each marker-written before and cleared after (TKApplyGroup),
  // so a launch crash names exactly one group and the feed settles
  // between surgeries.
  if (stage == 2) {
    TKApplyGroup(@"tabBar", ^{ TKApplyTabBar(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKApplyGroup(@"gestures", ^{ TKInstallProfileTabPress(); });
    });
  } else if (stage == 3) {
    TKGuarded(@"stage3.apply", ^{ TKFeaturesApply(); });
  } else if (stage == 4) {
    TKApplyGroup(@"gestures", ^{ TKInstallGestures(); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKApplyGroup(@"overlay", ^{ TKUpdateOverlay(); });
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2.4 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKApplyGroup(@"reminder", ^{ TKApplyUploadReminder(NO); });
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(3.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKGuarded(@"stage4.apply", ^{ TKFeaturesApply(); });
      TKLaunchSequencing = NO;
      TKCrumb(@"launch sequencing done");
    });
  }
}

void TKFeaturesMenuEntriesReady(void) {
  // Beta 12: floating button removed at Dieu's request. Menu access is
  // the Settings header card, side-drawer row (both injected from
  // viewDidAppear, allowed in safe mode / update pause) and the open
  // gesture. Install gestures at stage 1 — not stage 4 — so shake /
  // two-finger / profile long-press work even when features are paused.
  // Migrate a stored "Floating button" opener to Shake.
  if ([TKPick(@"features.openGesture") isEqualToString:@"Floating button"]) {
    [NSUserDefaults.standardUserDefaults setObject:@"Shake"
        forKey:@"tokify.features.openGesture"];
    NSLog(@"[Tokify] open gesture migrated Floating button -> Shake");
  }
  if (TKStage < 1) TKStage = 1;
  TKGuarded(@"stage1.gestures", ^{ TKInstallGestures(); });
  if (TKRecoveryMessage) TKToast(TKRecoveryMessage);
  NSLog(@"[Tokify] stage 1: menu entries ready, opener %@",
        TKPick(@"features.openGesture"));
}

// Swizzle helper: exchanges implementations only when both sides exist.
static BOOL TKSwizzle(Class cls, SEL original, SEL replacement, BOOL classMethod) {
  if (!cls) return NO;
  Method a = classMethod ? class_getClassMethod(cls, original)
                         : class_getInstanceMethod(cls, original);
  Method b = classMethod ? class_getClassMethod(cls, replacement)
                         : class_getInstanceMethod(cls, replacement);
  if (!a || !b) {
    TKHooksSkipped++;
    TKLogHook([NSString stringWithFormat:@"SKIP missing %@ %@",
        NSStringFromClass(cls), NSStringFromSelector(original)]);
    NSLog(@"[Tokify] hook skipped (missing method): %@ %@",
          NSStringFromClass(cls), NSStringFromSelector(original));
    return NO;
  }
  if (method_getNumberOfArguments(a) != method_getNumberOfArguments(b)) {
    TKHooksSkipped++;
    NSLog(@"[Tokify] hook skipped (arg count): %@ %@",
          NSStringFromClass(cls), NSStringFromSelector(original));
    return NO;
  }
  // Return + argument type classes must match, or the replacement would
  // corrupt the call. First char of each type encoding is enough here.
  {
    char ra[8] = {0}, rb[8] = {0};
    method_getReturnType(a, ra, sizeof(ra));
    method_getReturnType(b, rb, sizeof(rb));
    // Beta 11: skip type qualifiers (r/o/n/N/R/V) and treat signed /
    // unsigned / BOOL-char spellings as the same class — Swift and
    // TikTok-internal methods were being rejected on spelling alone.
    BOOL (^sameType)(const char *, const char *) =
        ^BOOL(const char *x, const char *y) {
      while (*x && strchr("ronNRV", *x)) x++;
      while (*y && strchr("ronNRV", *y)) y++;
      if (*x == *y) return YES;
      const char *ints = "cCsSiIlLqQB";
      return *x && *y && strchr(ints, *x) && strchr(ints, *y);
    };
    BOOL typesOK = sameType(ra, rb);
    for (unsigned i = 2; typesOK && i < method_getNumberOfArguments(a); i++) {
      char ta[16] = {0}, tb[16] = {0};
      method_getArgumentType(a, i, ta, sizeof(ta));
      method_getArgumentType(b, i, tb, sizeof(tb));
      typesOK = sameType(ta, tb);
    }
    if (!typesOK) {
      TKHooksSkipped++;
      TKLogHook([NSString stringWithFormat:@"SKIP type %@ %@",
          NSStringFromClass(cls), NSStringFromSelector(original)]);
      NSLog(@"[Tokify] hook skipped (type mismatch): %@ %@",
            NSStringFromClass(cls), NSStringFromSelector(original));
      return NO;
    }
  }
  if (method_getImplementation(a) == method_getImplementation(b)) return YES;
  // Always write on the target class only, never exchange in place:
  // the replacement may live on a shared superclass/category (e.g. the
  // NSObject feed-filter category hooked onto several response classes),
  // and exchanging would rewrite it for every other class.
  Class target = classMethod ? object_getClass(cls) : cls;
  IMP originalIMP = method_getImplementation(a);
  if (class_addMethod(target, original, method_getImplementation(b),
                      method_getTypeEncoding(b))) {
    // Original was inherited; replacement now shadows it locally and
    // the replacement selector reaches the inherited implementation.
    class_replaceMethod(target, replacement, originalIMP,
                        method_getTypeEncoding(a));
  } else {
    IMP replaced = class_replaceMethod(target, original,
                                       method_getImplementation(b),
                                       method_getTypeEncoding(b));
    class_replaceMethod(target, replacement,
                        replaced ?: originalIMP, method_getTypeEncoding(a));
  }
  TKHooksInstalled++;
  TKLogHook([NSString stringWithFormat:@"OK %@ %@",
      NSStringFromClass(cls), NSStringFromSelector(original)]);
  NSLog(@"[Tokify] hook installed: %@ %@",
        NSStringFromClass(cls), NSStringFromSelector(original));
  return YES;
}

static id TKSafeKV(id object, NSString *key) {
  if (!object || !key) return nil;
  @try {
    return [object valueForKey:key];
  } @catch (NSException *e) {
    return nil;
  }
}

// ------------------------------------------------------- exact-count memory
// Raw counts seen in feed models, keyed by their abbreviated label text
// ("12.4K"). A label is only rewritten when its text maps to exactly one
// raw value, so a wrong number is never shown.
static NSMutableDictionary<NSString *, NSNumber *> *TKExactCounts;
static NSMutableSet<NSString *> *TKAmbiguousCounts;

static NSString *TKAbbreviated(long long value) {
  if (value < 1000) return [NSString stringWithFormat:@"%lld", value];
  double scaled = value;
  NSString *suffix = @"K";
  if (value >= 1000000) { scaled = value / 1000000.0; suffix = @"M"; }
  else scaled = value / 1000.0;
  if (scaled >= 100) return [NSString stringWithFormat:@"%.0f%@", scaled, suffix];
  NSString *text = [NSString stringWithFormat:@"%.1f%@", scaled, suffix];
  return [text stringByReplacingOccurrencesOfString:@".0" withString:@""];
}

static void TKRememberCount(id raw) {
  if (![raw isKindOfClass:NSNumber.class] || !TKExactCounts) return;
  long long value = [raw longLongValue];
  if (value < 1000) return;
  NSString *key = TKAbbreviated(value);
  NSNumber *existing = TKExactCounts[key];
  if (existing && existing.longLongValue != value) {
    [TKAmbiguousCounts addObject:key];
    [TKExactCounts removeObjectForKey:key];
  } else if (![TKAmbiguousCounts containsObject:key]) {
    TKExactCounts[key] = @(value);
  }
}

// Upload dates learned from feed models, keyed by author + description
// (and description alone). A date is only shown on an unambiguous match,
// so a wrong date is never displayed next to a username.
static NSMutableDictionary<NSString *, NSNumber *> *TKDateByKey;
static NSMutableSet<NSString *> *TKAmbiguousDates;

static void TKRememberDate(NSString *key, NSNumber *time) {
  if (!key.length || !time) return;
  if (!TKDateByKey) {
    TKDateByKey = [NSMutableDictionary dictionary];
    TKAmbiguousDates = [NSMutableSet set];
    TKLastGlobalSpeed = TKPick(@"playback.speed");
  }
  NSNumber *existing = TKDateByKey[key];
  if (existing && llabs(existing.longLongValue - time.longLongValue) > 60) {
    [TKAmbiguousDates addObject:key];
    [TKDateByKey removeObjectForKey:key];
  } else if (![TKAmbiguousDates containsObject:key]) {
    TKDateByKey[key] = time;
  }
}

static NSString *TKAuthorName(id aweme) {
  id author = TKSafeKV(aweme, @"author");
  for (NSString *key in @[@"uniqueId", @"nickname", @"shortId"]) {
    id value = TKSafeKV(author, key);
    if ([value isKindOfClass:NSString.class] && [value length])
      return [[value stringByReplacingOccurrencesOfString:@"@" withString:@""]
          lowercaseString];
  }
  return nil;
}

static NSString *TKAwemeDescription(id aweme) {
  for (NSString *key in @[@"desc", @"caption"]) {
    id value = TKSafeKV(aweme, key);
    if ([value isKindOfClass:NSString.class] && [value length]) return value;
  }
  return nil;
}

// Video identity learned from feed models, for bookmarks. Keyed by
// caption; ambiguous captions are dropped so a bookmark never carries
// another video's link.
static NSMutableDictionary<NSString *, NSDictionary *> *TKVideoByCaption;
static NSMutableSet<NSString *> *TKAmbiguousCaptions;

static NSString *TKAwemeID(id aweme) {
  for (NSString *key in @[@"itemID", @"awemeId", @"aweme_id", @"itemId"]) {
    id value = TKSafeKV(aweme, key);
    if ([value isKindOfClass:NSString.class] && [value length] &&
        [[value stringByTrimmingCharactersInSet:
            NSCharacterSet.decimalDigitCharacterSet] length] == 0)
      return value;
    if ([value isKindOfClass:NSNumber.class] && [value longLongValue] > 0)
      return [value stringValue];
  }
  return nil;
}

static NSNumber *TKAwemeDuration(id aweme) {
  id video = TKSafeKV(aweme, @"video");
  for (id source in @[video ?: NSNull.null, aweme]) {
    if (source == NSNull.null) continue;
    for (NSString *key in @[@"duration", @"durationSeconds", @"videoDuration"]) {
      id value = TKSafeKV(source, key);
      if (![value isKindOfClass:NSNumber.class]) continue;
      double seconds = [value doubleValue];
      if (seconds > 3600) seconds /= 1000.0; // milliseconds
      if (seconds > 0 && seconds < 86400) return @(seconds);
    }
  }
  return nil;
}

static void TKLearnFromAwemeLocked(id aweme);
static id TKLearnLock(void) {
  static id lock;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ lock = [NSObject new]; });
  return lock;
}
static BOOL TKLearningWanted(void) {
  // Beta 15: model learning is KVC-heavy and ran for every model in
  // every feed list. Only learn when a feature consumes it.
  return TKOn(@"features.exactCounts") || TKOn(@"features.showDate") ||
         TKOn(@"features.bookmarkChip") || TKOn(@"features.videoInfo") ||
         TKOn(@"feed.hideWatched");
}
static void TKLearnFromAweme(id aweme) {
  if (!aweme || !TKLearningWanted()) return;
  // Feed response setters can run on a background queue; the learning
  // dictionaries and stats defaults are not safe for concurrent writes.
  @synchronized (TKLearnLock()) { TKLearnFromAwemeLocked(aweme); }
}
static void TKLearnFromAwemeLocked(id aweme) {
  // Beta 15: hard caps. Unbounded learning dictionaries grew for the
  // whole session (memory pressure = jetsam that looks like a crash).
  if (TKExactCounts.count > 2000) [TKExactCounts removeAllObjects];
  if (TKAmbiguousCounts.count > 2000) [TKAmbiguousCounts removeAllObjects];
  if (TKDateByKey.count > 2000) [TKDateByKey removeAllObjects];
  if (TKAmbiguousDates.count > 2000) [TKAmbiguousDates removeAllObjects];
  if (TKVideoByCaption.count > 1000) [TKVideoByCaption removeAllObjects];
  if (TKAmbiguousCaptions.count > 1000)
    [TKAmbiguousCaptions removeAllObjects];
  NSString *videoID = TKAwemeID(aweme);
  NSString *author = TKAuthorName(aweme);
  NSString *desc = TKAwemeDescription(aweme);
  // Watch stats: distinct videos seen in the model pass (local-only).
  [TKSettings.shared recordVideoSeen:videoID ?:
      (desc ? [NSString stringWithFormat:@"%@\n%@", author ?: @"", desc] : nil)];
  if (desc) {
    if (!TKVideoByCaption) {
      TKVideoByCaption = [NSMutableDictionary dictionary];
      TKAmbiguousCaptions = [NSMutableSet set];
    }
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    if (author) info[@"author"] = author;
    info[@"caption"] = desc;
    if (videoID) info[@"id"] = videoID;
    NSNumber *duration = TKAwemeDuration(aweme);
    if (duration) info[@"duration"] = duration;
    id learnedStats = TKSafeKV(aweme, @"statistics");
    if (learnedStats) {
      NSMutableDictionary *counts = [NSMutableDictionary dictionary];
      for (NSString *key in @[@"diggCount", @"commentCount", @"shareCount",
                              @"playCount", @"collectCount"])
        if ([TKSafeKV(learnedStats, key) isKindOfClass:NSNumber.class])
          counts[key] = TKSafeKV(learnedStats, key);
      if (counts.count) info[@"counts"] = counts;
    }
    for (NSString *key in @[@"createTime", @"create_time", @"createdAt"]) {
      id value = TKSafeKV(aweme, key);
      if ([value isKindOfClass:NSNumber.class]) {
        double seconds = [value doubleValue];
        if (seconds > 1e12) seconds /= 1000.0;
        if (seconds > 1420070400 &&
            seconds < NSDate.date.timeIntervalSince1970 + 86400)
          info[@"createTime"] = @((long long)seconds);
        break;
      }
    }
    if (videoID && author)
      info[@"link"] = [NSString stringWithFormat:
          @"https://www.tiktok.com/@%@/video/%@", author, videoID];
    NSDictionary *existing = TKVideoByCaption[desc];
    if (existing && ![existing isEqualToDictionary:info]) {
      [TKAmbiguousCaptions addObject:desc];
      [TKVideoByCaption removeObjectForKey:desc];
    } else if (![TKAmbiguousCaptions containsObject:desc]) {
      TKVideoByCaption[desc] = info;
    }
  }
  id stats = TKSafeKV(aweme, @"statistics");
  if (stats) {
    for (NSString *key in @[@"diggCount", @"commentCount", @"shareCount",
                            @"playCount", @"collectCount", @"forwardCount"])
      TKRememberCount(TKSafeKV(stats, key));
  }
  NSNumber *time = nil;
  for (NSString *key in @[@"createTime", @"create_time", @"createdAt"]) {
    id value = TKSafeKV(aweme, key);
    if ([value isKindOfClass:NSNumber.class]) { time = value; break; }
  }
  if (!time) return;
  double seconds = time.doubleValue;
  if (seconds > 1e12) seconds /= 1000.0; // milliseconds
  double now = NSDate.date.timeIntervalSince1970;
  if (seconds < 1420070400 || seconds > now + 86400) return; // sane range
  NSNumber *stamp = @((long long)seconds);
  if (desc) TKRememberDate(desc, stamp);
  if (desc && author)
    TKRememberDate([author stringByAppendingFormat:@"\n%@", desc], stamp);
}

static NSString *TKRelativeDate(NSNumber *stamp) {
  double age = NSDate.date.timeIntervalSince1970 - stamp.doubleValue;
  if (age < 3600)
    return age < 120 ? @"just now"
                     : [NSString stringWithFormat:@"%dm ago", (int)(age / 60)];
  if (age < 86400)
    return [NSString stringWithFormat:@"%dh ago", (int)(age / 3600)];
  if (age < 86400 * 30)
    return [NSString stringWithFormat:@"%dd ago", (int)(age / 86400)];
  if (age < 86400 * 365)
    return [NSString stringWithFormat:@"%dmo ago", (int)(age / (86400 * 30))];
  return [NSString stringWithFormat:@"%dy ago", (int)(age / (86400 * 365))];
}

// The user's own word lists (keyword filter, comment tools), comma or
// newline separated. Empty list = the feature does nothing, ever.
static NSArray<NSString *> *TKWordList(NSString *defaultsKey) {
  NSString *raw = [NSUserDefaults.standardUserDefaults
      stringForKey:defaultsKey] ?: @"";
  NSMutableArray<NSString *> *words = [NSMutableArray array];
  NSCharacterSet *seps =
      [NSCharacterSet characterSetWithCharactersInString:@",\n"];
  for (NSString *part in [raw componentsSeparatedByCharactersInSet:seps]) {
    NSString *word = [[part stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet] lowercaseString];
    if (word.length) [words addObject:word];
  }
  return words;
}
static NSArray<NSString *> *TKActiveKeywords(void) {
  NSString *mode = TKPick(@"feed.keywordFilter");
  if ([mode isEqualToString:@"Off"]) return @[];
  NSArray<NSString *> *words = TKWordList(@"tokify.keywords");
  NSInteger cap = [mode integerValue]; // "3 words" / "10 words"
  if (cap > 0 && (NSInteger)words.count > cap)
    return [words subarrayWithRange:NSMakeRange(0, cap)];
  return words;
}

// ------------------------------------------------------------ feed filtering
// Hide LIVE / hide suggested run on the model list before TikTok renders
// it. Response classes vary by build; each is hooked only if it exists.
static NSArray *TKFilterAwemeList(NSArray *list) {
  if (![list isKindOfClass:NSArray.class]) return list;
  // Beta 15: no filter and no learning consumer = original list,
  // untouched. This hook sits on TikTok's feed pipeline.
  if (!TKLearningWanted() && !TKOn(@"feed.hideLive") &&
      !TKOn(@"feed.hideSuggested") &&
      [TKPick(@"feed.keywordFilter") isEqualToString:@"Off"] &&
      [TKPick(@"feed.hideUnder") doubleValue] <= 0 &&
      [TKPick(@"feed.hideOver") doubleValue] <= 0 &&
      !TKOn(@"feed.hideWatched") &&
      ![NSUserDefaults.standardUserDefaults
          stringForKey:@"tokify.blockedCreators"].length)
    return list;
  BOOL hideLive = TKOn(@"feed.hideLive");
  BOOL hideSuggested = TKOn(@"feed.hideSuggested");
  NSArray<NSString *> *keywords = TKActiveKeywords();
  // Beta 5 feed filters. All default off/empty; a model with no
  // discoverable duration/author/id is never dropped by these.
  double hideUnder = [TKPick(@"feed.hideUnder") doubleValue];
  double hideOver = [TKPick(@"feed.hideOver") doubleValue];
  if (hideOver > 0 && hideOver <= 10) hideOver *= 60; // minutes picker
  NSMutableSet<NSString *> *blocked = [NSMutableSet set];
  for (NSString *name in TKWordList(@"tokify.blockedCreators"))
    [blocked addObject:[name stringByReplacingOccurrencesOfString:@"@"
                                                         withString:@""]];
  NSSet<NSString *> *watched = TKOn(@"feed.hideWatched")
      ? TKSettings.shared.previouslySeenVideoIDs : nil;
  NSMutableArray *kept = [NSMutableArray arrayWithCapacity:list.count];
  for (id aweme in list) {
    TKLearnFromAweme(aweme);
    BOOL drop = NO;
    if (hideLive) {
      id isLive = TKSafeKV(aweme, @"isLive");
      id type = TKSafeKV(aweme, @"awemeType");
      if (([isLive isKindOfClass:NSNumber.class] && [isLive boolValue]) ||
          ([type isKindOfClass:NSNumber.class] && [type integerValue] == 101))
        drop = YES;
    }
    if (!drop && keywords.count) {
      NSString *haystack = [[NSString stringWithFormat:@"%@ %@",
          TKAwemeDescription(aweme) ?: @"", TKAuthorName(aweme) ?: @""]
          lowercaseString];
      for (NSString *word in keywords)
        if ([haystack containsString:word]) { drop = YES; break; }
    }
    if (!drop && (hideUnder > 0 || hideOver > 0)) {
      NSNumber *duration = TKAwemeDuration(aweme);
      if (duration) {
        if (hideUnder > 0 && duration.doubleValue < hideUnder) drop = YES;
        if (hideOver > 0 && duration.doubleValue > hideOver) drop = YES;
      }
    }
    if (!drop && blocked.count) {
      NSString *author = TKAuthorName(aweme);
      if (author && [blocked containsObject:author]) drop = YES;
    }
    if (!drop && watched.count) {
      NSString *videoID = TKAwemeID(aweme);
      NSString *desc = TKAwemeDescription(aweme);
      NSString *fallback = desc ? [NSString stringWithFormat:@"%@\n%@",
          TKAuthorName(aweme) ?: @"", desc] : nil;
      if ((videoID && [watched containsObject:videoID]) ||
          (fallback && [watched containsObject:fallback]))
        drop = YES;
    }
    if (!drop && hideSuggested) {
      NSString *name = NSStringFromClass([aweme class]);
      id suggested = TKSafeKV(aweme, @"isSuggested");
      // Reference fact: suggested big card is a model flag.
      id bigCard = TKSafeKV(aweme, @"isUserRecommendBigCard");
      if ([name containsString:@"Suggest"] ||
          ([suggested isKindOfClass:NSNumber.class] && [suggested boolValue]) ||
          ([bigCard isKindOfClass:NSNumber.class] && [bigCard boolValue]))
        drop = YES;
    }
    if (!drop) [kept addObject:aweme];
  }
  // Beta 15: original identity when nothing dropped; never hand
  // TikTok an empty list it may index into.
  if (kept.count == list.count) return list;
  if (!kept.count && list.count) return list;
  return kept;
}

@interface NSObject (TKFeedFilter)
- (void)tk_setAwemeList:(id)list;
@end
@implementation NSObject (TKFeedFilter)
- (void)tk_setAwemeList:(id)list {
  // Beta 22: this sits on TikTok's launch feed pipeline. Anything
  // that is not a plain array, and safe mode, pass straight through;
  // the probe itself is exception-guarded so forensics can never be
  // the crash.
  if (TKSafeMode || ![list isKindOfClass:NSArray.class]) {
    [self tk_setAwemeList:list];
    return;
  }
  TKFeedListsSeen++;
  // Beta 21 probe: which hooked class actually receives lists on
  // TikTok 48.1 (beta 19: 12 classes hooked, 0 lists seen).
  @try {
    @synchronized (TKLearnLock()) {
      if (!TKFeedListByClass)
        TKFeedListByClass = [NSMutableDictionary dictionary];
      NSString *cls = NSStringFromClass(self.class);
      NSNumber *seen = TKFeedListByClass[cls];
      TKFeedListByClass[cls] = @(seen.integerValue + 1);
    }
  } @catch (NSException *e) { /* probe only */ }
  id filtered = list;
  @try { filtered = TKFilterAwemeList(list); }
  @catch (NSException *e) {
    NSLog(@"[Tokify] feed filter failed: %@ %@", e.name, e.reason);
    filtered = list;
  }
  [self tk_setAwemeList:filtered];
}
@end

// ------------------------------------------------------------------ playback

static __weak AVPlayer *TKCurrentPlayer;
static BOOL TKHoldSpeedActive;
static NSTimeInterval TKLastAdvance;
static __weak AVPlayerItem *TKLastAdvancedItem;
static id TKTimeObserver;
static __weak AVPlayer *TKObservedPlayer;

static NSString *TKCurrentAuthor;
static NSDictionary *TKCurrentInfo;

static float TKDesiredRateUncached(void);
static float TKDesiredRate(void) {
  // Beta 15: setRate: is a hot hook; cache for 1s (settings cache
  // already makes reads cheap, this skips creator lookup too).
  static float cachedRate = 1.0f;
  static NSTimeInterval cachedAt;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  if (!TKHoldSpeedActive && now - cachedAt < 1.0) return cachedRate;
  float rate = TKDesiredRateUncached();
  cachedRate = rate;
  cachedAt = now;
  return rate;
}
static float TKDesiredRateUncached(void) {
  if (TKHoldSpeedActive && TKOn(@"playback.holdSpeed")) return 2.0f;
  // Speed memory: a remembered per-creator speed wins over the global
  // picker, which stays the fallback for everyone else.
  if (TKOn(@"playback.speedMemory") && TKCurrentAuthor.length) {
    NSNumber *remembered =
        [TKSettings.shared speedForCreator:TKCurrentAuthor];
    if (remembered && remembered.floatValue > 0)
      return remembered.floatValue;
  }
  NSString *speed = TKPick(@"playback.speed");
  float rate = [speed floatValue];
  return rate > 0 ? rate : 1.0f;
}

// Progress bar overlay (own window, touches only on the bar itself).
@interface TKBarWindow : UIWindow
@property (nonatomic, weak) UIView *touchView;
@property (nonatomic, weak) UIView *touchView2;
@end
@implementation TKBarWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:point withEvent:event];
  return (hit == self.touchView || hit == self.touchView2) ? hit : nil;
}
@end

static TKBarWindow *TKProgressWindow;
static UIView *TKProgressTrack;
static UIView *TKProgressRail;
static UIView *TKProgressFill;
static UIButton *TKBookmarkChip;

@interface TKProgressTarget : NSObject
@end
@implementation TKProgressTarget
- (void)bookmarkTapped { TKBookmarkCurrent(); }
- (void)scrub:(UIPanGestureRecognizer *)gesture {
  AVPlayer *player = TKCurrentPlayer;
  AVPlayerItem *item = player.currentItem;
  if (!item) return;
  double duration = CMTimeGetSeconds(item.duration);
  if (!isfinite(duration) || duration <= 0) return;
  CGPoint point = [gesture locationInView:TKProgressTrack];
  double fraction = MAX(0, MIN(1, point.x / MAX(1, TKProgressTrack.bounds.size.width)));
  [player seekToTime:CMTimeMakeWithSeconds(duration * fraction, NSEC_PER_SEC)
     toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
}
@end

static void TKEnsureProgressBar(void) {
  if (TKProgressWindow) return;
  UIWindow *app = TKAppWindow();
  if (!app) return;
  TKProgressWindow = [[TKBarWindow alloc] initWithWindowScene:app.windowScene];
  TKProgressWindow.windowLevel = UIWindowLevelNormal + 1;
  TKProgressWindow.backgroundColor = UIColor.clearColor;
  UIViewController *vc = [UIViewController new];
  vc.view.backgroundColor = UIColor.clearColor;
  TKProgressWindow.rootViewController = vc;
  CGRect bounds = app.bounds;
  TKProgressTrack = [[UIView alloc] initWithFrame:CGRectMake(
      0, bounds.size.height - 86, bounds.size.width, 14)];
  TKProgressTrack.autoresizingMask =
      UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
  TKProgressTrack.backgroundColor = UIColor.clearColor;
  TKProgressRail = [[UIView alloc]
      initWithFrame:CGRectMake(0, 11, bounds.size.width, 3)];
  TKProgressRail.autoresizingMask = UIViewAutoresizingFlexibleWidth;
  TKProgressRail.backgroundColor = [UIColor colorWithWhite:1 alpha:0.25];
  TKProgressFill = [[UIView alloc] initWithFrame:CGRectMake(0, 11, 0, 3)];
  TKProgressFill.backgroundColor = TKAppearanceAccent();
  [TKProgressTrack addSubview:TKProgressRail];
  [TKProgressTrack addSubview:TKProgressFill];
  static TKProgressTarget *target;
  if (!target) target = [TKProgressTarget new];
  [TKProgressTrack addGestureRecognizer:
      [[UIPanGestureRecognizer alloc] initWithTarget:target action:@selector(scrub:)]];
  [vc.view addSubview:TKProgressTrack];
  TKProgressWindow.touchView = TKProgressTrack;
  // Bookmark chip: small save button above the progress bar, right side.
  TKBookmarkChip = [UIButton buttonWithType:UIButtonTypeCustom];
  [TKBookmarkChip setImage:[UIImage systemImageNamed:@"bookmark.fill"]
                  forState:UIControlStateNormal];
  TKBookmarkChip.tintColor = [TKSettings colorFromHex:@"#0d1a10"];
  TKBookmarkChip.backgroundColor = TKAppearanceAccent();
  TKBookmarkChip.layer.cornerRadius = 19;
  TKBookmarkChip.layer.cornerCurve = kCACornerCurveContinuous;
  TKBookmarkChip.frame = CGRectMake(bounds.size.width - 62,
                                    bounds.size.height - 142, 46, 38);
  TKBookmarkChip.autoresizingMask =
      UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleTopMargin;
  TKBookmarkChip.accessibilityLabel = @"Bookmark this video";
  [TKBookmarkChip addTarget:target action:@selector(bookmarkTapped)
           forControlEvents:UIControlEventTouchUpInside];
  TKBookmarkChip.hidden = YES;
  [vc.view addSubview:TKBookmarkChip];
  TKProgressWindow.touchView2 = TKBookmarkChip;
  TKProgressWindow.hidden = YES;
}

static void TKLayoutProgressBar(void) {
  if (!TKProgressWindow || !TKProgressTrack) return;
  CGRect bounds = TKProgressWindow.bounds;
  NSString *style = TKPick(@"playback.progressStyle");
  CGFloat height = [style isEqualToString:@"Thick"] ? 7
                 : [style isEqualToString:@"Glow"] ? 5 : 3;
  BOOL top = [TKPick(@"playback.progressPosition") isEqualToString:@"Top"];
  CGFloat y = top ? TKProgressWindow.safeAreaInsets.top + 2
                  : bounds.size.height - 86;
  TKProgressTrack.frame = CGRectMake(0, y, bounds.size.width, 18);
  TKProgressTrack.autoresizingMask = UIViewAutoresizingFlexibleWidth |
      (top ? UIViewAutoresizingFlexibleBottomMargin
           : UIViewAutoresizingFlexibleTopMargin);
  CGFloat railY = (18 - height) / 2;
  TKProgressRail.frame = CGRectMake(0, railY, bounds.size.width, height);
  TKProgressRail.layer.cornerRadius = height / 2;
  CGRect fill = TKProgressFill.frame;
  fill.origin.y = railY;
  fill.size.height = height;
  TKProgressFill.frame = fill;
  TKProgressFill.layer.cornerRadius = height / 2;
  UIColor *colour = [TKPick(@"playback.progressColour")
      isEqualToString:@"White"] ? UIColor.whiteColor
                                : TKAppearanceAccent();
  TKProgressFill.backgroundColor = colour;
  if ([style isEqualToString:@"Glow"]) {
    TKProgressFill.layer.shadowColor = colour.CGColor;
    TKProgressFill.layer.shadowRadius = 8;
    TKProgressFill.layer.shadowOpacity = 0.9;
    TKProgressFill.layer.shadowOffset = CGSizeZero;
  } else {
    TKProgressFill.layer.shadowOpacity = 0;
  }
}

static void TKUpdateProgress(void) {
  BOOL show = TKOn(@"features.progressBar") && TKCurrentPlayer &&
              TKCurrentPlayer.rate > 0 && !TKScreenshotOn;
  BOOL chip = TKOn(@"features.bookmarkChip") && !TKScreenshotOn &&
              TKCurrentPlayer != nil;
  // Beta 15: the 0.25s player tick used to walk the window for the
  // current author even with progress/chip off. Only refresh when a
  // visible consumer needs it.
  if (show || chip) TKRefreshCurrentVideo();
  if (show || chip) TKEnsureProgressBar();
  if (!TKProgressWindow) return;
  TKProgressWindow.hidden = !(show || chip);
  TKProgressTrack.hidden = !show;
  TKBookmarkChip.hidden = !chip;
  if (chip) TKBookmarkChip.backgroundColor = TKAppearanceAccent();
  if (!show) return;
  TKLayoutProgressBar();
  AVPlayerItem *item = TKCurrentPlayer.currentItem;
  double duration = item ? CMTimeGetSeconds(item.duration) : 0;
  double now = item ? CMTimeGetSeconds(item.currentTime) : 0;
  double fraction = (isfinite(duration) && duration > 0)
                        ? MAX(0, MIN(1, now / duration)) : 0;
  CGRect frame = TKProgressFill.frame;
  frame.size.width = TKProgressTrack.bounds.size.width * fraction;
  TKProgressFill.frame = frame;
}

// Advance the feed by one page: the largest vertical paging scroll view
// in the app window (AWENewFeedTableView and friends are all UIScrollView).
// Beta 24 (Dieu's beta 22 breadcrumbs: launch died inside
// "group feedScroll start", never done): this walk was the whole
// feedScroll apply, and it was unbounded — depth 14, no node budget,
// descending into every feed cell's subtree while TikTok was still
// building the feed, reading contentSize on every scroll view it met.
// An EXC_BAD_ACCESS / stack blow there is not catchable by @try.
// Now: cached weak result revalidated cheaply, iterative walk with a
// hard node budget, never descend into a scroll view's own subviews
// (cells), skip hidden/Tokify subtrees, finite-geometry checks, and
// pagingEnabled preferred so contentSize is only read on large
// candidates. Main thread only.
static __weak UIScrollView *TKCachedFeedScroll;
static NSInteger TKFeedWalkNodes;
static UIScrollView *TKFeedScrollView(void) {
  if (!NSThread.isMainThread) return nil;
  UIWindow *window = TKAppWindow();
  if (!window) return nil;
  UIScrollView *cached = TKCachedFeedScroll;
  if (cached && cached.window == window && !cached.hidden &&
      cached.bounds.size.height > 300 &&
      isfinite(cached.bounds.size.width) &&
      isfinite(cached.bounds.size.height)) {
    TKFeedWalkNodes = 0;
    return cached;
  }
  TKCachedFeedScroll = nil;
  UIScrollView *best = nil;
  CGFloat bestArea = 0;
  NSInteger budget = 2000;
  TKFeedWalkNodes = 0;
  // Iterative stack of (view, depth); subviews snapshotted so a
  // hierarchy mutation mid-walk cannot corrupt enumeration.
  NSMutableArray<UIView *> *stack = [NSMutableArray arrayWithObject:window];
  NSMutableArray<NSNumber *> *depths = [NSMutableArray arrayWithObject:@0];
  while (stack.count && budget-- > 0) {
    UIView *view = stack.lastObject;
    NSInteger depth = depths.lastObject.integerValue;
    [stack removeLastObject];
    [depths removeLastObject];
    TKFeedWalkNodes++;
    if (!view || view.hidden || view.alpha < 0.05) continue;
    if (view != window && TKIsTokifyView(view)) continue;
    BOOL isScroll = [view isKindOfClass:UIScrollView.class];
    if (isScroll && view != window) {
      UIScrollView *scroll = (UIScrollView *)view;
      CGFloat w = scroll.bounds.size.width;
      CGFloat h = scroll.bounds.size.height;
      if (isfinite(w) && isfinite(h) && h > 300 && w > 200) {
        BOOL vertical = scroll.isPagingEnabled;
        if (!vertical) {
          CGSize content = scroll.contentSize;
          vertical = isfinite(content.height) &&
                     content.height > h + 50;
        }
        CGFloat area = w * h;
        if (vertical && area > bestArea) {
          best = scroll;
          bestArea = area;
        }
      }
      // Never descend into a scroll view: its subtree is cells,
      // the huge part of the feed hierarchy, and the feed scroll
      // view itself is never nested inside another scroll view.
      continue;
    }
    if (depth >= 10) continue;
    for (UIView *sub in [view.subviews copy]) {
      [stack addObject:sub];
      [depths addObject:@(depth + 1)];
    }
  }
  if (best) TKCachedFeedScroll = best;
  return best;
}

static __weak UIViewController *TKFeedViewController;
// Beta 17 auto-scroll crash fix. Beta 16 evidence: feedScroll group
// quarantined, then features.autoScroll auto-disabled after two
// crashes. The old advance trusted a remembered feed VC (possibly
// off-screen/replaced), called an unverified scrollToNextVideo
// signature, could fire repeatedly from loop + near-end + end
// notification, and had no photo/carousel guard (Dieu's video shows
// 1/2, 2/2 photo posts). Now: main thread, app active, menu closed,
// real video item with finite duration, one advance per item with
// cooldown, VC alive and on screen, selector signature verified,
// marker+breadcrumb around the advance so any crash is attributed
// to feedScroll, paging-scroll fallback only when not dragging.
static void TKAdvanceFeed(void) {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKAdvanceFeed(); });
    return;
  }
  if (TKSafeMode || TKMenuPresented || !TKOn(@"features.autoScroll") ||
      TKOn(@"playback.loop"))
    return;
  if (UIApplication.sharedApplication.applicationState !=
      UIApplicationStateActive)
    return;
  AVPlayer *player = TKCurrentPlayer;
  AVPlayerItem *item = player.currentItem;
  if (!player || !item) return;
  double duration = CMTimeGetSeconds(item.duration);
  // Photo/carousel posts and live have no finite video duration:
  // never auto-advance them.
  if (!isfinite(duration) || duration < 0.5) return;
  if (TKLastAdvancedItem == item) return;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  if (now - TKLastAdvance < 2.5) return;
  TKLastAdvance = now;
  TKLastAdvancedItem = item;
  // Beta 21 round 3 (crashed twice again on beta 19 after the beta
  // 17 guards): the 1.5s marker window blamed feedScroll for ANY
  // death shortly after a video ended — and videos end constantly.
  // Marker now covers only the advance call itself (+0.5s settle),
  // clears only if it is still ours, the selector's return type is
  // verified void, and every advance breadcrumbs its method so the
  // next Diagnostics names exactly what ran.
  TKMarkerWrite(@"feedScroll");
  TKGuarded(@"autoScrollAdvance", ^{
    UIViewController *feedVC = TKFeedViewController;
    BOOL onScreen = feedVC && feedVC.isViewLoaded &&
        feedVC.view.window != nil && !feedVC.view.hidden &&
        feedVC.view.alpha > 0.1 && !feedVC.presentedViewController;
    Method method = feedVC ? class_getInstanceMethod(feedVC.class,
        @selector(scrollToNextVideo)) : NULL;
    char returnType[16] = {0};
    if (method) method_getReturnType(method, returnType, sizeof(returnType));
    // Only the exact no-argument void signature is safe to call blind.
    if (onScreen && method &&
        method_getNumberOfArguments(method) == 2 &&
        returnType[0] == 'v') {
      TKAutoAdvanceMethod = [NSString stringWithFormat:
          @"scrollToNextVideo on %@", NSStringFromClass(feedVC.class)];
      TKCrumb([NSString stringWithFormat:@"autoScroll advance %@",
          TKAutoAdvanceMethod]);
      ((void (*)(id, SEL))objc_msgSend)(feedVC,
          @selector(scrollToNextVideo));
      TKAutoAdvanceCount++;
      return;
    }
    UIScrollView *feed = TKFeedScrollView();
    if (!feed || feed.isDragging || feed.isDecelerating) {
      TKAutoAdvanceMethod = @"skipped (no settled feed scroll view)";
      TKCrumb(@"autoScroll skipped: no settled feed scroll view");
      return;
    }
    CGFloat page = feed.bounds.size.height;
    if (!isfinite(page) || page < 300) return;
    CGFloat target = feed.contentOffset.y + page;
    CGFloat maxOffset = feed.contentSize.height - page;
    if (!isfinite(target) || !isfinite(maxOffset)) return;
    if (target > maxOffset + 1) {
      TKAutoAdvanceMethod = @"skipped (already at last video)";
      return;
    }
    TKAutoAdvanceMethod = @"paging scroll fallback";
    TKCrumb(@"autoScroll advance paging fallback");
    [feed setContentOffset:CGPointMake(feed.contentOffset.x, target)
                  animated:YES];
    TKAutoAdvanceCount++;
  });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    NSString *body = [NSString stringWithContentsOfFile:TKMarkerPath()
        encoding:NSUTF8StringEncoding error:nil];
    if ([body hasPrefix:@"feedScroll"]) TKMarkerClear();
  });
}

static void TKVideoEnded(AVPlayerItem *item) {
  // Notification object is untyped; never message an unknown object
  // as an AVPlayerItem.
  if (![item isKindOfClass:AVPlayerItem.class]) return;
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKVideoEnded(item); });
    return;
  }
  AVPlayer *player = TKCurrentPlayer;
  if (!player || player.currentItem != item) return;
  if (TKOn(@"playback.loop")) {
    [player seekToTime:kCMTimeZero];
    [player play];
  } else if (TKOn(@"features.autoScroll")) {
    TKAdvanceFeed();
  }
}

static void TKWatchPlayer(AVPlayer *player) {
  // Beta 24 observer balance: exactly one periodic observer, always
  // removed from the player it was added to before a new one is
  // added, token nilled even if the old player already deallocated
  // (weak ref nil — its observer died with it), add guarded so a
  // tearing-down player cannot throw into tk_play.
  if (player && TKObservedPlayer == player && TKTimeObserver) return;
  if (TKObservedPlayer && TKTimeObserver)
    @try { [TKObservedPlayer removeTimeObserver:TKTimeObserver]; }
    @catch (NSException *e) { /* player already tearing down */ }
  TKTimeObserver = nil;
  TKObservedPlayer = player;
  if (!player) return;
  __weak AVPlayer *weakPlayer = player;
  @try {
    TKTimeObserver = [player addPeriodicTimeObserverForInterval:
                          CMTimeMakeWithSeconds(0.25, NSEC_PER_SEC)
        queue:dispatch_get_main_queue()
        usingBlock:^(CMTime time) {
          AVPlayer *observed = weakPlayer;
          if (!observed || observed != TKCurrentPlayer) return;
          TKUpdateProgress();
          // TikTok loops internally, so the end notification may never
          // fire; near-end + auto-scroll (and loop off) advances instead.
          AVPlayerItem *item = observed.currentItem;
          if (!item || TKOn(@"playback.loop") || !TKOn(@"features.autoScroll"))
            return;
          double duration = CMTimeGetSeconds(item.duration);
          double now = CMTimeGetSeconds(item.currentTime);
          if (isfinite(duration) && isfinite(now) && duration > 3 &&
              now > duration - 0.35 && observed.rate > 0)
            TKAdvanceFeed();
        }];
  } @catch (NSException *e) {
    TKTimeObserver = nil;
    TKCrumb([NSString stringWithFormat:
        @"watchPlayer addObserver failed: %@", e.name]);
  }
}

@interface AVPlayer (TKPlayback)
- (void)tk_play;
- (void)tk_setRate:(float)rate;
@end
@implementation AVPlayer (TKPlayback)
- (void)tk_play {
  TKCurrentPlayer = self;
  if (!TKPlayerSeen) {
    TKPlayerSeen = YES;
    // Beta 21: first playing video proves the feed settled; the
    // launch-sequencing apply ran before feed chrome existed and
    // read rail/caption/top-tabs 0. Re-apply now that it is real.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.8 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKFeaturesScheduleApply();
    });
  }
  // Beta 15: play can be called off-main; UIKit work must not run
  // there. Record now, watch/progress on main.
  if (NSThread.isMainThread) {
    TKGuarded(@"watchPlayer", ^{ TKWatchPlayer(self); });
  } else {
    __weak AVPlayer *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (weakSelf) TKGuarded(@"watchPlayer", ^{ TKWatchPlayer(weakSelf); });
    });
  }
  static const void *mutedKey = &mutedKey;
  if (TKOn(@"playback.startMuted") &&
      !objc_getAssociatedObject(self, mutedKey)) {
    objc_setAssociatedObject(self, mutedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    self.muted = YES;
  }
  [self tk_play];
  TKGuarded(@"playRate", ^{
    float desired = TKDesiredRate();
    if (desired != 1.0f) [self tk_setRate:desired];
    if (NSThread.isMainThread) TKUpdateProgress();
    else dispatch_async(dispatch_get_main_queue(),
                        ^{ TKUpdateProgress(); });
  });
}
- (void)tk_setRate:(float)rate {
  // TikTok resets rate to 1 on each video; keep the chosen speed while
  // playing, but never fight an explicit pause (rate 0).
  if (rate > 0) {
    float desired = TKDesiredRate();
    if (desired != 1.0f) rate = desired;
  }
  [self tk_setRate:rate];
}
@end

// -------------------------------------------------------------------- labels

static CGFloat TKTextScale(NSString *choice) {
  if ([choice isEqualToString:@"Small"]) return 0.85;
  if ([choice isEqualToString:@"Large"]) return 1.15;
  if ([choice isEqualToString:@"Extra large"]) return 1.3;
  return 1.0;
}

static BOOL TKAncestorClassContains(UIView *view, NSArray<NSString *> *fragments) {
  for (UIView *v = view; v; v = v.superview) {
    NSString *name = NSStringFromClass(v.class);
    for (NSString *fragment in fragments)
      if ([name containsString:fragment]) return YES;
  }
  return NO;
}

static BOOL TKForceCaptionStyle;
static const void *TKFontTransformedKey = &TKFontTransformedKey;
static NSInteger TKFontLabelsStyled;
// Beta 19 font engine. Family + text size apply across TikTok (feed,
// comments, inbox, profile, settings) because ONLY the font changes:
// text colour, shadow and background are never touched here, so the
// beta 17 ghost text (white-on-white from high-contrast, fixed in
// beta 18) cannot come back. Caption size / bold stay caption-only,
// comment size comment-only. Scale is relative to each label's own
// point size and capped, Dynamic Type traits are preserved, and a
// label already carrying our transformed font is never re-scaled.
static UIFont *TKTransformedFont(UIFont *font, UIView *label) {
  // Beta 21: setFont: is a hot hook (2079 transforms in beta 19
  // Diagnostics). Cache the font settings for 1s instead of three
  // settings reads per label, and count UNIQUE labels styled, not
  // every transform of a reused cell.
  static NSString *cachedFamily;
  static CGFloat cachedScale, cachedCaption, cachedComment;
  static BOOL cachedBold;
  static NSTimeInterval cachedAt;
  NSTimeInterval nowFont = NSDate.date.timeIntervalSince1970;
  if (nowFont - cachedAt > 1.0 || !cachedFamily) {
    cachedAt = nowFont;
    cachedFamily = TKPick(@"font.family") ?: @"System";
    cachedScale = TKTextScale(TKPick(@"font.textSize"));
    cachedCaption = TKTextScale(TKPick(@"appearance.captionSize"));
    cachedComment = TKTextScale(TKPick(@"feed.commentSize"));
    cachedBold = TKOn(@"font.boldCaptions");
  }
  NSString *family = cachedFamily;
  CGFloat scale = cachedScale;
  CGFloat captionScale = cachedCaption;
  CGFloat commentScale = cachedComment;
  BOOL boldWanted = cachedBold;
  BOOL familyWanted = family.length &&
      ![family isEqualToString:@"System"];
  if (!familyWanted && scale == 1.0 && captionScale == 1.0 &&
      commentScale == 1.0 && !boldWanted && !TKForceCaptionStyle)
    return font;
  // Never compound: if TikTok hands back the font we produced under
  // the SAME settings signature, keep it. Beta 26: if the user
  // changed family/size since, re-transform from the stored
  // original point size instead of being stuck on the old font
  // (comment cells reuse labels across font changes).
  NSString *sig = [NSString stringWithFormat:@"%@|%.2f|%.2f|%.2f|%d",
      family, scale, captionScale, commentScale, boldWanted];
  NSArray *prior = objc_getAssociatedObject(label, TKFontTransformedKey);
  CGFloat baseSize = font.pointSize;
  if ([prior isKindOfClass:NSArray.class] && prior.count == 3) {
    UIFont *already = prior[0];
    if ([font.fontName isEqualToString:already.fontName] &&
        fabs(font.pointSize - already.pointSize) < 0.01) {
      if ([prior[2] isEqualToString:sig]) return font;
      baseSize = [prior[1] doubleValue] ?: font.pointSize;
    }
  }
  // Ancestor walks only when a context-specific setting is on.
  BOOL needsContext = TKForceCaptionStyle || captionScale != 1.0 ||
      commentScale != 1.0 || boldWanted;
  BOOL captionContext = needsContext && (TKForceCaptionStyle ||
      TKAncestorClassContains(label, @[@"BottomBar", @"Desc", @"Caption",
          @"BottomInfo", @"FeedInfo", @"DescriptionBar", @"Author",
          @"UserName", @"FeedBaseBottom", @"PlayInteraction"]));
  BOOL commentContext = needsContext &&
      TKAncestorClassContains(label, @[@"Comment"]);
  if (captionContext) scale *= captionScale;
  if (commentContext) scale *= commentScale;
  scale = MAX(0.8, MIN(1.45, scale));
  BOOL bold = (boldWanted && captionContext) ||
      (font.fontDescriptor.symbolicTraits & UIFontDescriptorTraitBold);
  if (!familyWanted && scale == 1.0 &&
      !(boldWanted && captionContext && !bold))
    return font;
  CGFloat size = MAX(8, MIN(40, baseSize * scale));
  UIFont *result = nil;
  if (familyWanted)
    result = [TKSettings bundledFontForFamily:family size:size bold:bold];
  if (!result) {
    UIFontDescriptor *descriptor = font.fontDescriptor;
    if ([family isEqualToString:@"Rounded"])
      descriptor = [descriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded] ?: descriptor;
    else if ([family isEqualToString:@"Mono"])
      descriptor = [descriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignMonospaced] ?: descriptor;
    else if ([family isEqualToString:@"Serif"])
      descriptor = [descriptor fontDescriptorWithDesign:UIFontDescriptorSystemDesignSerif] ?: descriptor;
    if (boldWanted && captionContext) {
      UIFontDescriptor *bolded = [descriptor fontDescriptorWithSymbolicTraits:
          descriptor.symbolicTraits | UIFontDescriptorTraitBold];
      if (bolded) descriptor = bolded;
    }
    result = [UIFont fontWithDescriptor:descriptor size:size] ?: font;
  }
  if (result != font) {
    objc_setAssociatedObject(label, TKFontTransformedKey,
        @[result, @(baseSize), sig], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    static const void *TKFontCountedKey = &TKFontCountedKey;
    if (!objc_getAssociatedObject(label, TKFontCountedKey)) {
      objc_setAssociatedObject(label, TKFontCountedKey, @YES,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      TKFontLabelsStyled++;
    }
  }
  return result;
}

// Beta 26: comments (and much of TikTok) render through attributed
// strings — TTTAttributedLabel-style — so the setFont: hook never
// sees comment text/names/timestamps. Transform the font attribute
// runs in place, preserving every other attribute (colour, links,
// paragraph style). Ranges without a font get the view's own font
// transformed, so plain attributed text still picks the family up.
static NSAttributedString *TKTransformedAttributed(
    NSAttributedString *attr, UIView *view) {
  if (!attr.length || TKSafeMode || TKIsTokifyView(view)) return attr;
  NSString *family = TKPick(@"font.family") ?: @"System";
  BOOL familyWanted = family.length &&
      ![family isEqualToString:@"System"];
  if (!familyWanted &&
      TKTextScale(TKPick(@"font.textSize")) == 1.0 &&
      TKTextScale(TKPick(@"feed.commentSize")) == 1.0 &&
      TKTextScale(TKPick(@"appearance.captionSize")) == 1.0)
    return attr;
  NSMutableAttributedString *out = [attr mutableCopy];
  __block BOOL changed = NO;
  [attr enumerateAttribute:NSFontAttributeName
      inRange:NSMakeRange(0, attr.length) options:0
      usingBlock:^(id value, NSRange range, BOOL *stop) {
        UIFont *font = [value isKindOfClass:UIFont.class] ? value : nil;
        if (!font && [view isKindOfClass:UILabel.class])
          font = ((UILabel *)view).font;
        if (!font) return;
        UIFont *next = TKTransformedFont(font, view);
        if (next && next != font) {
          [out addAttribute:NSFontAttributeName value:next range:range];
          changed = YES;
        }
      }];
  return changed ? out : attr;
}
// Force the current font onto a comment subtree: labels (plain +
// attributed), the comment input field/view and its placeholder.
// Bounded walk; colours untouched.
static void TKForceCommentFonts(UIView *root) {
  if (!root || TKSafeMode) return;
  __block NSInteger budget = 400;
  __block void (^walk)(UIView *);
  void (^visit)(UIView *) = ^(UIView *view) {
    if (budget-- <= 0 || TKIsTokifyView(view)) return;
    @try {
      if ([view isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)view;
        if (label.attributedText.length)
          label.attributedText =
              TKTransformedAttributed(label.attributedText, label);
        else if (label.font)
          label.font = TKTransformedFont(label.font, label);
      } else if ([view isKindOfClass:UITextField.class]) {
        UITextField *field = (UITextField *)view;
        if (field.font) field.font = TKTransformedFont(field.font, field);
        if (field.attributedPlaceholder.length)
          field.attributedPlaceholder =
              TKTransformedAttributed(field.attributedPlaceholder, field);
      } else if ([view isKindOfClass:UITextView.class]) {
        UITextView *textView = (UITextView *)view;
        if (textView.attributedText.length)
          textView.attributedText =
              TKTransformedAttributed(textView.attributedText, textView);
        else if (textView.font)
          textView.font = TKTransformedFont(textView.font, textView);
      }
    } @catch (NSException *e) {}
    for (UIView *sub in [view.subviews copy]) walk(sub);
  };
  __weak __block void (^weakWalk)(UIView *) = visit;
  walk = ^(UIView *view) { weakWalk(view); };
  // visit captures walk by reference through the block variable;
  // assign before first call.
  walk(root);
}

@interface UILabel (TKLabels)
- (void)tk_setText:(NSString *)text;
- (void)tk_setFont:(UIFont *)font;
- (void)tk_setAttributedText:(NSAttributedString *)text;
@end
@interface UITextView (TKFont)
- (void)tk_fontSetAttributedText:(NSAttributedString *)text;
@end
@implementation UILabel (TKLabels)
- (void)tk_setText:(NSString *)text {
  static BOOL inHook;
  @try {
  if (!inHook && text && NSThread.isMainThread && !TKSafeMode &&
      TKOn(@"features.exactCounts") && !TKIsTokifyView(self)) {
    inHook = YES;
    NSNumber *exact = nil;
    @synchronized (TKLearnLock()) { exact = TKExactCounts[text]; }
    if (exact) {
      NSNumberFormatter *formatter = [NSNumberFormatter new];
      formatter.numberStyle = NSNumberFormatterDecimalStyle;
      NSString *formatted = [formatter stringFromNumber:exact];
      if (formatted) text = formatted;
    }
    inHook = NO;
  }
  } @catch (NSException *e) { inHook = NO; NSLog(@"[Tokify] setText: %@", e.reason); }
  [self tk_setText:text];
}
- (void)tk_setFont:(UIFont *)font {
  static BOOL inHook;
  @try {
    if (!inHook && font && NSThread.isMainThread && !TKSafeMode &&
        !TKIsTokifyView(self)) {
      inHook = YES;
      font = TKTransformedFont(font, self);
      inHook = NO;
    }
  } @catch (NSException *e) { inHook = NO; NSLog(@"[Tokify] setFont: %@", e.reason); }
  [self tk_setFont:font];
}
- (void)tk_setAttributedText:(NSAttributedString *)text {
  static BOOL inHook;
  @try {
    if (!inHook && text.length && NSThread.isMainThread) {
      inHook = YES;
      text = TKTransformedAttributed(text, self);
      inHook = NO;
    }
  } @catch (NSException *e) { inHook = NO; NSLog(@"[Tokify] setAttributedText: %@", e.reason); }
  [self tk_setAttributedText:text];
}
@end
@implementation UITextView (TKFont)
- (void)tk_fontSetAttributedText:(NSAttributedString *)text {
  static BOOL inHook;
  @try {
    if (!inHook && text.length && NSThread.isMainThread &&
        TKAncestorClassContains(self, @[@"Comment"])) {
      inHook = YES;
      text = TKTransformedAttributed(text, self);
      inHook = NO;
    }
  } @catch (NSException *e) { inHook = NO; }
  [self tk_fontSetAttributedText:text];
}
@end

// ------------------------------------------------------- confirm like/follow

static BOOL TKBypassConfirm;

@interface UIControl (TKConfirm)
- (void)tk_sendActionsForControlEvents:(UIControlEvents)events;
@end
@implementation UIControl (TKConfirm)
- (void)tk_sendActionsForControlEvents:(UIControlEvents)events {
  if (events == UIControlEventTouchUpInside && !TKBypassConfirm &&
      [self isKindOfClass:UIButton.class] && !TKIsTokifyView(self)) {
    NSString *label = [NSString stringWithFormat:@"%@ %@",
        self.accessibilityLabel ?: @"",
        self.accessibilityIdentifier ?: @""];
    NSString *kind = nil;
    if (TKOn(@"features.confirmLike") &&
        ([label containsString:@"Like"] || [label containsString:@"like"]))
      kind = @"Like this video?";
    else if (TKOn(@"features.confirmFollow") &&
             ([label containsString:@"Follow"] && ![label containsString:@"Following"]))
      kind = @"Follow this account?";
    else if (TKOn(@"privacy.confirmShare") && [label containsString:@"Share"])
      kind = @"Share this video?";
    if (kind) {
      UIWindow *window = TKAppWindow();
      UIViewController *presenter = window.rootViewController;
      while (presenter.presentedViewController)
        presenter = presenter.presentedViewController;
      if (presenter) {
        UIControl *control = self;
        UIAlertController *alert =
            [UIAlertController alertControllerWithTitle:kind message:nil
                                         preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
                                                  style:UIAlertActionStyleCancel
                                                handler:nil]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Yes"
                                                  style:UIAlertActionStyleDefault
                                                handler:^(UIAlertAction *action) {
          TKBypassConfirm = YES;
          [control sendActionsForControlEvents:UIControlEventTouchUpInside];
          TKBypassConfirm = NO;
        }]];
        [presenter presentViewController:alert animated:YES completion:nil];
        return;
      }
    }
  }
  // Watch stats: a like tap that reaches here goes through (a confirmed
  // like counts on the Yes re-send; the blocked first tap returned above).
  if (events == UIControlEventTouchUpInside &&
      [self isKindOfClass:UIButton.class] && !TKIsTokifyView(self)) {
    NSString *label = self.accessibilityLabel ?: @"";
    if (([label containsString:@"Like"] || [label containsString:@"like"]) &&
        ![label containsString:@"Unlike"] && ![label containsString:@"unlike"])
      [TKSettings.shared recordLike];
  }
  // Follow animation: spring + accent glow, never blocks the tap. When
  // confirm-follow is on, this runs on the confirmed re-send instead.
  if (events == UIControlEventTouchUpInside &&
      TKOn(@"animations.followAnim") && !TKOn(@"animations.reduceMotion") &&
      [self isKindOfClass:UIButton.class] && !TKIsTokifyView(self)) {
    NSString *label = self.accessibilityLabel ?: @"";
    if ([label containsString:@"Follow"] &&
        ![label containsString:@"Following"]) {
      UIView *button = self;
      button.layer.shadowColor = TKAppearanceAccent().CGColor;
      button.layer.shadowRadius = 10;
      button.layer.shadowOpacity = 0.9;
      button.transform = CGAffineTransformMakeScale(1.35, 1.35);
      [UIView animateWithDuration:0.45 delay:0
          usingSpringWithDamping:0.45 initialSpringVelocity:0.7 options:0
          animations:^{
            button.transform = CGAffineTransformIdentity;
            button.layer.shadowOpacity = 0;
          } completion:nil];
    }
  }
  if (events == UIControlEventTouchDown && TKOn(@"animations.buttonBounce") &&
      [self isKindOfClass:UIButton.class] && !TKIsTokifyView(self) &&
      !TKOn(@"animations.reduceMotion")) {
    [UIView animateWithDuration:0.12 animations:^{
      self.transform = CGAffineTransformMakeScale(0.88, 0.88);
    } completion:^(BOOL done) {
      [UIView animateWithDuration:0.35 delay:0
          usingSpringWithDamping:0.45 initialSpringVelocity:0.6 options:0
          animations:^{ self.transform = CGAffineTransformIdentity; }
          completion:nil];
    }];
  }
  [self tk_sendActionsForControlEvents:events];
}
@end

// ------------------------------------------------------------- Safari links

@interface UIViewController (TKSafari)
- (void)tk_presentViewController:(UIViewController *)vc
                        animated:(BOOL)animated
                      completion:(void (^)(void))completion;
- (void)tk_viewDidAppear:(BOOL)animated;
@end
@implementation UIViewController (TKSafari)
- (void)tk_presentViewController:(UIViewController *)vc
                        animated:(BOOL)animated
                      completion:(void (^)(void))completion {
  if (TKOn(@"features.safariLinks") && vc) {
    NSString *name = NSStringFromClass(vc.class);
    if ([name isEqualToString:@"SFSafariViewController"] ||
        [name isEqualToString:@"SparkViewController"]) {
      NSURL *url = nil;
      for (NSString *key in @[@"originURL", @"url", @"URL", @"initialURL", @"requestURL"]) {
        id value = TKSafeKV(vc, key);
        if ([value isKindOfClass:NSURL.class]) { url = value; break; }
        if ([value isKindOfClass:NSString.class] && [value hasPrefix:@"http"]) {
          url = [NSURL URLWithString:value];
          break;
        }
      }
      if (!url) {
        id request = TKSafeKV(vc, @"request");
        id requestURL = TKSafeKV(request, @"URL");
        if ([requestURL isKindOfClass:NSURL.class]) url = requestURL;
      }
      if (url && [url.scheme hasPrefix:@"http"]) {
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:nil];
        if (completion) completion();
        return;
      }
      // URL not discoverable: fall through and present normally.
    }
  }
  [self tk_presentViewController:vc animated:animated completion:completion];
}
- (void)tk_viewDidAppear:(BOOL)animated {
  [self tk_viewDidAppear:animated];
  if ([NSStringFromClass(self.class) containsString:@"NewFeedTableView"] ||
      [self respondsToSelector:@selector(scrollToNextVideo)])
    TKFeedViewController = self;
  // Settings entry is user-navigated and just a menu button: allowed in
  // safe mode and during update pause, no settled gate (beta 6 pill
  // could miss if detection ran too early / class name differed).
  if (![NSStringFromClass(self.class) hasPrefix:@"TK"]) {
    // Beta 15: injection detection used to scan every appearing VC
    // (settings table walk + six 6000-node drawer label searches).
    // Throttle per view controller: once per 3s, and never again
    // once both entries are in. Safe-mode entry still works: the
    // first appearance of Settings/drawer always attempts.
    static const void *TKEntryAttemptKey = &TKEntryAttemptKey;
    NSNumber *lastAttempt =
        objc_getAssociatedObject(self.view, TKEntryAttemptKey);
    NSTimeInterval nowAttempt = NSDate.date.timeIntervalSince1970;
    BOOL entriesIn =
        objc_getAssociatedObject(self.view, TKSettingsEntryKey) ||
        objc_getAssociatedObject(self.view, TKDrawerEntryKey);
    if (!entriesIn &&
        (!lastAttempt || nowAttempt - lastAttempt.doubleValue > 3.0)) {
      objc_setAssociatedObject(self.view, TKEntryAttemptKey, @(nowAttempt),
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      __weak UIViewController *weakSelf = self;
      dispatch_async(dispatch_get_main_queue(), ^{
        TKGuarded(@"settingsEntry", ^{ TKInjectSettingsEntry(weakSelf); });
        TKGuarded(@"sideDrawerEntry", ^{ TKInjectSideDrawerEntry(weakSelf); });
        // Drawer rows may only exist after its slide-in animation.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
          TKGuarded(@"sideDrawerEntryRetry",
                    ^{ TKInjectSideDrawerEntry(weakSelf); });
          // Beta 21: Settings card got no retry (drawer did) and
          // read injected 0; its table may load after viewDidAppear.
          TKGuarded(@"settingsEntryRetry",
                    ^{ TKInjectSettingsEntry(weakSelf); });
        });
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(1.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
          TKGuarded(@"settingsEntryRetry2",
                    ^{ TKInjectSettingsEntry(weakSelf); });
        });
      });
    }
  }
  if (TKSafeMode || TKUpdatePaused || TKStage < 3) return;
  if (![NSStringFromClass(self.class) hasPrefix:@"TK"]) {
    static NSTimeInterval lastApply;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (now - lastApply > 0.4) {
      lastApply = now;
      dispatch_async(dispatch_get_main_queue(), ^{
        TKFeaturesScheduleApply();
      });
    }
  }
}
@end

// ---------------------------------------------- haptics / motion / promotion

@interface UIImpactFeedbackGenerator (TKHaptics)
- (void)tk_impactOccurred;
@end
@implementation UIImpactFeedbackGenerator (TKHaptics)
- (void)tk_impactOccurred {
  if (TKOn(@"animations.haptics")) [self tk_impactOccurred];
}
@end

@interface UINotificationFeedbackGenerator (TKHaptics)
- (void)tk_notificationOccurred:(UINotificationFeedbackType)type;
@end
@implementation UINotificationFeedbackGenerator (TKHaptics)
- (void)tk_notificationOccurred:(UINotificationFeedbackType)type {
  if (TKOn(@"animations.haptics")) [self tk_notificationOccurred:type];
}
@end

@interface UISelectionFeedbackGenerator (TKHaptics)
- (void)tk_selectionChanged;
@end
@implementation UISelectionFeedbackGenerator (TKHaptics)
- (void)tk_selectionChanged {
  if (TKOn(@"animations.haptics")) [self tk_selectionChanged];
}
@end

@interface UIView (TKMotion)
+ (void)tk_animateWithDuration:(NSTimeInterval)duration
                    animations:(void (^)(void))animations;
+ (void)tk_animateWithDuration:(NSTimeInterval)duration
                    animations:(void (^)(void))animations
                    completion:(void (^)(BOOL))completion;
@end
@implementation UIView (TKMotion)
+ (void)tk_animateWithDuration:(NSTimeInterval)duration
                    animations:(void (^)(void))animations {
  if (TKOn(@"animations.reduceMotion")) duration *= 0.25;
  [self tk_animateWithDuration:duration animations:animations];
}
+ (void)tk_animateWithDuration:(NSTimeInterval)duration
                    animations:(void (^)(void))animations
                    completion:(void (^)(BOOL))completion {
  if (TKOn(@"animations.reduceMotion")) duration *= 0.25;
  [self tk_animateWithDuration:duration animations:animations completion:completion];
}
@end

@interface CADisplayLink (TKPromotion)
+ (CADisplayLink *)tk_displayLinkWithTarget:(id)target selector:(SEL)selector;
@end
@implementation CADisplayLink (TKPromotion)
+ (CADisplayLink *)tk_displayLinkWithTarget:(id)target selector:(SEL)selector {
  CADisplayLink *link = [self tk_displayLinkWithTarget:target selector:selector];
  if (TKOn(@"fun.promotion") && link) {
    if (@available(iOS 15.0, *)) {
      link.preferredFrameRateRange = CAFrameRateRangeMake(80, 120, 120);
    } else {
      link.preferredFramesPerSecond = 120;
    }
  }
  return link;
}
@end

// ------------------------------------------------------------ creator tools
// Preset hashtag sets / caption templates on the keyboard accessory bar
// of caption editors. Counts come from the picker; content is editable
// after insertion, like any typed text.

static NSArray<NSString *> *TKHashtagSets(void) {
  return @[@"#fyp #foryou #viral", @"#tokify #edit #fyp", @"#daily #vlog #fyp",
           @"#dance #trend #fyp", @"#funny #comedy #fyp", @"#food #recipe #fyp",
           @"#gaming #clips #fyp", @"#music #song #fyp"];
}
static NSArray<NSString *> *TKCaptionTemplates(void) {
  return @[@"POV: ", @"Day in my life: ", @"Wait for it... ",
           @"Rating this out of 10: ", @"Story time: ", @"Part 1: "];
}

@interface TKCreatorTarget : NSObject
@property (nonatomic, weak) UIView *editor;
@end
@implementation TKCreatorTarget
- (void)insert:(UIButton *)sender {
  NSString *text = sender.accessibilityLabel;
  if (!text) return;
  UIView *editor = self.editor;
  if ([editor isKindOfClass:UITextView.class]) {
    UITextView *textView = (UITextView *)editor;
    NSRange range = textView.selectedRange;
    NSString *current = textView.text ?: @"";
    if (range.location > current.length) range = NSMakeRange(current.length, 0);
    textView.text = [current stringByReplacingCharactersInRange:range
        withString:[text stringByAppendingString:@" "]];
    textView.selectedRange = NSMakeRange(range.location + text.length + 1, 0);
  } else if ([editor isKindOfClass:UITextField.class]) {
    UITextField *field = (UITextField *)editor;
    field.text = [(field.text ?: @"") stringByAppendingString:
        [@" " stringByAppendingString:text]];
  }
}
@end

static void TKAttachCreatorBar(UIView *editor) {
  NSString *hashtagChoice = TKPick(@"creator.hashtagSets");
  NSString *templateChoice = TKPick(@"creator.captionTemplates");
  NSInteger hashtagCount = [hashtagChoice integerValue];
  NSInteger templateCount = [templateChoice integerValue];
  if ([hashtagChoice isEqualToString:@"Unlimited"]) hashtagCount = 8;
  if (hashtagCount <= 0 && templateCount <= 0) return;
  if (![editor respondsToSelector:@selector(setInputAccessoryView:)]) return;
  // Beta 15: ONE shared target. Replacing a static target deallocated
  // the previous one while its buttons still pointed at it (dangling
  // target = crash on tap). Same class fixed for gestures below.
  static TKCreatorTarget *target;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ target = [TKCreatorTarget new]; });
  target.editor = editor;
  UIScrollView *bar = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, 390, 46)];
  bar.backgroundColor = [TKSettings colorFromHex:@"#101613"];
  bar.showsHorizontalScrollIndicator = NO;
  CGFloat x = 8;
  NSMutableArray<NSString *> *items = [NSMutableArray array];
  for (NSInteger i = 0; i < MIN(hashtagCount, (NSInteger)TKHashtagSets().count); i++)
    [items addObject:TKHashtagSets()[i]];
  for (NSInteger i = 0; i < MIN(templateCount, (NSInteger)TKCaptionTemplates().count); i++)
    [items addObject:TKCaptionTemplates()[i]];
  for (NSString *item in items) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    [button setTitle:item forState:UIControlStateNormal];
    [button setTitleColor:TKAppearanceAccent() forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    button.layer.cornerRadius = 14;
    button.accessibilityLabel = item;
    [button sizeToFit];
    CGRect frame = button.frame;
    frame.origin = CGPointMake(x, 8);
    frame.size.width += 24;
    frame.size.height = 30;
    button.frame = frame;
    x += frame.size.width + 8;
    [button addTarget:target action:@selector(insert:)
        forControlEvents:UIControlEventTouchUpInside];
    [bar addSubview:button];
  }
  bar.contentSize = CGSizeMake(x, 46);
  [(id)editor setInputAccessoryView:bar];
}

@interface UITextView (TKCreator)
- (BOOL)tk_becomeFirstResponder;
@end
@implementation UITextView (TKCreator)
- (BOOL)tk_becomeFirstResponder {
  if (!TKIsTokifyView(self)) TKAttachCreatorBar(self);
  return [self tk_becomeFirstResponder];
}
@end

@interface UITextField (TKCreator)
- (BOOL)tk_becomeFirstResponder;
@end
@implementation UITextField (TKCreator)
- (BOOL)tk_becomeFirstResponder {
  if (!TKIsTokifyView(self)) TKAttachCreatorBar(self);
  return [self tk_becomeFirstResponder];
}
@end

// ------------------------------------------------------------- scan helpers

static const void *TKOrigAlphaKey = &TKOrigAlphaKey;
static const void *TKOrigColorKey = &TKOrigColorKey;
static const void *TKOrigRadiusKey = &TKOrigRadiusKey;
static const void *TKOrigBorderKey = &TKOrigBorderKey;
static const void *TKGestureKey = &TKGestureKey;
static const void *TKOrigStyleKey = &TKOrigStyleKey;
static const void *TKStaggerKey = &TKStaggerKey;
static const void *TKCaptionTapKey = &TKCaptionTapKey;
static const void *TKCommentBgKey = &TKCommentBgKey;
static const void *TKGridOrigKey = &TKGridOrigKey;
static const void *TKTabPressKey = &TKTabPressKey;
static const void *TKCaptionBlurKey = &TKCaptionBlurKey;
static const void *TKCaptionOrigBgKey = &TKCaptionOrigBgKey;
static const void *TKOrigTintKey = &TKOrigTintKey;
static const void *TKOrigTextKey = &TKOrigTextKey;
static const void *TKOrigImageKey = &TKOrigImageKey;
static const void *TKOrigFontKey = &TKOrigFontKey;
static const void *TKOrigShadowKey = &TKOrigShadowKey;
static const void *TKOrigTitleKey = &TKOrigTitleKey;
static const void *TKOrigBgKey = &TKOrigBgKey;
static const void *TKOrigOpacityKey = &TKOrigOpacityKey;
// Beta 15: distinct keys per purpose. Sharing TKOrigStyleKey between
// the 9-element tab-bar array and 5-element container arrays could
// read past the end; TKOrigColorKey held both UIColor and
// UIRefreshControl on scroll views.
static const void *TKTabBarStyleKey = &TKTabBarStyleKey;
static const void *TKContainerStyleKey = &TKContainerStyleKey;
static const void *TKRefreshControlKey = &TKRefreshControlKey;

// Beta 13 appearance restore plumbing. Every TikTok view Tokify
// recolours remembers its original tint/text/image/font/background
// once; turning the setting off (or back to default) restores it, so
// Appearance never permanently stains TikTok.
static void TKStoreOnce(UIView *view, const void *key, id value) {
  if (!objc_getAssociatedObject(view, key))
    objc_setAssociatedObject(view, key, value ?: NSNull.null,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}
static id TKStored(UIView *view, const void *key) {
  id value = objc_getAssociatedObject(view, key);
  return value == NSNull.null ? nil : value;
}
// Tint a detected TikTok control AND its icon/label children. Setting
// tintColor alone (beta <=12) did nothing visible: TikTok's icons are
// original-rendering images and its labels carry explicit text colours.
// Small icon image views switch to template rendering (original image
// stored for restore); labels/buttons take the accent text colour.
static void TKTintSubtree(UIView *view, UIColor *accent, BOOL on, int depth) {
  if (!view || depth > 5 || TKIsTokifyView(view)) return;
  // Beta 18: never template-tint the centre create (+) button. Its
  // glyph is a multicolour pill; template rendering turned it into
  // a solid accent blob with the plus gone (beta 17 screenshots).
  // Restore anything an earlier beta stained, then leave it alone.
  NSString *ownLabel = [(view.accessibilityLabel ?: @"") lowercaseString];
  if ([ownLabel containsString:@"create"] ||
      [ownLabel containsString:@"post video"]) {
    if ([view isKindOfClass:UIButton.class]) {
      UIButton *button = (UIButton *)view;
      UIImage *orig = TKStored(button, TKOrigImageKey);
      if (orig) [button setImage:orig forState:UIControlStateNormal];
      UIColor *title = TKStored(button, TKOrigTitleKey);
      if (title) [button setTitleColor:title
                               forState:UIControlStateNormal];
    }
    if ([view isKindOfClass:UIImageView.class]) {
      UIImageView *imageView = (UIImageView *)view;
      UIImage *orig = TKStored(imageView, TKOrigImageKey);
      if (orig) imageView.image = orig;
    }
    view.tintColor = TKStored(view, TKOrigTintKey);
    return;
  }
  TKStoreOnce(view, TKOrigTintKey, view.tintColor);
  view.tintColor = on ? accent : TKStored(view, TKOrigTintKey);
  if ([view isKindOfClass:UILabel.class]) {
    UILabel *label = (UILabel *)view;
    TKStoreOnce(label, TKOrigTextKey, label.textColor);
    label.textColor = on ? accent : TKStored(label, TKOrigTextKey);
  }
  if ([view isKindOfClass:UIButton.class]) {
    UIButton *button = (UIButton *)view;
    TKStoreOnce(button, TKOrigTitleKey,
        [button titleColorForState:UIControlStateNormal]);
    if ([button titleForState:UIControlStateNormal].length)
      [button setTitleColor:on ? accent
                               : TKStored(button, TKOrigTitleKey)
                   forState:UIControlStateNormal];
    UIImage *image = [button imageForState:UIControlStateNormal];
    if (image && button.bounds.size.width <= 90 &&
        button.bounds.size.height <= 90) {
      TKStoreOnce(button, TKOrigImageKey, image);
      UIImage *orig = TKStored(button, TKOrigImageKey);
      [button setImage:on ? [orig imageWithRenderingMode:
                                 UIImageRenderingModeAlwaysTemplate]
                          : orig
              forState:UIControlStateNormal];
    }
  }
  if ([view isKindOfClass:UIImageView.class]) {
    UIImageView *imageView = (UIImageView *)view;
    CGFloat side = MAX(imageView.bounds.size.width,
                       imageView.bounds.size.height);
    if (imageView.image && side > 8 && side <= 52) {
      TKStoreOnce(imageView, TKOrigImageKey, imageView.image);
      UIImage *orig = TKStored(imageView, TKOrigImageKey);
      imageView.image = on ? [orig imageWithRenderingMode:
                                  UIImageRenderingModeAlwaysTemplate]
                           : orig;
    }
  }
  for (UIView *sub in [view.subviews copy])
    TKTintSubtree(sub, accent, on, depth + 1);
}
// Caption/label font + contrast with restore (caption size, bold,
// font family, text size, high contrast) for geometry-detected labels
// whose class names the setFont hook cannot recognise.
static void TKSetHiddenByTokify(UIView *view, BOOL hidden);
static void TKStyleCaptionLabel(UILabel *label) {
  TKStoreOnce(label, TKOrigFontKey, label.font);
  TKStoreOnce(label, TKOrigTextKey, label.textColor);
  TKStoreOnce(label, TKOrigShadowKey,
      @[label.shadowColor ?: NSNull.null,
        [NSValue valueWithCGSize:label.shadowOffset]]);
  UIFont *orig = TKStored(label, TKOrigFontKey) ?: label.font;
  // TKTransformedFont reads caption size/bold/family/text size; feed it
  // the ORIGINAL font so re-applies never compound the scale.
  TKForceCaptionStyle = YES;
  label.font = TKTransformedFont(orig, label);
  TKForceCaptionStyle = NO;
  if (TKOn(@"accessibility.highContrast")) {
    label.textColor = UIColor.whiteColor;
    label.shadowColor = [UIColor colorWithWhite:0 alpha:0.85];
    label.shadowOffset = CGSizeMake(0, 1);
  } else {
    // Beta 18: this restore used to be skipped whenever
    // TKOrigColorKey was set — and every caller sets it first — so
    // high-contrast white text + shadow stained labels forever,
    // including inbox rows it should never have touched.
    UIColor *origText = TKStored(label, TKOrigTextKey);
    if (origText) label.textColor = origText;
    NSArray *shadow = TKStored(label, TKOrigShadowKey);
    if (shadow.count == 2) {
      label.shadowColor = shadow[0] == NSNull.null ? nil : shadow[0];
      label.shadowOffset = [shadow[1] CGSizeValue];
    }
  }
}
// Undo caption styling on a label that is not feed chrome (inbox /
// profile / settings lists stained by earlier betas, or a reused
// cell that moved off the feed). Originals only; no new styling.
static void TKRestoreCaptionLabel(UILabel *label) {
  if (!objc_getAssociatedObject(label, TKOrigFontKey) &&
      !objc_getAssociatedObject(label, TKOrigShadowKey))
    return;
  UIFont *origFont = TKStored(label, TKOrigFontKey);
  if (origFont) label.font = origFont;
  UIColor *origText = TKStored(label, TKOrigTextKey);
  if (origText) label.textColor = origText;
  NSArray *shadow = TKStored(label, TKOrigShadowKey);
  if (shadow.count == 2) {
    label.shadowColor = shadow[0] == NSNull.null ? nil : shadow[0];
    label.shadowOffset = [shadow[1] CGSizeValue];
  }
  TKSetHiddenByTokify(label, NO);
}

static void TKSetHiddenByTokify(UIView *view, BOOL hidden) {
  if (!view) return;
  NSNumber *orig = objc_getAssociatedObject(view, TKOrigAlphaKey);
  if (hidden) {
    // Beta 14 root cause of "hide tabs don't work": TikTok's layout
    // resets alpha to 1 on scroll/reuse, but the stored original made
    // us skip re-hiding forever. Store original once, re-assert
    // alpha 0 on every apply while the toggle is on.
    if (!orig)
      objc_setAssociatedObject(view, TKOrigAlphaKey,
          @(view.alpha > 0 ? view.alpha : 1),
          OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    view.alpha = 0;
    view.userInteractionEnabled = NO;
  } else if (orig) {
    view.alpha = orig.doubleValue;
    view.userInteractionEnabled = YES;
    objc_setAssociatedObject(view, TKOrigAlphaKey, nil,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
}

// Beta 15 lean walk: ONE shared budget per top-level operation.
// Before, every nested TKWalk(view, 0, ...) reset the budget to 6000,
// so an apply with nested walks was effectively unbounded over a
// mutating hierarchy. Budget is armed by TKFeaturesApply (and by the
// first depth-0 walk when unarmed); nested walks draw from it.
static NSInteger TKWalkBudget;
static BOOL TKWalkBudgetArmed;
static void TKWalk(UIView *view, int depth, void (^visit)(UIView *)) {
  if (!view || depth > 14) return;
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKWalk(view, depth, visit); });
    return;
  }
  if (depth == 0 && !TKWalkBudgetArmed) {
    TKWalkBudget = 2500;
    TKWalkBudgetArmed = YES;
    @try { TKWalk(view, 1, visit); } @catch (NSException *e) {}
    TKWalkBudgetArmed = NO;
    return;
  }
  if (--TKWalkBudget < 0) return; // pathological hierarchy: stop, never hang
  // Hidden subtrees cannot need styling; skipping them also avoids
  // touching views TikTok is mid-teardown on. (Tokify hides via
  // alpha, not hidden, so restore paths still see our views.)
  if (depth > 1 && view.hidden) return;
  @try { visit(view); }
  @catch (NSException *e) {
    NSLog(@"[Tokify] walk visit failed (%@): %@",
          NSStringFromClass(view.class), e.reason);
  }
  // Snapshot: visit may mutate the hierarchy (hide/restyle/add blur),
  // and mutating subviews while enumerating them is a crash.
  for (UIView *sub in [view.subviews copy]) TKWalk(sub, depth + 1, visit);
}

static BOOL TKClassContains(UIView *view, NSArray<NSString *> *fragments) {
  NSString *name = NSStringFromClass(view.class);
  for (NSString *fragment in fragments)
    if ([name containsString:fragment]) return YES;
  return NO;
}

// Long-press targets: copy caption, save avatar.
@interface TKLongPressTarget : NSObject
@end
@implementation TKLongPressTarget
- (void)copyLabel:(UILongPressGestureRecognizer *)gesture {
  if (gesture.state != UIGestureRecognizerStateBegan) return;
  if (!TKOn(@"features.copyDesc")) return;
  UILabel *label = (UILabel *)gesture.view;
  if (![label isKindOfClass:UILabel.class] || !label.text.length) return;
  UIPasteboard.generalPasteboard.string = label.text;
  TKToast(@"Description copied");
}
- (void)saveAvatar:(UILongPressGestureRecognizer *)gesture {
  if (gesture.state != UIGestureRecognizerStateBegan) return;
  if (!TKOn(@"avatar.savePfp")) return;
  UIImageView *imageView = (UIImageView *)gesture.view;
  if (![imageView isKindOfClass:UIImageView.class] || !imageView.image) return;
  // Only where the host app already declares photo-add permission;
  // requesting without the usage string would crash TikTok.
  if (![NSBundle.mainBundle objectForInfoDictionaryKey:
          @"NSPhotoLibraryAddUsageDescription"]) return;
  UIImage *image = imageView.image;
  [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly
      handler:^(PHAuthorizationStatus status) {
    if (status != PHAuthorizationStatusAuthorized &&
        status != PHAuthorizationStatusLimited) return;
    [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
      [PHAssetCreationRequest creationRequestForAssetFromImage:image];
    } completionHandler:^(BOOL success, NSError *error) {
      dispatch_async(dispatch_get_main_queue(), ^{
        TKToast(success ? @"Profile picture saved" : @"Could not save picture");
      });
    }];
  }];
}
@end

static TKLongPressTarget *TKSharedLongPress(void) {
  static TKLongPressTarget *target;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ target = [TKLongPressTarget new]; });
  return target;
}

static void TKEnsureLongPress(UIView *view, SEL action) {
  if (objc_getAssociatedObject(view, TKGestureKey)) return;
  objc_setAssociatedObject(view, TKGestureKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  view.userInteractionEnabled = YES;
  UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
      initWithTarget:TKSharedLongPress() action:action];
  press.minimumPressDuration = 0.5;
  [view addGestureRecognizer:press];
}

// ------------------------------------------------------------- motion blur
// A low-alpha blur over the feed while it scrolls fast, fading on settle.
// Driven by a setContentOffset swizzle on the paging scroll view (KVO on
// a view TikTok may deallocate would be a crash risk); the overlay never
// takes touches.
@interface TKScrollWatcher : NSObject
@property (nonatomic, weak) UIScrollView *scrollView;
@property (nonatomic, strong) UIVisualEffectView *blur;
@property (nonatomic) CGFloat lastOffset;
@property (nonatomic) NSTimeInterval lastTime;
@end
@implementation TKScrollWatcher
- (void)scrollViewDidScroll {
  if (!TKOn(@"fun.motionBlur") || TKOn(@"animations.reduceMotion")) {
    self.blur.alpha = 0;
    return;
  }
  // Beta 15: setContentOffset fires per frame; blur updates at ~20Hz
  // and only when the target actually changes (no animate spam).
  static NSTimeInterval lastBlurTime;
  NSTimeInterval blurNow = NSDate.date.timeIntervalSince1970;
  if (blurNow - lastBlurTime < 0.05) return;
  lastBlurTime = blurNow;
  UIScrollView *scroll = self.scrollView;
  UIWindow *window = TKAppWindow();
  if (!scroll || !window) return;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  CGFloat offset = scroll.contentOffset.y;
  CGFloat velocity = now > self.lastTime
      ? fabs(offset - self.lastOffset) / (now - self.lastTime) : 0;
  self.lastOffset = offset;
  self.lastTime = now;
  if (!self.blur || self.blur.superview != window) {
    [self.blur removeFromSuperview];
    self.blur = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    self.blur.frame = window.bounds;
    self.blur.autoresizingMask =
        UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    self.blur.userInteractionEnabled = NO;
    self.blur.alpha = 0;
    [window addSubview:self.blur];
  }
  CGFloat target = velocity > 1400 ? MIN(0.35, velocity / 9000.0) : 0;
  static CGFloat lastBlurAlpha;
  if (fabs(target - lastBlurAlpha) < 0.03) return;
  lastBlurAlpha = target;
  [UIView animateWithDuration:target > 0 ? 0.08 : 0.3
                   animations:^{ self.blur.alpha = target; }];
}
@end

static TKScrollWatcher *TKWatcher(void) {
  static TKScrollWatcher *watcher;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ watcher = [TKScrollWatcher new]; });
  return watcher;
}

static void TKWatchFeedScroll(void) {
  // Beta 24: the watcher exists only for motion blur. Auto-scroll
  // finds the feed scroll view at advance time (TKAdvanceFeed), so
  // when motion blur is off this group must not walk the hierarchy
  // at all — Dieu's beta 22 launch died in exactly that walk during
  // apply #1, with motion blur at its default off. Player-dependent
  // work also waits until a player has been seen (feed proven
  // settled); tk_play's first-seen re-apply runs this again then.
  if (!TKOn(@"fun.motionBlur") || TKOn(@"animations.reduceMotion")) {
    TKWatcher().scrollView = nil;
    if (TKLaunchSequencing)
      TKCrumb(@"feedScroll: skipped (motion blur off)");
    return;
  }
  if (!TKPlayerSeen) {
    if (TKLaunchSequencing)
      TKCrumb(@"feedScroll: deferred (no player yet)");
    return;
  }
  if (TKLaunchSequencing) TKCrumb(@"feedScroll: find feed scroll view");
  __block UIScrollView *feed = nil;
  TKGuarded(@"feedScrollFind", ^{ feed = TKFeedScrollView(); });
  if (TKLaunchSequencing)
    TKCrumb([NSString stringWithFormat:
        @"feedScroll: walk done (%ld nodes, %@)",
        (long)TKFeedWalkNodes, feed ? @"found" : @"none"]);
  if (!feed) return;
  TKGuarded(@"feedScrollWatch", ^{
    TKScrollWatcher *watcher = TKWatcher();
    if (watcher.scrollView == feed) return;
    watcher.scrollView = feed;
    CGPoint offset = feed.contentOffset;
    watcher.lastOffset = isfinite(offset.y) ? offset.y : 0;
    watcher.lastTime = NSDate.date.timeIntervalSince1970;
  });
  if (TKLaunchSequencing) TKCrumb(@"feedScroll: watcher set");
}

@interface UIScrollView (TKMotionBlur)
- (void)tk_setContentOffset:(CGPoint)offset;
@end
@implementation UIScrollView (TKMotionBlur)
- (void)tk_setContentOffset:(CGPoint)offset {
  [self tk_setContentOffset:offset];
  if (TKSafeMode || TKWatcher().scrollView != self) return;
  if (TKStage >= 4 && TKOn(@"fun.motionBlur"))
    TKGuarded(@"motionBlur", ^{ [TKWatcher() scrollViewDidScroll]; });
  // Beta 15 lean settle detection: this hook fires every scroll frame.
  // Before, EVERY call scheduled a dispatch_after block (thousands
  // queued during a fling). Now at most one pending check exists, it
  // only arms while actually scrolling, and it re-checks dragging /
  // decelerating before asking for a re-apply.
  static BOOL settlePending;
  static CGPoint lastSettleOffset;
  if (settlePending) { lastSettleOffset = offset; return; }
  if (!self.isDragging && !self.isDecelerating) return;
  settlePending = YES;
  lastSettleOffset = offset;
  __weak UIScrollView *weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    settlePending = NO;
    UIScrollView *scroll = weakSelf;
    if (!scroll || scroll.isDragging || scroll.isDecelerating) return;
    if (CGPointEqualToPoint(scroll.contentOffset, lastSettleOffset))
      TKReapplyThrottled();
  });
}
@end

// ------------------------------------------------------------- list stagger
// Cells cascade in on first appearance. Delegate willDisplayCell belongs
// to TikTok, so this rides didMoveToWindow on the cell classes instead.
static void TKStaggerCell(UIView *cell) {
  if (TKSafeMode || !cell.window || !TKOn(@"animations.listStagger") ||
      TKOn(@"animations.reduceMotion") || TKIsTokifyView(cell) ||
      objc_getAssociatedObject(cell, TKStaggerKey)) return;
  objc_setAssociatedObject(cell, TKStaggerKey, @YES,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  CGFloat delay = MIN(0.3, MAX(0, cell.frame.origin.y) / 4000.0);
  cell.alpha = 0;
  cell.transform = CGAffineTransformMakeTranslation(0, 14);
  __weak UIView *weakCell = cell;
  [UIView animateWithDuration:0.35 delay:delay options:0 animations:^{
    weakCell.alpha = 1;
    weakCell.transform = CGAffineTransformIdentity;
  } completion:^(BOOL done) {
    // A reused cell must never stay invisible/transformed.
    if (!done) {
      weakCell.alpha = 1;
      weakCell.transform = CGAffineTransformIdentity;
    }
  }];
}

@interface UITableViewCell (TKStagger)
- (void)tk_didMoveToWindow;
@end
@implementation UITableViewCell (TKStagger)
- (void)tk_didMoveToWindow {
  [self tk_didMoveToWindow];
  // Beta 15: NO re-apply from cell appearance. Every cell entering a
  // window used to schedule a full hierarchy apply; scroll-settle +
  // viewDidAppear + menu-close cover new screens leanly.
  TKStaggerCell(self);
  if (self.window && (TKClassContains(self, @[@"Comment"]) ||
      TKAncestorClassContains(self, @[@"Comment"])))
    TKForceCommentFonts(self);
}
@end

@interface UICollectionViewCell (TKStagger)
- (void)tk_didMoveToWindow;
@end
@implementation UICollectionViewCell (TKStagger)
- (void)tk_didMoveToWindow {
  [self tk_didMoveToWindow];
  // Full-screen feed cells are not lists; leave them alone.
  if (self.bounds.size.height <= 260) TKStaggerCell(self);
  if (self.window && (TKClassContains(self, @[@"Comment"]) ||
      TKAncestorClassContains(self, @[@"Comment"])))
    TKForceCommentFonts(self);
}
@end

// -------------------------------------------------------- captions always on
// Defensive only: tap a caption control once per video, and only when its
// label says captions are off. Never guess at internal defaults keys.
static void TKApplyCaptions(UIView *view, UIWindow *window) {
  if (!TKOn(@"accessibility.captionsAlways")) return;
  if (![view isKindOfClass:UIButton.class] || view.alpha < 0.1 || view.hidden)
    return;
  NSString *label = [(view.accessibilityLabel ?: @"") lowercaseString];
  BOOL captionControl = [label containsString:@"caption"] ||
                        [label containsString:@"subtitle"];
  BOOL looksOff = [label containsString:@"off"] ||
                  [label containsString:@"turn on"] ||
                  [label containsString:@"enable"];
  if (!captionControl || !looksOff) return;
  if (TKAncestorClassContains(view, @[@"Share", @"ActionSheet", @"Comment"]))
    return;
  CGRect frame = [view convertRect:view.bounds toView:window];
  if (!CGRectIntersectsRect(frame, window.bounds)) return;
  AVPlayerItem *item = TKCurrentPlayer.currentItem;
  id lastItem = objc_getAssociatedObject(view, TKCaptionTapKey);
  if (item && lastItem == item) return; // once per video
  objc_setAssociatedObject(view, TKCaptionTapKey, item ?: @YES,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  // Beta 9: never fire a control action in the middle of the hierarchy
  // walk — TikTok may rebuild the tree under us. Next runloop instead.
  UIButton *button = (UIButton *)view;
  dispatch_async(dispatch_get_main_queue(), ^{
    TKGuarded(@"captionsTap", ^{
      [button sendActionsForControlEvents:UIControlEventTouchUpInside];
    });
  });
}

// ---------------------------------------------------------- upload reminder
// Daily local notification at 19:00. Permission is requested only when the
// toggle is turned on; turning it off cancels the reminder.
static BOOL TKReminderWasOn;
static BOOL TKReminderStateKnown;

static void TKScheduleReminder(void) {
  UNUserNotificationCenter *center =
      UNUserNotificationCenter.currentNotificationCenter;
  UNMutableNotificationContent *content = [UNMutableNotificationContent new];
  content.title = @"Tokify";
  content.body = @"A draft is waiting. Post it, or note why not.";
  content.sound = UNNotificationSound.defaultSound;
  NSDateComponents *when = [NSDateComponents new];
  when.hour = 19;
  when.minute = 0;
  UNCalendarNotificationTrigger *trigger =
      [UNCalendarNotificationTrigger triggerWithDateMatchingComponents:when
                                                                repeats:YES];
  UNNotificationRequest *request =
      [UNNotificationRequest requestWithIdentifier:@"tokify.uploadReminder"
                                           content:content trigger:trigger];
  [center addNotificationRequest:request withCompletionHandler:nil];
}

static void TKApplyUploadReminder(BOOL mayRequestPermission) {
  BOOL on = TKOn(@"creator.uploadReminder");
  UNUserNotificationCenter *center =
      UNUserNotificationCenter.currentNotificationCenter;
  if (!on) {
    [center removePendingNotificationRequestsWithIdentifiers:
        @[@"tokify.uploadReminder"]];
    TKReminderWasOn = NO;
    TKReminderStateKnown = YES;
    return;
  }
  BOOL justTurnedOn = TKReminderStateKnown && !TKReminderWasOn;
  TKReminderWasOn = YES;
  TKReminderStateKnown = YES;
  [center getNotificationSettingsWithCompletionHandler:
      ^(UNNotificationSettings *settings) {
    dispatch_async(dispatch_get_main_queue(), ^{
      UNAuthorizationStatus status = settings.authorizationStatus;
      if (status == UNAuthorizationStatusAuthorized ||
          status == UNAuthorizationStatusProvisional) {
        TKScheduleReminder();
      } else if (status == UNAuthorizationStatusNotDetermined &&
                 mayRequestPermission && justTurnedOn) {
        [center requestAuthorizationWithOptions:
                    UNAuthorizationOptionAlert | UNAuthorizationOptionSound
            completionHandler:^(BOOL granted, NSError *error) {
          if (granted)
            dispatch_async(dispatch_get_main_queue(), ^{
              TKScheduleReminder();
            });
        }];
      }
    });
  }];
}


// ---------------------------------------------------------------- tab bar

static __weak UITabBarController *TKTabController;
static __weak UITabBarController *TKRemovedShopController;
static UIViewController *TKRemovedShopVC;
static UITabBarItem *TKRemovedShopItem;
static NSInteger TKRemovedShopIndex = -1;
static BOOL TKDefaultTabApplied;

static UITabBarController *TKFindTabControllerDepth(UIViewController *vc,
                                                    int depth) {
  if (!vc || depth > 12) return nil;
  if ([vc isKindOfClass:UITabBarController.class]) return (UITabBarController *)vc;
  for (UIViewController *child in [vc.childViewControllers copy]) {
    UITabBarController *found = TKFindTabControllerDepth(child, depth + 1);
    if (found) return found;
  }
  if (vc.presentedViewController)
    return TKFindTabControllerDepth(vc.presentedViewController, depth + 1);
  return nil;
}
static UITabBarController *TKFindTabController(UIViewController *vc) {
  return TKFindTabControllerDepth(vc, 0);
}

static void TKApplyTabBar(void) {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKApplyTabBar(); });
    return;
  }
  UIWindow *window = TKAppWindow();
  if (!window) return;
  UITabBarController *tabs = TKFindTabController(window.rootViewController);
  if (!tabs) return;
  if (TKRemovedShopVC && TKRemovedShopController != tabs) {
    // Account switch / controller rebuild: stale shop state must not
    // be reinserted into a new controller.
    TKRemovedShopVC = nil;
    TKRemovedShopItem = nil;
    TKRemovedShopIndex = -1;
    TKRemovedShopController = nil;
  }
  TKTabController = tabs;
  // Never do tab surgery under a presented sheet (login/onboarding is
  // exactly when round-2 crashed), mid-transition, or off-window.
  // viewDidAppear re-applies after dismissal, so skipping is safe.
  UIViewController *selected = tabs.selectedViewController;
  if (!tabs.view.window || tabs.presentedViewController ||
      selected.presentedViewController ||
      window.rootViewController.presentedViewController ||
      tabs.transitionCoordinator || selected.transitionCoordinator) {
    static NSTimeInterval lastSkipLog;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (now - lastSkipLog > 5) {
      lastSkipLog = now;
      NSLog(@"[Tokify] tab surgery skipped (sheet/transition/off-window)");
    }
    return;
  }
  BOOL hideShop = TKOn(@"feed.hideShop");
  if (hideShop && !TKRemovedShopVC) {
    NSArray<UIViewController *> *vcs = tabs.viewControllers;
    // Beta 21: beta 7 strictness (Home must be selected) plus
    // tabBarItem.title-only matching meant Hide Shop silently never
    // fired (beta 19 Diagnostics: toggle on, Shop still there, no
    // reason). Removing a NON-selected tab is safe from any tab;
    // titles are gathered from every place TikTok may put them, and
    // every outcome records a Diagnostics reason. Note TikTok 48.1
    // bottom bar is Home/Friends/+/Inbox/Profile — Shop lives in
    // the TOP row, hidden by the geometry pass; this path covers
    // builds/accounts where Shop is a bottom tab.
    BOOL expectedShape = vcs.count >= 4 && vcs.count <= 6;
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    for (NSUInteger i = 0; i < vcs.count; i++) {
      NSString *t = vcs[i].tabBarItem.title ?: vcs[i].title ?: @"";
      if (!t.length && i < tabs.tabBar.items.count)
        t = tabs.tabBar.items[i].title ?:
            tabs.tabBar.items[i].accessibilityLabel ?: @"";
      [titles addObject:t.length ? t : @"(untitled)"];
    }
    if (!expectedShape) {
      TKShopReason = [NSString stringWithFormat:
          @"skipped: %lu bottom tabs (expected 4-6)",
          (unsigned long)vcs.count];
    } else if (vcs.count > 3) {
      BOOL foundShop = NO;
      for (NSUInteger i = 0; i < vcs.count; i++) {
        NSString *title = titles[i];
        NSString *label = vcs[i].tabBarItem.accessibilityLabel ?: @"";
        if ([title containsString:@"Shop"] || [label containsString:@"Shop"]) {
          foundShop = YES;
          if (tabs.selectedIndex == (NSInteger)i) {
            TKShopReason = @"Shop tab is selected; hides after you leave it";
            break; // never yank visible tab
          }
          // Next runloop, re-checked: UIKit aborts on VC removal during
          // its own layout/transition work, and @try cannot catch that.
          UIViewController *shopVC = vcs[i];
          NSInteger shopIndex = (NSInteger)i;
          dispatch_async(dispatch_get_main_queue(), ^{
            TKGuarded(@"removeShopTab", ^{
              if (TKRemovedShopVC || !tabs.view.window ||
                  tabs.presentedViewController ||
                  tabs.transitionCoordinator ||
                  tabs.viewControllers.count <= 3 ||
                  ![tabs.viewControllers containsObject:shopVC] ||
                  tabs.selectedViewController == shopVC) return;
              NSInteger before = tabs.selectedIndex;
              TKRemovedShopVC = shopVC;
              TKRemovedShopController = tabs;
              TKRemovedShopItem = shopVC.tabBarItem;
              TKRemovedShopIndex = shopIndex;
              NSMutableArray *kept = [tabs.viewControllers mutableCopy];
              [kept removeObject:shopVC];
              tabs.viewControllers = kept;
              if (before >= (NSInteger)kept.count)
                tabs.selectedIndex = kept.count - 1;
              else if (before > shopIndex)
                tabs.selectedIndex = before - 1;
              TKShopReason = @"bottom Shop tab removed by Tokify";
              NSLog(@"[Tokify] Shop tab removed");
            });
          });
          break;
        }
      }
      if (!foundShop)
        TKShopReason = [NSString stringWithFormat:
            @"no Shop in bottom bar (%@); top-row Shop entry is "
            @"hidden by the feed pass",
            [titles componentsJoinedByString:@", "]];
    }
  } else if (!hideShop && TKRemovedShopVC) {
    dispatch_async(dispatch_get_main_queue(), ^{
      TKGuarded(@"restoreShopTab", ^{
        if (!TKRemovedShopVC || tabs.presentedViewController ||
            tabs.transitionCoordinator) return;
        NSMutableArray *vcs = [tabs.viewControllers mutableCopy];
        if (![vcs containsObject:TKRemovedShopVC]) {
          NSInteger index = MIN(TKRemovedShopIndex, (NSInteger)vcs.count);
          [vcs insertObject:TKRemovedShopVC atIndex:MAX(0, index)];
          tabs.viewControllers = vcs;
        }
        TKRemovedShopVC = nil;
        TKRemovedShopItem = nil;
        TKRemovedShopIndex = -1;
        TKRemovedShopController = nil;
      });
    });
  }
  // New tab bar / adaptive interface / backgrounds in accent. Originals
  // are stored once and restored when everything is turned off. The bar
  // itself is restyled in place (floating look, blur, accent) rather than
  // moved, so TikTok's layout and hit areas stay exactly where they were.
  UITabBar *bar = tabs.tabBar;
  BOOL newTabBar = TKOn(@"appearance.newTabBar");
  BOOL adaptive = TKOn(@"appearance.adaptive");
  BOOL bgAccent = TKOn(@"appearance.bgAccent");
  // Beta 13: theme pack / accent alone must tint TikTok's tab bar.
  // Before, only new-tab-bar/adaptive/backgrounds touched it, so
  // picking Larpz Pink changed the menu and nothing in TikTok.
  BOOL coloursAccent = TKOn(@"appearance.coloursAccent");
  if ((newTabBar || adaptive) &&
      (tabs.viewControllers.count < 4 || tabs.viewControllers.count > 6)) {
    static BOOL loggedRestyle;
    if (!loggedRestyle) {
      loggedRestyle = YES;
      NSLog(@"[Tokify] tab restyle skipped: unexpected tab count %lu",
            (unsigned long)tabs.viewControllers.count);
    }
    newTabBar = NO;
    adaptive = NO;
  }
  if (!objc_getAssociatedObject(bar, TKTabBarStyleKey)) {
    objc_setAssociatedObject(bar, TKTabBarStyleKey, @[
      bar.backgroundColor ?: NSNull.null, bar.tintColor ?: NSNull.null,
      bar.unselectedItemTintColor ?: NSNull.null, @(bar.layer.cornerRadius),
      @(bar.layer.borderWidth),
      bar.layer.borderColor ? (__bridge id)bar.layer.borderColor : NSNull.null,
      @(bar.clipsToBounds),
      bar.standardAppearance ?: NSNull.null,
      bar.scrollEdgeAppearance ?: NSNull.null,
    ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  if (newTabBar || adaptive || bgAccent || coloursAccent) {
    UIColor *accent = TKAppearanceAccent();
    BOOL dark = bar.traitCollection.userInterfaceStyle !=
                UIUserInterfaceStyleLight;
    UITabBarAppearance *appearance = [UITabBarAppearance new];
    [appearance configureWithDefaultBackground];
    if (coloursAccent) {
      // Beta 23: selected in contrast-safe accent (darkened on a
      // light bar, brightened on dark), unselected in plain grey.
      // Faded-accent unselected made every tab pale blue with no
      // visible selected state (Dieu's inbox/profile screenshots).
      UIColor *selected = dark ? TKAccentOnDark() : TKAccentOnLight();
      UIColor *normal = dark ? [UIColor colorWithWhite:1 alpha:0.62]
                             : [UIColor colorWithWhite:0 alpha:0.52];
      appearance.stackedLayoutAppearance.selected.iconColor = selected;
      appearance.stackedLayoutAppearance.selected.titleTextAttributes =
          @{NSForegroundColorAttributeName: selected};
      appearance.stackedLayoutAppearance.normal.iconColor = normal;
      appearance.stackedLayoutAppearance.normal.titleTextAttributes =
          @{NSForegroundColorAttributeName: normal};
      appearance.inlineLayoutAppearance.selected.iconColor = selected;
      appearance.inlineLayoutAppearance.selected.titleTextAttributes =
          @{NSForegroundColorAttributeName: selected};
      appearance.inlineLayoutAppearance.normal.iconColor = normal;
      appearance.inlineLayoutAppearance.normal.titleTextAttributes =
          @{NSForegroundColorAttributeName: normal};
      appearance.compactInlineLayoutAppearance.selected.iconColor = selected;
      appearance.compactInlineLayoutAppearance.selected.titleTextAttributes =
          @{NSForegroundColorAttributeName: selected};
      appearance.compactInlineLayoutAppearance.normal.iconColor = normal;
      appearance.compactInlineLayoutAppearance.normal.titleTextAttributes =
          @{NSForegroundColorAttributeName: normal};
      TKAppearTabTinted++;
    }
    if (adaptive) {
      appearance.backgroundEffect = [UIBlurEffect
          effectWithStyle:dark ? UIBlurEffectStyleSystemThinMaterialDark
                               : UIBlurEffectStyleSystemThinMaterialLight];
      appearance.backgroundColor =
          [accent colorWithAlphaComponent:dark ? 0.16 : 0.22];
    } else if (newTabBar) {
      appearance.backgroundEffect = [UIBlurEffect
          effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark];
      // Beta 20: translucent dark over blur, not solid black.
      appearance.backgroundColor =
          [UIColor colorWithWhite:0.04 alpha:0.72];
    } else {
      appearance.backgroundColor =
          [accent colorWithAlphaComponent:bgAccent ? 0.25 : 0.12];
    }
    appearance.shadowColor = UIColor.clearColor;
    bar.standardAppearance = appearance;
    bar.scrollEdgeAppearance = appearance;
    bar.backgroundColor = appearance.backgroundColor;
    bar.tintColor = coloursAccent
        ? (dark ? TKAccentOnDark() : TKAccentOnLight()) : accent;
    bar.unselectedItemTintColor =
        [UIColor colorWithWhite:dark ? 1 : 0 alpha:dark ? 0.62 : 0.52];
    if (newTabBar) {
      // Beta 18: radius only, never clip. clipsToBounds on the bar
      // cut the top off tab icons (Profile in Dieu's screenshot)
      // and the capsule must stay the bar's own height — no frame
      // mutation anywhere in tab restyle, safe area included.
      bar.layer.cornerRadius = MIN(24, bar.bounds.size.height / 2);
      bar.layer.cornerCurve = kCACornerCurveContinuous;
      bar.layer.borderWidth = 1;
      bar.layer.borderColor = coloursAccent
          ? [accent colorWithAlphaComponent:0.45].CGColor
          : [UIColor colorWithWhite:1 alpha:0.14].CGColor;
      bar.clipsToBounds = NO;
    } else {
      // Restore shape when New tab bar is switched back off.
      NSArray *orig = objc_getAssociatedObject(bar, TKTabBarStyleKey);
      if (orig) {
        bar.layer.cornerRadius = [orig[3] doubleValue];
        bar.layer.borderWidth = [orig[4] doubleValue];
        bar.layer.borderColor =
            orig[5] == NSNull.null ? nil : (__bridge CGColorRef)orig[5];
        bar.clipsToBounds = [orig[6] boolValue];
      }
    }
  } else {
    NSArray *orig = objc_getAssociatedObject(bar, TKTabBarStyleKey);
    if (orig) {
      bar.backgroundColor = orig[0] == NSNull.null ? nil : orig[0];
      bar.tintColor = orig[1] == NSNull.null ? nil : orig[1];
      bar.unselectedItemTintColor = orig[2] == NSNull.null ? nil : orig[2];
      bar.layer.cornerRadius = [orig[3] doubleValue];
      bar.layer.borderWidth = [orig[4] doubleValue];
      bar.layer.borderColor =
          orig[5] == NSNull.null ? nil : (__bridge CGColorRef)orig[5];
      bar.clipsToBounds = [orig[6] boolValue];
      if (orig.count > 7)
        bar.standardAppearance = orig[7] == NSNull.null ? nil : orig[7];
      if (orig.count > 8)
        bar.scrollEdgeAppearance = orig[8] == NSNull.null ? nil : orig[8];
    }
  }
  if (!TKDefaultTabApplied && tabs.viewControllers.count > 1) {
    TKDefaultTabApplied = YES;
    NSString *choice = TKPick(@"features.defaultTab");
    if ([choice isEqualToString:@"Profile"]) {
      tabs.selectedIndex = MAX(0, (NSInteger)tabs.viewControllers.count - 1);
    } else {
      tabs.selectedIndex = 0; // Following and For You both live on Home
      if ([choice isEqualToString:@"Following"]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
          TKWalk(TKAppWindow(), 0, ^(UIView *view) {
            if ([view isKindOfClass:UIButton.class] &&
                [((UIButton *)view).accessibilityLabel isEqualToString:@"Following"] &&
                view.frame.origin.y < 200)
              [(UIButton *)view sendActionsForControlEvents:UIControlEventTouchUpInside];
          });
        });
      }
    }
  }
}

// ------------------------------------------------------------ avatar styling

static void TKStyleAvatar(UIImageView *imageView) {
  NSString *shape = TKPick(@"avatar.shape");
  BOOL outline = TKOn(@"avatar.outline");
  BOOL ring = TKOn(@"avatar.ringColour");
  CALayer *layer = imageView.layer;
  if (!objc_getAssociatedObject(imageView, TKOrigRadiusKey)) {
    objc_setAssociatedObject(imageView, TKOrigRadiusKey, @(layer.cornerRadius),
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(imageView, TKOrigBorderKey,
        @[@(layer.borderWidth), layer.borderColor ? (__bridge id)layer.borderColor : NSNull.null],
        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }
  CGFloat side = MIN(imageView.bounds.size.width, imageView.bounds.size.height);
  if (side < 20 || side > 160) return;
  imageView.clipsToBounds = YES;
  if ([shape isEqualToString:@"Squircle"]) layer.cornerRadius = side * 0.32;
  else if ([shape isEqualToString:@"Rounded square"]) layer.cornerRadius = side * 0.18;
  else if ([shape isEqualToString:@"Hexagon"]) {
    layer.cornerRadius = 0;
    CAShapeLayer *mask = [CAShapeLayer layer];
    UIBezierPath *path = [UIBezierPath bezierPath];
    for (int i = 0; i < 6; i++) {
      double angle = M_PI / 3 * i - M_PI / 2;
      CGPoint point = CGPointMake(imageView.bounds.size.width / 2 + cos(angle) * side / 2,
                                  imageView.bounds.size.height / 2 + sin(angle) * side / 2);
      if (i == 0) [path moveToPoint:point]; else [path addLineToPoint:point];
    }
    [path closePath];
    mask.path = path.CGPath;
    layer.mask = mask;
  } else {
    layer.cornerRadius = side / 2; // Circle
    layer.mask = nil;
  }
  if (![shape isEqualToString:@"Hexagon"]) layer.mask = nil;
  TKAppearAvatars++;
  if (ring) {
    layer.borderWidth = 2.5;
    layer.borderColor = TKAppearanceAccent().CGColor;
  } else if (outline) {
    layer.borderWidth = 1.5;
    layer.borderColor = TKOn(@"appearance.coloursAccent")
        ? TKAppearanceAccent().CGColor
        : [UIColor colorWithWhite:1 alpha:0.85].CGColor;
  } else {
    NSArray *orig = objc_getAssociatedObject(imageView, TKOrigBorderKey);
    layer.borderWidth = [orig[0] doubleValue];
    layer.borderColor = orig[1] == NSNull.null ? nil : (__bridge CGColorRef)orig[1];
  }
  if (TKOn(@"avatar.savePfp")) TKEnsureLongPress(imageView, @selector(saveAvatar:));
}

// Real gradient text: a gradient rendered to an image the size of the
// label, used as a pattern colour. Regenerated when the label resizes.
static UIColor *TKGradientColour(CGSize size) {
  if (size.width < 8 || size.height < 4) return TKAppearanceAccent();
  UIGraphicsBeginImageContextWithOptions(size, NO, 0);
  CGContextRef ctx = UIGraphicsGetCurrentContext();
  NSArray *colours = @[
    (id)TKAppearanceAccent().CGColor,
    (id)[TKSettings colorFromHex:@"#25f4ee"].CGColor,
    (id)[TKSettings colorFromHex:@"#ff5c8a"].CGColor,
  ];
  CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
  CGGradientRef gradient = CGGradientCreateWithColors(space,
      (__bridge CFArrayRef)colours, NULL);
  CGContextDrawLinearGradient(ctx, gradient, CGPointZero,
      CGPointMake(size.width, 0), 0);
  UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
  CGGradientRelease(gradient);
  CGColorSpaceRelease(space);
  UIGraphicsEndImageContext();
  return image ? [UIColor colorWithPatternImage:image]
               : TKAppearanceAccent();
}


// ------------------------------------------------------------- comment tools
// Highlight comments containing the user's words (accent background) and
// blank comments containing hide words. Defensive cell scan by class-name
// fragment + label text; originals restored when lists empty/off.
static void TKApplyCommentTools(UIView *view) {
  BOOL isCell = [view isKindOfClass:UITableViewCell.class] ||
                [view isKindOfClass:UICollectionViewCell.class];
  if (!isCell) return;
  if (!TKClassContains(view, @[@"Comment"])) return;
  // Beta 15: word lists parsed once per 5s, not per comment cell.
  static NSArray<NSString *> *highlightCache, *hideCache;
  static NSTimeInterval wordCacheAt;
  NSTimeInterval wordNow = NSDate.date.timeIntervalSince1970;
  if (wordNow - wordCacheAt > 5) {
    wordCacheAt = wordNow;
    highlightCache = TKWordList(@"tokify.commentKeywords");
    hideCache = TKWordList(@"tokify.commentHideWords");
  }
  NSArray<NSString *> *highlight = highlightCache;
  NSArray<NSString *> *hide = hideCache;
  if (!highlight.count && !hide.count) {
    TKSetHiddenByTokify(view, NO);
    UIColor *orig = objc_getAssociatedObject(view, TKCommentBgKey);
    if (orig) view.backgroundColor = orig == (id)NSNull.null ? nil : orig;
    return;
  }
  NSMutableString *text = [NSMutableString string];
  TKWalk(view, 0, ^(UIView *sub) {
    if ([sub isKindOfClass:UILabel.class] && ((UILabel *)sub).text.length)
      [text appendFormat:@" %@ ", ((UILabel *)sub).text];
  });
  NSString *haystack = text.lowercaseString;
  BOOL shouldHide = NO;
  for (NSString *word in hide)
    if ([haystack containsString:word]) { shouldHide = YES; break; }
  TKSetHiddenByTokify(view, shouldHide);
  if (shouldHide) return;
  BOOL shouldHighlight = NO;
  for (NSString *word in highlight)
    if ([haystack containsString:word]) { shouldHighlight = YES; break; }
  if (!objc_getAssociatedObject(view, TKCommentBgKey))
    objc_setAssociatedObject(view, TKCommentBgKey,
        view.backgroundColor ?: NSNull.null,
        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  if (shouldHighlight) {
    view.backgroundColor =
        [TKAppearanceAccent() colorWithAlphaComponent:0.18];
  } else {
    UIColor *orig = objc_getAssociatedObject(view, TKCommentBgKey);
    view.backgroundColor = orig == (id)NSNull.null ? nil : orig;
  }
}

// -------------------------------------------------------------- profile grid
// Columns / thumbnail shape on profile collection views only. Scoped by
// class-name fragments and cell height so the full-screen feed paging
// layout is never touched; original itemSize restored on Default. If
// TikTok's delegate sizes cells itself, itemSize is ignored and this
// no-ops rather than fighting it.
static void TKApplyProfileGrid(UIView *view, UIWindow *window) {
  if (![view isKindOfClass:UICollectionView.class]) return;
  UICollectionView *collection = (UICollectionView *)view;
  if (![collection.collectionViewLayout
          isKindOfClass:UICollectionViewFlowLayout.class]) return;
  BOOL profileContext =
      TKClassContains(view, @[@"Profile", @"UserPage", @"UserVideo",
                              @"AwemeList", @"PostList", @"UserPost",
                              @"PersonalPage", @"AccountPage"]) ||
      TKAncestorClassContains(view, @[@"Profile", @"UserPage",
                                      @"PersonalPage", @"Account"]);
  // Beta 13 geometry fallback: a non-full-screen grid whose visible
  // cells are thumbnail-sized (~1/3 width) is a profile/search grid,
  // never the paging feed. Only when a non-default choice is set, so
  // Default never touches a grid Tokify does not recognise.
  if (!profileContext &&
      (![TKPick(@"appearance.profileColumns") isEqualToString:@"Default"] ||
       ![TKPick(@"appearance.profileThumb") isEqualToString:@"Default"]) &&
      collection.bounds.size.height < window.bounds.size.height * 0.92) {
    for (UICollectionViewCell *cell in collection.visibleCells) {
      CGFloat cw = cell.bounds.size.width;
      if (cw > 60 && cw < window.bounds.size.width * 0.45 &&
          cell.bounds.size.height < 320) { profileContext = YES; break; }
    }
  }
  if (!profileContext) return;
  if (collection.bounds.size.height > window.bounds.size.height * 0.92 &&
      collection.bounds.size.width >= window.bounds.size.width - 1)
    return; // full-screen: that is the feed, never restyle it
  UICollectionViewFlowLayout *layout =
      (UICollectionViewFlowLayout *)collection.collectionViewLayout;
  NSString *columnsChoice = TKPick(@"appearance.profileColumns");
  NSString *thumbChoice = TKPick(@"appearance.profileThumb");
  NSInteger columns = [columnsChoice integerValue];
  if (!objc_getAssociatedObject(collection, TKGridOrigKey))
    objc_setAssociatedObject(collection, TKGridOrigKey,
        @[@(layout.itemSize.width), @(layout.itemSize.height)],
        OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  NSArray *orig = objc_getAssociatedObject(collection, TKGridOrigKey);
  CGSize target;
  if (columns <= 0 && [thumbChoice isEqualToString:@"Default"]) {
    target = CGSizeMake([orig[0] doubleValue], [orig[1] doubleValue]);
  } else {
    NSInteger cols = columns > 0 ? columns : 3;
    CGFloat spacing = layout.minimumInteritemSpacing;
    CGFloat insets = layout.sectionInset.left + layout.sectionInset.right;
    CGFloat width = (collection.bounds.size.width - insets -
                     spacing * (cols - 1)) / cols;
    if (width < 40) return;
    CGFloat height = [thumbChoice isEqualToString:@"Tall"] ? width * 4.0 / 3.0
                                                           : width;
    target = CGSizeMake(width, height);
  }
  if (columns > 0 || ![thumbChoice isEqualToString:@"Default"])
    TKAppearProfileGrids++;
  if (fabs(layout.itemSize.width - target.width) > 1 ||
      fabs(layout.itemSize.height - target.height) > 1) {
    layout.itemSize = target;
    [layout invalidateLayout];
  }
}

// ---------------------------------------------------------------- bookmarks
// Save the on-screen video: caption matched against model-learned info.
// A canonical link is built only from real model id + author; otherwise
// author + caption are saved and the menu says the link is unavailable.
// Links only, never a download.
static void TKBookmarkCurrent(void) {
  UIWindow *window = TKAppWindow();
  if (!window) return;
  __block NSString *author = nil;
  __block NSString *caption = nil;
  TKWalk(window, 0, ^(UIView *view) {
    if (caption) return;
    if (!TKClassContains(view, @[@"FeedBaseBottomBar", @"FeedBottomBar",
            @"BottomInfoBar", @"FeedInfoBar", @"DescriptionBar"]))
      return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    TKWalk(view, 0, ^(UIView *sub) {
      if ([sub isKindOfClass:UILabel.class] &&
          ((UILabel *)sub).text.length > 1)
        [labels addObject:(UILabel *)sub];
    });
    if (labels.count) {
      author = [[labels[0].text
          stringByReplacingOccurrencesOfString:@"@" withString:@""]
          lowercaseString];
      // Strip Tokify's badge/date suffixes from the saved author.
      NSRegularExpression *suffix = [NSRegularExpression
          regularExpressionWithPattern:
              @"( \\u2713)?( \\u00b7 (just now|\\d+(m|h|d|mo|y) ago))?$"
          options:0 error:nil];
      author = [suffix stringByReplacingMatchesInString:author options:0
          range:NSMakeRange(0, author.length) withTemplate:@""];
    }
    for (UILabel *label in labels)
      if (label.text.length > 12) { caption = label.text; break; }
    if (!caption && labels.count > 1) caption = labels[1].text;
  });
  NSDictionary *info = nil;
  if (caption)
    @synchronized (TKLearnLock()) { info = TKVideoByCaption[caption]; }
  NSMutableDictionary *bookmark = [NSMutableDictionary dictionary];
  bookmark[@"author"] = info[@"author"] ?: author ?: @"";
  bookmark[@"caption"] = info[@"caption"] ?: caption ?: @"";
  if (info[@"link"]) bookmark[@"link"] = info[@"link"];
  bookmark[@"savedAt"] = @(NSDate.date.timeIntervalSince1970);
  if (![bookmark[@"author"] length] && ![bookmark[@"caption"] length]) {
    TKToast(@"Nothing to bookmark here");
    return;
  }
  [TKSettings.shared addBookmark:bookmark];
  TKToast(info[@"link"] ? @"Bookmarked" : @"Bookmarked (no link found)");
}

// ------------------------------------------------------ current video info
// Author/caption read from the on-screen bottom bar, matched against
// model-learned info. Used by speed memory and the info panel; values
// are only ever real model/player data, never fabricated.
static void TKRefreshCurrentVideo(void) {
  static NSTimeInterval lastRefresh;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  if (now - lastRefresh < 2.0) return;
  lastRefresh = now;
  UIWindow *window = TKAppWindow();
  if (!window) return;
  __block NSString *author = nil;
  __block NSString *caption = nil;
  TKWalk(window, 0, ^(UIView *view) {
    if (caption) return;
    if (!TKClassContains(view, @[@"FeedBaseBottomBar", @"FeedBottomBar",
            @"BottomInfoBar", @"FeedInfoBar", @"DescriptionBar"]))
      return;
    NSMutableArray<UILabel *> *labels = [NSMutableArray array];
    TKWalk(view, 0, ^(UIView *sub) {
      if ([sub isKindOfClass:UILabel.class] &&
          ((UILabel *)sub).text.length > 1)
        [labels addObject:(UILabel *)sub];
    });
    if (labels.count) {
      author = [[labels[0].text
          stringByReplacingOccurrencesOfString:@"@" withString:@""]
          lowercaseString];
      NSRegularExpression *suffix = [NSRegularExpression
          regularExpressionWithPattern:
              @"( \\u2713)?( \\u00b7 (just now|\\d+(m|h|d|mo|y) ago))?$"
          options:0 error:nil];
      author = [suffix stringByReplacingMatchesInString:author options:0
          range:NSMakeRange(0, author.length) withTemplate:@""];
    }
    for (UILabel *label in labels)
      if (label.text.length > 12) { caption = label.text; break; }
    if (!caption && labels.count > 1) caption = labels[1].text;
  });
  NSDictionary *info = nil;
  if (caption)
    @synchronized (TKLearnLock()) { info = TKVideoByCaption[caption]; }
  TKCurrentInfo = info;
  TKCurrentAuthor = info[@"author"] ?: author;
}

static NSString *TKFormattedCount(NSNumber *value) {
  if (!value) return @"Unavailable";
  NSNumberFormatter *formatter = [NSNumberFormatter new];
  formatter.numberStyle = NSNumberFormatterDecimalStyle;
  return [formatter stringFromNumber:value] ?: @"Unavailable";
}

static void TKShowVideoInfo(void) {
  if (!TKOn(@"features.videoInfo")) return;
  TKRefreshCurrentVideo();
  NSDictionary *info = TKCurrentInfo;
  NSDictionary *counts = info[@"counts"];
  NSMutableArray<NSString *> *lines = [NSMutableArray array];
  NSString *author = info[@"author"] ?: TKCurrentAuthor;
  [lines addObject:[NSString stringWithFormat:@"Author: %@",
      author.length ? [@"@" stringByAppendingString:author]
                    : @"Unavailable"]];
  [lines addObject:[NSString stringWithFormat:@"Caption: %@",
      info[@"caption"] ?: @"Unavailable"]];
  NSNumber *stamp = info[@"createTime"];
  [lines addObject:[NSString stringWithFormat:@"Uploaded: %@",
      stamp ? TKRelativeDate(stamp) : @"Unavailable"]];
  double duration = info[@"duration"] ? [info[@"duration"] doubleValue] : 0;
  AVPlayerItem *item = TKCurrentPlayer.currentItem;
  if (duration <= 0 && item) {
    double playerDuration = CMTimeGetSeconds(item.duration);
    if (isfinite(playerDuration) && playerDuration > 0)
      duration = playerDuration;
  }
  [lines addObject:[NSString stringWithFormat:@"Duration: %@",
      duration > 0 ? [NSString stringWithFormat:@"%dm %02ds",
          (int)duration / 60, (int)duration % 60] : @"Unavailable"]];
  [lines addObject:[NSString stringWithFormat:@"Likes: %@",
      TKFormattedCount(counts[@"diggCount"])]];
  [lines addObject:[NSString stringWithFormat:@"Comments: %@",
      TKFormattedCount(counts[@"commentCount"])]];
  [lines addObject:[NSString stringWithFormat:@"Shares: %@",
      TKFormattedCount(counts[@"shareCount"])]];
  [lines addObject:[NSString stringWithFormat:@"Plays: %@",
      TKFormattedCount(counts[@"playCount"])]];
  // Resolution / fps from the real player track, when there is one.
  NSString *resolution = @"Unavailable";
  NSString *fps = @"Unavailable";
  for (AVPlayerItemTrack *track in item.tracks ?: @[]) {
    AVAssetTrack *assetTrack = track.assetTrack;
    if (![assetTrack.mediaType isEqualToString:AVMediaTypeVideo]) continue;
    CGSize size = CGSizeApplyAffineTransform(assetTrack.naturalSize,
                                             assetTrack.preferredTransform);
    size = CGSizeMake(fabs(size.width), fabs(size.height));
    if (size.width > 0 && size.height > 0)
      resolution = [NSString stringWithFormat:@"%dx%d",
          (int)size.width, (int)size.height];
    if (assetTrack.nominalFrameRate > 0)
      fps = [NSString stringWithFormat:@"%.0f fps",
          assetTrack.nominalFrameRate];
    break;
  }
  if ([resolution isEqualToString:@"Unavailable"] && item) {
    CGSize size = item.presentationSize;
    if (size.width > 0 && size.height > 0)
      resolution = [NSString stringWithFormat:@"%dx%d",
          (int)size.width, (int)size.height];
  }
  [lines addObject:[NSString stringWithFormat:@"Resolution: %@", resolution]];
  [lines addObject:[NSString stringWithFormat:@"Frame rate: %@", fps]];
  UIWindow *window = TKAppWindow();
  UIViewController *presenter = window.rootViewController;
  while (presenter.presentedViewController)
    presenter = presenter.presentedViewController;
  if (!presenter) return;
  UIAlertController *alert = [UIAlertController
      alertControllerWithTitle:@"Video info"
                       message:[lines componentsJoinedByString:@"\n"]
                preferredStyle:UIAlertControllerStyleAlert];
  [alert addAction:[UIAlertAction actionWithTitle:@"Done"
                                            style:UIAlertActionStyleDefault
                                          handler:nil]];
  [presenter presentViewController:alert animated:YES completion:nil];
}

// ---------------------------------------------------------- screenshot mode
static void TKSetScreenshotMode(BOOL on) {
  if (TKScreenshotOn == on) return;
  TKScreenshotOn = on;
  NSInteger token = ++TKScreenshotToken;
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.screenshotMode" object:@(on)];
  TKToast(on ? @"Screenshot mode — two-finger tap to exit"
             : @"Screenshot mode off");
  TKFeaturesApply();
  TKUpdateProgress();
  TKUpdateOverlay();
  if (on) {
    // Safety: never stay hidden. Auto-restore after 30 seconds.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(30 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
      if (TKScreenshotOn && token == TKScreenshotToken)
        TKSetScreenshotMode(NO);
    });
  }
}

// ------------------------------------------------------ clock/battery pill
// Small draggable overlay in its own window; only the pill takes
// touches. Battery monitoring is on only while the battery part shows.
static TKBarWindow *TKOverlayWindow;
static UIButton *TKOverlayPill;
static NSTimer *TKOverlayTimer;

@interface TKOverlayTarget : NSObject
@end
@implementation TKOverlayTarget
- (void)pan:(UIPanGestureRecognizer *)gesture {
  CGPoint move = [gesture translationInView:TKOverlayWindow];
  TKOverlayPill.center = CGPointMake(TKOverlayPill.center.x + move.x,
                                     TKOverlayPill.center.y + move.y);
  [gesture setTranslation:CGPointZero inView:TKOverlayWindow];
  if (gesture.state == UIGestureRecognizerStateEnded) {
    CGRect bounds = TKOverlayWindow.bounds;
    CGFloat x = MAX(60, MIN(bounds.size.width - 60, TKOverlayPill.center.x));
    CGFloat y = MAX(70, MIN(bounds.size.height - 70, TKOverlayPill.center.y));
    TKOverlayPill.center = CGPointMake(x, y);
    [NSUserDefaults.standardUserDefaults
        setObject:@{@"x": @(x), @"y": @(y)}
           forKey:@"tokify.overlayPosition"];
  }
}
@end

static void TKUpdateOverlay(void) {
  BOOL showClock = TKOn(@"fun.showClock");
  BOOL showBattery = TKOn(@"fun.showBattery");
  BOOL show = (showClock || showBattery) && !TKScreenshotOn;
  UIDevice.currentDevice.batteryMonitoringEnabled = show && showBattery;
  if (!show) {
    TKOverlayWindow.hidden = YES;
    [TKOverlayTimer invalidate];
    TKOverlayTimer = nil;
    return;
  }
  if (!TKOverlayWindow) {
    UIWindow *app = TKAppWindow();
    if (!app) return;
    TKOverlayWindow = [[TKBarWindow alloc]
        initWithWindowScene:app.windowScene];
    TKOverlayWindow.windowLevel = UIWindowLevelNormal + 2;
    TKOverlayWindow.backgroundColor = UIColor.clearColor;
    UIViewController *vc = [UIViewController new];
    vc.view.backgroundColor = UIColor.clearColor;
    TKOverlayWindow.rootViewController = vc;
    TKOverlayPill = [UIButton buttonWithType:UIButtonTypeCustom];
    TKOverlayPill.layer.cornerRadius = 18;
    TKOverlayPill.layer.cornerCurve = kCACornerCurveContinuous;
    TKOverlayPill.titleLabel.font =
        [UIFont systemFontOfSize:13 weight:UIFontWeightBold];
    TKOverlayPill.accessibilityLabel = @"Tokify clock and battery";
    static TKOverlayTarget *target;
    if (!target) target = [TKOverlayTarget new];
    [TKOverlayPill addGestureRecognizer:
        [[UIPanGestureRecognizer alloc] initWithTarget:target
                                                action:@selector(pan:)]];
    NSDictionary *saved = [NSUserDefaults.standardUserDefaults
        dictionaryForKey:@"tokify.overlayPosition"];
    CGRect bounds = app.bounds;
    CGFloat x = saved ? [saved[@"x"] doubleValue] : bounds.size.width / 2;
    CGFloat y = saved ? [saved[@"y"] doubleValue] : 110;
    TKOverlayPill.frame = CGRectMake(0, 0, 150, 36);
    TKOverlayPill.center = CGPointMake(x, y);
    [vc.view addSubview:TKOverlayPill];
    TKOverlayWindow.touchView = TKOverlayPill;
  }
  NSMutableArray<NSString *> *parts = [NSMutableArray array];
  if (showClock) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.dateStyle = NSDateFormatterNoStyle;
    formatter.timeStyle = NSDateFormatterShortStyle;
    [parts addObject:[formatter stringFromDate:NSDate.date]];
  }
  if (showBattery) {
    float level = UIDevice.currentDevice.batteryLevel;
    if (level < 0) {
      [parts addObject:@"Battery --%"];
    } else {
      BOOL charging = UIDevice.currentDevice.batteryState ==
                      UIDeviceBatteryStateCharging ||
                      UIDevice.currentDevice.batteryState ==
                      UIDeviceBatteryStateFull;
      [parts addObject:[NSString stringWithFormat:@"%d%%%@",
          (int)lroundf(level * 100), charging ? @" charging" : @""]];
    }
  }
  [TKOverlayPill setTitle:[parts componentsJoinedByString:@"  ·  "]
                 forState:UIControlStateNormal];
  [TKOverlayPill setTitleColor:[TKSettings colorFromHex:@"#0d1a10"]
                      forState:UIControlStateNormal];
  TKOverlayPill.backgroundColor =
      [TKAppearanceAccent() colorWithAlphaComponent:0.92];
  [TKOverlayPill sizeToFit];
  CGRect frame = TKOverlayPill.frame;
  frame.size.width += 32;
  frame.size.height = 36;
  CGPoint center = TKOverlayPill.center;
  TKOverlayPill.frame = frame;
  TKOverlayPill.center = center;
  TKOverlayWindow.hidden = NO;
  if (!TKOverlayTimer)
    TKOverlayTimer = [NSTimer scheduledTimerWithTimeInterval:20
                                                     repeats:YES
                                                       block:^(NSTimer *t) {
      TKUpdateOverlay();
    }];
}

// ------------------------------------------------- geometry detection
// Beta 11: class-name fragments are guesswork against TikTok 48.x and
// half the tweaks silently never matched. This pass detects the feed
// chrome by what it IS on screen — accessibility labels + position —
// which does not depend on internal class names at all:
//   right rail  = Like/Comment/Share buttons stacked on the right edge
//   top tabs    = Following / For You near the top centre
//   caption     = username/caption labels in the bottom-left
//   tab bar     = Home/Shop/Create/Inbox/Profile row at the very bottom
//     (TikTok's bar is custom; there may be no UITabBarController, so
//      Hide Shop / new tab bar / accent had nothing to act on)
// Everything is restored when its toggle is off (TKSetHiddenByTokify
// remembers original alpha), and counts land in Diagnostics.
static NSString *TKViewLabel(UIView *view) {
  NSMutableString *label = [NSMutableString string];
  if (view.accessibilityLabel.length)
    [label appendFormat:@"%@ ", view.accessibilityLabel];
  if (view.accessibilityIdentifier.length)
    [label appendFormat:@"%@ ", view.accessibilityIdentifier];
  if ([view isKindOfClass:UIButton.class]) {
    NSString *title = [(UIButton *)view titleForState:UIControlStateNormal];
    if (title.length) [label appendFormat:@"%@ ", title];
  }
  if ([view isKindOfClass:UILabel.class] && ((UILabel *)view).text.length)
    [label appendString:((UILabel *)view).text];
  return label;
}
static BOOL TKLabelHas(NSString *label, NSArray<NSString *> *words) {
  NSString *lower = label.lowercaseString;
  for (NSString *word in words)
    if ([lower containsString:word]) return YES;
  return NO;
}
// Ancestor that looks like one tab-bar item (narrow, bottom-anchored).
static UIView *TKTabItemAncestor(UIView *view, UIWindow *window) {
  UIView *item = view;
  for (int i = 0; i < 4 && item.superview; i++) {
    CGRect frame = [item convertRect:item.bounds toView:window];
    if (frame.size.width >= 36 && frame.size.width <= 120 &&
        frame.size.height >= 30 && frame.size.height <= 90)
      return item;
    item = item.superview;
    if (item == window) break;
  }
  return view;
}
static void TKGeometryApply(UIWindow *window, BOOL hideRail,
                            BOOL hideCaption, BOOL hideTabs, BOOL hideLive) {
  CGFloat w = window.bounds.size.width, h = window.bounds.size.height;
  if (w < 100 || h < 100) return;
  BOOL coloursAccent = TKOn(@"appearance.coloursAccent");
  BOOL capsule = TKOn(@"appearance.capsuleTabs");
  CGFloat railOpacity = [TKPick(@"appearance.buttonOpacity") floatValue] / 100.0;
  if (railOpacity <= 0) railOpacity = 1;
  __block NSInteger rail = 0, caption = 0, topTabs = 0;
  TKHideTopTabsHidden = 0; TKHideRailHidden = 0; TKHideCaptionHidden = 0;
  __block NSInteger tabItems = 0, shopHidden = 0;
  __block NSInteger tabTinted = TKAppearTabTinted, railTinted = 0, topTinted = 0;
  __block NSInteger captionsStyled = 0, followTinted = 0;
  UIColor *accent = TKAppearanceAccent();
  __block UIView *tabContainer = nil;
  __block UIView *topTabParent = nil;
  // Beta 17: top-row candidates for position-based hide. TikTok
  // 48.1.0 top bar is LIVE | <city> | Following | Shop | For You;
  // exact-label matching missed it (labels may carry suffixes, city
  // name unknown, Shop/LIVE were not in the hide set). Collect
  // short labelled items in the top strip; after the walk, if a row
  // of >=3 shares a baseline and includes Following/For You, the
  // whole row is the tab bar.
  __block NSMutableArray<UIView *> *topRow = [NSMutableArray array];
  // Beta 18: collect first, style after the walk. Tab items need
  // selected-state + unique-item handling, caption labels need
  // proof this screen is actually the feed (rail/top tabs seen)
  // before any caption/high-contrast styling touches them.
  __block NSMutableArray<UIView *> *tabItemViews = [NSMutableArray array];
  __block NSMutableDictionary<NSValue *, NSString *> *tabItemNames =
      [NSMutableDictionary dictionary];
  __block NSMutableArray<UILabel *> *captionCandidates =
      [NSMutableArray array];
  __block NSMutableArray<UIView *> *topTabLabelViews =
      [NSMutableArray array];
  TKWalk(window, 0, ^(UIView *view) {
    if (TKIsTokifyView(view) || view.hidden) return;
    if (view.window != window) return;
    CGRect frame = [view convertRect:view.bounds toView:window];
    if (frame.size.width < 8 || frame.size.height < 8) return;
    if (!CGRectIntersectsRect(frame, window.bounds)) return;
    NSString *label = TKViewLabel(view);
    BOOL isButton = [view isKindOfClass:UIButton.class] ||
                    [view isKindOfClass:UIControl.class];
    // --- bottom tab bar items (custom bar included): collect
    // unique items; tint/hide after the walk (beta 18).
    if (frame.origin.y > h * 0.88 &&
        TKLabelHas(label, @[@"home", @"shop", @"create", @"inbox",
                            @"profile", @"friends", @"discover"]) &&
        frame.size.width < w * 0.45) {
      UIView *item = TKTabItemAncestor(view, window);
      NSValue *key = [NSValue valueWithPointer:(__bridge void *)item];
      if (!tabItemNames[key]) {
        [tabItemViews addObject:item];
        tabItemNames[key] = label.lowercaseString;
      }
      // Container: SMALLEST bottom-anchored wide ancestor, height
      // capped at a real tab bar (49 + safe area). Before, the
      // last/widest ancestor up to 130pt won, so the capsule
      // outline was ~2x tab-bar height with empty space below the
      // labels (beta 17 screenshots, feed + inbox).
      for (UIView *v = item.superview; v && v != window; v = v.superview) {
        CGRect vf = [v convertRect:v.bounds toView:window];
        if (vf.size.width > w * 0.8 && vf.size.height >= 44 &&
            vf.size.height <= 96 && vf.origin.y > h - 120 &&
            vf.origin.y + vf.size.height >= h - 4) {
          if (!tabContainer ||
              vf.size.height < tabContainer.bounds.size.height)
            tabContainer = v;
        }
      }
      return;
    }
    // --- right rail buttons. Beta 21: TikTok 48.1 rail items are
    // not necessarily UIControls (element-based interaction layer),
    // so requiring isButton read rail 0. Any rail-sized labelled
    // view on the right edge counts, deduped by view.
    if (frame.origin.x > w * 0.70 &&
        frame.origin.y > h * 0.28 && frame.origin.y < h * 0.88 &&
        frame.size.width >= 24 && frame.size.width <= 110 &&
        frame.size.height >= 24 && frame.size.height <= 130 &&
        TKLabelHas(label, @[@"like", @"comment", @"share", @"favorite",
                            @"favourite", @"save", @"collect"])) {
      rail++;
      TKSetHiddenByTokify(view, hideRail);
      if (hideRail) TKHideRailHidden = rail;
      if (!hideRail) {
        // Icon + count label in accent; originals restored when off.
        TKTintSubtree(view, accent, coloursAccent, 0);
        if (coloursAccent) railTinted++;
        if (railOpacity < 1) {
          if (!objc_getAssociatedObject(view, TKOrigOpacityKey))
            objc_setAssociatedObject(view, TKOrigOpacityKey, @(view.alpha),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          view.alpha = railOpacity;
        } else {
          NSNumber *orig = objc_getAssociatedObject(view, TKOrigOpacityKey);
          if (orig) {
            view.alpha = orig.doubleValue;
            objc_setAssociatedObject(view, TKOrigOpacityKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          }
        }
      }
      return;
    }
    // Top-strip row candidates (see topRow above): short label,
    // tab-sized, below the status bar, above the feed chrome.
    if (frame.origin.y >= 36 && frame.origin.y < 175 &&
        frame.size.height >= 16 && frame.size.height <= 64 &&
        frame.size.width >= 28 && frame.size.width <= w * 0.42 &&
        label.length >= 2 && label.length <= 40 &&
        !TKLabelHas(label, @[@"search", @"profile picture", @"avatar"]))
      [topRow addObject:view];
    // --- top tabs Following / For You (+ LIVE / Shop entries)
    if (frame.origin.y < 190 && frame.origin.x > w * 0.04 &&
        frame.origin.x < w * 0.97 && frame.size.width < w * 0.55 &&
        TKLabelHas(label, @[@"following", @"for you", @"friends",
                            @"explore", @"shop", @"live"])) {
      topTabs++;
      // Hide the whole tab-control container, not just the label:
      // the underline/container otherwise stays and TikTok re-shows
      // the label inside it. Climb to a wide, short, top-anchored
      // ancestor; fall back to the matched view itself.
      UIView *tabControl = view;
      for (UIView *v = view.superview; v && v != window;
           v = v.superview) {
        CGRect vf = [v convertRect:v.bounds toView:window];
        if (vf.origin.y < 190 && vf.size.height >= 28 &&
            vf.size.height <= 76 && vf.size.width >= 140 &&
            vf.size.width < w * 0.98)
          tabControl = v;
        else if (vf.size.height > 110) break;
      }
      // LIVE / Shop entries also obey their own toggles when
      // Hide top tabs is off.
      BOOL entryHide = hideTabs ||
          (hideLive && TKLabelHas(label, @[@"live"]) &&
           !TKLabelHas(label, @[@"following", @"for you"])) ||
          (TKOn(@"feed.hideShop") && TKLabelHas(label, @[@"shop"]) &&
           !TKLabelHas(label, @[@"following", @"for you"]));
      // Container only hides with Hide top tabs; a LIVE/Shop-only
      // hide must not take the whole tab bar with it.
      TKSetHiddenByTokify(tabControl, hideTabs);
      if (tabControl != view || entryHide)
        TKSetHiddenByTokify(view, entryHide);
      if (hideTabs) TKHideTopTabsHidden = topTabs;
      if (!entryHide) {
        TKTintSubtree(view, accent, coloursAccent, 0);
        if (coloursAccent) topTinted++;
      }
      if (view.superview && view.superview != window)
        topTabParent = view.superview;
      if (![topTabLabelViews containsObject:view])
        [topTabLabelViews addObject:view];
      return;
    }
    if (hideLive && isButton && frame.origin.y < 150 &&
        TKLabelHas(label, @[@"live"]) &&
        !TKLabelHas(label, @[@"following", @"for you"])) {
      TKSetHiddenByTokify(view, YES);
      return;
    }
    // --- Follow buttons (profile, feed, comments): accent background
    // with readable ink, originals restored when off. Exact "Follow"
    // only, never "Following" (already-followed state stays TikTok's).
    if (isButton && frame.size.width >= 56 && frame.size.width <= 220 &&
        frame.size.height >= 28 && frame.size.height <= 64) {
      NSString *trimmed = [label stringByTrimmingCharactersInSet:
          NSCharacterSet.whitespaceCharacterSet];
      if ([trimmed isEqualToString:@"Follow"] ||
          [trimmed hasPrefix:@"Follow "]) {
        UIButton *button = (UIButton *)view;
        TKStoreOnce(button, TKOrigBgKey, button.backgroundColor);
        TKStoreOnce(button, TKOrigTitleKey,
            [button titleColorForState:UIControlStateNormal]);
        if (coloursAccent) {
          button.backgroundColor = accent;
          [button setTitleColor:TKOnAccentInk(accent)
                       forState:UIControlStateNormal];
          followTinted++;
        } else {
          button.backgroundColor = TKStored(button, TKOrigBgKey);
          [button setTitleColor:TKStored(button, TKOrigTitleKey)
                       forState:UIControlStateNormal];
        }
        return;
      }
    }
    // --- caption / username candidate labels, bottom-left.
    // Collected only; styled after the walk IF this screen proved
    // to be the feed (rail or top tabs detected). Beta 17 styled
    // these by position alone, so inbox rows in the same zone got
    // white high-contrast text on white and names hidden.
    if ([view isKindOfClass:UILabel.class] &&
        frame.origin.x < w * 0.72 && frame.origin.y > h * 0.62 &&
        frame.origin.y < h * 0.88 && frame.size.width > 40) {
      UILabel *text = (UILabel *)view;
      if (text.text.length < 2) return;
      if (TKLabelHas(label, @[@"home", @"shop", @"create", @"inbox",
                              @"profile", @"friends"])) return;
      [captionCandidates addObject:text];
      return;
    }
  });
  // Beta 18 post-walk: tab items, then caption candidates.
  {
    // Player seen also proves feed: captions must not stay unstyled
    // just because rail/top detection missed on a new layout.
    BOOL feedChrome = rail > 0 || topTabs > 0 || TKPlayerSeen;
    // --- tab items: unique, sorted, selected-aware
    NSArray<UIView *> *items = [tabItemViews sortedArrayUsingComparator:
        ^NSComparisonResult(UIView *a, UIView *b) {
      CGFloat ax = [a convertRect:a.bounds toView:window].origin.x;
      CGFloat bx = [b convertRect:b.bounds toView:window].origin.x;
      return ax < bx ? NSOrderedAscending
                     : ax > bx ? NSOrderedDescending : NSOrderedSame;
    }];
    tabItems = items.count;
    NSInteger selectedItem = -1;
    for (NSUInteger i = 0; i < items.count; i++) {
      __block BOOL trait = NO;
      TKWalk(items[i], 0, ^(UIView *sub) {
        if (sub.accessibilityTraits & UIAccessibilityTraitSelected)
          trait = YES;
      });
      if (trait) selectedItem = (NSInteger)i;
    }
    if (selectedItem < 0 && TKTabController &&
        TKTabController.viewControllers.count == items.count)
      selectedItem = TKTabController.selectedIndex;
    if (selectedItem < 0) {
      // Fallback: boldest tab label is TikTok's selected item.
      CGFloat best = 0;
      for (NSUInteger i = 0; i < items.count; i++) {
        __block CGFloat weight = 0;
        TKWalk(items[i], 0, ^(UIView *sub) {
          if ([sub isKindOfClass:UILabel.class] &&
              ((UILabel *)sub).text.length) {
            UIFontDescriptorSymbolicTraits traits =
                ((UILabel *)sub).font.fontDescriptor.symbolicTraits;
            if (traits & UIFontDescriptorTraitBold) weight = 1;
          }
        });
        if (weight > best) { best = weight; selectedItem = (NSInteger)i; }
      }
    }
    BOOL darkBar = window.traitCollection.userInterfaceStyle !=
                   UIUserInterfaceStyleLight;
    UIColor *grey = darkBar ? [UIColor colorWithWhite:1 alpha:0.62]
                            : [UIColor colorWithWhite:0 alpha:0.52];
    for (NSUInteger i = 0; i < items.count; i++) {
      UIView *item = items[i];
      NSString *name = tabItemNames[
          [NSValue valueWithPointer:(__bridge void *)item]] ?: @"";
      if ([name containsString:@"shop"]) {
        BOOL hide = TKOn(@"feed.hideShop");
        TKSetHiddenByTokify(item, hide);
        if (hide) shopHidden++;
      }
      if ([name containsString:@"create"]) {
        // Centre + stays TikTok's own (white in Dieu's shot).
        TKTintSubtree(item, accent, NO, 0);
        continue;
      }
      BOOL selected = (NSInteger)i == selectedItem;
      // Beta 23: selected = contrast-safe accent, rest = grey.
      // All-pale-accent hid which tab was selected on light bars.
      UIColor *colour = selected
          ? (darkBar ? TKAccentOnDark() : TKAccentOnLight())
          : grey;
      if (selected || coloursAccent) tabTinted++;
      TKStoreOnce(item, TKOrigTintKey, item.tintColor);
      item.tintColor = colour;
      __block BOOL labelDone = NO;
      TKWalk(item, 0, ^(UIView *sub) {
        if ([sub isKindOfClass:UILabel.class]) {
          UILabel *label = (UILabel *)sub;
          TKStoreOnce(label, TKOrigTextKey, label.textColor);
          // One label per item takes the colour; duplicate/ghost
          // labels TikTok stacks for state changes restore to
          // original instead of doubling ("Profile" ghost).
          if (!labelDone && label.text.length) {
            label.textColor = colour;
            labelDone = YES;
          } else if (label.text.length) {
            UIColor *orig = TKStored(label, TKOrigTextKey);
            if (orig) label.textColor = orig;
          }
        } else if ([sub isKindOfClass:UIImageView.class]) {
          UIImageView *imageView = (UIImageView *)sub;
          CGFloat side = MAX(imageView.bounds.size.width,
                             imageView.bounds.size.height);
          if (imageView.image && side > 8 && side <= 40) {
            TKStoreOnce(imageView, TKOrigImageKey, imageView.image);
            UIImage *orig = TKStored(imageView, TKOrigImageKey);
            imageView.image = [orig imageWithRenderingMode:
                UIImageRenderingModeAlwaysTemplate];
            imageView.tintColor = colour;
          }
        } else if ([sub isKindOfClass:UIButton.class]) {
          UIButton *button = (UIButton *)sub;
          TKStoreOnce(button, TKOrigTitleKey,
              [button titleColorForState:UIControlStateNormal]);
          if ([button titleForState:UIControlStateNormal].length)
            [button setTitleColor:colour
                         forState:UIControlStateNormal];
          UIImage *image = [button imageForState:UIControlStateNormal];
          if (image && button.bounds.size.width <= 64 &&
              button.bounds.size.height <= 64) {
            TKStoreOnce(button, TKOrigImageKey, image);
            UIImage *orig = TKStored(button, TKOrigImageKey);
            [button setImage:[orig imageWithRenderingMode:
                UIImageRenderingModeAlwaysTemplate]
                    forState:UIControlStateNormal];
            button.tintColor = colour;
          }
        }
      });
    }
    // --- caption candidates: feed screens only
    for (UILabel *text in captionCandidates) {
      if (!feedChrome) {
        TKRestoreCaptionLabel(text);
        continue;
      }
      caption++;
      TKSetHiddenByTokify(text, hideCaption);
      if (hideCaption) { TKHideCaptionHidden = caption; continue; }
      TKStoreOnce(text, TKOrigColorKey, text.textColor);
      TKStyleCaptionLabel(text);
      captionsStyled++;
      NSString *captionBg = TKPick(@"appearance.captionBackground");
      TKStoreOnce(text, TKOrigBgKey, text.backgroundColor);
      if ([captionBg isEqualToString:@"Solid"]) {
        text.backgroundColor = TKOn(@"appearance.bgAccent")
            ? [accent colorWithAlphaComponent:0.55]
            : [UIColor colorWithWhite:0 alpha:0.55];
        text.layer.cornerRadius = 8;
        text.clipsToBounds = YES;
      } else if ([captionBg isEqualToString:@"None"]) {
        text.backgroundColor = UIColor.clearColor;
      } else if (![captionBg isEqualToString:@"Blur"]) {
        text.backgroundColor = TKStored(text, TKOrigBgKey);
      }
      if (TKOn(@"features.copyDesc") && text.text.length > 12)
        TKEnsureLongPress(text, @selector(copyLabel:));
      if ([text.text hasPrefix:@"@"] && !TKOn(@"privacy.streamer")) {
        NSString *nameColour = TKPick(@"myname.nameColour");
        if (TKOn(@"myname.gradientName"))
          text.textColor = TKGradientColour(text.bounds.size);
        else if ([nameColour isEqualToString:@"Pink"])
          text.textColor = [TKSettings colorFromHex:@"#ff5c8a"];
        else if ([nameColour isEqualToString:@"Cyan"])
          text.textColor = [TKSettings colorFromHex:@"#25f4ee"];
        else if ([nameColour isEqualToString:@"Gold"])
          text.textColor = [TKSettings colorFromHex:@"#ffc24b"];
        else if ([nameColour isEqualToString:@"White"])
          text.textColor = TKStored(text, TKOrigColorKey);
        else
          text.textColor = accent;
      }
    }
  }
  // Beta 17 position-based top-row hide/restore: group candidates
  // by baseline; a row with >=3 items including Following or
  // For You is the top tab bar (city tab included by position,
  // whatever it is called). Hide every item in that row when
  // hideTabs is on; restore when off. Search icon (unlabelled /
  // excluded above) stays.
  {
    NSMutableDictionary<NSNumber *, NSMutableArray<UIView *> *> *rows =
        [NSMutableDictionary dictionary];
    for (UIView *candidate in topRow) {
      CGRect cf = [candidate convertRect:candidate.bounds toView:window];
      NSNumber *baseline = @(llround((cf.origin.y + cf.size.height / 2) / 14.0));
      if (!rows[baseline]) rows[baseline] = [NSMutableArray array];
      [rows[baseline] addObject:candidate];
    }
    for (NSNumber *baseline in rows) {
      NSArray<UIView *> *row = rows[baseline];
      if (row.count < 3) continue;
      BOOL hasFeedTab = NO;
      for (UIView *candidate in row)
        if (TKLabelHas(TKViewLabel(candidate),
                       @[@"following", @"for you"]))
          hasFeedTab = YES;
      if (!hasFeedTab) continue;
      for (UIView *candidate in row) {
        // Only tab-sized items were collected; hide those directly.
        // LIVE/Shop keep their own toggles when hideTabs is off.
        NSString *clabel = TKViewLabel(candidate);
        BOOL entryHide = hideTabs ||
            (hideLive && TKLabelHas(clabel, @[@"live"])) ||
            (TKOn(@"feed.hideShop") && TKLabelHas(clabel, @[@"shop"]));
        TKSetHiddenByTokify(candidate, entryHide);
      }
      // Count the row as detected top tabs even when not hiding
      // (beta 19 read top tabs 0 with Following/For You on screen).
      topTabs = MAX(topTabs, (NSInteger)row.count);
      for (UIView *candidate in row)
        if (TKOn(@"feed.hideShop") &&
            TKLabelHas(TKViewLabel(candidate), @[@"shop"]))
          shopHidden = MAX(shopHidden, 1);
      if (hideTabs)
        TKHideTopTabsHidden = MAX(TKHideTopTabsHidden,
                                  (NSInteger)row.count);
      break;
    }
  }
  // Capsule pill behind top tabs, restorable. Beta 18: the pill
  // must wrap the Following/For You labels visibly. Before, any
  // superview 24-64pt tall got an opaque accent background; when
  // that superview was a sibling background (not the labels'
  // ancestor) it drew a huge empty teal pill OVER the tab row
  // with the labels hidden under it. Now: common ancestor of the
  // actual labels, height/width fitted to the label row, labels
  // brought to front with readable ink — or no capsule at all.
  if (topTabLabelViews.count >= 2 && !hideTabs) {
    // Common ancestor of the first two tab labels.
    UIView *common = nil;
    for (UIView *v = topTabLabelViews[0].superview; v && v != window;
         v = v.superview) {
      BOOL containsSecond = NO;
      for (UIView *u = topTabLabelViews[1]; u; u = u.superview)
        if (u == v) containsSecond = YES;
      if (containsSecond) { common = v; break; }
      if (v.bounds.size.height > 72) break;
    }
    if (common) topTabParent = common;
    CGRect pf = topTabParent
        ? [topTabParent convertRect:topTabParent.bounds toView:window]
        : CGRectZero;
    // Label row bounding box in window coordinates.
    CGRect rowBox = CGRectNull;
    for (UIView *labelView in topTabLabelViews) {
      CGRect lf = [labelView convertRect:labelView.bounds toView:window];
      rowBox = CGRectIsNull(rowBox) ? lf : CGRectUnion(rowBox, lf);
    }
    BOOL labelsInside = common != nil;
    BOOL fitsRow = pf.size.height >= 28 && pf.size.height <= 56 &&
        pf.size.width <= rowBox.size.width + 96 &&
        pf.size.width >= rowBox.size.width &&
        pf.size.width < w * 0.95;
    if (topTabParent && labelsInside && fitsRow) {
      if (!objc_getAssociatedObject(topTabParent, TKContainerStyleKey)) {
        objc_setAssociatedObject(topTabParent, TKContainerStyleKey, @[
          topTabParent.backgroundColor ?: NSNull.null,
          @(topTabParent.layer.cornerRadius),
          @(topTabParent.layer.borderWidth),
          topTabParent.layer.borderColor
              ? (__bridge id)topTabParent.layer.borderColor : NSNull.null,
          @(topTabParent.clipsToBounds),
        ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      }
      if (capsule) {
        // Beta 20: subtle translucent-dark pill, accent border
        // only. Accent-fill at 0.24-0.38 over a light video made a
        // huge pale-green slab with black labels (Dieu's shot).
        UIColor *pill = [UIColor colorWithWhite:0 alpha:0.38];
        topTabParent.backgroundColor = pill;
        topTabParent.layer.cornerRadius =
            MAX(14, topTabParent.bounds.size.height / 2);
        topTabParent.layer.cornerCurve = kCACornerCurveContinuous;
        topTabParent.layer.borderWidth = 1;
        topTabParent.layer.borderColor =
            [accent colorWithAlphaComponent:0.55].CGColor;
        topTabParent.clipsToBounds = NO;
        // Labels on top, readable: bring each label's direct child
        // of the pill to front and set ink that contrasts the pill.
        for (UIView *labelView in topTabLabelViews) {
          UIView *child = labelView;
          while (child.superview && child.superview != topTabParent)
            child = child.superview;
          if (child.superview == topTabParent)
            [topTabParent bringSubviewToFront:child];
          TKWalk(labelView, 0, ^(UIView *sub) {
            if ([sub isKindOfClass:UILabel.class]) {
              UILabel *label = (UILabel *)sub;
              TKStoreOnce(label, TKOrigTextKey, label.textColor);
              // White on the dark pill; selected (bold) full
              // white, the rest softened — never black ink.
              BOOL selected = (label.font.fontDescriptor.symbolicTraits &
                               UIFontDescriptorTraitBold) != 0;
              label.textColor = selected ? UIColor.whiteColor
                  : [UIColor colorWithWhite:1 alpha:0.72];
            }
          });
        }
      } else {
        NSArray *orig = objc_getAssociatedObject(topTabParent, TKContainerStyleKey);
        if (orig) {
          topTabParent.backgroundColor =
              orig[0] == NSNull.null ? nil : orig[0];
          topTabParent.layer.cornerRadius = [orig[1] doubleValue];
          topTabParent.layer.borderWidth = [orig[2] doubleValue];
          topTabParent.layer.borderColor =
              orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
          topTabParent.clipsToBounds = [orig[4] boolValue];
        }
        for (UIView *labelView in topTabLabelViews)
          TKWalk(labelView, 0, ^(UIView *sub) {
            if ([sub isKindOfClass:UILabel.class]) {
              UIColor *origText = TKStored((UILabel *)sub, TKOrigTextKey);
              if (origText) ((UILabel *)sub).textColor = origText;
            }
          });
      }
    } else if (topTabParent &&
               objc_getAssociatedObject(topTabParent, TKContainerStyleKey)) {
      // Guard failed: never draw the pill; restore any earlier one.
      NSArray *orig = objc_getAssociatedObject(topTabParent, TKContainerStyleKey);
      topTabParent.backgroundColor = orig[0] == NSNull.null ? nil : orig[0];
      topTabParent.layer.cornerRadius = [orig[1] doubleValue];
      topTabParent.layer.borderWidth = [orig[2] doubleValue];
      topTabParent.layer.borderColor =
          orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
      topTabParent.clipsToBounds = [orig[4] boolValue];
    }
  }
  // Custom tab bar restyle when there is no UITabBarController bar.
  // Beta 18: if a real UITabBar exists it is already restyled in
  // TKApplyTabBar; restyling its container too drew a second,
  // taller capsule outline around it. Container must also be a
  // real tab-bar height (<=96 incl. safe area) — never taller.
  if (tabContainer && tabItems >= 3 && TKTabController &&
      objc_getAssociatedObject(tabContainer, TKContainerStyleKey)) {
    NSArray *orig = objc_getAssociatedObject(tabContainer, TKContainerStyleKey);
    tabContainer.backgroundColor = orig[0] == NSNull.null ? nil : orig[0];
    tabContainer.layer.cornerRadius = [orig[1] doubleValue];
    tabContainer.layer.borderWidth = [orig[2] doubleValue];
    tabContainer.layer.borderColor =
        orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
    tabContainer.clipsToBounds = [orig[4] boolValue];
  }
  if (tabContainer && tabItems >= 3 && !TKTabController &&
      tabContainer.bounds.size.height <= 96) {
    BOOL newTabBar = TKOn(@"appearance.newTabBar");
    BOOL adaptive = TKOn(@"appearance.adaptive");
    BOOL bgAccent = TKOn(@"appearance.bgAccent");
    if (!objc_getAssociatedObject(tabContainer, TKContainerStyleKey)) {
      objc_setAssociatedObject(tabContainer, TKContainerStyleKey, @[
        tabContainer.backgroundColor ?: NSNull.null,
        @(tabContainer.layer.cornerRadius),
        @(tabContainer.layer.borderWidth),
        tabContainer.layer.borderColor
            ? (__bridge id)tabContainer.layer.borderColor : NSNull.null,
        @(tabContainer.clipsToBounds),
      ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if (newTabBar || adaptive || bgAccent || coloursAccent) {
      tabContainer.backgroundColor = adaptive || bgAccent
          ? [accent colorWithAlphaComponent:0.22]
          : coloursAccent
              ? [accent colorWithAlphaComponent:0.12]
              : [UIColor colorWithWhite:0.04 alpha:0.72];
      if (newTabBar) {
        tabContainer.layer.cornerRadius =
            MIN(24, tabContainer.bounds.size.height / 2);
        tabContainer.layer.cornerCurve = kCACornerCurveContinuous;
        tabContainer.layer.borderWidth = 1;
        tabContainer.layer.borderColor = coloursAccent
            ? [accent colorWithAlphaComponent:0.45].CGColor
            : [UIColor colorWithWhite:1 alpha:0.14].CGColor;
        // No clip: clipping cut icon tops; height is the bar's own.
        tabContainer.clipsToBounds = NO;
      } else {
        NSArray *orig = objc_getAssociatedObject(tabContainer, TKContainerStyleKey);
        if (orig) {
          tabContainer.layer.cornerRadius = [orig[1] doubleValue];
          tabContainer.layer.borderWidth = [orig[2] doubleValue];
          tabContainer.layer.borderColor =
              orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
          tabContainer.clipsToBounds = [orig[4] boolValue];
        }
      }
    } else {
      NSArray *orig = objc_getAssociatedObject(tabContainer, TKContainerStyleKey);
      if (orig) {
        tabContainer.backgroundColor = orig[0] == NSNull.null ? nil : orig[0];
        tabContainer.layer.cornerRadius = [orig[1] doubleValue];
        tabContainer.layer.borderWidth = [orig[2] doubleValue];
        tabContainer.layer.borderColor =
            orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
        tabContainer.clipsToBounds = [orig[4] boolValue];
      }
    }
  }
  TKDetectRail = rail;
  TKDetectCaption = caption;
  TKDetectTopTabs = topTabs;
  TKAppearTabTinted = tabTinted;
  TKAppearRailTinted = railTinted;
  TKAppearTopTinted = topTinted;
  TKAppearCaptions = captionsStyled;
  TKAppearFollow = followTinted;
  TKDetectCustomTabBar = tabContainer ? tabItems : 0;
  TKDetectShopHidden = shopHidden;
  if (tabContainer) TKDetectTabBar = tabItems;
  TKLastApplyWasFeed = rail > 0 || topTabs > 0 || caption > 0;
  if (TKLastApplyWasFeed) {
    TKFeedSnapRail = rail;
    TKFeedSnapCaption = caption;
    TKFeedSnapTopTabs = topTabs;
    TKFeedSnapTabItems = tabItems;
    TKFeedSnapShopHidden = shopHidden;
    TKFeedSnapTime = NSDate.date.timeIntervalSince1970;
    if (shopHidden > 0 && TKOn(@"feed.hideShop"))
      TKShopReason = @"Shop entry hidden in feed top row";
  }
}

// ------------------------------------------------------------------- apply

static BOOL TKCleanSessionOn;

// Beta 9: coalesce rapid toggles / preset bursts into one apply,
// 0.35s after the last change, always on the main queue. While the
// menu is presented, hierarchy-affecting apply is deferred to menu
// close (cheap things — player rate, progress — still update live in
// the settingsChanged observer).
// Beta 23 instant colour: when accent/theme/saturation changes,
// recolour the tab bar + progress immediately, even with the menu
// open (no hierarchy walk, no tab surgery — appearance objects
// only, the beta 9 menu-open crash path stays avoided). The full
// walk still runs on menu close / schedule and recolours rail,
// captions, inbox and profile.
static NSString *TKColourSignature(void) {
  return [NSString stringWithFormat:@"%@|%.1f|%@|%d|%d",
      TKSettings.shared.accentHex, TKSettings.shared.saturation,
      TKPick(@"appearance.themePack"),
      TKOn(@"appearance.coloursAccent"), TKOn(@"appearance.bgAccent")];
}
static void TKApplyColourFast(void) {
  if (TKSafeMode || TKStage < 2) return;
  TKGuarded(@"colourFast", ^{
    UITabBar *bar = TKTabController.tabBar;
    if (bar && TKOn(@"appearance.coloursAccent")) {
      BOOL dark = bar.traitCollection.userInterfaceStyle !=
                  UIUserInterfaceStyleLight;
      UIColor *selected = dark ? TKAccentOnDark() : TKAccentOnLight();
      UIColor *normal = dark ? [UIColor colorWithWhite:1 alpha:0.62]
                             : [UIColor colorWithWhite:0 alpha:0.52];
      UITabBarAppearance *appearance = [UITabBarAppearance new];
      [appearance configureWithDefaultBackground];
      appearance.stackedLayoutAppearance.selected.iconColor = selected;
      appearance.stackedLayoutAppearance.selected.titleTextAttributes =
          @{NSForegroundColorAttributeName: selected};
      appearance.stackedLayoutAppearance.normal.iconColor = normal;
      appearance.stackedLayoutAppearance.normal.titleTextAttributes =
          @{NSForegroundColorAttributeName: normal};
      appearance.inlineLayoutAppearance.selected.iconColor = selected;
      appearance.inlineLayoutAppearance.normal.iconColor = normal;
      appearance.compactInlineLayoutAppearance.selected.iconColor = selected;
      appearance.compactInlineLayoutAppearance.normal.iconColor = normal;
      appearance.backgroundColor =
          [TKAppearanceAccent() colorWithAlphaComponent:
              TKOn(@"appearance.bgAccent") ? 0.25 : 0.12];
      appearance.shadowColor = UIColor.clearColor;
      bar.standardAppearance = appearance;
      bar.scrollEdgeAppearance = appearance;
      bar.tintColor = selected;
      bar.unselectedItemTintColor = normal;
    }
    TKUpdateProgress();
  });
}
static void TKFeaturesScheduleApply(void) {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKFeaturesScheduleApply(); });
    return;
  }
  if (TKMenuPresented) { TKApplyPending = YES; return; }
  NSInteger generation = ++TKScheduleGeneration;
  // Beta 23: 0.35s -> 0.05s. Still coalesces preset/toggle bursts
  // via the generation token, but a single change feels instant.
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    if (generation != TKScheduleGeneration) return; // superseded
    if (TKMenuPresented) { TKApplyPending = YES; return; }
    TKGuarded(@"scheduledApply", ^{ TKFeaturesApply(); });
  });
}

// Beta 11: new feed cells / scroll settle re-apply, throttled. The
// old one-shot walk styled only the first screen; scrolling to a new
// video brought back rail/caption/tabs unstyled ("only works in the
// menu"). Cheap: schedule coalesces, apply is capped.
static void TKReapplyThrottled(void) {
  if (TKSafeMode || TKUpdatePaused || TKStage < 3 || TKMenuPresented)
    return;
  if (UIApplication.sharedApplication.applicationState !=
      UIApplicationStateActive)
    return;
  UIScrollView *feed = TKWatcher().scrollView;
  if (feed && (feed.isDragging || feed.isDecelerating)) return;
  static NSTimeInterval last;
  static BOOL trailingPending;
  NSTimeInterval now = NSDate.date.timeIntervalSince1970;
  if (now - last < 2.5) {
    // One trailing apply so the final screen still gets styled,
    // without stacking applies during a scroll session.
    if (!trailingPending) {
      trailingPending = YES;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        trailingPending = NO;
        TKReapplyThrottled();
      });
    }
    return;
  }
  last = now;
  TKFeaturesScheduleApply();
}
void TKFeaturesApply(void) {
  if (!NSThread.isMainThread) {
    dispatch_async(dispatch_get_main_queue(), ^{ TKFeaturesApply(); });
    return;
  }
  if (TKSafeMode || TKUpdatePaused) return; // menu entries only
  if (TKStage < 3) return; // walks are stage 3
  if (TKMenuPresented) { TKApplyPending = YES; return; }
  if (UIApplication.sharedApplication.applicationState !=
      UIApplicationStateActive)
    return; // never mutate hierarchy while backgrounding
  // Beta 16: never walk/restyle under a login/onboarding sheet; the
  // feed behind it is not settled and tab surgery there was a
  // launch-crash suspect. Retry shortly; comment sheets do not block.
  {
    UIViewController *presented =
        TKAppWindow().rootViewController.presentedViewController;
    NSString *name = presented
        ? NSStringFromClass(presented.class) : @"";
    if ([name containsString:@"Login"] ||
        [name containsString:@"Onboard"] ||
        [name containsString:@"Auth"] ||
        [name containsString:@"SignIn"]) {
      TKCrumb(@"apply deferred (login sheet)");
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(),
          ^{ TKFeaturesScheduleApply(); });
      return;
    }
  }
  // Beta 14: never stack applies. Scroll re-apply + menu-close apply
  // + foreground apply could overlap walks over a mutating hierarchy.
  static BOOL TKApplyInProgress;
  if (TKApplyInProgress) { TKApplyPending = YES; return; }
  TKApplyInProgress = YES;
  TKApplyCount++;
  TKLastApplyTime = NSDate.date.timeIntervalSince1970;
  // One shared walk budget for the whole apply (main + geometry +
  // nested walks), armed here and disarmed at the end.
  TKWalkBudget = 3500;
  TKWalkBudgetArmed = YES;
  static NSTimeInterval lastApplyCrumb;
  if (TKLastApplyTime - lastApplyCrumb > 15) {
    lastApplyCrumb = TKLastApplyTime;
    TKCrumb([NSString stringWithFormat:@"apply #%ld stage %ld",
        (long)TKApplyCount, (long)TKStage]);
  }
  TKAppearTabTinted = 0;
  TKAppearLightTinted = 0;
  TKAppearAvatars = 0;
  TKAppearProfileGrids = 0;
  UIWindow *window = TKAppWindow();
  if (!window) {
    TKWalkBudgetArmed = NO;
    TKApplyInProgress = NO;
    return;
  }
  TKApplyGroup(@"tabBar", ^{ TKApplyTabBar(); });
  TKApplyGroup(@"gestures", ^{ TKInstallProfileTabPress(); });
  TKApplyGroup(@"feedScroll", ^{ TKWatchFeedScroll(); });
  TKLastAppliedGroup = @"hideChrome";
  if ([TKQuarantinedGroups containsObject:@"hideChrome"]) {
    if (!TKGroupSkipped) TKGroupSkipped = [NSMutableDictionary dictionary];
    TKCountGroup(TKGroupSkipped, @"hideChrome");
    if (TKLaunchSequencing)
      TKCrumb(@"group hideChrome quarantined, skipped");
  } else {
  if (TKLaunchSequencing) TKCrumb(@"group hideChrome start");
  TKMarkerWrite(@"hideChrome");
  @try {

  BOOL hideRail = TKOn(@"hide.hideRail") || TKCleanSessionOn || TKScreenshotOn;
  BOOL hideCaption = TKOn(@"hide.hideCaption") || TKCleanSessionOn || TKScreenshotOn;
  BOOL hideTabs = TKOn(@"hide.hideTabs") || TKCleanSessionOn || TKScreenshotOn;
  BOOL hideLive = TKOn(@"feed.hideLive");
  BOOL hideSuggested = TKOn(@"feed.hideSuggested");
  BOOL streamer = TKOn(@"privacy.streamer");
  BOOL highContrast = TKOn(@"accessibility.highContrast");
  BOOL translucent = TKOn(@"feed.translucentComments");
  CGFloat railOpacity = [TKPick(@"appearance.buttonOpacity") floatValue] / 100.0;
  if (railOpacity <= 0) railOpacity = 1;
  BOOL coloursAccent = TKOn(@"appearance.coloursAccent");
  NSString *nameColour = TKPick(@"myname.nameColour");
  BOOL gradientName = TKOn(@"myname.gradientName");
  BOOL nameBadge = TKOn(@"myname.nameBadge");
  CGFloat windowHeight = window.bounds.size.height;

  // Screenshot mode also hides the tab bar itself (restored on exit).
  if (TKTabController) TKSetHiddenByTokify(TKTabController.tabBar, TKScreenshotOn);
  // Beta 18: high-contrast candidates collected, applied only if
  // the geometry pass proves this is the feed. Position alone
  // whited inbox/profile list text on white (ghost text).
  __block NSMutableArray<UILabel *> *contrastCandidates =
      [NSMutableArray array];
  // Beta 23: inbox/profile icon buttons + link labels, tinted
  // after the walk only if this screen is NOT the feed.
  __block NSMutableArray<UIView *> *lightCandidates =
      [NSMutableArray array];
  TKWalk(window, 0, ^(UIView *view) {
    if (TKIsTokifyView(view)) return;
    TKApplyCommentTools(view);
    TKApplyProfileGrid(view, window);
    // Right rail (like / comment / share stack)
    // Reference facts (BHTikTok headers, 2023): rail container is
    // TTKFeedInteraction*ContainerElement, buttons AWEFeedVideoButton.
    if (TKClassContains(view, @[@"RightInteraction", @"FeedRightStack",
            @"InteractionBar", @"RightAction", @"FeedActionBar",
            @"FeedInteraction", @"InteractionContainer",
            @"FeedPassthroughStack"])) {
      TKSetHiddenByTokify(view, hideRail);
      if (!hideRail) {
        TKTintSubtree(view, TKAppearanceAccent(), coloursAccent, 0);
        if (railOpacity < 1) {
          if (!objc_getAssociatedObject(view, TKOrigOpacityKey))
            objc_setAssociatedObject(view, TKOrigOpacityKey, @(view.alpha),
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          view.alpha = railOpacity;
        } else {
          NSNumber *orig = objc_getAssociatedObject(view, TKOrigOpacityKey);
          if (orig) {
            view.alpha = orig.doubleValue;
            objc_setAssociatedObject(view, TKOrigOpacityKey, nil,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          }
        }
      }
      return;
    }
    // Caption / bottom bar (username, description, music)
    if (TKClassContains(view, @[@"FeedBaseBottomBar", @"FeedBottomBar",
            @"BottomInfoBar", @"FeedInfoBar", @"DescriptionBar",
            @"PlayInteractionAuthor", @"UserNameLabel",
            @"TTTAttributedLabel"])) {
      TKCountGroup(TKGroupFired, @"captionFound");
      TKSetHiddenByTokify(view, hideCaption);
      // Username label: first label in the bar. The other labels are
      // caption/music candidates for the upload-date lookup.
      __block UILabel *username = nil;
      NSMutableArray<UILabel *> *barLabels = [NSMutableArray array];
      TKWalk(view, 0, ^(UIView *sub) {
        if ([sub isKindOfClass:UILabel.class] &&
            ((UILabel *)sub).text.length > 1) {
          if (!username) username = (UILabel *)sub;
          [barLabels addObject:(UILabel *)sub];
        }
        if ([sub isKindOfClass:UILabel.class] && TKOn(@"features.copyDesc") &&
            ((UILabel *)sub).text.length > 12)
          TKEnsureLongPress(sub, @selector(copyLabel:));
      });
      if (username) {
        TKSetHiddenByTokify(username, streamer);
        if (!streamer) {
          if (!objc_getAssociatedObject(username, TKOrigColorKey) &&
              username.textColor)
            objc_setAssociatedObject(username, TKOrigColorKey, username.textColor,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          if (gradientName) {
            username.textColor = TKGradientColour(username.bounds.size);
          } else if (![nameColour isEqualToString:@"White"]) {
            UIColor *colour = TKAppearanceAccent();
            if ([nameColour isEqualToString:@"Pink"])
              colour = [TKSettings colorFromHex:@"#ff5c8a"];
            else if ([nameColour isEqualToString:@"Cyan"])
              colour = [TKSettings colorFromHex:@"#25f4ee"];
            else if ([nameColour isEqualToString:@"Gold"])
              colour = [TKSettings colorFromHex:@"#ffc24b"];
            username.textColor = colour;
          } else {
            UIColor *orig = objc_getAssociatedObject(username, TKOrigColorKey);
            if (orig) username.textColor = orig;
          }
          // Badge + upload date suffixes. Strip ours first, then re-add
          // what is currently on, so turning a toggle off restores the
          // plain username and a reused cell never stacks suffixes.
          NSString *text = username.text ?: @"";
          NSRegularExpression *suffix = [NSRegularExpression
              regularExpressionWithPattern:
                  @"( \u2713)?( \u00b7 (just now|\\d+(m|h|d|mo|y) ago))?$"
              options:0 error:nil];
          NSString *base = [suffix stringByReplacingMatchesInString:text
              options:0 range:NSMakeRange(0, text.length) withTemplate:@""];
          NSMutableString *styled = [base mutableCopy];
          if (nameBadge && base.length) [styled appendString:@" \u2713"];
          if (TKOn(@"features.showDate") && base.length) {
            NSString *author = [[base
                stringByReplacingOccurrencesOfString:@"@" withString:@""]
                lowercaseString];
            NSMutableSet<NSNumber *> *matches = [NSMutableSet set];
            @synchronized (TKLearnLock()) {
              for (UILabel *label in barLabels) {
                if (label == username || !label.text.length) continue;
                NSNumber *byPair = TKDateByKey[
                    [author stringByAppendingFormat:@"\n%@", label.text]];
                if (byPair) [matches addObject:byPair];
                NSNumber *byDesc = TKDateByKey[label.text];
                if (byDesc) [matches addObject:byDesc];
              }
            }
            // Only an unambiguous single date is ever shown.
            if (matches.count == 1)
              [styled appendFormat:@" \u00b7 %@",
                  TKRelativeDate(matches.anyObject)];
          }
          if (![styled isEqualToString:text]) username.text = styled;
        }
      }
      // Caption background (beta 5). Caption text size is the existing
      // Appearance > Caption size picker, separate from comment size.
      NSString *captionBg = TKPick(@"appearance.captionBackground");
      for (UILabel *label in barLabels) {
        TKStoreOnce(label, TKOrigColorKey, label.textColor);
        TKStyleCaptionLabel(label);
        if (label == username) {
          // Name colour wins over high-contrast white for the username.
          if (!streamer && gradientName)
            label.textColor = TKGradientColour(label.bounds.size);
          else if (!streamer && ![nameColour isEqualToString:@"White"])
            label.textColor = [nameColour isEqualToString:@"Pink"]
                ? [TKSettings colorFromHex:@"#ff5c8a"]
                : [nameColour isEqualToString:@"Cyan"]
                    ? [TKSettings colorFromHex:@"#25f4ee"]
                    : [nameColour isEqualToString:@"Gold"]
                        ? [TKSettings colorFromHex:@"#ffc24b"]
                        : TKAppearanceAccent();
          continue;
        }
        if (label.text.length <= 12) continue;
        if (!objc_getAssociatedObject(label, TKCaptionOrigBgKey))
          objc_setAssociatedObject(label, TKCaptionOrigBgKey,
              label.backgroundColor ?: NSNull.null,
              OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        UIVisualEffectView *blur =
            objc_getAssociatedObject(label, TKCaptionBlurKey);
        if ([captionBg isEqualToString:@"Blur"] && label.superview) {
          if (!blur) {
            blur = [[UIVisualEffectView alloc] initWithEffect:
                [UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
            blur.layer.cornerRadius = 10;
            blur.clipsToBounds = YES;
            blur.userInteractionEnabled = NO;
            [label.superview insertSubview:blur belowSubview:label];
            objc_setAssociatedObject(label, TKCaptionBlurKey, blur,
                                     OBJC_ASSOCIATION_RETAIN_NONATOMIC);
          }
          blur.hidden = hideCaption;
          blur.frame = CGRectInset(label.frame, -6, -3);
          label.backgroundColor = UIColor.clearColor;
        } else {
          if (blur) blur.hidden = YES;
          if ([captionBg isEqualToString:@"Solid"]) {
            label.backgroundColor = TKOn(@"appearance.bgAccent")
                ? [TKAppearanceAccent() colorWithAlphaComponent:0.55]
                : [UIColor colorWithWhite:0 alpha:0.55];
            label.layer.cornerRadius = 8;
            label.clipsToBounds = YES;
          } else if ([captionBg isEqualToString:@"None"]) {
            label.backgroundColor = UIColor.clearColor;
          } else {
            id orig = objc_getAssociatedObject(label, TKCaptionOrigBgKey);
            label.backgroundColor =
                (orig && orig != NSNull.null) ? orig : nil;
          }
        }
      }
      return;
    }
    // Top Following / For You tabs: hide, or restyle onto a capsule pill.
    if (TKClassContains(view, @[@"FeedTabControl", @"FeedTopTab", @"HomeTabBar",
            @"TopTabBar", @"HomeTopTab", @"FeedHeaderTab"])) {
      TKSetHiddenByTokify(view, hideTabs);
      if (!objc_getAssociatedObject(view, TKOrigStyleKey)) {
        objc_setAssociatedObject(view, TKOrigStyleKey, @[
          view.backgroundColor ?: NSNull.null, @(view.layer.cornerRadius),
          @(view.layer.borderWidth),
          view.layer.borderColor ? (__bridge id)view.layer.borderColor
                                 : NSNull.null,
          @(view.clipsToBounds),
        ], OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      }
      // Beta 18: only a tab-row-sized control gets the pill, and
      // never with clipping — an oversized/opaque capsule covering
      // the labels is worse than no capsule.
      if (TKOn(@"appearance.capsuleTabs") &&
          view.bounds.size.height >= 28 &&
          view.bounds.size.height <= 56) {
        // Beta 20: subtle translucent-dark pill (see geometry
        // capsule), accent border only, white labels below.
        view.backgroundColor = [UIColor colorWithWhite:0 alpha:0.38];
        view.layer.cornerRadius = MAX(14, view.bounds.size.height / 2);
        view.layer.cornerCurve = kCACornerCurveContinuous;
        view.layer.borderWidth = 1;
        view.layer.borderColor =
            [TKAppearanceAccent() colorWithAlphaComponent:0.55].CGColor;
        view.clipsToBounds = NO;
        TKWalk(view, 0, ^(UIView *sub) {
          if ([sub isKindOfClass:UILabel.class]) {
            UILabel *label = (UILabel *)sub;
            if (!label.text.length) return;
            TKStoreOnce(label, TKOrigTextKey, label.textColor);
            BOOL selected = (label.font.fontDescriptor.symbolicTraits &
                             UIFontDescriptorTraitBold) != 0;
            label.textColor = selected ? UIColor.whiteColor
                : [UIColor colorWithWhite:1 alpha:0.72];
          }
        });
      } else {
        NSArray *orig = objc_getAssociatedObject(view, TKOrigStyleKey);
        if (orig) {
          view.backgroundColor = orig[0] == NSNull.null ? nil : orig[0];
          view.layer.cornerRadius = [orig[1] doubleValue];
          view.layer.borderWidth = [orig[2] doubleValue];
          view.layer.borderColor =
              orig[3] == NSNull.null ? nil : (__bridge CGColorRef)orig[3];
          view.clipsToBounds = [orig[4] boolValue];
        }
      }
      return;
    }
    TKApplyCaptions(view, window);
    if (hideLive && TKClassContains(view, @[@"LiveFeedEntrance"]))
      TKSetHiddenByTokify(view, YES);
    // LIVE entry in the top bar area only (not live badges on videos)
    if (hideLive && [view isKindOfClass:UIButton.class]) {
      CGRect frame = [view convertRect:view.bounds toView:window];
      NSString *label = view.accessibilityLabel ?: @"";
      if (frame.origin.y < 140 &&
          ([label isEqualToString:@"LIVE"] ||
           [label containsString:@"LIVE"] ||
           [label containsString:@"Live now"]))
        TKSetHiddenByTokify(view, YES);
    }
    // Suggested-account cards
    if (TKClassContains(view, @[@"SuggestUser", @"SuggestedAccount",
                                @"RecommendUserCard", @"SuggestedCard",
                                @"RecommendCard", @"DiscoveryCard",
                                @"PeopleYouMayKnow", @"FollowRecommend",
                                @"UserRecommend"]))
      TKSetHiddenByTokify(view, hideSuggested);
    // Translucent comment sheet. Beta 20 root cause (Dieu's beta 19
    // screenshot): beta 18 darkened any sheet-sized Comment* view to
    // near-black and whitened labels found in the same walk. On
    // device the matched view could be a foreground dim/overlay
    // sibling (background draws OVER the cells: text, avatars and
    // images all dimmed) or the cells arrived after the walk, so
    // black text sat on a black sheet. Never darken comments again:
    // the sheet stays light (translucent white, or a pale accent
    // wash with Backgrounds in accent), original text colours are
    // restored, content alpha is repaired to 1, and only a view
    // that provably CONTAINS the comment list is styled — a sibling
    // overlay gets its original background back instead.
    if (TKClassContains(view, @[@"CommentSheet", @"CommentPanel",
                                @"CommentContainer", @"CommentList",
                                @"CommentsView", @"AWEComment",
                                @"TTKComment", @"CommentBottom",
                                @"CommentDrawer"])) {
      CGRect sheetFrame = [view convertRect:view.bounds toView:window];
      BOOL sheetSized = sheetFrame.size.width > window.bounds.size.width * 0.8 &&
                        sheetFrame.size.height > windowHeight * 0.3;
      if (sheetSized) {
        __block NSInteger labelCount = 0;
        __block BOOL hasList = NO;
        TKWalk(view, 0, ^(UIView *sub) {
          if ([sub isKindOfClass:UILabel.class] &&
              ((UILabel *)sub).text.length) labelCount++;
          if ([sub isKindOfClass:UIScrollView.class] ||
              [sub isKindOfClass:UITableView.class] ||
              [sub isKindOfClass:UICollectionView.class]) hasList = YES;
        });
        BOOL containsComments = hasList && labelCount >= 2;
        if (!objc_getAssociatedObject(view, TKOrigColorKey) && view.backgroundColor)
          objc_setAssociatedObject(view, TKOrigColorKey, view.backgroundColor,
                                   OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (containsComments && (translucent || TKOn(@"appearance.bgAccent"))) {
          if (TKOn(@"appearance.bgAccent")) {
            // Pale accent wash: accent blended into white so black
            // comment text always reads. Alpha < 1 only when the
            // user asked for translucency.
            CGFloat r = 0, g = 0, b = 0, a = 0;
            [TKAppearanceAccent() getRed:&r green:&g blue:&b alpha:&a];
            view.backgroundColor = [UIColor
                colorWithRed:0.86 + r * 0.14 green:0.86 + g * 0.14
                        blue:0.86 + b * 0.14
                       alpha:translucent ? 0.94 : 1.0];
          } else {
            view.backgroundColor =
                [UIColor colorWithWhite:1 alpha:0.92];
          }
        } else {
          // Off, or not the real sheet (overlay sibling): restore.
          UIColor *orig = objc_getAssociatedObject(view, TKOrigColorKey);
          if (orig) view.backgroundColor = orig;
        }
        if (containsComments) {
          // Beta 26: font in comments — text, names, timestamps,
          // input + placeholder (attributed runs included).
          TKForceCommentFonts(view);
          // Repair content: alpha back to 1 (unless Tokify hid it),
          // text/title colours back to TikTok originals (undoes
          // beta 18 white-on-dark), dark descendant backgrounds
          // stored by earlier betas restored.
          TKWalk(view, 0, ^(UIView *sub) {
            if (sub != view && sub.alpha < 1 &&
                !objc_getAssociatedObject(sub, TKOrigAlphaKey) &&
                ([sub isKindOfClass:UILabel.class] ||
                 [sub isKindOfClass:UIImageView.class] ||
                 [sub isKindOfClass:UIButton.class] ||
                 [sub isKindOfClass:UITableViewCell.class] ||
                 [sub isKindOfClass:UICollectionViewCell.class]))
              sub.alpha = 1;
            if ([sub isKindOfClass:UILabel.class]) {
              UIColor *origText = TKStored((UILabel *)sub, TKOrigTextKey);
              if (origText) ((UILabel *)sub).textColor = origText;
            } else if ([sub isKindOfClass:UIButton.class]) {
              UIColor *origTitle = TKStored((UIButton *)sub, TKOrigTitleKey);
              if (origTitle)
                [(UIButton *)sub setTitleColor:origTitle
                                      forState:UIControlStateNormal];
            }
            if (sub != view) {
              UIColor *origBg = objc_getAssociatedObject(sub, TKOrigColorKey);
              if (origBg && [origBg isKindOfClass:UIColor.class])
                sub.backgroundColor = origBg;
            }
          });
        }
      }
    }
    // Rail buttons in accent (icon template + count label, restorable)
    if (TKClassContains(view, @[@"FeedVideoButton", @"InteractionButton",
            @"FeedButton"]))
      TKTintSubtree(view, TKAppearanceAccent(), coloursAccent, 0);
    // Avatars: class fragments, accessibility label, or geometry
    // (small near-square image on the right rail / profile header).
    if ([view isKindOfClass:UIImageView.class]) {
      UIImageView *imageView = (UIImageView *)view;
      CGFloat iw = imageView.bounds.size.width;
      CGFloat ih = imageView.bounds.size.height;
      CGRect frame = [view convertRect:view.bounds toView:window];
      BOOL avatarClass = TKClassContains(view,
          @[@"Avatar", @"UserIcon", @"ProfileImage", @"HeadImage",
            @"BDImageView", @"UserAvatar", @"AuthorAvatar"]);
      BOOL avatarLabel = TKLabelHas(
          (view.accessibilityLabel ?: @"").lowercaseString,
          @[@"profile picture", @"avatar"]);
      // Beta 20: geometry alone matched the Profile tab icon
      // (bottom-right, near-square) and ringed it in accent.
      // Tab-zone images are never avatars; geometry-only matches
      // must be rail-avatar sized (>=36), and anything previously
      // ringed in the tab zone gets its border/radius back.
      BOOL inTabZone = frame.origin.y > windowHeight * 0.86 ||
          TKAncestorClassContains(view, @[@"TabBar", @"Tabbar"]);
      BOOL avatarGeometry = iw >= 36 && iw <= 96 && ih >= 36 && ih <= 96 &&
          fabs(iw - ih) < 8 && !inTabZone &&
          (frame.origin.x > window.bounds.size.width * 0.72 ||
           frame.origin.y < windowHeight * 0.42);
      if (inTabZone) {
        NSArray *origBorder =
            objc_getAssociatedObject(imageView, TKOrigBorderKey);
        if (origBorder) {
          imageView.layer.borderWidth = [origBorder[0] doubleValue];
          imageView.layer.borderColor = origBorder[1] == NSNull.null
              ? nil : (__bridge CGColorRef)origBorder[1];
          NSNumber *origRadius =
              objc_getAssociatedObject(imageView, TKOrigRadiusKey);
          if (origRadius)
            imageView.layer.cornerRadius = origRadius.doubleValue;
          imageView.clipsToBounds = NO;
        }
      } else if ((avatarClass || avatarLabel || avatarGeometry) &&
                 imageView.image)
        TKStyleAvatar(imageView);
    }
    // Pull-to-refresh
    if ([view isKindOfClass:UIScrollView.class] && TKOn(@"features.noPullRefresh")) {
      UIScrollView *scroll = (UIScrollView *)view;
      if (scroll.refreshControl) {
        objc_setAssociatedObject(scroll, TKRefreshControlKey, scroll.refreshControl,
                                 OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        scroll.refreshControl = nil;
      }
    }
    // Beta 23 light-surface candidates: small icon-only buttons
    // (profile top buttons, profile tab icons, inbox actions) and
    // link-style labels. Excludes rail, tab zone, centre create,
    // Follow (handled above), and badge-carrying buttons (badge
    // counts stay TikTok red). Collected only; tinted post-walk
    // when the screen proves not to be the feed, restored on feed
    // or when colours-in-accent is off.
    if ([view isKindOfClass:UIButton.class]) {
      UIButton *button = (UIButton *)view;
      CGRect bf = [view convertRect:view.bounds toView:window];
      NSString *blabel = (view.accessibilityLabel ?: @"").lowercaseString;
      BOOL iconOnly = ![button titleForState:UIControlStateNormal].length;
      BOOL badge = NO;
      for (UIView *sub in button.subviews)
        if ([sub isKindOfClass:UILabel.class] &&
            ((UILabel *)sub).text.length &&
            ((UILabel *)sub).text.length <= 3 &&
            [((UILabel *)sub).text
                stringByTrimmingCharactersInSet:
                    NSCharacterSet.decimalDigitCharacterSet].length == 0)
          badge = YES;
      if (iconOnly && !badge &&
          bf.size.width >= 24 && bf.size.width <= 64 &&
          bf.size.height >= 24 && bf.size.height <= 64 &&
          bf.origin.y > 56 && bf.origin.y < windowHeight * 0.86 &&
          !(bf.origin.x > window.bounds.size.width * 0.82 &&
            bf.origin.y > windowHeight * 0.35) &&
          ![blabel containsString:@"create"] &&
          ![blabel containsString:@"follow"] &&
          !TKAncestorClassContains(view, @[@"TabBar", @"Tabbar"]))
        [lightCandidates addObject:button];
    }
    if ([view isKindOfClass:UILabel.class]) {
      UILabel *label = (UILabel *)view;
      NSString *text = label.text ?: @"";
      if (([text hasPrefix:@"View "] || [text hasPrefix:@"See more"] ||
           [text hasPrefix:@"See all"]) &&
          text.length < 60)
        [lightCandidates addObject:label];
    }
    if ([view isKindOfClass:UILabel.class] &&
        (highContrast || objc_getAssociatedObject(view, TKOrigShadowKey))) {
      CGRect frame = [view convertRect:view.bounds toView:window];
      if (frame.origin.y > windowHeight * 0.45 &&
          frame.origin.y < windowHeight * 0.88 &&
          frame.origin.x < window.bounds.size.width * 0.78)
        [contrastCandidates addObject:(UILabel *)view];
    }
  });
  // Beta 11 geometry/label pass: catches rail/caption/top tabs/tab
  // bar even when TikTok's class names do not match our fragments.
  TKGeometryApply(window, hideRail, hideCaption, hideTabs, hideLive);
  {
    BOOL feedChrome = TKDetectRail > 0 || TKDetectTopTabs > 0;
    // Beta 23: colours on inbox/profile too. Accent-on-light
    // (darkened) so icons/links read on white; originals restore
    // on the feed or when colours-in-accent turns off.
    for (UIView *candidate in lightCandidates) {
      BOOL tint = !feedChrome && coloursAccent;
      if ([candidate isKindOfClass:UIButton.class]) {
        TKTintSubtree(candidate, TKAccentOnLight(), tint, 0);
        if (tint) TKAppearLightTinted++;
      } else if ([candidate isKindOfClass:UILabel.class]) {
        UILabel *label = (UILabel *)candidate;
        TKStoreOnce(label, TKOrigTextKey, label.textColor);
        label.textColor = tint ? TKAccentOnLight()
                               : TKStored(label, TKOrigTextKey);
        if (tint) TKAppearLightTinted++;
      }
    }
    for (UILabel *label in contrastCandidates) {
      if (feedChrome && highContrast) TKStyleCaptionLabel(label);
      else TKRestoreCaptionLabel(label);
    }
  }
  if (!TKGroupFired) TKGroupFired = [NSMutableDictionary dictionary];
  TKCountGroup(TKGroupFired, @"hideChrome");
  // walkStyle runs inside this walk; count it so Diagnostics does
  // not imply it never fired (absent in beta 19 report).
  TKCountGroup(TKGroupFired, @"walkStyle");
  if (TKLaunchSequencing)
    [NSUserDefaults.standardUserDefaults
        removeObjectForKey:@"tokify.groupOffence.hideChrome"];
  } @catch (NSException *e) {
    if (!TKGroupSkipped) TKGroupSkipped = [NSMutableDictionary dictionary];
    TKCountGroup(TKGroupSkipped, @"hideChrome");
    NSLog(@"[Tokify] hideChrome failed: %@ %@", e.name, e.reason);
    TKCrumb([NSString stringWithFormat:@"group hideChrome failed %@", e.name]);
  }
  TKMarkerClear();
  if (TKLaunchSequencing) TKCrumb(@"group hideChrome done");
  }
  TKApplyGroup(@"progress", ^{ TKUpdateProgress(); });
  TKApplyGroup(@"overlay", ^{ TKUpdateOverlay(); });
  // Beta 21 settle retry: an apply that found no feed chrome at all
  // probably ran before the feed loaded (launch sequencing). Retry
  // a few times, capped, instead of leaving detection at zero until
  // the next scroll/menu close.
  {
    static NSInteger zeroRetries;
    if (!TKLastApplyWasFeed && zeroRetries < 4 && !TKMenuPresented) {
      zeroRetries++;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        TKFeaturesScheduleApply();
      });
    } else if (TKLastApplyWasFeed) {
      zeroRetries = 0;
    }
  }
  TKMarkerClear(); // whole apply survived: no crash to recover from
  TKWalkBudgetArmed = NO;
  TKApplyInProgress = NO;
  if (TKApplyPending) {
    TKApplyPending = NO;
    TKFeaturesScheduleApply();
  }
}

// ----------------------------------------------------------------- gestures
// Attached to the app window, simultaneous with TikTok's own gestures and
// never cancelling touches, so native behaviour keeps working underneath.

@interface TKGestureTarget : NSObject <UIGestureRecognizerDelegate>
@end
@implementation TKGestureTarget
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture
    shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)other {
  return YES;
}
- (void)holdSpeed:(UILongPressGestureRecognizer *)gesture {
  if (!TKOn(@"playback.holdSpeed")) return;
  AVPlayer *player = TKCurrentPlayer;
  if (!player) return;
  if (gesture.state == UIGestureRecognizerStateBegan) {
    TKHoldSpeedActive = YES;
    if (player.rate > 0) player.rate = 2.0f;
    TKToast(@"2x");
  } else if (gesture.state == UIGestureRecognizerStateEnded ||
             gesture.state == UIGestureRecognizerStateCancelled) {
    TKHoldSpeedActive = NO;
    if (player.rate > 0) player.rate = TKDesiredRate();
  }
}
- (void)doubleTap:(UITapGestureRecognizer *)gesture {
  UIWindow *window = TKAppWindow();
  if (!window) return;
  CGPoint point = [gesture locationInView:window];
  CGFloat width = window.bounds.size.width;
  AVPlayer *player = TKCurrentPlayer;
  if (TKOn(@"playback.seekGestures") && player.currentItem &&
      (point.x < width * 0.35 || point.x > width * 0.65)) {
    double amount = [TKPick(@"playback.seekAmount") doubleValue];
    if (amount <= 0) amount = 10;
    double delta = point.x < width * 0.35 ? -amount : amount;
    double now = CMTimeGetSeconds(player.currentItem.currentTime);
    double duration = CMTimeGetSeconds(player.currentItem.duration);
    double target = MAX(0, isfinite(duration) ? MIN(duration - 0.2, now + delta)
                                              : now + delta);
    [player seekToTime:CMTimeMakeWithSeconds(target, NSEC_PER_SEC)
       toleranceBefore:kCMTimeZero toleranceAfter:kCMTimeZero];
    TKToast([NSString stringWithFormat:@"%@%ds", delta < 0 ? @"-" : @"+",
             (int)amount]);
    return;
  }
  NSString *animation = TKPick(@"fun.likeAnim");
  if ([animation isEqualToString:@"Classic"] || TKOn(@"animations.reduceMotion"))
    return;
  NSString *symbol = @"heart.fill";
  if ([animation isEqualToString:@"Stars"]) symbol = @"star.fill";
  else if ([animation isEqualToString:@"Cookie"]) symbol = @"circle.hexagongrid.fill";
  UIImageView *burst = [[UIImageView alloc]
      initWithImage:[UIImage systemImageNamed:symbol]];
  burst.tintColor = TKAppearanceAccent();
  burst.frame = CGRectMake(point.x - 45, point.y - 45, 90, 90);
  burst.contentMode = UIViewContentModeScaleAspectFit;
  burst.transform = CGAffineTransformMakeScale(0.4, 0.4);
  [window addSubview:burst];
  [UIView animateWithDuration:0.35 delay:0
      usingSpringWithDamping:0.5 initialSpringVelocity:0.8 options:0
      animations:^{ burst.transform = CGAffineTransformIdentity; }
      completion:^(BOOL done) {
        [UIView animateWithDuration:0.4 delay:0.25 options:0 animations:^{
          burst.alpha = 0;
          burst.transform = CGAffineTransformMakeTranslation(0, -60);
        } completion:^(BOOL done2) { [burst removeFromSuperview]; }];
      }];
}
- (void)volumePan:(UIPanGestureRecognizer *)gesture {
  if (!TKOn(@"playback.volumeGesture")) return;
  UIWindow *window = TKAppWindow();
  if (!window) return;
  CGPoint point = [gesture locationInView:window];
  if (point.x < window.bounds.size.width * 0.85 &&
      gesture.state == UIGestureRecognizerStateBegan) return;
  static MPVolumeView *volumeView;
  static UISlider *volumeSlider;
  if (!volumeView) {
    volumeView = [[MPVolumeView alloc] initWithFrame:CGRectMake(-100, -100, 10, 10)];
    for (UIView *sub in volumeView.subviews)
      if ([sub isKindOfClass:UISlider.class]) volumeSlider = (UISlider *)sub;
    [window addSubview:volumeView];
  }
  if (!volumeSlider) return;
  CGPoint move = [gesture translationInView:window];
  volumeSlider.value = MAX(0, MIN(1, volumeSlider.value - move.y / 300.0));
  [gesture setTranslation:CGPointZero inView:window];
}
- (void)twoFingerTap:(UITapGestureRecognizer *)gesture {
  // Exit screenshot mode first; otherwise this may be the menu opener.
  if (TKScreenshotOn) { TKSetScreenshotMode(NO); return; }
  if ([TKPick(@"features.openGesture") isEqualToString:@"Two-finger tap"])
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"tokify.openMenu" object:nil];
}
- (void)threeFingerTap:(UITapGestureRecognizer *)gesture {
  // Video info panel. Three fingers: two is menu/clean, four is
  // screenshot mode, so this never fights either.
  TKShowVideoInfo();
}
- (void)fourFingerTap:(UITapGestureRecognizer *)gesture {
  if (!TKOn(@"hide.screenshotMode")) return;
  TKSetScreenshotMode(!TKScreenshotOn);
}
- (void)profileTabPress:(UILongPressGestureRecognizer *)gesture {
  if (gesture.state != UIGestureRecognizerStateBegan) return;
  if (![TKPick(@"features.openGesture")
          isEqualToString:@"Long-press profile tab"]) return;
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.openMenu" object:nil];
}
- (void)cleanMode:(UILongPressGestureRecognizer *)gesture {
  if (gesture.state != UIGestureRecognizerStateBegan) return;
  if (!TKOn(@"hide.cleanMode")) return;
  TKCleanSessionOn = !TKCleanSessionOn;
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.cleanMode" object:@(TKCleanSessionOn)];
  TKToast(TKCleanSessionOn ? @"Clean mode on" : @"Clean mode off");
  TKFeaturesApply();
}
@end

static void TKInstallGestures(void) {
  UIWindow *window = TKAppWindow();
  if (!window || objc_getAssociatedObject(window, TKGestureKey)) return;
  objc_setAssociatedObject(window, TKGestureKey, @YES,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  static TKGestureTarget *target;
  if (!target) target = [TKGestureTarget new];
  UILongPressGestureRecognizer *hold = [[UILongPressGestureRecognizer alloc]
      initWithTarget:target action:@selector(holdSpeed:)];
  hold.minimumPressDuration = 0.45;
  hold.cancelsTouchesInView = NO;
  hold.delegate = target;
  [window addGestureRecognizer:hold];
  UITapGestureRecognizer *doubleTap = [[UITapGestureRecognizer alloc]
      initWithTarget:target action:@selector(doubleTap:)];
  doubleTap.numberOfTapsRequired = 2;
  doubleTap.cancelsTouchesInView = NO;
  doubleTap.delegate = target;
  [window addGestureRecognizer:doubleTap];
  UIPanGestureRecognizer *volume = [[UIPanGestureRecognizer alloc]
      initWithTarget:target action:@selector(volumePan:)];
  volume.cancelsTouchesInView = NO;
  volume.delegate = target;
  [window addGestureRecognizer:volume];
  UILongPressGestureRecognizer *clean = [[UILongPressGestureRecognizer alloc]
      initWithTarget:target action:@selector(cleanMode:)];
  clean.numberOfTouchesRequired = 2;
  clean.minimumPressDuration = 0.5;
  clean.cancelsTouchesInView = NO;
  clean.delegate = target;
  [window addGestureRecognizer:clean];
  UITapGestureRecognizer *twoFinger = [[UITapGestureRecognizer alloc]
      initWithTarget:target action:@selector(twoFingerTap:)];
  twoFinger.numberOfTouchesRequired = 2;
  twoFinger.cancelsTouchesInView = NO;
  twoFinger.delegate = target;
  [window addGestureRecognizer:twoFinger];
  UITapGestureRecognizer *threeFinger = [[UITapGestureRecognizer alloc]
      initWithTarget:target action:@selector(threeFingerTap:)];
  threeFinger.numberOfTouchesRequired = 3;
  threeFinger.cancelsTouchesInView = NO;
  threeFinger.delegate = target;
  [window addGestureRecognizer:threeFinger];
  UITapGestureRecognizer *fourFinger = [[UITapGestureRecognizer alloc]
      initWithTarget:target action:@selector(fourFingerTap:)];
  fourFinger.numberOfTouchesRequired = 4;
  fourFinger.cancelsTouchesInView = NO;
  fourFinger.delegate = target;
  [window addGestureRecognizer:fourFinger];
}

// Long-press on the profile (last) tab button, when that opener is
// chosen. Attached once per tab bar; the handler checks the setting.
static void TKInstallProfileTabPress(void) {
  if (!TKTabController) return;
  NSMutableArray<UIView *> *buttons = [NSMutableArray array];
  TKWalk(TKTabController.tabBar, 0, ^(UIView *view) {
    if ([NSStringFromClass(view.class) containsString:@"TabBarButton"])
      [buttons addObject:view];
  });
  UIView *profile = buttons.lastObject;
  if (!profile || objc_getAssociatedObject(profile, TKTabPressKey)) return;
  objc_setAssociatedObject(profile, TKTabPressKey, @YES,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  static TKGestureTarget *target;
  if (!target) target = [TKGestureTarget new];
  UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc]
      initWithTarget:target action:@selector(profileTabPress:)];
  press.minimumPressDuration = 0.6;
  press.cancelsTouchesInView = NO;
  press.delegate = target;
  [profile addGestureRecognizer:press];
}

// Shake to open: motionEnded rides the responder chain to the window.
@interface UIWindow (TKShake)
- (void)tk_motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event;
@end
@implementation UIWindow (TKShake)
- (void)tk_motionEnded:(UIEventSubtype)motion withEvent:(UIEvent *)event {
  [self tk_motionEnded:motion withEvent:event];
  if (motion == UIEventSubtypeMotionShake &&
      [TKPick(@"features.openGesture") isEqualToString:@"Shake"] &&
      self.windowLevel == UIWindowLevelNormal)
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"tokify.openMenu" object:nil];
}
@end

// ------------------------------------------------- TikTok settings entry
// "Add the mod menu in the TikTok setting", redone beta 7: a real Tokify
// card as the settings table's header (original header preserved below
// it), bottom pill only as fallback. Detection is broad: class-name
// fragments, "Settings" title, or known settings row labels in the
// table. Idempotent, accent-aware, toggle removes it cleanly.
static const void *TKSettingsOrigHeaderKey = &TKSettingsOrigHeaderKey;

@interface TKSettingsEntryTarget : NSObject
@end
@implementation TKSettingsEntryTarget
- (void)openTokify {
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.openMenu" object:nil];
}
@end

static TKSettingsEntryTarget *TKSettingsTarget(void) {
  static TKSettingsEntryTarget *target;
  if (!target) target = [TKSettingsEntryTarget new];
  return target;
}

// Scalloped mint badge, drawn like the menu's section badges.
static UIImage *TKScallopBadge(CGFloat size) {
  UIGraphicsBeginImageContextWithOptions(CGSizeMake(size, size), NO, 0);
  UIBezierPath *path = [UIBezierPath bezierPath];
  NSInteger bumps = 12;
  CGPoint centre = CGPointMake(size / 2, size / 2);
  for (NSInteger i = 0; i < bumps * 2; i++) {
    CGFloat angle = (CGFloat)i / (bumps * 2) * 2 * M_PI;
    CGFloat radius = (i % 2 == 0) ? size * 0.48 : size * 0.40;
    CGPoint point = CGPointMake(centre.x + cos(angle) * radius,
                                centre.y + sin(angle) * radius);
    if (i == 0) [path moveToPoint:point];
    else [path addLineToPoint:point];
  }
  [path closePath];
  [TKAppearanceAccent() setFill];
  [path fill];
  UIImage *note = [UIImage systemImageNamed:@"music.note"
      withConfiguration:[UIImageSymbolConfiguration
          configurationWithPointSize:size * 0.42
                              weight:UIImageSymbolWeightSemibold]];
  [note drawInRect:CGRectInset(CGRectMake(0, 0, size, size),
                                size * 0.27, size * 0.27)
         blendMode:kCGBlendModeNormal alpha:1];
  UIImage *image = UIGraphicsGetImageFromCurrentImageContext();
  UIGraphicsEndImageContext();
  return image;
}

static UIButton *TKSettingsCard(CGFloat width) {
  UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
  card.frame = CGRectMake(0, 0, width, 76);
  card.backgroundColor = [TKSettings colorFromHex:@"#151929"];
  card.layer.cornerRadius = 16;
  card.layer.cornerCurve = kCACornerCurveContinuous;
  card.accessibilityLabel = @"Tokify mod menu";
  UIImageView *badge = [[UIImageView alloc]
      initWithImage:TKScallopBadge(44)];
  badge.accessibilityIdentifier = @"tokifyEntryBadge";
  badge.frame = CGRectMake(14, 16, 44, 44);
  badge.userInteractionEnabled = NO;
  [card addSubview:badge];
  UILabel *title = [[UILabel alloc] initWithFrame:
      CGRectMake(70, 14, width - 110, 24)];
  title.text = @"Tokify";
  title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
  title.textColor = UIColor.whiteColor;
  title.userInteractionEnabled = NO;
  [card addSubview:title];
  UILabel *subtitle = [[UILabel alloc] initWithFrame:
      CGRectMake(70, 40, width - 110, 20)];
  subtitle.text = [NSString stringWithFormat:@"Mod menu · %@",
      TKSettings.versionLabel];
  subtitle.font = [UIFont systemFontOfSize:13];
  subtitle.textColor = [UIColor colorWithWhite:1 alpha:0.6];
  subtitle.userInteractionEnabled = NO;
  [card addSubview:subtitle];
  UIImageView *chevron = [[UIImageView alloc] initWithImage:
      [UIImage systemImageNamed:@"chevron.right"]];
  chevron.tintColor = [UIColor colorWithWhite:1 alpha:0.4];
  chevron.frame = CGRectMake(width - 34, 28, 14, 20);
  chevron.contentMode = UIViewContentModeScaleAspectFit;
  chevron.userInteractionEnabled = NO;
  [card addSubview:chevron];
  [card addTarget:TKSettingsTarget() action:@selector(openTokify)
      forControlEvents:UIControlEventTouchUpInside];
  return card;
}

static UITableView *TKFindTable(UIView *view, int depth) {
  if (!view || depth > 8) return nil;
  if ([view isKindOfClass:UITableView.class]) return (UITableView *)view;
  for (UIView *sub in [view.subviews copy]) {
    UITableView *found = TKFindTable(sub, depth + 1);
    if (found) return found;
  }
  return nil;
}

static BOOL TKLooksLikeSettings(UIViewController *vc) {
  NSString *name = NSStringFromClass(vc.class);
  if ([name hasPrefix:@"TK"]) return NO;
  for (NSString *fragment in @[@"Settings", @"Setting", @"Preferences",
                               @"PrivacySetting", @"AccountSetting"])
    if ([name containsString:fragment]) return YES;
  NSString *title = vc.title ?: vc.navigationItem.title ?: @"";
  if ([title isEqualToString:@"Settings"] ||
      [title containsString:@"Settings and privacy"]) return YES;
  // Known settings row labels in the table (bounded scan).
  UITableView *table = TKFindTable(vc.view, 0);
  if (table) {
    __block BOOL found = NO;
    __block NSInteger budget = 250;
    TKWalk(table, 0, ^(UIView *view) {
      if (found || budget-- <= 0) return;
      if ([view isKindOfClass:UILabel.class]) {
        NSString *text = ((UILabel *)view).text ?: @"";
        for (NSString *label in @[@"Manage account", @"Privacy",
             @"Notifications", @"Content preferences", @"Log out",
             @"Switch account"])
          if ([text isEqualToString:label]) { found = YES; return; }
      }
    });
    if (found) return YES;
  }
  return NO;
}

static void TKRemoveSettingsEntry(UIViewController *vc) {
  UIView *entry = objc_getAssociatedObject(vc.view, TKSettingsEntryKey);
  if (!entry) return;
  UITableView *table = TKFindTable(vc.view, 0);
  UIView *orig = objc_getAssociatedObject(vc.view, TKSettingsOrigHeaderKey);
  if (table && [table.tableHeaderView isDescendantOfView:entry.superview ?: entry]) {
    table.tableHeaderView = (orig == (id)NSNull.null) ? nil : orig;
  }
  [entry removeFromSuperview];
  objc_setAssociatedObject(vc.view, TKSettingsEntryKey, nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  objc_setAssociatedObject(vc.view, TKSettingsOrigHeaderKey, nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  NSLog(@"[Tokify] settings entry removed");
}

// Beta 13: an already-injected entry recolours with the accent
// instead of keeping the colour from injection time.
static void TKRefreshEntryAccent(UIView *entry) {
  if (!entry) return;
  TKWalk(entry, 0, ^(UIView *view) {
    if ([view.accessibilityIdentifier isEqualToString:@"tokifyEntryBadge"] &&
        [view isKindOfClass:UIImageView.class]) {
      CGFloat side = MAX(view.bounds.size.width, view.bounds.size.height);
      if (side > 8) ((UIImageView *)view).image = TKScallopBadge(side);
    }
    if ([view.accessibilityIdentifier isEqualToString:@"tokifyEntryPill"])
      view.backgroundColor = TKAppearanceAccent();
  });
}
static void TKInjectSettingsEntry(UIViewController *vc) {
  if (!vc || !vc.view.window) return;
  if (!TKLooksLikeSettings(vc)) {
    NSString *title = vc.title ?: vc.navigationItem.title ?: @"";
    if ([title containsString:@"Setting"])
      TKSettingsSeen = [NSString stringWithFormat:
          @"%@ (title %@, not recognised as Settings)",
          NSStringFromClass(vc.class), title];
    return;
  }
  TKSettingsSeen = NSStringFromClass(vc.class);
  if (!TKOn(@"features.settingsEntry")) {
    TKRemoveSettingsEntry(vc);
    return;
  }
  UIView *existingEntry = objc_getAssociatedObject(vc.view, TKSettingsEntryKey);
  if (existingEntry) { TKRefreshEntryAccent(existingEntry); return; }
  NSString *name = NSStringFromClass(vc.class);
  UITableView *table = TKFindTable(vc.view, 0);
  if (table) {
    // Header card: Tokify card on top, original header preserved below.
    CGFloat width = table.bounds.size.width;
    if (width < 100) width = vc.view.bounds.size.width;
    UIView *orig = table.tableHeaderView;
    CGFloat origHeight = orig ? orig.frame.size.height : 0;
    UIView *container = [[UIView alloc] initWithFrame:
        CGRectMake(0, 0, width, 76 + 12 + origHeight)];
    UIButton *card = TKSettingsCard(width - 32);
    card.frame = CGRectMake(16, 6, width - 32, 76);
    [container addSubview:card];
    if (orig) {
      orig.frame = CGRectMake(0, 88, width, origHeight);
      [container addSubview:orig];
    }
    objc_setAssociatedObject(vc.view, TKSettingsOrigHeaderKey,
        orig ?: NSNull.null, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    objc_setAssociatedObject(vc.view, TKSettingsEntryKey, container,
                             OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    table.tableHeaderView = container;
    TKEntrySettingsInjected++;
    NSLog(@"[Tokify] settings entry injected via header into %@", name);
    return;
  }
  // Fallback: bottom pill (beta 6 behaviour).
  UIButton *pill = [UIButton buttonWithType:UIButtonTypeCustom];
  pill.backgroundColor = TKAppearanceAccent();
  pill.accessibilityIdentifier = @"tokifyEntryPill";
  pill.layer.cornerRadius = 22;
  pill.layer.cornerCurve = kCACornerCurveContinuous;
  pill.layer.shadowColor = UIColor.blackColor.CGColor;
  pill.layer.shadowOpacity = 0.35;
  pill.layer.shadowRadius = 12;
  pill.layer.shadowOffset = CGSizeMake(0, 4);
  [pill setImage:[UIImage systemImageNamed:@"music.note"]
        forState:UIControlStateNormal];
  [pill setTitle:@"  Tokify · Mod menu" forState:UIControlStateNormal];
  pill.titleLabel.font = [UIFont systemFontOfSize:15
                                           weight:UIFontWeightSemibold];
  [pill setTitleColor:[TKSettings colorFromHex:@"#0d1a10"]
             forState:UIControlStateNormal];
  pill.tintColor = [TKSettings colorFromHex:@"#0d1a10"];
  pill.accessibilityLabel = @"Tokify mod menu";
  [pill addTarget:TKSettingsTarget() action:@selector(openTokify)
      forControlEvents:UIControlEventTouchUpInside];
  pill.translatesAutoresizingMaskIntoConstraints = NO;
  [vc.view addSubview:pill];
  [NSLayoutConstraint activateConstraints:@[
    [pill.centerXAnchor constraintEqualToAnchor:vc.view.centerXAnchor],
    [pill.bottomAnchor constraintEqualToAnchor:vc.view.safeAreaLayoutGuide.bottomAnchor
                                      constant:-18],
    [pill.heightAnchor constraintEqualToConstant:44],
    [pill.widthAnchor constraintGreaterThanOrEqualToConstant:190],
  ]];
  [vc.view bringSubviewToFront:pill];
  objc_setAssociatedObject(vc.view, TKSettingsEntryKey, pill,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  TKEntrySettingsInjected++;
  NSLog(@"[Tokify] settings entry injected via pill into %@", name);
}


// ------------------------------------------------- TikTok side drawer entry
// Dieu 2026-12-18: "put menu on here too side" — the profile hamburger
// drawer (Balance / Activity center / Offline videos / Your QR code /
// TikTok Studio / Settings and privacy). Same toggle as the Settings
// card. Detection by those row labels together (or drawer-ish class
// name plus a label); row injected below "Settings and privacy" inside
// the drawer's scroll content so it positions naturally and never
// covers existing rows. Idempotent, guarded, logged.
static UILabel *TKFindLabel(UIView *root, NSString *text, NSInteger *budget) {
  if (!root || *budget <= 0) return nil;
  (*budget)--;
  if ([root isKindOfClass:UILabel.class] &&
      [((UILabel *)root).text isEqualToString:text])
    return (UILabel *)root;
  for (UIView *sub in [root.subviews copy]) {
    UILabel *found = TKFindLabel(sub, text, budget);
    if (found) return found;
  }
  return nil;
}

static UIScrollView *TKFindScroll(UIView *view, int depth) {
  if (!view || depth > 8) return nil;
  if ([view isKindOfClass:UIScrollView.class] &&
      ![view isKindOfClass:UITableView.class] &&
      ![view isKindOfClass:UICollectionView.class])
    return (UIScrollView *)view;
  for (UIView *sub in [view.subviews copy]) {
    UIScrollView *found = TKFindScroll(sub, depth + 1);
    if (found) return found;
  }
  return nil;
}

static void TKRemoveSideDrawerEntry(UIViewController *vc) {
  UIView *entry = objc_getAssociatedObject(vc.view, TKDrawerEntryKey);
  if (!entry) return;
  [entry removeFromSuperview];
  objc_setAssociatedObject(vc.view, TKDrawerEntryKey, nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  NSLog(@"[Tokify] side drawer entry removed");
}

static void TKInjectSideDrawerEntry(UIViewController *vc) {
  if (!vc || !vc.view.window) return;
  NSString *name = NSStringFromClass(vc.class);
  if ([name hasPrefix:@"TK"]) return;
  if (!TKOn(@"features.settingsEntry")) {
    TKRemoveSideDrawerEntry(vc);
    return;
  }
  UIView *existingDrawer = objc_getAssociatedObject(vc.view, TKDrawerEntryKey);
  if (existingDrawer) { TKRefreshEntryAccent(existingDrawer); return; }

  // Known drawer row labels; need the core trio, or a drawer-ish class
  // name plus at least two of them. The Settings page itself does not
  // carry Balance/Activity center, so the two entries never collide.
  NSArray<NSString *> *labels = @[@"Balance", @"Activity center",
      @"Settings and privacy", @"Offline videos", @"Your QR code",
      @"TikTok Studio"];
  // Beta 15: ONE bounded pass for all labels (was six 6000-node
  // searches on every appearing view controller).
  NSMutableDictionary<NSString *, UILabel *> *found =
      [NSMutableDictionary dictionary];
  {
    NSSet<NSString *> *wanted = [NSSet setWithArray:labels];
    __block NSInteger budget = 1500;
    TKWalk(vc.view, 0, ^(UIView *view) {
      if (budget-- <= 0 || found.count >= wanted.count) return;
      if ([view isKindOfClass:UILabel.class]) {
        NSString *text = ((UILabel *)view).text ?: @"";
        if ([wanted containsObject:text] && !found[text])
          found[text] = (UILabel *)view;
      }
    });
  }
  BOOL core = found[@"Balance"] && found[@"Activity center"] &&
              found[@"Settings and privacy"];
  BOOL drawerClass = NO;
  for (NSString *fragment in @[@"Drawer", @"SideMenu", @"ProfileMenu",
                               @"Hamburger", @"MorePanel"])
    if ([name containsString:fragment]) drawerClass = YES;
  if (!core && !(drawerClass && found.count >= 2 &&
                 found[@"Settings and privacy"])) {
    return; // not the drawer; stay silent, this runs on every VC
  }

  UILabel *anchor = found[@"Settings and privacy"];
  UIView *host = TKFindScroll(vc.view, 0) ?: vc.view;
  // Anchor row = the label's ancestor directly under the host content,
  // so the Tokify row lands right below "Settings and privacy".
  CGRect anchorFrame = [anchor convertRect:anchor.bounds toView:host];
  CGFloat rowY = CGRectGetMaxY(anchorFrame) + 14;
  CGFloat rowX = MAX(16, CGRectGetMinX(anchorFrame) - 44);
  CGFloat rowWidth = host.bounds.size.width - rowX - 16;
  if (rowWidth < 160) {
    NSLog(@"[Tokify] side drawer entry skipped: drawer too narrow");
    return;
  }

  UIButton *row = [UIButton buttonWithType:UIButtonTypeCustom];
  row.frame = CGRectMake(rowX, rowY, rowWidth, 52);
  row.accessibilityLabel = @"Tokify mod menu";
  UIImageView *badge = [[UIImageView alloc] initWithImage:TKScallopBadge(30)];
  badge.accessibilityIdentifier = @"tokifyEntryBadge";
  badge.frame = CGRectMake(0, 11, 30, 30);
  badge.contentMode = UIViewContentModeScaleAspectFit;
  badge.userInteractionEnabled = NO;
  [row addSubview:badge];
  UILabel *title = [[UILabel alloc] initWithFrame:
      CGRectMake(44, 0, rowWidth - 76, 52)];
  title.text = @"Tokify";
  title.font = anchor.font ?: [UIFont systemFontOfSize:17
                                                 weight:UIFontWeightSemibold];
  title.textColor = anchor.textColor ?: UIColor.labelColor;
  title.userInteractionEnabled = NO;
  [row addSubview:title];
  UIImageView *chevron = [[UIImageView alloc] initWithImage:
      [UIImage systemImageNamed:@"chevron.right"
          withConfiguration:[UIImageSymbolConfiguration
              configurationWithPointSize:13
                                  weight:UIImageSymbolWeightSemibold]]];
  chevron.frame = CGRectMake(rowWidth - 22, 17, 12, 18);
  chevron.contentMode = UIViewContentModeScaleAspectFit;
  chevron.tintColor = [UIColor colorWithWhite:0.55 alpha:1];
  chevron.userInteractionEnabled = NO;
  [row addSubview:chevron];
  [row addTarget:TKSettingsTarget() action:@selector(openTokify)
      forControlEvents:UIControlEventTouchUpInside];

  [host addSubview:row];
  [host bringSubviewToFront:row];
  if ([host isKindOfClass:UIScrollView.class]) {
    UIScrollView *scroll = (UIScrollView *)host;
    CGFloat needed = CGRectGetMaxY(row.frame) + 24;
    if (scroll.contentSize.height < needed)
      scroll.contentSize = CGSizeMake(scroll.contentSize.width, needed);
  }
  objc_setAssociatedObject(vc.view, TKDrawerEntryKey, row,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  TKEntryDrawerInjected++;
  NSLog(@"[Tokify] side drawer entry injected into %@", name);
}

static NSString *TKApplyBlockedReason(void) {
  if (TKSafeMode) return @"safe mode (previous launch crashed)";
  if (TKUpdatePaused) return @"update pause (open menu once)";
  if (TKMenuPresented) return @"menu open (colour live, rest on close)";
  if (TKStage < 3)
    return [NSString stringWithFormat:@"still staging (stage %ld of 4)",
            (long)TKStage];
  if (!TKAppWindow()) return @"no app window yet";
  return @"not blocked";
}
// Beta 14 Restart now: persist everything and clear crash markers
// so the deliberate exit is never read as a crash (no safe mode, no
// auto-disable on the next launch). Caller then exit(0)s; iOS has no
// public self-relaunch, so the user reopens TikTok to apply.
void TKFeaturesPrepareRestart(void) {
  TKCrumb(@"deliberate restart");
  TKMarkerClear();
  TKLaunchFlagClear(@"deliberate restart");
  [NSUserDefaults.standardUserDefaults synchronize];
  NSLog(@"[Tokify] restart: settings saved, markers cleared, exiting");
}
NSString *TKFeaturesDiagnostics(void) {
  NSMutableString *out = [NSMutableString string];
  [out appendFormat:@"Tokify %@\n", TKSettings.versionLabel];
  [out appendFormat:@"Apply blocked by: %@\n", TKApplyBlockedReason()];
  [out appendFormat:@"Accent: %@ (%@), theme: %@\n",
      TKSettings.shared.accentHex, TKSettings.shared.accentName,
      TKPick(@"appearance.themePack")];
  [out appendFormat:@"Detected last feed apply: rail %ld, caption %ld, "
      @"top tabs %ld, tab items %ld, Shop hidden %ld (%@)\n",
      (long)TKFeedSnapRail, (long)TKFeedSnapCaption,
      (long)TKFeedSnapTopTabs, (long)TKFeedSnapTabItems,
      (long)TKFeedSnapShopHidden,
      TKFeedSnapTime > 0
          ? [NSDateFormatter localizedStringFromDate:
                [NSDate dateWithTimeIntervalSince1970:TKFeedSnapTime]
                dateStyle:NSDateFormatterNoStyle
                timeStyle:NSDateFormatterMediumStyle]
          : @"no feed apply yet"];
  [out appendFormat:@"Last apply screen: %@ (rail %ld, caption %ld, "
      @"top tabs %ld, tab items %ld, custom bar %ld)\n",
      TKLastApplyWasFeed ? @"feed" : @"not feed / feed not loaded yet",
      (long)TKDetectRail, (long)TKDetectCaption, (long)TKDetectTopTabs,
      (long)TKDetectTabBar, (long)TKDetectCustomTabBar];
  [out appendFormat:@"Hidden last apply: top tabs %ld (toggle %@), "
      @"rail %ld, caption %ld, Shop %ld (toggle %@)\n",
      (long)TKHideTopTabsHidden,
      TKOn(@"hide.hideTabs") ? @"on" : @"off",
      (long)TKHideRailHidden, (long)TKHideCaptionHidden,
      (long)TKDetectShopHidden,
      TKOn(@"feed.hideShop") ? @"on" : @"off"];
  [out appendFormat:@"Appearance in TikTok last apply: tab tinted %ld, "
      @"rail tinted %ld, top tabs tinted %ld, captions styled %ld, "
      @"avatars styled %ld, follow tinted %ld, profile grids %ld, "
      @"inbox/profile tinted %ld\n",
      (long)TKAppearTabTinted, (long)TKAppearRailTinted,
      (long)TKAppearTopTinted, (long)TKAppearCaptions,
      (long)TKAppearAvatars, (long)TKAppearFollow,
      (long)TKAppearProfileGrids, (long)TKAppearLightTinted];
  [out appendFormat:@"Colour engine: accent %@ saturation %d%%, "
      @"colours-in-accent %@, backgrounds %@\n",
      TKSettings.shared.accentHex, (int)TKSettings.shared.saturation,
      TKOn(@"appearance.coloursAccent") ? @"on" : @"off",
      TKOn(@"appearance.bgAccent") ? @"on" : @"off"];
  [out appendFormat:@"Font: %@, text size %@, unique labels styled %ld\n",
      TKPick(@"font.family"), TKPick(@"font.textSize"),
      (long)TKFontLabelsStyled];
  [out appendFormat:@"Custom fonts: %@%@\n",
      TKSettings.customFontFamilies.count
          ? [TKSettings.customFontFamilies componentsJoinedByString:@", "]
          : @"none uploaded",
      TKSettings.lastCustomFontError
          ? [NSString stringWithFormat:@"; last upload error: %@",
                TKSettings.lastCustomFontError] : @""];
  [out appendFormat:@"Menu entries: Settings card injected %ld, "
      @"side drawer row injected %ld, opener %@, last Settings "
      @"screen seen: %@\n",
      (long)TKEntrySettingsInjected, (long)TKEntryDrawerInjected,
      TKPick(@"features.openGesture"),
      TKSettingsSeen ?: @"none this launch"];
  [out appendFormat:@"Stage reached: %ld of 4%@\n", (long)TKStage,
      TKStage >= 4 ? @" (all features staged in)"
                   : @" (features still staging in)"];
  [out appendFormat:@"Safe mode: %@\n", TKSafeMode ? @"ON (features paused)"
                                                    : @"off"];
  [out appendFormat:@"Update pause: %@\n",
      TKUpdatePaused ? @"ON (open menu or wait 30s)" : @"off"];
  [out appendFormat:@"Hooks installed: %ld, skipped: %ld\n",
      (long)TKHooksInstalled, (long)TKHooksSkipped];
  [out appendFormat:@"Feed lists seen: %ld, models seen: %ld\n",
      (long)TKFeedListsSeen, (long)TKModelsSeen];
  if (TKFeedListByClass.count) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *cls in [TKFeedListByClass.allKeys
             sortedArrayUsingSelector:@selector(compare:)])
      [parts addObject:[NSString stringWithFormat:@"%@ x%ld", cls,
          (long)TKFeedListByClass[cls].integerValue]];
    [out appendFormat:@"Feed lists by class: %@\n",
        [parts componentsJoinedByString:@", "]];
  }
  [out appendFormat:@"Auto-scroll advances: %ld, last method: %@\n",
      (long)TKAutoAdvanceCount, TKAutoAdvanceMethod ?: @"none yet"];
  [out appendFormat:@"Video player seen: %@\n",
      TKPlayerSeen ? @"yes" : @"not yet"];
  [out appendFormat:@"Feature apply runs: %ld\n", (long)TKApplyCount];
  [out appendFormat:@"Tab bar found: %@\n",
      TKTabController ? @"yes" : @"not yet"];
  [out appendFormat:@"Shop: %@\n",
      !TKOn(@"feed.hideShop") ? @"Hide Shop is off"
      : TKShopReason ?: @"not checked yet (open the feed)"];
  [out appendFormat:@"Progress bar: %@\n",
      !TKOn(@"features.progressBar") ? @"off"
      : TKPlayerSeen ? @"on, player seen"
                     : @"on, waiting for a playing video"];
  [out appendFormat:@"Last applied group: %@\n",
      TKLastAppliedGroup ?: @"none yet"];
  [out appendFormat:@"Last apply: %@ (stage %ld)\n",
      TKLastApplyTime > 0
          ? [NSDateFormatter localizedStringFromDate:
                [NSDate dateWithTimeIntervalSince1970:TKLastApplyTime]
                dateStyle:NSDateFormatterNoStyle
                timeStyle:NSDateFormatterMediumStyle]
          : @"never",
      (long)TKStage];
  [out appendFormat:@"Menu open (apply deferred): %@\n",
      TKMenuPresented ? @"yes" : @"no"];
  [out appendFormat:@"Quarantined this launch: %@\n",
      TKQuarantinedGroups.count
          ? [[TKQuarantinedGroups.allObjects
                sortedArrayUsingSelector:@selector(compare:)]
                componentsJoinedByString:@", "]
          : @"none"];
  [out appendFormat:@"Recovery: %@\n", TKRecoveryMessage ?: @"none"];
  [out appendFormat:@"Last changed setting: %@\n",
      [NSUserDefaults.standardUserDefaults
          stringForKey:@"tokify.lastChangedKey"] ?: @"none"];
  [out appendFormat:@"Auto-disabled after crash: %@\n",
      TKAutoDisabled.count
          ? [TKAutoDisabled componentsJoinedByString:@", "]
          : @"none"];
  [out appendFormat:@"Last auto-disable: %@\n",
      [NSUserDefaults.standardUserDefaults
          stringForKey:@"tokify.lastAutoDisable"] ?: @"never"];
  [out appendString:@"Groups fired:\n"];
  if (!TKGroupFired.count) [out appendString:@"  none yet\n"];
  for (NSString *group in [TKGroupFired.allKeys
           sortedArrayUsingSelector:@selector(compare:)])
    [out appendFormat:@"  %@: %ld\n", group,
        (long)TKGroupFired[group].integerValue];
  [out appendString:@"Hooks:\n"];
  if (!TKHookLog.count) [out appendString:@"  none recorded\n"];
  for (NSString *entry in TKHookLog)
    [out appendFormat:@"  %@\n", entry];
  [out appendString:@"Groups skipped/failed:\n"];
  if (!TKGroupSkipped.count) [out appendString:@"  none\n"];
  for (NSString *group in [TKGroupSkipped.allKeys
           sortedArrayUsingSelector:@selector(compare:)])
    [out appendFormat:@"  %@: %ld\n", group,
        (long)TKGroupSkipped[group].integerValue];
  [out appendString:@"Breadcrumbs (last 40, oldest first):\n"];
  NSString *crumbs = [NSString stringWithContentsOfFile:TKBreadcrumbPath()
      encoding:NSUTF8StringEncoding error:nil];
  if (crumbs.length) {
    for (NSString *line in [crumbs componentsSeparatedByString:@"\n"])
      if (line.length) [out appendFormat:@"  %@\n", line];
  } else {
    [out appendString:@"  none recorded\n"];
  }
  return out;
}

// Reference-fact hooks (BHTikTok/BHTikTokPlusPlus headers, facts only,
// 2-3 years stale vs TikTok 48.1.0 — every one is class/selector
// guarded and Diagnostics reports whether it resolved on device).
@interface NSObject (TKModelLearn)
- (id)tk_initWithDictionary:(id)dict error:(id *)error;
- (void)tk_playerWillLoopPlaying:(id)player;
@end
@implementation NSObject (TKModelLearn)
- (id)tk_initWithDictionary:(id)dict error:(id *)error {
  TKModelsSeen++;
  id model = [self tk_initWithDictionary:dict error:error];
  // Learn only (counts/dates/bookmarks); never drop or alter models
  // here — filtering stays in the feed-list hook.
  // Beta 15: learning happens once, in the feed-list hook. Learning
  // here too doubled KVC work per model.
  (void)model;
  return model;
}
- (void)tk_playerWillLoopPlaying:(id)player {
  [self tk_playerWillLoopPlaying:player];
  // TikTok loops internally; this is the real video-end point.
  if (!TKSafeMode && !TKOn(@"playback.loop") &&
      TKOn(@"features.autoScroll"))
    dispatch_async(dispatch_get_main_queue(), ^{ TKAdvanceFeed(); });
}
@end

// ------------------------------------------------------------------ install
//
// Beta 22 launch-crash fix. Dieu's beta 21 video: splash ~2s, back
// to App Library, and safe mode did not rescue it. Root cause, line
// by line: TKFeaturesInstall ran EVERYTHING synchronously in the
// constructor — font registration (file decode + CoreText), crash
// recovery, update detection, 19 core swizzles, beta 21's feed scan
// (an NSMutableArray retaining EVERY runtime class, NSStringFromClass
// twice per class, up to 24 setAwemeList: hooks including generic
// data controllers), reference hooks — and the safe-mode launch
// flag was only armed later, on first didBecomeActive. A death in
// the ctor therefore (a) repeated identically every launch and
// (b) never armed safe mode.
//
// Beta 22: the ctor does three cheap things only — breadcrumb,
// check+arm the launch flag (safe mode decided here), register
// lifecycle observers. ALL hook installs are deferred to staged
// launch after first didBecomeActive: menu-entry hooks first, core
// hooks at +3s (+6s on update launches), fonts/feed-scan/reference
// hooks 2s after that. If the previous launch died, safe mode
// installs NOTHING except menu-entry hooks/gestures. Every step
// breadcrumbs, so Diagnostics names exactly where a launch died.

static BOOL TKMenuHooksDone;
static BOOL TKCoreHooksDone;
static BOOL TKDeferredDone;

static void TKInstallMenuEntryHooks(void) {
  if (TKMenuHooksDone) return;
  TKMenuHooksDone = YES;
  TKCrumb(@"install menu-entry hooks start");
  TKGuarded(@"menuEntryHooks", ^{
    // Settings card / side-drawer injection + shake opener. These
    // are the only hooks safe mode ever installs.
    TKSwizzle(UIViewController.class, @selector(viewDidAppear:),
              @selector(tk_viewDidAppear:), NO);
    TKSwizzle(UIWindow.class, @selector(motionEnded:withEvent:),
              @selector(tk_motionEnded:withEvent:), NO);
  });
  TKCrumb(@"install menu-entry hooks done");
}

static void TKInstallCoreHooks(void) {
  if (TKCoreHooksDone) return;
  TKCoreHooksDone = YES;
  TKCrumb(@"install core hooks start");
  TKGuarded(@"coreHooks", ^{
    TKSwizzle(AVPlayer.class, @selector(play), @selector(tk_play), NO);
    TKSwizzle(AVPlayer.class, @selector(setRate:), @selector(tk_setRate:), NO);
    TKSwizzle(UILabel.class, @selector(setText:), @selector(tk_setText:), NO);
    TKSwizzle(UILabel.class, @selector(setFont:), @selector(tk_setFont:), NO);
    TKSwizzle(UILabel.class, @selector(setAttributedText:),
              @selector(tk_setAttributedText:), NO);
    TKSwizzle(UITextView.class, @selector(setAttributedText:),
              @selector(tk_fontSetAttributedText:), NO);
    TKSwizzle(UIControl.class, @selector(sendActionsForControlEvents:),
              @selector(tk_sendActionsForControlEvents:), NO);
    TKSwizzle(UIViewController.class,
              @selector(presentViewController:animated:completion:),
              @selector(tk_presentViewController:animated:completion:), NO);
    TKSwizzle(UIImpactFeedbackGenerator.class, @selector(impactOccurred),
              @selector(tk_impactOccurred), NO);
    TKSwizzle(UINotificationFeedbackGenerator.class,
              @selector(notificationOccurred:),
              @selector(tk_notificationOccurred:), NO);
    TKSwizzle(UISelectionFeedbackGenerator.class, @selector(selectionChanged),
              @selector(tk_selectionChanged), NO);
    TKSwizzle(UIView.class, @selector(animateWithDuration:animations:),
              @selector(tk_animateWithDuration:animations:), YES);
    TKSwizzle(UIView.class, @selector(animateWithDuration:animations:completion:),
              @selector(tk_animateWithDuration:animations:completion:), YES);
    TKSwizzle(CADisplayLink.class, @selector(displayLinkWithTarget:selector:),
              @selector(tk_displayLinkWithTarget:selector:), YES);
    TKSwizzle(UITextView.class, @selector(becomeFirstResponder),
              @selector(tk_becomeFirstResponder), NO);
    TKSwizzle(UITextField.class, @selector(becomeFirstResponder),
              @selector(tk_becomeFirstResponder), NO);
    TKSwizzle(UITableViewCell.class, @selector(didMoveToWindow),
              @selector(tk_didMoveToWindow), NO);
    TKSwizzle(UICollectionViewCell.class, @selector(didMoveToWindow),
              @selector(tk_didMoveToWindow), NO);
    TKSwizzle(UIScrollView.class, @selector(setContentOffset:),
              @selector(tk_setContentOffset:), NO);
  });
  TKCrumb(@"install core hooks done");
}

// Beta 24: feed-hook install took ~2s on Dieu's phone (breadcrumbs
// 20:10:20 -> 20:10:22) on the main thread during launch. Leaner:
// own-method check via class_copyMethodList (no superclass method
// resolution per candidate), priority bucket hooked immediately,
// the long tail deferred 3s and only if priority hooked few, cap
// 12, timing breadcrumb so Diagnostics proves the cost.
static NSMutableArray *TKFeedHookedClasses;
static NSInteger TKFeedHookedCount;
static BOOL TKFeedHooksStarted;
static void TKHookFeedBucket(NSArray *bucket, NSInteger cap) {
  for (id clsObj in bucket) {
    if (TKFeedHookedCount >= cap) break;
    Class cls = (Class)clsObj;
    if ([TKFeedHookedClasses containsObject:(id)cls]) continue;
    // Only where the class itself defines setAwemeList: (inherited
    // would double-filter / recurse through a hooked superclass).
    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(cls, &methodCount);
    Method m = NULL;
    for (unsigned int i = 0; i < methodCount; i++) {
      if (method_getName(methods[i]) == @selector(setAwemeList:)) {
        m = methods[i];
        break;
      }
    }
    if (!m) { free(methods); continue; }
    char argType[16] = {0};
    if (method_getNumberOfArguments(m) == 3)
      method_getArgumentType(m, 2, argType, sizeof(argType));
    free(methods);
    const char *t = argType;
    while (*t && strchr("ronNRV", *t)) t++;
    if (*t != '@') continue;
    BOOL subclassOfHooked = NO;
    for (Class c = class_getSuperclass(cls); c;
         c = class_getSuperclass(c))
      if ([TKFeedHookedClasses containsObject:(id)c]) {
        subclassOfHooked = YES; break;
      }
    if (!subclassOfHooked &&
        TKSwizzle(cls, @selector(setAwemeList:),
                  @selector(tk_setAwemeList:), NO)) {
      TKFeedHookedCount++;
      [TKFeedHookedClasses addObject:(id)cls];
    }
  }
}
static void TKInstallFeedHooks(void) {
  if (TKFeedHooksStarted) return;
  TKFeedHooksStarted = YES;
  TKCrumb(@"install feed hooks start");
  NSTimeInterval started = NSDate.date.timeIntervalSince1970;
  TKGuarded(@"feedHooks", ^{
    // Feed response models. Facts (selector name) only; the
    // implementation is Tokify's own. C-string name matching, only
    // candidate classes collected, priority names first.
    unsigned int classCount = 0;
    Class *classes = objc_copyClassList(&classCount);
    if (!classes) {
      TKCrumb(@"install feed hooks done (no class list)");
      return;
    }
    NSMutableArray *priority = [NSMutableArray array];
    NSMutableArray *rest = [NSMutableArray array];
    for (unsigned int i = 0; i < classCount; i++) {
      const char *name = class_getName(classes[i]);
      if (!name || strncmp(name, "TK", 2) == 0) continue;
      BOOL prio = strstr(name, "AwemeList") ||
                  strstr(name, "FeedData") ||
                  strstr(name, "FeedList");
      if (prio) { [priority addObject:(id)classes[i]]; continue; }
      if (strstr(name, "Feed") || strstr(name, "Aweme") ||
          strstr(name, "Response"))
        [rest addObject:(id)classes[i]];
    }
    free(classes);
    if (!TKFeedHookedClasses) TKFeedHookedClasses = [NSMutableArray array];
    TKHookFeedBucket(priority, 12);
    NSInteger ms = (NSInteger)((NSDate.date.timeIntervalSince1970 - started) * 1000);
    TKCrumb([NSString stringWithFormat:
        @"install feed hooks priority done (%ld hooked, %ldms)",
        (long)TKFeedHookedCount, (long)ms]);
    if (TKFeedHookedCount < 12 && rest.count) {
      // Long tail off the launch path; safe mode / menu state do
      // not matter for a hook install, but never stack it on a
      // backgrounding app.
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(3.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (TKSafeMode) return;
        TKGuarded(@"feedHooksRest", ^{
          TKHookFeedBucket(rest, 12);
          TKLogHook([NSString stringWithFormat:
              @"feed classes hooked: %ld", (long)TKFeedHookedCount]);
          TKCrumb([NSString stringWithFormat:
              @"install feed hooks done (%ld hooked)",
              (long)TKFeedHookedCount]);
        });
      });
    } else {
      TKLogHook([NSString stringWithFormat:
          @"feed classes hooked: %ld", (long)TKFeedHookedCount]);
      TKCrumb([NSString stringWithFormat:
          @"install feed hooks done (%ld hooked)",
          (long)TKFeedHookedCount]);
    }
  });
  // Beta 15: AVPlayer-subclass scan REMOVED. Hooking a subclass
  // override whose super is also hooked recurses forever when the
  // subclass calls [super play] (stack overflow). Base-class hook
  // + periodic observer is enough.
}

static void TKInstallReferenceHooks(void) {
  TKCrumb(@"install reference hooks start");
  TKGuarded(@"referenceHooks", ^{
    Class aweme = NSClassFromString(@"AWEAwemeModel");
    if (aweme)
      TKSwizzle(aweme, @selector(initWithDictionary:error:),
                @selector(tk_initWithDictionary:error:), NO);
    else
      TKLogHook(@"SKIP no class AWEAwemeModel");
    Class playerCtl = NSClassFromString(@"AWEPlayVideoPlayerController");
    if (playerCtl)
      TKSwizzle(playerCtl, @selector(playerWillLoopPlaying:),
                @selector(tk_playerWillLoopPlaying:), NO);
    else
      TKLogHook(@"SKIP no class AWEPlayVideoPlayerController");
    // Probe-only: interaction container hide mechanism. Logged,
    // not called — exceptArray semantics are unverified on 48.x.
    Class interaction = NSClassFromString(
        @"TTKFeedInteractionLegacyMainContainerElement");
    TKLogHook([NSString stringWithFormat:
        @"probe TTKFeedInteractionLegacyMainContainerElement: %@",
        interaction ? @"present" : @"absent"]);
    Class tabControl = NSClassFromString(@"TikTokFeedTabControl");
    TKLogHook([NSString stringWithFormat:
        @"probe TikTokFeedTabControl: %@",
        tabControl ? @"present" : @"absent"]);
    Class liveEntrance = NSClassFromString(@"AWELiveFeedEntranceView");
    TKLogHook([NSString stringWithFormat:
        @"probe AWELiveFeedEntranceView: %@",
        liveEntrance ? @"present" : @"absent"]);
    Class bdImage = NSClassFromString(@"BDImageView");
    TKLogHook([NSString stringWithFormat:@"probe BDImageView: %@",
        bdImage ? @"present" : @"absent"]);
  });
  TKCrumb(@"install reference hooks done");
}

static void TKRegisterFeatureObservers(void) {
  [[NSNotificationCenter defaultCenter]
      addObserverForName:AVPlayerItemDidPlayToEndTimeNotification
                  object:nil queue:NSOperationQueue.mainQueue
              usingBlock:^(NSNotification *note) {
    TKVideoEnded(note.object);
  }];
  [[NSNotificationCenter defaultCenter]
      addObserverForName:@"tokify.settingsChanged"
                  object:nil queue:NSOperationQueue.mainQueue
              usingBlock:^(NSNotification *note) {
    TKCrumb(@"settings changed");
    // Speed memory: only a deliberate global-speed change while a
    // creator is on screen is remembered for that creator.
    NSString *globalSpeed = TKPick(@"playback.speed");
    if (TKLastGlobalSpeed &&
        ![globalSpeed isEqualToString:TKLastGlobalSpeed] &&
        TKOn(@"playback.speedMemory")) {
      TKRefreshCurrentVideo();
      if (TKCurrentAuthor.length && [globalSpeed floatValue] > 0)
        [TKSettings.shared rememberSpeed:[globalSpeed floatValue]
                             forCreator:TKCurrentAuthor];
    }
    TKLastGlobalSpeed = globalSpeed;
    // Beta 23: colour changes land instantly, menu open or not.
    static NSString *lastColourSig;
    NSString *colourSig = TKColourSignature();
    if (lastColourSig && ![colourSig isEqualToString:lastColourSig])
      TKApplyColourFast();
    lastColourSig = colourSig;
    AVPlayer *player = TKCurrentPlayer;
    if (player && player.rate > 0) player.rate = TKDesiredRate();
    TKGuarded(@"settingsChanged", ^{
      // Cheap, safe while the menu is open: progress + screenshot exit.
      if (!TKOn(@"hide.screenshotMode") && TKScreenshotOn)
        TKSetScreenshotMode(NO);
      TKUpdateProgress();
      // Everything hierarchy-touching is debounced and, while the
      // menu is presented, deferred to menu close (beta 9). Rapid
      // toggles and presets coalesce into a single apply.
      if (!TKSafeMode && TKStage >= 4 && !TKMenuPresented) {
        TKApplyGroup(@"reminder", ^{ TKApplyUploadReminder(YES); });
        TKApplyGroup(@"overlay", ^{ TKUpdateOverlay(); });
        TKMarkerClear();
      }
      TKFeaturesScheduleApply();
    });
  }];
  [[NSNotificationCenter defaultCenter]
      addObserverForName:@"tokify.startScreenshot"
                  object:nil queue:NSOperationQueue.mainQueue
              usingBlock:^(NSNotification *note) {
    TKSetScreenshotMode(YES);
  }];
}

// Everything heavy, staged after first didBecomeActive. Never runs
// in safe mode.
static void TKDeferredInstall(void) {
  if (TKDeferredDone || TKSafeMode) return;
  TKDeferredDone = YES;
  TKCrumb(@"deferred install start");
  TKGuarded(@"applyCrashRecovery", ^{ TKRecoverFromApplyCrash(); });
  TKCrumb(@"deferred recovery done");
  TKGuarded(@"detectUpdate", ^{ TKDetectUpdateLaunch(); });
  TKCrumb(@"deferred update check done");
  TKExactCounts = [NSMutableDictionary dictionary];
  TKAmbiguousCounts = [NSMutableSet set];
  TKDateByKey = [NSMutableDictionary dictionary];
  TKAmbiguousDates = [NSMutableSet set];
  TKLastGlobalSpeed = TKPick(@"playback.speed");
  TKInstallMenuEntryHooks();
  TKInstallCoreHooks();
  TKGuarded(@"featureObservers", ^{ TKRegisterFeatureObservers(); });
  TKCrumb(@"deferred observers done");
  // Fonts, feed scan and reference hooks last, 2s later still:
  // file decode + CoreText and the runtime class scan are the
  // heaviest install work and the feed does not need them in the
  // first seconds. Font registration is also on-demand from the
  // menu/font hook, so nothing breaks if this has not run yet.
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(2.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    if (TKSafeMode) return;
    TKCrumb(@"deferred fonts start");
    TKGuarded(@"registerFonts", ^{ [TKSettings registerBundledFonts]; });
    TKCrumb(@"deferred fonts done");
    TKInstallFeedHooks();
    TKInstallReferenceHooks();
    TKCrumb(@"deferred install done");
  });
}

static void TKFirstActive(void) {
  TKFirstActiveTime = NSDate.date.timeIntervalSince1970;
  NSLog(@"[Tokify] didBecomeActive (first)");
  TKCrumb(@"first active");
  TKLaunchFlagScheduleStableClear();
  if (TKSafeMode) {
    TKLaunchSequencing = NO;
    NSLog(@"[Tokify] safe mode: menu entry only, no feature hooks");
    TKCrumb(@"safe mode: menu entry only");
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      TKInstallMenuEntryHooks();
    });
    return;
  }
  TKGuarded(@"statsStart", ^{ [TKSettings.shared statsSessionStarted]; });
  // All hook installs staged after active: +3s normally, +6s on
  // the first launch of an update. Nothing Tokify installs can
  // take the splash down.
  NSTimeInterval hookDelay = TKUpdateLaunch ? 6 : 3;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(hookDelay * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKDeferredInstall(); });
  // Beta 11 watchdog: whatever the gate combination, stages must
  // complete. 15s after first active, if still staging and not in
  // safe mode, clear any update pause and finish staging. Menu
  // open/close normally beats this; it exists so apply can never
  // sit blocked for a whole session.
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(15 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    if (TKSafeMode || TKStage >= 4) return;
    NSLog(@"[Tokify] watchdog: finishing stages (was %ld, "
          @"updatePaused %@)", (long)TKStage,
          TKUpdatePaused ? @"yes" : @"no");
    TKUpdatePaused = NO;
    TKAdvanceStage(2);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(3); });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(5.0 * NSEC_PER_SEC)), dispatch_get_main_queue(),
        ^{ TKAdvanceStage(4); });
  });
  // Staged launch: no hierarchy mutation in the first seconds;
  // update launches stretch further and pause for menu/30s.
  NSTimeInterval base = TKUpdateLaunch ? 12 : 5;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(base * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(2); });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)((base + 3) * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(3); });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)((base + 6) * NSEC_PER_SEC)), dispatch_get_main_queue(),
      ^{ TKAdvanceStage(4); });
}

void TKFeaturesInstall(void) {
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    // CONSTRUCTOR: minimal by design (beta 22). Breadcrumb, safe
    // mode check+arm, lifecycle observers. No hooks, no fonts, no
    // class scan, no settings-heavy work.
    TKCrumb([NSString stringWithFormat:@"launch %@ ctor", TKVersion]);
    TKGuarded(@"launchFlag", ^{ TKLaunchFlagCheckAndArm(); });
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      if (TKFirstActiveTime == 0) {
        TKFirstActive();
        return;
      }
      if (TKSafeMode) return;
      // Foreground return: re-apply at current stage.
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (TKStage >= 4) TKGuarded(@"foregroundApply", ^{ TKFeaturesApply(); });
      });
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillResignActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      if (TKDeferredDone) [TKSettings.shared statsSessionEnded];
      [TKOverlayTimer invalidate];
      TKOverlayTimer = nil;
      // Beta 14: resigning/backgrounding/being killed from the
      // background is NOT a crash. Clear the apply marker so the
      // next launch never auto-disables settings for a normal kill.
      TKMarkerClear();
      TKLaunchFlagClear(@"clean resign active");
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidEnterBackgroundNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKCrumb(@"backgrounded cleanly");
      TKMarkerClear();
      TKLaunchFlagClear(@"backgrounded cleanly");
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillTerminateNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKMarkerClear();
      TKLaunchFlagClear(@"will terminate");
    }];
    TKCrumb(@"ctor done, hooks deferred");
    // Late load: app may already be active, so didBecomeActive may
    // never fire again. Still nothing synchronous in the ctor.
    if (UIApplication.sharedApplication.applicationState ==
        UIApplicationStateActive) {
      dispatch_async(dispatch_get_main_queue(), ^{
        if (TKFirstActiveTime == 0) TKFirstActive();
      });
    }
  });
}
