#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// The mod menu, built to docs/mockup.html: dark green-black, mint accent,
// scalloped badges, 2-column section cards, seal toggles, Done pill.
// sectionID nil = home grid; otherwise that section's subpage.
@interface TKMenuViewController : UIViewController
- (instancetype)initWithSectionID:(nullable NSString *)sectionID;
// What's New: shows the current version's sheet if that version has not been
// dismissed yet (tokify.whatsNew.seen). Safe to call on every launch.
+ (void)presentWhatsNewIfNeededFrom:(UIViewController *)presenter;
+ (void)presentWhatsNewFrom:(UIViewController *)presenter;
// Close the menu window and run deferred feature apply. Implemented in
// Tweak.x (owns the window); declared here so the contract is visible.
- (void)tkCloseMenu;
@end

NS_ASSUME_NONNULL_END
