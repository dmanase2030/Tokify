#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Beta 4 feature layer: wires every TikTok-internal toggle.
// Everything here is defensive runtime discovery — guarded swizzles and
// hierarchy scans that silently no-op when a class, label, or view is
// absent, so a TikTok update can disable a feature but never crash the app.
// Clean-built; TikTok class/selector names are factual references only.

// Install swizzles + observers once, from the tweak constructor.
void TKFeaturesInstall(void);
// Re-apply scan-based features (tab bar, hide interface, avatars, ...).
// Cheap when nothing scan-based is enabled; safe to call often.
void TKFeaturesApply(void);
// Crash-loop safe mode: YES when the previous launch died during the
// launch window. Hierarchy work, gestures, overlay, reminder and app
// lock are paused for that launch; Settings/drawer entries and the
// open gesture still reach the menu.
BOOL TKFeaturesSafeMode(void);
// One-time safe-mode toast (call at stage 1).
void TKFeaturesAnnounceSafeMode(void);
// Beta 7 staged launch: stage 1 menu entries+gestures, 2 tab bar, 3 hierarchy
// walks, 4 gestures/overlay/reminder. First launch of a new version
// pauses stages 2-4 until the menu is opened once or 30s stable.
NSInteger TKFeaturesStage(void);
// Beta 12 stage 1: no floating button. Settings/drawer detection runs
// from viewDidAppear; this installs the open gestures early so the
// menu is reachable in safe mode and during the update pause too.
void TKFeaturesMenuEntriesReady(void);
BOOL TKFeaturesUpdatePaused(void);
void TKFeaturesMenuOpened(void);
// Beta 9: menu closed — deferred hierarchy apply runs once, now.
void TKFeaturesMenuClosed(void);
void TKFeaturesAnnounceUpdatePause(void);
// Human-readable firing state for About > Diagnostics (beta 8): stage
// reached, safe mode, hooks installed/skipped, feed/player seen, tab
// controller and Shop tab state. Screenshot-able, no console needed.
NSString *TKFeaturesDiagnostics(void);
// Beta 14: save settings + clear crash markers before Restart exit.
void TKFeaturesPrepareRestart(void);
// Beta 16 recovery: YES when a group is quarantined/auto-disabled
// this launch; retry re-enables, lifts quarantine, re-applies.
BOOL TKFeaturesHasRecovery(void);
void TKFeaturesRetryRecovery(void);

NS_ASSUME_NONNULL_END
