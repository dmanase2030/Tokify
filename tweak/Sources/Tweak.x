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

// Window that only receives touches on the floating button itself.
@interface TKPassthroughWindow : UIWindow
@property (nonatomic, weak) UIView *touchView;
@end
@implementation TKPassthroughWindow
- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
  UIView *hit = [super hitTest:point withEvent:event];
  return hit == self.touchView ? hit : nil;
}
@end

static TKPassthroughWindow *TKButtonWindow;
static UIWindow *TKMenuWindow;
static UIWindow *TKCoverWindow;
static UIButton *TKFloatingButton;
static BOOL TKButtonHiddenForSession;
static BOOL TKUnlockedThisForeground;
static NSTimer *TKSleepTimer;
static NSTimer *TKAutoHideTimer;
static BOOL TKButtonAutoHidden;
static BOOL TKCleanModeOn;
static BOOL TKScreenshotModeOn;
static void TKRefreshButtonVisibility(void);
static void TKScheduleAutoHide(void);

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

@interface TKButtonTarget : NSObject
@end
@implementation TKButtonTarget
- (void)tap {
  if (TKButtonAutoHidden) {
    // Edge tap on the faded button brings it back; next tap opens.
    TKButtonAutoHidden = NO;
    TKRefreshButtonVisibility();
    TKScheduleAutoHide();
    return;
  }
  TKScheduleAutoHide();
  if ([TKSettings.shared boolForKey:@"animations.haptics"])
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
  TKPresentMenu();
}
- (void)pan:(UIPanGestureRecognizer *)gesture {
  CGPoint move = [gesture translationInView:TKButtonWindow];
  TKFloatingButton.center = CGPointMake(TKFloatingButton.center.x + move.x,
                                        TKFloatingButton.center.y + move.y);
  [gesture setTranslation:CGPointZero inView:TKButtonWindow];
  if (gesture.state == UIGestureRecognizerStateBegan) {
    TKButtonAutoHidden = NO;
    TKRefreshButtonVisibility();
  }
  if (gesture.state == UIGestureRecognizerStateEnded) {
    TKScheduleAutoHide();
    CGRect bounds = TKButtonWindow.bounds;
    CGFloat x = TKFloatingButton.center.x < bounds.size.width / 2 ? 40 : bounds.size.width - 40;
    CGFloat y = MAX(90, MIN(bounds.size.height - 110, TKFloatingButton.center.y));
    [UIView animateWithDuration:0.3 animations:^{
      TKFloatingButton.center = CGPointMake(x, y);
    }];
    [NSUserDefaults.standardUserDefaults setObject:@{@"x": @(x), @"y": @(y)}
                                            forKey:@"tokify.buttonPosition"];
  }
}
- (void)longPress:(UILongPressGestureRecognizer *)gesture {
  if (gesture.state != UIGestureRecognizerStateBegan) return;
  // Clean mode / hide until next launch.
  TKButtonHiddenForSession = YES;
  TKButtonWindow.hidden = YES;
}
@end

static void TKInstallFloatingButton(void) {
  if (TKButtonWindow || TKButtonHiddenForSession) return;
  UIWindowScene *scene = nil;
  for (UIScene *s in UIApplication.sharedApplication.connectedScenes)
    if ([s isKindOfClass:UIWindowScene.class] &&
        s.activationState == UISceneActivationStateForegroundActive)
      scene = (UIWindowScene *)s;
  if (!scene) return;
  TKButtonWindow = [[TKPassthroughWindow alloc] initWithWindowScene:scene];
  TKButtonWindow.windowLevel = UIWindowLevelAlert - 1;
  TKButtonWindow.backgroundColor = UIColor.clearColor;
  UIViewController *vc = [UIViewController new];
  vc.view.backgroundColor = UIColor.clearColor;
  TKButtonWindow.rootViewController = vc;

  TKFloatingButton = [UIButton buttonWithType:UIButtonTypeCustom];
  TKFloatingButton.backgroundColor = TKSettings.shared.accentColor;
  TKFloatingButton.layer.cornerRadius = 17;
  TKFloatingButton.layer.cornerCurve = kCACornerCurveContinuous;
  TKFloatingButton.layer.shadowColor = UIColor.blackColor.CGColor;
  TKFloatingButton.layer.shadowOpacity = 0.45;
  TKFloatingButton.layer.shadowRadius = 14;
  TKFloatingButton.layer.shadowOffset = CGSizeMake(0, 6);
  [TKFloatingButton setImage:[UIImage systemImageNamed:@"music.note"] forState:UIControlStateNormal];
  TKFloatingButton.tintColor = [TKSettings colorFromHex:@"#0d1a10"];
  NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:@"tokify.buttonPosition"];
  CGRect bounds = scene.coordinateSpace.bounds;
  CGFloat x = saved ? [saved[@"x"] doubleValue] : bounds.size.width - 40;
  CGFloat y = saved ? [saved[@"y"] doubleValue] : bounds.size.height * 0.62;
  TKFloatingButton.frame = CGRectMake(0, 0, 54, 54);
  TKFloatingButton.center = CGPointMake(x, y);
  static TKButtonTarget *target;
  target = [TKButtonTarget new];
  [TKFloatingButton addTarget:target action:@selector(tap) forControlEvents:UIControlEventTouchUpInside];
  [TKFloatingButton addGestureRecognizer:
      [[UIPanGestureRecognizer alloc] initWithTarget:target action:@selector(pan:)]];
  UILongPressGestureRecognizer *hold =
      [[UILongPressGestureRecognizer alloc] initWithTarget:target action:@selector(longPress:)];
  hold.minimumPressDuration = 0.6;
  [TKFloatingButton addGestureRecognizer:hold];
  [vc.view addSubview:TKFloatingButton];
  TKButtonWindow.touchView = TKFloatingButton;
  TKButtonWindow.hidden = NO;
  TKRefreshButtonVisibility();
  TKScheduleAutoHide();
}

// Floating button visibility (beta 4): a non-button open gesture hides
// it, clean/screenshot mode hide it, auto-hide fades it to the edge
// (tap the faded edge button to bring it back).
static void TKRefreshButtonVisibility(void) {
  if (!TKButtonWindow) return;
  BOOL gestureOpener = ![[TKSettings.shared
      stringForKey:@"features.openGesture"]
      isEqualToString:@"Floating button"];
  TKButtonWindow.hidden = TKButtonHiddenForSession || gestureOpener ||
                          TKCleanModeOn || TKScreenshotModeOn;
  TKFloatingButton.alpha = TKButtonAutoHidden ? 0.18 : 1.0;
}
static void TKScheduleAutoHide(void) {
  [TKAutoHideTimer invalidate];
  TKAutoHideTimer = nil;
  NSInteger seconds = [[TKSettings.shared
      stringForKey:@"features.autoHideButton"] integerValue];
  if (seconds <= 0) {
    if (TKButtonAutoHidden) {
      TKButtonAutoHidden = NO;
      TKRefreshButtonVisibility();
    }
    return;
  }
  TKAutoHideTimer = [NSTimer scheduledTimerWithTimeInterval:seconds
                                                     repeats:NO
                                                       block:^(NSTimer *timer) {
    TKButtonAutoHidden = YES;
    TKRefreshButtonVisibility();
  }];
}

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
        addObserverForName:@"tokify.cleanMode"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKCleanModeOn = [note.object boolValue];
      TKRefreshButtonVisibility();
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"tokify.screenshotMode"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKScreenshotModeOn = [note.object boolValue];
      if (TKScreenshotModeOn && TKMenuWindow) {
        TKMenuWindow.hidden = YES;
        TKMenuWindow = nil;
        // Beta 11: this close path bypassed tkCloseMenu, leaving
        // TKMenuPresented stuck YES and every apply deferred forever
        // (screenshot hide itself never applied).
        TKFeaturesMenuClosed();
      }
      TKRefreshButtonVisibility();
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"tokify.openMenu"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKButtonAutoHidden = NO;
      TKRefreshButtonVisibility();
      TKScheduleAutoHide();
      TKPresentMenu();
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:@"tokify.settingsChanged"
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      TKButtonAutoHidden = NO;
      TKRefreshButtonVisibility();
      TKScheduleAutoHide();
      if (TKFloatingButton)
        TKFloatingButton.backgroundColor = TKSettings.shared.accentColor;
    }];
    [[NSNotificationCenter defaultCenter]
        addObserverForName:UIApplicationDidBecomeActiveNotification
                    object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(NSNotification *note) {
      static BOOL firstActive = YES;
      // Stage 1 (button + menu) only after the feed settles; update
      // launches wait longer. No hierarchy mutation before this.
      NSTimeInterval delay = firstActive
          ? (TKFeaturesUpdatePaused() ? 6.0 : 4.0) : 0.1;
      firstActive = NO;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
          (int64_t)(delay * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        @try {
          TKInstallFloatingButton();
          NSLog(@"[Tokify] stage 1: floating button installed");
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
          TKInstallFloatingButton();
          NSLog(@"[Tokify] stage 1: floating button installed (late load)");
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
