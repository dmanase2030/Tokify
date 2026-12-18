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

@property (nonatomic, copy) NSString *accentHex;
@property (nonatomic, copy) NSString *accentName;
@property (nonatomic) double saturation; // percent, 0-200
- (UIColor *)accentColor;
+ (UIColor *)colorFromHex:(NSString *)hex;
+ (NSArray<NSArray<NSString *> *> *)accents; // [name, hex]

- (NSInteger)onCountForSection:(NSDictionary *)section;
- (NSInteger)totalOn;
- (NSInteger)changedCount;

- (NSDictionary *)exportPayload;
- (BOOL)importPayload:(NSDictionary *)payload;
- (NSString *)shareCode;
- (BOOL)importShareCode:(NSString *)code;
- (void)resetAll;
@end

NS_ASSUME_NONNULL_END
