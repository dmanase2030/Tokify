#import <UIKit/UIKit.h>
#import <LocalAuthentication/LocalAuthentication.h>
#import "TKMenu.h"
#import "TKFeatures.h"
#import "TKSettings.h"

// Tokify entry point. Clean-built: no third-party tweak code. Beta 4 wires
// the TikTok-internal features through TKFeatures (defensive runtime
// discovery, silent no-op when a target is absent); see README for the
// honest wired vs stored-only list.

@interface TKMenuViewController (TKClose)
- (void)tkCloseMenu;
@end

static UIWindow *TKMenuWindow;
static UIWindow *TKCoverWindow;
static BOOL TKUnlockedThisForeground;
static NSTimer *TKSleepTimer;

static UIViewController *TKTopViewController(void) {
  UIViewController *vc = TKMenuWindow.rootViewController;
  while (vc.presentedViewController) vc = vc.presentedViewController;
  return vc;
}

static void TKShowCover(BOOL blur) {
  if (TKCoverWindow) return;
  UIWindowScene *scene = nil;
  for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
    if ([s isKindOfClass:UIWindowScene.class] &&
        s.activationState == UISceneActivationStateForegroundActive)
      scene = (UIWindowScene *)s;
  if (!scene) return;
  TKCoverWindow = [[UIWindow alloc] initWithWindowScene:scene];
  TKCoverWindow.windowLevel = UIWindowLevelAlert + 10;
  UIViewController *vc = [UIViewController new];
  if (blur) {
    UIVisualEffectView *effect = [[UIVisualEffectView alloc]
        initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleDark]];
    effect.frame = vc.view.bounds;
    effect.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    [vc.view addSubview:effect];
  } else {
    vc.view.backgroundColor = [TKSettings colorFromHex:@"#090c0a"];
  }
  TKCoverWindow.rootViewController = vc;
  TKCoverWindow.hidden = NO;
}
static void TKHideCover(void) {
  TKCoverWindow.hidden = YES;
  TKCoverWindow = nil;
}

static void TKPresentMenuLocked(void);
static void TKPresentMenu(void) {
  @try { TKPresentMenuLocked(); }
  @catch (NSException *e) {
    NSLog(@"[Tokify] present menu failed: %@ %@", e.name, e.reason);
    TKMenuWindow.hidden = YES;
    TKMenuWindow = nil;
    // Never leave apply deferred with no menu on screen (beta 11).
    TKFeaturesMenuClosed();
  }
  if (!TKMenuWindow) TKFeaturesMenuClosed();
}
static void TKPresentMenuLocked(void) {
  TKFeaturesMenuOpened(); // clears first-launch-of-update pause
  if (TKMenuWindow) {
    TKMenuWindow.hidden = NO;
    return;
  }
  UIWindowScene *scene = nil;
  for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
    if ([s isKindOfClass:UIWindowScene.class] &&
        s.activationState == UISceneActivationStateForegroundActive)
      scene = (UIWindowScene *)s;
  if (!scene) return;
  TKMenuWindow = [[UIWindow alloc] initWithWindowScene:scene];
  TKMenuWindow.windowLevel = UIWindowLevelAlert + 1;
  TKMenuViewController *home = [[TKMenuViewController alloc] initWithSectionID:nil];
  UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:home];
  nav.navigationBarHidden = YES;
  // Close button lives on the home page via a swipe-down on the nav bar area:
  // a small grabber button pinned to the top of the window.
  UIButton *close = [UIButton buttonWithType:UIButtonTypeCustom];
  [close setImage:[UIImage systemImageNamed:@"chevron.down"] forState:UIControlStateNormal];
  close.tintColor = TKSettings.shared.accentColor;
  close.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
  close.layer.cornerRadius = 18;
  close.frame = CGRectMake(scene.coordinateSpace.bounds.size.width - 60, 54, 44, 36);
  close.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
  [close addTarget:home action:@selector(tkCloseMenu) forControlEvents:UIControlEventTouchUpInside];
  TKMenuWindow.rootViewController = nav;
  TKMenuWindow.hidden = NO;
  [TKMenuWindow addSubview:close];
  [TKMenuViewController presentWhatsNewIfNeededFrom:TKTopViewController()];
}

@implementation TKMenuViewController (TKClose)
- (void)tkCloseMenu {
  TKMenuWindow.hidden = YES;
  TKFeaturesMenuClosed(); // deferred apply runs after menu is gone
  // Rebuild next open so accent/settings changes show everywhere.
  TKMenuWindow = nil;
}
@end

static void TKArmSleepTimer(void) {
  [TKSleepTimer invalidate];
  TKSleepTimer = nil;
  NSString *choice = [TKSettings.shared stringForKey:@"playback.sleepTimer"];
  NSInteger minutes = [choice integerValue];
  if (minutes <= 0) return;
  TKSleepTimer = [NSTimer scheduledTimerWithTimeInterval:minutes * 60
                                                  repeats:NO
                                                    block:^(NSTimer *timer) {
    // Same as the user closing the app; settings are already saved.
    exit(0);
  }];
}

static void TKAuthenticateIfNeeded(void) {
  if (![TKSettings.shared boolForKey:@"privacy.appLock"] || TKUnlockedThisForeground) {
    TKHideCover();
    return;
  }
  TKShowCover(NO);
  LAContext *context = [LAContext new];
  NSError *error = nil;
  if (![context canEvaluatePolicy:LAPolicyDeviceOwnerAuthentication error:&error]) {
    TKUnlockedThisForeground = YES;
    TKHideCover();
    return;
  }
  [context evaluatePolicy:LAPolicyDeviceOwnerAuthentication
          localizedReason:@"Unlock Tokify"
                    reply:^(BOOL success, NSError *authError) {
    dispatch_async(dispatch_get_main_queue(), ^{
      if (success) {
        TKUnlockedThisForeground = YES;
        TKHideCover();
      }
      // On failure the cover stays; foregrounding again retries.
    });
  }];
}

%ctor {
  // Main app process only: never in share/notification extensions,
  // where UIApplication and window assumptions break.
  NSString *bundleID = NSBundle.mainBundle.bundleIdentifier ?: @"";
  NSString *exe = NSProcessInfo.processInfo.processName ?: @"";
  NSString *bundlePath = NSBundle.mainBundle.bundlePath ?: @"";
  // Exact IDs, plus signer-altered/regional variants (beta 11: the
  // exact allowlist silently killed the whole tweak if ESign changed
  // the bundle ID). Extensions still excluded by path + name.
  BOOL mainApp = [bundleID isEqualToString:@"com.zhiliaoapp.musically"] ||
                 [bundleID isEqualToString:@"com.ss.iphone.ugc.Ame"] ||
                 [bundleID containsString:@"musically"] ||
                 [bundleID containsString:@"ugc.Ame"] ||
                 [exe isEqualToString:@"TikTok"];
  if (!mainApp || [bundlePath containsString:@".appex"] ||
      [exe containsString:@"Extension"] ||
      [exe containsString:@"Widget"]) {
    NSLog(@"[Tokify] skipping non-main process %@ (%@)", exe, bundleID);
    return;
  }
  NSLog(@"[Tokify] ctor in %@", exe);
  @try { TKFeaturesInstall(); }
  @catch (NSException *e) {
    NSLog(@"[Tokify] feature install failed: %@ %@", e.name, e.reason);
  }
  dispatch_async(dispatch_get_main_queue(), ^{
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"tokify.screenshotMode"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      if ([note.object boolValue] && TKMenuWindow) {
        TKMenuWindow.hidden = YES;
        TKMenuWindow = nil;
        // Beta 11: this close path bypassed tkCloseMenu, leaving
        // TKMenuPresented stuck YES and every apply deferred forever
        // (screenshot hide itself never applied).
        TKFeaturesMenuClosed();
      }
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"tokify.openMenu"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKPresentMenu();
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      static BOOL firstActive = YES;
      // Stage 1 (menu entries + gestures) only after the feed settles; update
      // launches wait longer. No hierarchy mutation before this.
      NSTimeInterval delay = firstActive
          ? (TKFeaturesUpdatePaused() ? 6.0 : 4.0) : 0.1;
      firstActive = NO;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try {
          TKFeaturesMenuEntriesReady();
          NSLog(@"[Tokify] stage 1: menu entries ready (Settings/drawer/gestures)");
          TKFeaturesAnnounceUpdatePause();
          if (TKFeaturesSafeMode()) {
            NSLog(@"[Tokify] safe mode: app lock + sleep timer paused");
            TKFeaturesAnnounceSafeMode();
          } else {
            TKAuthenticateIfNeeded();
            TKArmSleepTimer();
          }
        } @catch (NSException *e) {
          NSLog(@"[Tokify] launch UI failed: %@ %@", e.name, e.reason);
        }
      });
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationWillResignActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKUnlockedThisForeground = NO;
      if ([TKSettings.shared boolForKey:@"privacy.hideSwitcher"] ||
          [TKSettings.shared boolForKey:@"privacy.streamer"])
        TKShowCover(YES);
    }];
    // First launch may already be active by the time the dylib loads.
    if (UIApplication.sharedApplication.applicationState == UIApplicationStateActive) {
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)((TKFeaturesUpdatePaused() ? 6.0 : 4.0) * NSEC_PER_SEC)),
          dispatch_get_main_queue(), ^{
        @try {
          TKFeaturesMenuEntriesReady();
          NSLog(@"[Tokify] stage 1: menu entries ready (late load)");
          TKFeaturesAnnounceUpdatePause();
          if (TKFeaturesSafeMode()) {
            TKFeaturesAnnounceSafeMode();
          } else {
            TKAuthenticateIfNeeded();
            TKArmSleepTimer();
          }
        } @catch (NSException *e) {
          NSLog(@"[Tokify] launch UI failed: %@ %@", e.name, e.reason);
        }
      });
    }
  });
}
