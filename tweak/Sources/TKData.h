#import <Foundation/Foundation.h>

// Section/row catalogue. Names, descriptions, defaults and picker options
// mirror docs/mockup.html exactly; keep them in sync when either changes.
// Row dict: key, title, desc, icon (SF Symbol name), type (t/p/a),
// default (NSNumber for t, NSString for p), options (picker choices).
@interface TKData : NSObject
+ (NSArray<NSDictionary *> *)sections;
@end
