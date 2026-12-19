#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

// One version, everywhere. Bump this, version.txt and CHANGELOG.md together,
// and add the new version's entry to +changelog — the What's New sheet then
// shows itself on first load of that version (standing rule, see AGENTS.md).
extern NSString *const TKVersion;

@interface TKSettings : NSObject
+ (instancetype)shared;

// Version-keyed What's New highlights: version -> [{icon,title,description}]
+ (NSDictionary<NSString *, NSArray<NSDictionary *> *> *)changelog;
+ (NSString *)versionLabel; // "1.0.0 beta 1"

- (BOOL)boolForKey:(NSString *)key;              // "section.row"
- (void)setBool:(BOOL)value forKey:(NSString *)key;
- (NSString *)stringForKey:(NSString *)key;
- (void)setString:(NSString *)value forKey:(NSString *)key;
// Beta 9: batch many writes (preset/import/theme) into ONE
// settingsChanged notification, so apply runs once, not per key.
- (void)beginBatch;
- (void)endBatch;
// Drop cached values after direct-defaults recovery writes (beta 16).
- (void)invalidateAllCaches;

@property (nonatomic, copy) NSString *accentHex;
@property (nonatomic, copy) NSString *accentName;
@property (nonatomic) double saturation; // percent, 0-200
- (UIColor *)accentColor;
+ (UIColor *)colorFromHex:(NSString *)hex;
+ (NSArray<NSArray<NSString *> *> *)accents; // [name, hex]
// Beta 19 bundled fonts (OFL, tweak/Fonts, licences in
// docs/font-licenses): register once, guarded; resolve a picker
// family name to a real font at a size/weight, nil = system design.
+ (void)registerBundledFonts;
+ (nullable UIFont *)bundledFontForFamily:(NSString *)family
                                     size:(CGFloat)size bold:(BOOL)bold;
+ (NSArray<NSString *> *)bundledFontFamilies;
// Beta 19 custom fonts: Dieu uploads .ttf/.otf via Files; copies live
// in Documents/TokifyFontsCustom, re-registered every launch, listed
// in the font picker next to bundled families. 10MB cap, corrupt
// files rejected. Delete removes the files (selected family resets).
+ (NSArray<NSString *> *)customFontFamilies;
+ (nullable NSString *)installCustomFontAtURL:(NSURL *)url;
// Beta 25: same install, but failure carries a human reason for the
// toast + Diagnostics instead of a silent nil.
+ (nullable NSString *)installCustomFontAtURL:(NSURL *)url
                                errorMessage:(NSString *_Nullable *_Nullable)errorMessage;
+ (nullable NSString *)lastCustomFontError;
+ (BOOL)deleteCustomFontFamily:(NSString *)family;

// Theme packs (beta 5): a pack sets menu colours + accent + saturation
// together. A custom accent overrides the pack accent until the pack is
// reapplied. Mint is exactly the original look.
- (UIColor *)themeColor:(NSString *)role; // bg/card/card2/text/muted/faint/ink
- (void)applyThemePack:(NSString *)name;
// Custom accent: validated #RRGGBB, recents capped at 8.
- (BOOL)applyCustomAccentHex:(NSString *)hex;
- (BOOL)applyCustomAccentHexPreview:(NSString *)hex; // validates only
- (NSArray<NSString *> *)accentRecents;

- (NSInteger)onCountForSection:(NSDictionary *)section;
- (NSInteger)totalOn;
- (NSInteger)changedCount;

// Presets: one-tap bundles of existing settings + accent. Applying one
// only sets the keys it names; export/reset already make it reversible.
// Returns YES when appearance keys changed (menu shows the restart banner).
- (BOOL)applyPreset:(NSString *)name; // cleanFeed/creator/minimal/maxFun
- (void)saveCustomPreset;
- (BOOL)hasCustomPreset;
- (BOOL)applyCustomPreset;

// Watch stats: local-only counters (tokify.stats.*). Nothing leaves the
// phone; they are not in export/share codes.
- (NSDictionary *)watchStats; // videos,totalSeconds,likes,longestSeconds
- (void)recordVideoSeen:(NSString *)videoID;
- (void)recordLike;
- (void)statsSessionStarted;
- (void)statsSessionEnded;
- (void)resetStats;
// Video IDs seen before today (hide-already-watched snapshot).
- (NSSet<NSString *> *)previouslySeenVideoIDs;

// Speed memory (beta 5): playback speed per creator, capped, local-only.
- (NSNumber *)speedForCreator:(NSString *)creator;
- (void)rememberSpeed:(float)speed forCreator:(NSString *)creator;
- (void)clearSpeedMemory;

// Bookmarks: saved video links + author/caption/note (tokify.bookmarks).
// Links only; included in export/import.
- (NSArray<NSDictionary *> *)bookmarks;
- (void)addBookmark:(NSDictionary *)bookmark;
- (void)removeBookmarkAtIndex:(NSUInteger)index;
- (void)clearBookmarks;

- (NSDictionary *)exportPayload;
- (BOOL)importPayload:(NSDictionary *)payload;
- (NSString *)shareCode;
- (BOOL)importShareCode:(NSString *)code;
- (void)resetAll;
@end

NS_ASSUME_NONNULL_END
