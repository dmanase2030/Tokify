#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// Beta 2 feature layer: wires the TikTok-internal toggles beta 1 stored.
// Everything here is defensive runtime discovery — guarded swizzles and
// hierarchy scans that silently no-op when a class, label, or view is
// absent, so a TikTok update can disable a feature but never crash the app.
// Clean-built; TikTok class/selector names are factual references only.

// Install swizzles + observers once, from the tweak constructor.
void TKFeaturesInstall(void);
// Re-apply scan-based features (tab bar, hide interface, avatars, ...).
// Cheap when nothing scan-based is enabled; safe to call often.
void TKFeaturesApply(void);

NS_ASSUME_NONNULL_END
