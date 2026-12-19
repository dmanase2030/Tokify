#import "TKMenu.h"
#import <math.h>
#import "TKData.h"
#import "TKSettings.h"
#import "TKFeatures.h"
#import <QuartzCore/QuartzCore.h>
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <CoreImage/CoreImage.h>
#import <stdlib.h>

// Colours from the active theme pack (Mint = the original mockup palette).
static UIColor *TKBG(void)      { return [TKSettings.shared themeColor:@"bg"]; }
static UIColor *TKCard(void)    { return [TKSettings.shared themeColor:@"card"]; }
static UIColor *TKCard2(void)   { return [TKSettings.shared themeColor:@"card2"]; }
static UIColor *TKLine(void)    { return [UIColor colorWithWhite:1 alpha:0.07]; }
static UIColor *TKText(void)    { return [TKSettings.shared themeColor:@"text"]; }
static UIColor *TKMuted(void)   { return [TKSettings.shared themeColor:@"muted"]; }
static UIColor *TKFaint(void)   { return [TKSettings.shared themeColor:@"faint"]; }
static UIColor *TKInk(void)     { return [TKSettings.shared themeColor:@"ink"]; }
static UIColor *TKAccent(void)  { return TKSettings.shared.accentColor; }

static UIFont *TKFont(CGFloat size, UIFontWeight weight) {
  NSString *family = [TKSettings.shared stringForKey:@"font.family"];
  NSString *sizeName = [TKSettings.shared stringForKey:@"font.textSize"];
  CGFloat scale = [sizeName isEqualToString:@"Small"] ? 0.92
                : [sizeName isEqualToString:@"Large"] ? 1.1
                : [sizeName isEqualToString:@"Extra large"] ? 1.22 : 1;
  size *= scale;
  UIFont *bundled = [TKSettings bundledFontForFamily:family
                                                 size:size
                                                 bold:weight >= UIFontWeightSemibold];
  if (bundled)
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:bundled maximumPointSize:size * 1.55];
  if ([family isEqualToString:@"Rounded"]) {
    UIFontDescriptor *d = [[UIFont systemFontOfSize:size weight:weight].fontDescriptor
        fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
    if (d) return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[UIFont fontWithDescriptor:d size:size]
        maximumPointSize:size * 1.55];
  }
  if ([family isEqualToString:@"Mono"])
    return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[UIFont monospacedSystemFontOfSize:size weight:weight]
        maximumPointSize:size * 1.55];
  if ([family isEqualToString:@"Serif"]) {
    UIFontDescriptor *d = [[UIFont systemFontOfSize:size weight:weight].fontDescriptor
        fontDescriptorWithDesign:UIFontDescriptorSystemDesignSerif];
    if (d) return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
        scaledFontForFont:[UIFont fontWithDescriptor:d size:size]
        maximumPointSize:size * 1.55];
  }
  UIFont *font = [UIFont systemFontOfSize:size weight:weight];
  // Follow Dynamic Type, capped so rows/cards keep their shape.
  return [[UIFontMetrics metricsForTextStyle:UIFontTextStyleBody]
      scaledFontForFont:font maximumPointSize:size * 1.55];
}

static UIImage *TKSymbol(NSString *name, CGFloat size) {
  UIImageSymbolConfiguration *cfg =
      [UIImageSymbolConfiguration configurationWithPointSize:size weight:UIImageSymbolWeightSemibold];
  return [UIImage systemImageNamed:name withConfiguration:cfg]
      ?: [UIImage systemImageNamed:@"sparkles" withConfiguration:cfg];
}

// Fixed-size symbol image: stack views must never stretch accessories.
// (Beta 7 Presets chevrons stretched across the row: Fill distribution
// picked the low-hugging UIImageView to absorb the extra width.)
static UIImageView *TKFixedSymbol(NSString *name, CGFloat pointSize,
                                  CGFloat width, CGFloat height) {
  UIImageView *iv = [[UIImageView alloc] initWithImage:TKSymbol(name, pointSize)];
  iv.contentMode = UIViewContentModeScaleAspectFit;
  [iv setContentHuggingPriority:UILayoutPriorityRequired
                        forAxis:UILayoutConstraintAxisHorizontal];
  [iv setContentHuggingPriority:UILayoutPriorityRequired
                        forAxis:UILayoutConstraintAxisVertical];
  [iv setContentCompressionResistancePriority:UILayoutPriorityRequired
                                      forAxis:UILayoutConstraintAxisHorizontal];
  [iv setContentCompressionResistancePriority:UILayoutPriorityRequired
                                      forAxis:UILayoutConstraintAxisVertical];
  [iv.widthAnchor constraintEqualToConstant:width].active = YES;
  [iv.heightAnchor constraintEqualToConstant:height].active = YES;
  return iv;
}
static UIImageView *TKChevron(void) {
  UIImageView *chev = TKFixedSymbol(@"chevron.right", 13, 12, 16);
  chev.tintColor = TKFaint();
  return chev;
}
// Readable text on an accent/danger fill in every theme pack and for any
// custom accent: dark ink on light fills, white on dark fills.
static UIColor *TKOnFill(UIColor *fill) {
  CGFloat r = 0, g = 0, b = 0, a = 0;
  [fill getRed:&r green:&g blue:&b alpha:&a];
  CGFloat luminance = 0.2126 * r + 0.7152 * g + 0.0722 * b;
  return luminance > 0.45 ? TKInk() : UIColor.whiteColor;
}
// Pill button whose fill and text always contrast (beta 7 Done pill
// rendered dark text with no visible fill). Configuration-based so
// TikTok appearance proxies cannot strip the background.
static void TKStylePill(UIButton *button, UIColor *fill) {
  UIButtonConfiguration *cfg =
      [UIButtonConfiguration filledButtonConfiguration];
  cfg.baseBackgroundColor = fill;
  cfg.baseForegroundColor = TKOnFill(fill);
  cfg.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
  cfg.title = [button titleForState:UIControlStateNormal];
  __weak UIButton *weakButton = button;
  cfg.titleTextAttributesTransformer =
      ^NSDictionary<NSAttributedStringKey, id> *(
          NSDictionary<NSAttributedStringKey, id> *attrs) {
    NSMutableDictionary *next = [attrs mutableCopy];
    if (weakButton.titleLabel.font)
      next[NSFontAttributeName] = weakButton.titleLabel.font;
    next[NSForegroundColorAttributeName] = TKOnFill(fill);
    return next;
  };
  button.configuration = cfg;
  button.backgroundColor = fill;
  [button setTitleColor:TKOnFill(fill) forState:UIControlStateNormal];
  button.tintColor = TKOnFill(fill);
  button.layer.cornerRadius = 24;
  button.layer.cornerCurve = kCACornerCurveContinuous;
  button.clipsToBounds = YES;
}

static UILabel *TKLabel(NSString *text, CGFloat size, UIFontWeight weight, UIColor *color) {
  UILabel *label = [UILabel new];
  label.text = text;
  label.font = TKFont(size, weight);
  label.textColor = color;
  label.numberOfLines = 0;
  return label;
}

// Hairline between grouped rows, inset past the badge column.
static UIView *TKSeparator(CGFloat leading) {
  UIView *wrap = [UIView new];
  UIView *line = [UIView new];
  line.backgroundColor = TKLine();
  line.translatesAutoresizingMaskIntoConstraints = NO;
  [wrap addSubview:line];
  [NSLayoutConstraint activateConstraints:@[
    [wrap.heightAnchor constraintEqualToConstant:1],
    [line.topAnchor constraintEqualToAnchor:wrap.topAnchor],
    [line.bottomAnchor constraintEqualToAnchor:wrap.bottomAnchor],
    [line.leadingAnchor constraintEqualToAnchor:wrap.leadingAnchor constant:leading],
    [line.trailingAnchor constraintEqualToAnchor:wrap.trailingAnchor constant:-12],
  ]];
  return wrap;
}
// Rows with hairlines between them (never above the first).
static NSArray<UIView *> *TKSeparatedRows(NSArray<UIView *> *rows, CGFloat leading) {
  NSMutableArray *out = [NSMutableArray array];
  for (UIView *row in rows) {
    if (out.count) [out addObject:TKSeparator(leading)];
    [out addObject:row];
  }
  return out;
}

// 9-lobe scallop, same construction as the mockup's seal shape.
static UIBezierPath *TKScallopPath(CGRect rect) {
  CGFloat cx = CGRectGetMidX(rect), cy = CGRectGetMidY(rect);
  CGFloat r = MIN(rect.size.width, rect.size.height) / 2 - 1;
  CGFloat depth = r * 0.12;
  NSInteger lobes = 9;
  UIBezierPath *path = [UIBezierPath bezierPath];
  for (NSInteger i = 0; i < lobes; i++) {
    CGFloat a = (i / (CGFloat)lobes) * M_PI * 2 - M_PI_2;
    CGFloat a2 = ((i + 1) / (CGFloat)lobes) * M_PI * 2 - M_PI_2;
    CGFloat am = (a + a2) / 2;
    CGPoint start = CGPointMake(cx + cos(a) * (r - depth), cy + sin(a) * (r - depth));
    CGPoint ctrl = CGPointMake(cx + cos(am) * (r + depth * 1.15), cy + sin(am) * (r + depth * 1.15));
    CGPoint end = CGPointMake(cx + cos(a2) * (r - depth), cy + sin(a2) * (r - depth));
    if (i == 0) [path moveToPoint:start];
    [path addQuadCurveToPoint:end controlPoint:ctrl];
  }
  [path closePath];
  return path;
}

// Accent scalloped badge with an SF Symbol in ink, like the mockup.
@interface TKBadgeView : UIView
@property (nonatomic, strong) CAShapeLayer *shape;
@property (nonatomic, strong) UIImageView *iconView;
- (instancetype)initWithSymbol:(NSString *)symbol size:(CGFloat)size;
@end
@implementation TKBadgeView
- (instancetype)initWithSymbol:(NSString *)symbol size:(CGFloat)size {
  self = [super initWithFrame:CGRectMake(0, 0, size, size)];
  if (self) {
    self.userInteractionEnabled = NO;
    // Beta 25 mockup: clean line icon on a soft accent tile, not a
    // solid scallop blob.
    self.backgroundColor = [TKAccent() colorWithAlphaComponent:0.14];
    self.layer.cornerRadius = size * 0.32;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1;
    self.layer.borderColor = [TKAccent() colorWithAlphaComponent:0.35].CGColor;
    _shape = [CAShapeLayer layer];
    _shape.fillColor = UIColor.clearColor.CGColor;
    [self.layer addSublayer:_shape];
    _iconView = [[UIImageView alloc] initWithImage:TKSymbol(symbol, size * 0.5)];
    _iconView.tintColor = TKAccent();
    _iconView.contentMode = UIViewContentModeScaleAspectFit;
    [self addSubview:_iconView];
    [self.widthAnchor constraintEqualToConstant:size].active = YES;
    [self.heightAnchor constraintEqualToConstant:size].active = YES;
  }
  return self;
}
- (void)layoutSubviews {
  [super layoutSubviews];
  self.shape.frame = self.bounds;
  CGFloat inset = self.bounds.size.width * 0.24;
  self.iconView.frame = CGRectInset(self.bounds, inset, inset);
}
- (void)refreshAccent {
  self.backgroundColor = [TKAccent() colorWithAlphaComponent:0.14];
  self.layer.borderColor = [TKAccent() colorWithAlphaComponent:0.35].CGColor;
  self.iconView.tintColor = TKAccent();
}
@end

// Toggle: iOS-style switch (beta 25 mockup), spring knob.
@interface TKSealView : UIView
@property (nonatomic, strong) UIView *track;
@property (nonatomic, strong) UIView *knob;
@property (nonatomic) BOOL on;
@end
@implementation TKSealView
- (instancetype)init {
  self = [super initWithFrame:CGRectMake(0, 0, 51, 31)];
  if (self) {
    self.userInteractionEnabled = NO;
    _track = [UIView new];
    _track.layer.cornerRadius = 15.5;
    _track.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_track];
    _knob = [UIView new];
    _knob.backgroundColor = UIColor.whiteColor;
    _knob.layer.cornerRadius = 13.5;
    _knob.layer.shadowColor = UIColor.blackColor.CGColor;
    _knob.layer.shadowOpacity = 0.25;
    _knob.layer.shadowRadius = 3;
    _knob.layer.shadowOffset = CGSizeMake(0, 1);
    [self addSubview:_knob];
    [self.widthAnchor constraintEqualToConstant:51].active = YES;
    [self.heightAnchor constraintEqualToConstant:31].active = YES;
    [self applyStateAnimated:NO];
  }
  return self;
}
- (void)setOn:(BOOL)on {
  BOOL changed = _on != on;
  _on = on;
  [self applyStateAnimated:changed && self.window != nil &&
      !UIAccessibilityIsReduceMotionEnabled() &&
      ![TKSettings.shared boolForKey:@"animations.reduceMotion"]];
}
- (void)applyStateAnimated:(BOOL)animated {
  self.track.backgroundColor = self.on ? TKAccent()
      : [UIColor colorWithWhite:1 alpha:0.16];
  CGFloat x = self.on ? 22 : 2;
  void (^move)(void) = ^{ self.knob.frame = CGRectMake(x, 2, 27, 27); };
  if (animated)
    [UIView animateWithDuration:0.38 delay:0
        usingSpringWithDamping:0.62 initialSpringVelocity:0.6
        options:UIViewAnimationOptionAllowUserInteraction
        animations:move completion:nil];
  else move();
}
- (void)layoutSubviews {
  [super layoutSubviews];
  self.track.frame = self.bounds;
  if (!self.knob.layer.animationKeys.count)
    self.knob.frame = CGRectMake(self.on ? 22 : 2, 2, 27, 27);
}
@end

// Logo tile: accent rounded square with a note glyph, standing in for the
// mockup's drawn logo (no image assets ship in the tweak).
static UIView *TKLogoTile(CGFloat size) {
  UIView *tile = [UIView new];
  tile.backgroundColor = TKAccent();
  tile.layer.cornerRadius = size * 0.3;
  tile.layer.cornerCurve = kCACornerCurveContinuous;
  UIImageView *note = TKFixedSymbol(@"music.note", size * 0.52,
                                     size * 0.6, size * 0.6);
  note.tintColor = TKOnFill(TKAccent());
  note.translatesAutoresizingMaskIntoConstraints = NO;
  [tile addSubview:note];
  [NSLayoutConstraint activateConstraints:@[
    [tile.widthAnchor constraintEqualToConstant:size],
    [tile.heightAnchor constraintEqualToConstant:size],
    [note.centerXAnchor constraintEqualToAnchor:tile.centerXAnchor],
    [note.centerYAnchor constraintEqualToAnchor:tile.centerYAnchor],
  ]];
  return tile;
}

// Live feed preview, mirroring the mockup: accent sun/hills scene, caption,
// right rail with a tappable like, progress bar, capsule or flat tab bar.
@interface TKPreviewView : UIView
@property (nonatomic) BOOL liked;
- (void)applySaturation:(double)percent;
@end
@implementation TKPreviewView {
  CALayer *_sky;
  CAShapeLayer *_sun, *_hillsBack, *_hillsFront;
  UIView *_caption, *_rail, *_tabBar, *_progress;
  UIButton *_likeButton;
  UILabel *_likeCount, *_userLabel;
}
- (instancetype)init {
  self = [super init];
  if (self) {
    self.layer.cornerRadius = 28;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    self.layer.borderWidth = 1;
    self.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.11].CGColor;
    self.clipsToBounds = YES;
    self.backgroundColor = [TKSettings colorFromHex:@"#0d1713"];
    _sky = [CALayer layer];
    [self.layer addSublayer:_sky];
    _sun = [CAShapeLayer layer];
    [self.layer addSublayer:_sun];
    _hillsBack = [CAShapeLayer layer];
    _hillsBack.fillColor = [TKSettings colorFromHex:@"#1a4032"].CGColor;
    [self.layer addSublayer:_hillsBack];
    _hillsFront = [CAShapeLayer layer];
    _hillsFront.fillColor = [TKSettings colorFromHex:@"#0a1a13"].CGColor;
    [self.layer addSublayer:_hillsFront];
    [self buildChrome];
    [self applySaturation:TKSettings.shared.saturation];
    [self.heightAnchor constraintEqualToConstant:400].active = YES;
  }
  return self;
}
- (UILabel *)railLabel:(NSString *)text {
  UILabel *l = TKLabel(text, 11, UIFontWeightBold, UIColor.whiteColor);
  l.textAlignment = NSTextAlignmentCenter;
  return l;
}
- (UIView *)railItem:(NSString *)symbol count:(NSString *)count {
  UIStackView *stack = [[UIStackView alloc] initWithArrangedSubviews:@[
    TKFixedSymbol(symbol, 28, 34, 34), [self railLabel:count]]];
  stack.axis = UILayoutConstraintAxisVertical;
  stack.alignment = UIStackViewAlignmentCenter;
  stack.spacing = 3;
  ((UIImageView *)stack.arrangedSubviews[0]).tintColor = UIColor.whiteColor;
  return stack;
}
- (void)buildChrome {
  TKSettings *s = TKSettings.shared;
  // Tabs capsule / plain
  UIView *tabs = [UIView new];
  tabs.translatesAutoresizingMaskIntoConstraints = NO;
  UILabel *following = TKLabel(@"Following", 13, UIFontWeightBold, [UIColor colorWithWhite:1 alpha:0.72]);
  UILabel *forYou = TKLabel(@"For You", 13, UIFontWeightBold, UIColor.whiteColor);
  UIStackView *tabStack = [[UIStackView alloc] initWithArrangedSubviews:@[following, forYou]];
  tabStack.spacing = 16;
  tabStack.translatesAutoresizingMaskIntoConstraints = NO;
  [tabs addSubview:tabStack];
  if ([s boolForKey:@"appearance.capsuleTabs"]) {
    tabs.backgroundColor = [UIColor colorWithRed:0.03 green:0.05 blue:0.04 alpha:0.55];
    tabs.layer.cornerRadius = 999;
    tabs.layer.borderWidth = 1;
    tabs.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
    forYou.textColor = TKOnFill(TKAccent());
    forYou.backgroundColor = TKAccent();
    forYou.layer.cornerRadius = 999;
    forYou.clipsToBounds = YES;
  }
  tabs.hidden = [s boolForKey:@"hide.hideTabs"];
  [self addSubview:tabs];

  // Right rail
  _likeButton = [UIButton buttonWithType:UIButtonTypeCustom];
  [_likeButton setImage:TKSymbol(@"heart", 33) forState:UIControlStateNormal];
  _likeButton.tintColor = UIColor.whiteColor;
  [_likeButton addTarget:self action:@selector(toggleLike) forControlEvents:UIControlEventTouchUpInside];
  _likeCount = [self railLabel:[self likeCountText]];
  UIStackView *likeStack = [[UIStackView alloc] initWithArrangedSubviews:@[_likeButton, _likeCount]];
  likeStack.axis = UILayoutConstraintAxisVertical;
  likeStack.alignment = UIStackViewAlignmentCenter;
  likeStack.spacing = 3;
  UIView *avatar = [UIView new];
  avatar.backgroundColor = [TKSettings colorFromHex:@"#1d3a2c"];
  avatar.layer.borderWidth = 2;
  avatar.layer.borderColor = [s boolForKey:@"avatar.outline"] ? TKAccent().CGColor : UIColor.clearColor.CGColor;
  NSString *shape = [s stringForKey:@"avatar.shape"];
  avatar.layer.cornerRadius = [shape isEqualToString:@"Circle"] ? 23
                             : [shape isEqualToString:@"Squircle"] ? 16
                             : [shape isEqualToString:@"Hexagon"] ? 8 : 10;
  [avatar.widthAnchor constraintEqualToConstant:46].active = YES;
  [avatar.heightAnchor constraintEqualToConstant:46].active = YES;
  UIImageView *person = TKFixedSymbol(@"person.fill", 24, 30, 30);
  person.tintColor = TKAccent();
  person.translatesAutoresizingMaskIntoConstraints = NO;
  [avatar addSubview:person];
  [NSLayoutConstraint activateConstraints:@[
    [person.centerXAnchor constraintEqualToAnchor:avatar.centerXAnchor],
    [person.centerYAnchor constraintEqualToAnchor:avatar.centerYAnchor],
  ]];
  _rail = [[UIStackView alloc] initWithArrangedSubviews:@[
    avatar, likeStack, [self railItem:@"bubble.left" count:@"842"],
    [self railItem:@"arrowshape.turn.up.right" count:@"1,204"]]];
  ((UIStackView *)_rail).axis = UILayoutConstraintAxisVertical;
  ((UIStackView *)_rail).alignment = UIStackViewAlignmentCenter;
  ((UIStackView *)_rail).spacing = 14;
  _rail.translatesAutoresizingMaskIntoConstraints = NO;
  _rail.alpha = [[s stringForKey:@"appearance.buttonOpacity"] doubleValue] / 100.0 ?: 1;
  _rail.hidden = [s boolForKey:@"hide.hideRail"];
  [self addSubview:_rail];

  // Caption
  _userLabel = TKLabel(@"@dieu", 16, UIFontWeightHeavy, [self nameColor]);
  NSMutableArray *captionViews = [NSMutableArray arrayWithObject:_userLabel];
  if ([s boolForKey:@"myname.nameBadge"]) {
    UILabel *badge = TKLabel(@" TOKIFY ", 9.5, UIFontWeightHeavy, TKOnFill(TKAccent()));
    badge.backgroundColor = TKAccent();
    badge.layer.cornerRadius = 999;
    badge.clipsToBounds = YES;
    [captionViews addObject:badge];
  }
  if ([s boolForKey:@"features.showDate"])
    [captionViews addObject:TKLabel(@"3d ago", 12, UIFontWeightSemibold, [UIColor colorWithWhite:1 alpha:0.7])];
  UIStackView *userRow = [[UIStackView alloc] initWithArrangedSubviews:captionViews];
  userRow.spacing = 7;
  userRow.alignment = UIStackViewAlignmentCenter;
  NSDictionary *capSizes = @{@"Small": @12.5, @"Default": @14, @"Large": @16, @"Extra large": @18};
  UILabel *cap = TKLabel([NSString stringWithFormat:@"%@ is here. every setting, redone #tokify #fyp",
                         TKSettings.versionLabel],
                         [capSizes[[s stringForKey:@"appearance.captionSize"]] doubleValue] ?: 14,
                         [s boolForKey:@"font.boldCaptions"] ? UIFontWeightBold : UIFontWeightRegular,
                         UIColor.whiteColor);
  UILabel *song = TKLabel(@"No One Noticed · The Marías", 12.5, UIFontWeightRegular,
                          [UIColor colorWithWhite:1 alpha:0.88]);
  _caption = [[UIStackView alloc] initWithArrangedSubviews:@[userRow, cap, song]];
  ((UIStackView *)_caption).axis = UILayoutConstraintAxisVertical;
  ((UIStackView *)_caption).alignment = UIStackViewAlignmentLeading;
  ((UIStackView *)_caption).spacing = 6;
  _caption.translatesAutoresizingMaskIntoConstraints = NO;
  _caption.hidden = [s boolForKey:@"hide.hideCaption"];
  [self addSubview:_caption];

  // Progress
  _progress = [UIView new];
  _progress.backgroundColor = [UIColor colorWithWhite:1 alpha:0.22];
  _progress.translatesAutoresizingMaskIntoConstraints = NO;
  UIView *fill = [UIView new];
  fill.backgroundColor = TKAccent();
  fill.translatesAutoresizingMaskIntoConstraints = NO;
  [_progress addSubview:fill];
  _progress.hidden = ![s boolForKey:@"features.progressBar"];
  [self addSubview:_progress];

  // Tab bar
  BOOL floating = [s boolForKey:@"appearance.newTabBar"];
  _tabBar = [UIView new];
  _tabBar.translatesAutoresizingMaskIntoConstraints = NO;
  _tabBar.backgroundColor = floating ? [UIColor colorWithRed:0.04 green:0.06 blue:0.04 alpha:0.85]
                                     : UIColor.blackColor;
  _tabBar.layer.cornerRadius = floating ? 28 : 0;
  _tabBar.layer.borderWidth = 1;
  _tabBar.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.14].CGColor;
  NSArray *items = @[@[@"house", @"Home"], @[@"safari", @"Discover"], @[@"plus", @"+"],
                     @[@"tray", @"Inbox"], @[@"person", @"Profile"]];
  NSMutableArray *views = [NSMutableArray array];
  for (NSArray *item in items) {
    UIImageView *iv = TKFixedSymbol(item[0], 21, 26, 26);
    BOOL isHome = [item[1] isEqualToString:@"Home"];
    BOOL isPlus = [item[1] isEqualToString:@"+"];
    iv.tintColor = isPlus ? TKInk() : isHome ? TKAccent() : [UIColor colorWithWhite:1 alpha:0.75];
    if (isPlus) {
      iv.backgroundColor = UIColor.whiteColor;
      iv.layer.cornerRadius = 10;
      iv.contentMode = UIViewContentModeScaleAspectFit;
      [iv.widthAnchor constraintEqualToConstant:46].active = YES;
      [iv.heightAnchor constraintEqualToConstant:32].active = YES;
    }
    UILabel *l = TKLabel(isPlus ? @"" : item[1], 9.5, UIFontWeightSemibold,
                         isHome ? TKAccent() : [UIColor colorWithWhite:1 alpha:0.75]);
    UIStackView *st = [[UIStackView alloc] initWithArrangedSubviews:@[iv, l]];
    st.axis = UILayoutConstraintAxisVertical;
    st.alignment = UIStackViewAlignmentCenter;
    st.spacing = 2;
    [views addObject:st];
  }
  UIStackView *barStack = [[UIStackView alloc] initWithArrangedSubviews:views];
  barStack.distribution = UIStackViewDistributionEqualSpacing;
  barStack.translatesAutoresizingMaskIntoConstraints = NO;
  [_tabBar addSubview:barStack];
  [self addSubview:_tabBar];

  [NSLayoutConstraint activateConstraints:@[
    [tabStack.topAnchor constraintEqualToAnchor:tabs.topAnchor constant:6],
    [tabStack.bottomAnchor constraintEqualToAnchor:tabs.bottomAnchor constant:-6],
    [tabStack.leadingAnchor constraintEqualToAnchor:tabs.leadingAnchor constant:14],
    [tabStack.trailingAnchor constraintEqualToAnchor:tabs.trailingAnchor constant:-14],
    [tabs.topAnchor constraintEqualToAnchor:self.topAnchor constant:14],
    [tabs.centerXAnchor constraintEqualToAnchor:self.centerXAnchor],
    [_rail.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-10],
    [_rail.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-96],
    [_caption.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:15],
    [_caption.trailingAnchor constraintLessThanOrEqualToAnchor:_rail.leadingAnchor constant:-12],
    [_caption.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-96],
    [_progress.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
    [_progress.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
    [_progress.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-84],
    [_progress.heightAnchor constraintEqualToConstant:3],
    [fill.leadingAnchor constraintEqualToAnchor:_progress.leadingAnchor],
    [fill.topAnchor constraintEqualToAnchor:_progress.topAnchor],
    [fill.bottomAnchor constraintEqualToAnchor:_progress.bottomAnchor],
    [fill.widthAnchor constraintEqualToAnchor:_progress.widthAnchor multiplier:0.38],
    [_tabBar.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:floating ? 14 : 0],
    [_tabBar.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:floating ? -14 : 0],
    [_tabBar.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:floating ? -13 : 0],
    [_tabBar.heightAnchor constraintEqualToConstant:floating ? 56 : 72],
    [barStack.leadingAnchor constraintEqualToAnchor:_tabBar.leadingAnchor constant:18],
    [barStack.trailingAnchor constraintEqualToAnchor:_tabBar.trailingAnchor constant:-18],
    [barStack.centerYAnchor constraintEqualToAnchor:_tabBar.centerYAnchor],
  ]];
}
- (void)applySaturation:(double)percent {
  CIFilter *filter = [CIFilter filterWithName:@"CIColorControls"];
  [filter setValue:@(percent / 100.0) forKey:kCIInputSaturationKey];
  self.layer.filters = filter ? @[filter] : nil;
  self.layer.shouldRasterize = YES;
  self.layer.rasterizationScale = UIScreen.mainScreen.scale;
}
- (UIColor *)nameColor {
  NSString *name = [TKSettings.shared stringForKey:@"myname.nameColour"];
  NSDictionary *map = @{@"Accent": TKAccent(), @"White": UIColor.whiteColor,
                        @"Pink": [TKSettings colorFromHex:@"#ff5c8a"],
                        @"Cyan": [TKSettings colorFromHex:@"#25f4ee"],
                        @"Gold": [TKSettings colorFromHex:@"#ffc24b"]};
  return map[name] ?: UIColor.whiteColor;
}
- (NSString *)likeCountText {
  if ([TKSettings.shared boolForKey:@"features.exactCounts"])
    return self.liked ? @"12,409" : @"12,408";
  return self.liked ? @"12.5K" : @"12.4K";
}
- (void)toggleLike {
  self.liked = !self.liked;
  _likeButton.tintColor = self.liked ? TKAccent() : UIColor.whiteColor;
  [_likeButton setImage:TKSymbol(self.liked ? @"heart.fill" : @"heart", 33)
               forState:UIControlStateNormal];
  _likeCount.text = [self likeCountText];
  if ([TKSettings.shared boolForKey:@"animations.haptics"])
    [[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
  if (self.liked && ![TKSettings.shared boolForKey:@"animations.reduceMotion"]) {
    for (NSInteger i = 0; i < 9; i++) {
      CGFloat heartSize = 16 + arc4random_uniform(10);
      UIImageView *heart = [[UIImageView alloc] initWithImage:TKSymbol(@"heart.fill", heartSize)];
      heart.frame = CGRectMake(0, 0, heartSize + 4, heartSize + 4);
      heart.contentMode = UIViewContentModeScaleAspectFit;
      heart.tintColor = TKAccent();
      heart.center = [_likeButton convertPoint:CGPointMake(CGRectGetMidX(_likeButton.bounds), 8) toView:self];
      [self addSubview:heart];
      CGFloat dx = (arc4random_uniform(130) - 90);
      CGFloat dy = -(60 + arc4random_uniform(120));
      [UIView animateWithDuration:0.85 delay:i * 0.028 options:UIViewAnimationOptionCurveEaseOut animations:^{
        heart.transform = CGAffineTransformMakeTranslation(dx, dy);
        heart.alpha = 0;
      } completion:^(BOOL done) { [heart removeFromSuperview]; }];
    }
  }
}
- (void)layoutSubviews {
  [super layoutSubviews];
  _sky.frame = self.bounds;
  BOOL accentBg = [TKSettings.shared boolForKey:@"appearance.bgAccent"];
  _sky.backgroundColor = (accentBg
      ? [TKAccent() colorWithAlphaComponent:0.38]
      : [TKSettings colorFromHex:@"#143327"]).CGColor;
  CGFloat w = self.bounds.size.width, h = self.bounds.size.height;
  _sun.frame = self.bounds;
  _sun.path = [UIBezierPath bezierPathWithOvalInRect:CGRectMake(w * 0.52, 58, 74, 74)].CGPath;
  _sun.fillColor = TKAccent().CGColor;
  UIBezierPath *back = [UIBezierPath bezierPath];
  [back moveToPoint:CGPointMake(0, h * 0.62)];
  [back addQuadCurveToPoint:CGPointMake(w * 0.45, h * 0.6) controlPoint:CGPointMake(w * 0.2, h * 0.5)];
  [back addQuadCurveToPoint:CGPointMake(w, h * 0.6) controlPoint:CGPointMake(w * 0.75, h * 0.52)];
  [back addLineToPoint:CGPointMake(w, h)];
  [back addLineToPoint:CGPointMake(0, h)];
  [back closePath];
  _hillsBack.frame = self.bounds;
  _hillsBack.path = back.CGPath;
  UIBezierPath *front = [UIBezierPath bezierPath];
  [front moveToPoint:CGPointMake(0, h * 0.84)];
  [front addQuadCurveToPoint:CGPointMake(w * 0.55, h * 0.82) controlPoint:CGPointMake(w * 0.25, h * 0.74)];
  [front addQuadCurveToPoint:CGPointMake(w, h * 0.8) controlPoint:CGPointMake(w * 0.8, h * 0.76)];
  [front addLineToPoint:CGPointMake(w, h)];
  [front addLineToPoint:CGPointMake(0, h)];
  [front closePath];
  _hillsFront.frame = self.bounds;
  _hillsFront.path = front.CGPath;
}
@end

// Bottom sheet base: grabber, title, subtitle, grouped rows, big buttons.
@interface TKSheetViewController : UIViewController
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *stack;
- (void)addTitle:(NSString *)title subtitle:(NSString *)subtitle;
- (void)addGroup:(NSArray<UIView *> *)rows;
- (UIButton *)bigButton:(NSString *)title style:(NSInteger)style; // 0 accent 1 plain 2 danger
@end
@implementation TKSheetViewController
- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = TKCard();
  self.modalPresentationStyle = UIModalPresentationPageSheet;
  if (@available(iOS 15.0, *)) {
    self.sheetPresentationController.detents = @[UISheetPresentationControllerDetent.mediumDetent,
                                                  UISheetPresentationControllerDetent.largeDetent];
    self.sheetPresentationController.prefersGrabberVisible = YES;
    self.sheetPresentationController.preferredCornerRadius = 32;
  }
  _scrollView = [UIScrollView new];
  _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:_scrollView];
  _stack = [UIStackView new];
  _stack.axis = UILayoutConstraintAxisVertical;
  _stack.spacing = 12;
  _stack.translatesAutoresizingMaskIntoConstraints = NO;
  [_scrollView addSubview:_stack];
  [NSLayoutConstraint activateConstraints:@[
    [_scrollView.topAnchor constraintEqualToAnchor:self.view.topAnchor],
    [_scrollView.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [_stack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:22],
    [_stack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-28],
    [_stack.leadingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.leadingAnchor constant:18],
    [_stack.trailingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.trailingAnchor constant:-18],
  ]];
}
- (void)addTitle:(NSString *)title subtitle:(NSString *)subtitle {
  [self.stack addArrangedSubview:TKLabel(title, 21, UIFontWeightHeavy, TKText())];
  if (subtitle.length)
    [self.stack addArrangedSubview:TKLabel(subtitle, 13, UIFontWeightRegular, TKMuted())];
}
- (void)addGroup:(NSArray<UIView *> *)rows {
  UIView *group = [UIView new];
  group.backgroundColor = [UIColor colorWithWhite:1 alpha:0.035];
  group.layer.cornerRadius = 28;
  group.layer.cornerCurve = kCACornerCurveContinuous;
  group.layer.borderWidth = 1;
  group.layer.borderColor = TKLine().CGColor;
  UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:rows];
  inner.axis = UILayoutConstraintAxisVertical;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [group addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:group.topAnchor constant:7],
    [inner.bottomAnchor constraintEqualToAnchor:group.bottomAnchor constant:-7],
    [inner.leadingAnchor constraintEqualToAnchor:group.leadingAnchor constant:7],
    [inner.trailingAnchor constraintEqualToAnchor:group.trailingAnchor constant:-7],
  ]];
  [self.stack addArrangedSubview:group];
}
- (UIButton *)bigButton:(NSString *)title style:(NSInteger)style {
  UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
  [button setTitle:title forState:UIControlStateNormal];
  button.titleLabel.font = TKFont(16.5, UIFontWeightHeavy);
  if (style == 1) {
    button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.10];
    [button setTitleColor:TKText() forState:UIControlStateNormal];
    button.layer.cornerRadius = 27;
    button.layer.cornerCurve = kCACornerCurveContinuous;
    button.clipsToBounds = YES;
  } else {
    TKStylePill(button, style == 2 ? [TKSettings colorFromHex:@"#ff6a55"]
                                   : TKAccent());
  }
  [button.heightAnchor constraintEqualToConstant:48].active = YES;
  [self.stack addArrangedSubview:button];
  return button;
}
@end

// What's New sheet. Start (or swipe-dismiss) marks this version seen.
@interface TKWhatsNewViewController : TKSheetViewController
@end
@implementation TKWhatsNewViewController
- (void)viewDidLoad {
  [super viewDidLoad];
  UIView *logo = TKLogoTile(62);
  UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[
    logo,
    TKLabel(@"What's new in Tokify", 25, UIFontWeightHeavy, TKText()),
    TKLabel([NSString stringWithFormat:@"version %@", TKSettings.versionLabel],
            13.5, UIFontWeightRegular, TKMuted()),
  ]];
  head.axis = UILayoutConstraintAxisVertical;
  head.alignment = UIStackViewAlignmentCenter;
  head.spacing = 8;
  [self.stack addArrangedSubview:head];
  NSMutableArray *rows = [NSMutableArray array];
  for (NSDictionary *item in TKSettings.changelog[TKVersion] ?: @[]) {
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[
      TKLabel(item[@"title"], 15, UIFontWeightBold, TKText()),
      TKLabel(item[@"description"], 12.5, UIFontWeightRegular, TKMuted()),
    ]];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[
      [[TKBadgeView alloc] initWithSymbol:item[@"icon"] size:46], text]];
    row.spacing = 13;
    row.alignment = UIStackViewAlignmentTop;
    [rows addObject:row];
  }
  [self addGroup:rows];
  UIButton *start = [self bigButton:@"Start" style:0];
  [start addTarget:self action:@selector(startTapped) forControlEvents:UIControlEventTouchUpInside];
}
- (void)markSeen {
  [NSUserDefaults.standardUserDefaults setObject:TKVersion forKey:@"tokify.whatsNew.seen"];
}
- (void)startTapped {
  [self markSeen];
  [self dismissViewControllerAnimated:YES completion:nil];
}
- (void)viewDidDisappear:(BOOL)animated {
  [super viewDidDisappear:animated];
  if (self.isBeingDismissed) [self markSeen];
}
@end

@interface TKMenuViewController (TKClose)
- (void)tkCloseMenu;
@end

@interface TKMenuViewController () <UITextFieldDelegate, UIDocumentPickerDelegate>
@property (nonatomic, copy, nullable) NSString *sectionID;
@property (nonatomic, strong) UIScrollView *scrollView;
@property (nonatomic, strong) UIStackView *stack;
@property (nonatomic, strong) NSMutableArray<UIView *> *cards;
@property (nonatomic, copy) NSString *query;
@property (nonatomic, strong) UITextField *searchField;
@property (nonatomic, strong) UIButton *searchClear;
@property (nonatomic, strong) UIButton *gravityReset;
@property (nonatomic) BOOL pickingFont;
@property (nonatomic) BOOL restartPending;
@property (nonatomic, strong, readonly, nullable) NSDictionary *section;
@end

@implementation TKMenuViewController

- (instancetype)initWithSectionID:(nullable NSString *)sectionID {
  self = [super init];
  if (self) _sectionID = [sectionID copy];
  return self;
}

+ (void)presentWhatsNewFrom:(UIViewController *)presenter {
  if (!presenter || !presenter.view.window ||
      presenter.presentedViewController) {
    NSLog(@"[Tokify] What's New skipped: no visible presenter");
    return;
  }
  NSLog(@"[Tokify] presenting What's New");
  [presenter presentViewController:[TKWhatsNewViewController new] animated:YES completion:nil];
}
+ (void)presentWhatsNewIfNeededFrom:(UIViewController *)presenter {
  NSString *seen = [NSUserDefaults.standardUserDefaults stringForKey:@"tokify.whatsNew.seen"];
  if ([seen isEqualToString:TKVersion]) return;
  if (!TKSettings.changelog[TKVersion]) return;
  [self presentWhatsNewFrom:presenter];
}

- (BOOL)reduceMotion { return UIAccessibilityIsReduceMotionEnabled() ||
    [TKSettings.shared boolForKey:@"animations.reduceMotion"]; }
- (void)haptic {
  if ([TKSettings.shared boolForKey:@"animations.haptics"])
    [[[UISelectionFeedbackGenerator alloc] init] selectionChanged];
}

- (NSDictionary *)section {
  for (NSDictionary *section in TKData.sections)
    if ([section[@"id"] isEqualToString:self.sectionID]) return section;
  return nil;
}

- (void)viewDidLoad {
  [super viewDidLoad];
  self.view.backgroundColor = TKBG();
  self.navigationController.navigationBarHidden = YES;
  _cards = [NSMutableArray array];
  _query = @"";

  // Sticky top bar: header (+ search on home) never scrolls away.
  UIView *topBar = [UIView new];
  topBar.backgroundColor = TKBG();
  topBar.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:topBar];
  UIView *topLine = [UIView new];
  topLine.backgroundColor = TKLine();
  topLine.translatesAutoresizingMaskIntoConstraints = NO;
  [topBar addSubview:topLine];
  UIStackView *topStack = [UIStackView new];
  topStack.axis = UILayoutConstraintAxisVertical;
  topStack.spacing = 10;
  topStack.translatesAutoresizingMaskIntoConstraints = NO;
  [topBar addSubview:topStack];
  [topStack addArrangedSubview:self.sectionID ? [self sectionTopBar]
                                              : [self homeTopBar]];
  if (!self.sectionID) [topStack addArrangedSubview:[self searchBarView]];

  // Sticky bottom bar: Done is always visible, clear of the home bar.
  UIView *bottomBar = [UIView new];
  bottomBar.backgroundColor = TKBG();
  bottomBar.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:bottomBar];
  UIView *bottomLine = [UIView new];
  bottomLine.backgroundColor = TKLine();
  bottomLine.translatesAutoresizingMaskIntoConstraints = NO;
  [bottomBar addSubview:bottomLine];
  UIButton *done = [UIButton buttonWithType:UIButtonTypeCustom];
  [done setTitle:@"Done" forState:UIControlStateNormal];
  done.titleLabel.font = TKFont(17, UIFontWeightHeavy);
  TKStylePill(done, TKAccent());
  done.accessibilityLabel = self.sectionID ? @"Done, back to sections"
                                           : @"Done, close Tokify menu";
  [done.heightAnchor constraintEqualToConstant:48].active = YES;
  done.layer.cornerRadius = 24;
  [done addTarget:self
           action:self.sectionID ? @selector(backTapped)
                                 : @selector(closeMenuTapped)
      forControlEvents:UIControlEventTouchUpInside];
  done.translatesAutoresizingMaskIntoConstraints = NO;
  [bottomBar addSubview:done];

  _scrollView = [UIScrollView new];
  _scrollView.translatesAutoresizingMaskIntoConstraints = NO;
  _scrollView.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
  _scrollView.alwaysBounceVertical = YES;
  [self.view addSubview:_scrollView];
  _stack = [UIStackView new];
  _stack.axis = UILayoutConstraintAxisVertical;
  _stack.spacing = 12;
  _stack.translatesAutoresizingMaskIntoConstraints = NO;
  [_scrollView addSubview:_stack];
  [NSLayoutConstraint activateConstraints:@[
    [topBar.topAnchor constraintEqualToAnchor:self.view.topAnchor],
    [topBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [topBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [topStack.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor constant:10],
    [topStack.bottomAnchor constraintEqualToAnchor:topBar.bottomAnchor constant:-12],
    [topStack.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor constant:16],
    [topStack.trailingAnchor constraintEqualToAnchor:topBar.trailingAnchor constant:-16],
    [topLine.leadingAnchor constraintEqualToAnchor:topBar.leadingAnchor],
    [topLine.trailingAnchor constraintEqualToAnchor:topBar.trailingAnchor],
    [topLine.bottomAnchor constraintEqualToAnchor:topBar.bottomAnchor],
    [topLine.heightAnchor constraintEqualToConstant:1],
    [bottomBar.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [bottomBar.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [bottomBar.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    [bottomLine.leadingAnchor constraintEqualToAnchor:bottomBar.leadingAnchor],
    [bottomLine.trailingAnchor constraintEqualToAnchor:bottomBar.trailingAnchor],
    [bottomLine.topAnchor constraintEqualToAnchor:bottomBar.topAnchor],
    [bottomLine.heightAnchor constraintEqualToConstant:1],
    [done.topAnchor constraintEqualToAnchor:bottomBar.topAnchor constant:10],
    [done.leadingAnchor constraintEqualToAnchor:bottomBar.leadingAnchor constant:16],
    [done.trailingAnchor constraintEqualToAnchor:bottomBar.trailingAnchor constant:-16],
    [done.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-10],
    [_scrollView.topAnchor constraintEqualToAnchor:topBar.bottomAnchor],
    [_scrollView.bottomAnchor constraintEqualToAnchor:bottomBar.topAnchor],
    [_scrollView.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
    [_scrollView.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
    [_stack.topAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.topAnchor constant:14],
    [_stack.bottomAnchor constraintEqualToAnchor:_scrollView.contentLayoutGuide.bottomAnchor constant:-24],
    [_stack.leadingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.leadingAnchor constant:16],
    [_stack.trailingAnchor constraintEqualToAnchor:_scrollView.frameLayoutGuide.trailingAnchor constant:-16],
  ]];
  [self rebuild];
}

- (UIView *)homeTopBar {
  UIButton *beta = [UIButton buttonWithType:UIButtonTypeCustom];
  [beta setTitle:[NSString stringWithFormat:@"BETA %@",
      [TKVersion componentsSeparatedByString:@"."].lastObject]
        forState:UIControlStateNormal];
  beta.titleLabel.font = TKFont(10.5, UIFontWeightHeavy);
  [beta setTitleColor:TKAccent() forState:UIControlStateNormal];
  beta.backgroundColor = [TKAccent() colorWithAlphaComponent:0.12];
  beta.layer.cornerRadius = 999;
  beta.layer.borderWidth = 1;
  beta.layer.borderColor = [TKAccent() colorWithAlphaComponent:0.45].CGColor;
  beta.accessibilityLabel = @"What's new in this beta";
  [beta.widthAnchor constraintGreaterThanOrEqualToConstant:62].active = YES;
  [beta.heightAnchor constraintEqualToConstant:24].active = YES;
  [beta setContentHuggingPriority:UILayoutPriorityRequired
                          forAxis:UILayoutConstraintAxisHorizontal];
  [beta addTarget:self action:@selector(betaTapped) forControlEvents:UIControlEventTouchUpInside];
  UILabel *title = TKLabel(@"Tokify", 20, UIFontWeightHeavy, TKText());
  title.numberOfLines = 1;
  UIStackView *titleRow = [[UIStackView alloc]
      initWithArrangedSubviews:@[title, beta, [UIView new]]];
  titleRow.spacing = 8;
  titleRow.alignment = UIStackViewAlignmentCenter;
  UILabel *subtitle = TKLabel(
      [NSString stringWithFormat:@"Mod settings · %@",
          TKSettings.versionLabel],
      12, UIFontWeightRegular, TKMuted());
  subtitle.numberOfLines = 1;
  subtitle.lineBreakMode = NSLineBreakByTruncatingTail;
  UIStackView *titles = [[UIStackView alloc]
      initWithArrangedSubviews:@[titleRow, subtitle]];
  titles.axis = UILayoutConstraintAxisVertical;
  titles.spacing = 1;
  [titles setContentHuggingPriority:UILayoutPriorityDefaultLow
                            forAxis:UILayoutConstraintAxisHorizontal];
  // Space for the close button Tweak.x overlays top-right.
  UIView *closeSpace = [UIView new];
  [closeSpace.widthAnchor constraintEqualToConstant:44].active = YES;
  [closeSpace setContentHuggingPriority:UILayoutPriorityRequired
                                forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *header = [[UIStackView alloc]
      initWithArrangedSubviews:@[TKLogoTile(40), titles, closeSpace]];
  header.spacing = 11;
  header.alignment = UIStackViewAlignmentCenter;
  return header;
}

- (UIView *)sectionTopBar {
  NSDictionary *section = self.section;
  UIButton *back = [UIButton buttonWithType:UIButtonTypeCustom];
  [back setImage:TKSymbol(@"chevron.left", 16) forState:UIControlStateNormal];
  [back setTitle:@"Tokify" forState:UIControlStateNormal];
  back.titleLabel.font = TKFont(16, UIFontWeightSemibold);
  [back setTitleColor:TKAccent() forState:UIControlStateNormal];
  back.tintColor = TKAccent();
  back.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
  [back.heightAnchor constraintEqualToConstant:40].active = YES;
  [back addTarget:self action:@selector(backTapped) forControlEvents:UIControlEventTouchUpInside];
  UILabel *title = TKLabel(section[@"title"] ?: @"", 17, UIFontWeightHeavy, TKText());
  title.textAlignment = NSTextAlignmentCenter;
  title.numberOfLines = 1;
  title.lineBreakMode = NSLineBreakByTruncatingTail;
  [title setContentHuggingPriority:UILayoutPriorityDefaultLow
                           forAxis:UILayoutConstraintAxisHorizontal];
  NSUInteger idx = section ? [TKData.sections indexOfObject:section] : 0;
  UILabel *index = TKLabel([NSString stringWithFormat:@" %lu / %lu ",
                            (unsigned long)idx + 1,
                            (unsigned long)TKData.sections.count],
                           12, UIFontWeightBold, TKAccent());
  index.backgroundColor = [TKAccent() colorWithAlphaComponent:0.13];
  index.layer.cornerRadius = 999;
  index.clipsToBounds = YES;
  [index setContentHuggingPriority:UILayoutPriorityRequired
                           forAxis:UILayoutConstraintAxisHorizontal];
  UIView *closeSpace = [UIView new];
  [closeSpace.widthAnchor constraintEqualToConstant:52].active = YES;
  [closeSpace setContentHuggingPriority:UILayoutPriorityRequired
                                forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *bar = [[UIStackView alloc]
      initWithArrangedSubviews:@[back, title, index, closeSpace]];
  bar.spacing = 10;
  bar.alignment = UIStackViewAlignmentCenter;
  return bar;
}

// Sticky search field. It lives outside the rebuilt stack, so typing
// never drops the keyboard or moves the caret.
- (UIView *)searchBarView {
  UIView *box = [UIView new];
  box.backgroundColor = TKCard();
  box.layer.cornerRadius = 999;
  box.layer.cornerCurve = kCACornerCurveContinuous;
  box.layer.borderWidth = 1;
  box.layer.borderColor = TKLine().CGColor;
  [box.heightAnchor constraintEqualToConstant:44].active = YES;
  UIImageView *icon = TKFixedSymbol(@"magnifyingglass", 17, 20, 20);
  icon.tintColor = TKMuted();
  icon.translatesAutoresizingMaskIntoConstraints = NO;
  [box addSubview:icon];
  _searchField = [UITextField new];
  // Attributed placeholder in muted (not faint): the plain placeholder
  // rendered near-invisible on the card (beta 10 screenshot).
  _searchField.attributedPlaceholder = [[NSAttributedString alloc]
      initWithString:@"Search all 112 settings"
          attributes:@{NSForegroundColorAttributeName: TKMuted(),
                       NSFontAttributeName: TKFont(15, UIFontWeightRegular)}];
  _searchField.font = TKFont(15, UIFontWeightRegular);
  _searchField.textColor = TKText();
  _searchField.tintColor = TKAccent();
  _searchField.returnKeyType = UIReturnKeySearch;
  _searchField.autocorrectionType = UITextAutocorrectionTypeNo;
  _searchField.accessibilityLabel = @"Search all settings";
  _searchField.delegate = self;
  _searchField.translatesAutoresizingMaskIntoConstraints = NO;
  [_searchField addTarget:self action:@selector(searchChanged:)
      forControlEvents:UIControlEventEditingChanged];
  [box addSubview:_searchField];
  _searchClear = [UIButton buttonWithType:UIButtonTypeCustom];
  [_searchClear setImage:TKSymbol(@"xmark", 12) forState:UIControlStateNormal];
  _searchClear.tintColor = TKMuted();
  _searchClear.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
  _searchClear.layer.cornerRadius = 16;
  _searchClear.hidden = YES;
  _searchClear.accessibilityLabel = @"Clear search";
  _searchClear.translatesAutoresizingMaskIntoConstraints = NO;
  [_searchClear addTarget:self action:@selector(clearSearchTapped)
      forControlEvents:UIControlEventTouchUpInside];
  [box addSubview:_searchClear];
  [NSLayoutConstraint activateConstraints:@[
    [icon.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:15],
    [icon.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    [_searchField.leadingAnchor constraintEqualToAnchor:icon.trailingAnchor constant:8],
    [_searchField.trailingAnchor constraintEqualToAnchor:_searchClear.leadingAnchor constant:-6],
    [_searchField.topAnchor constraintEqualToAnchor:box.topAnchor],
    [_searchField.bottomAnchor constraintEqualToAnchor:box.bottomAnchor],
    [_searchClear.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-8],
    [_searchClear.centerYAnchor constraintEqualToAnchor:box.centerYAnchor],
    [_searchClear.widthAnchor constraintEqualToConstant:32],
    [_searchClear.heightAnchor constraintEqualToConstant:32],
  ]];
  return box;
}
- (void)searchChanged:(UITextField *)field {
  self.query = [field.text stringByTrimmingCharactersInSet:
      NSCharacterSet.whitespaceCharacterSet];
  self.searchClear.hidden = !field.text.length;
  // Beta 15: debounce. Rebuilding the whole menu per keystroke is
  // layout churn that can hang/crash on fast typing.
  static NSInteger searchGeneration;
  NSInteger generation = ++searchGeneration;
  __weak typeof(self) weakSelf = self;
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
      (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
    if (generation != searchGeneration || !weakSelf) return;
    [weakSelf rebuild];
    weakSelf.scrollView.contentOffset = CGPointZero;
  });
}
- (void)clearSearchTapped {
  self.searchField.text = @"";
  self.query = @"";
  self.searchClear.hidden = YES;
  [self rebuild];
  [self.searchField becomeFirstResponder];
}
- (BOOL)textFieldShouldReturn:(UITextField *)textField {
  [textField resignFirstResponder];
  return YES;
}
- (void)closeMenuTapped {
  [self haptic];
  if ([self respondsToSelector:@selector(tkCloseMenu)]) [self tkCloseMenu];
  else [self dismissViewControllerAnimated:YES completion:nil];
}

// Beta 25 animations (mockup): press scale, stagger in, count-up.
// All instant under reduced motion.
- (void)addPressAnimation:(UIButton *)button {
  [button addTarget:self action:@selector(pressDown:)
      forControlEvents:UIControlEventTouchDown];
  [button addTarget:self action:@selector(pressUp:)
      forControlEvents:UIControlEventTouchUpInside |
                       UIControlEventTouchUpOutside |
                       UIControlEventTouchCancel];
}
- (void)pressDown:(UIButton *)sender {
  if ([self reduceMotion]) return;
  [UIView animateWithDuration:0.16 delay:0
      usingSpringWithDamping:0.7 initialSpringVelocity:0.4 options:0
      animations:^{ sender.transform = CGAffineTransformMakeScale(0.97, 0.97); }
      completion:nil];
}
- (void)pressUp:(UIButton *)sender {
  [UIView animateWithDuration:[self reduceMotion] ? 0 : 0.32 delay:0
      usingSpringWithDamping:0.55 initialSpringVelocity:0.7 options:0
      animations:^{ sender.transform = CGAffineTransformIdentity; }
      completion:nil];
}
- (void)animateEntrance {
  if ([self reduceMotion]) return;
  NSArray<UIView *> *views = [self.stack.arrangedSubviews copy];
  [views enumerateObjectsUsingBlock:^(UIView *view, NSUInteger i, BOOL *stop) {
    if (i > 14) return;
    view.alpha = 0;
    view.transform = CGAffineTransformMakeTranslation(0, 14);
    [UIView animateWithDuration:0.45 delay:MIN(i, 10) * 0.035
        usingSpringWithDamping:0.85 initialSpringVelocity:0.4
        options:UIViewAnimationOptionAllowUserInteraction
        animations:^{
          view.alpha = 1;
          view.transform = CGAffineTransformIdentity;
        } completion:nil];
  }];
  [self countUpStatsInView:self.stack];
}
- (void)countUpStatsInView:(UIView *)view {
  for (UIView *sub in view.subviews) {
    if ([sub isKindOfClass:UILabel.class] &&
        ((UILabel *)sub).accessibilityValue.length &&
        [((UILabel *)sub).accessibilityValue
            rangeOfCharacterFromSet:
                NSCharacterSet.decimalDigitCharacterSet.invertedSet]
            .location == NSNotFound) {
      UILabel *label = (UILabel *)sub;
      NSInteger target = label.accessibilityValue.integerValue;
      label.accessibilityValue = nil;
      if (target <= 0) continue;
      for (NSInteger step = 1; step <= 12; step++) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(step * 0.035 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
          if (label.window)
            label.text = [NSString stringWithFormat:@"%ld",
                (long)MIN(target, target * step / 12)];
        });
      }
    }
    [self countUpStatsInView:sub];
  }
}
- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  static NSMutableSet *seen;
  if (!seen) seen = [NSMutableSet set];
  NSValue *key = [NSValue valueWithNonretainedObject:self];
  if ([seen containsObject:key]) return;
  [seen addObject:key];
  [self animateEntrance];
}

- (void)clearStack {
  for (UIView *view in [self.stack.arrangedSubviews copy]) {
    [self.stack removeArrangedSubview:view];
    [view removeFromSuperview];
  }
  [self.cards removeAllObjects];
}
- (void)rebuild {
  // Beta 15: never stack rebuilds (search + toggle + toast paths).
  static BOOL rebuilding;
  if (rebuilding) return;
  rebuilding = YES;
  @try {
    CGFloat offset = self.scrollView.contentOffset.y;
    [self clearStack];
    if (self.sectionID) [self buildSection];
    else [self buildHome];
    CGFloat maxOffset = MAX(0, self.scrollView.contentSize.height -
                               self.scrollView.bounds.size.height);
    self.scrollView.contentOffset =
        CGPointMake(0, MIN(MAX(0, offset), maxOffset));
  } @catch (NSException *e) {
    NSLog(@"[Tokify] menu rebuild failed: %@ %@", e.name, e.reason);
  }
  rebuilding = NO;
}

- (UIView *)cardView:(UIColor *)background radius:(CGFloat)radius {
  UIView *card = [UIView new];
  card.backgroundColor = background;
  card.layer.cornerRadius = radius;
  card.layer.cornerCurve = kCACornerCurveContinuous;
  card.layer.borderWidth = 1;
  card.layer.borderColor = TKLine().CGColor;
  return card;
}

- (void)buildHome {
  if (self.query.length) {
    [self buildSearchResults];
    return;
  }
  [self.stack addArrangedSubview:[self heroView]];
  UILabel *label = TKLabel([NSString stringWithFormat:@"SECTIONS · %lu",
                            (unsigned long)TKData.sections.count],
                           12, UIFontWeightBold, TKFaint());
  [self.stack addArrangedSubview:label];
  NSArray<NSDictionary *> *sections = TKData.sections;
  for (NSUInteger i = 0; i < sections.count; i += 2) {
    NSMutableArray *pair = [NSMutableArray arrayWithObject:[self sectionCard:sections[i]]];
    if (i + 1 < sections.count) [pair addObject:[self sectionCard:sections[i + 1]]];
    else [pair addObject:[UIView new]];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:pair];
    row.distribution = UIStackViewDistributionFillEqually;
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentFill;
    [self.stack addArrangedSubview:row];
  }
  UILabel *foot = TKLabel([NSString stringWithFormat:@"Tokify %@ · built by Dieu\nChanges apply when you close the menu.",
      TKSettings.versionLabel], 11.5, UIFontWeightRegular, TKFaint());
  foot.textAlignment = NSTextAlignmentCenter;
  [self.stack addArrangedSubview:foot];

  if ([TKSettings.shared boolForKey:@"fun.zeroGravity"] && !self.query.length) {
    __weak typeof(self) weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
      if (!weakSelf.view.window || weakSelf.query.length) return;
      [weakSelf applyGravityAnimated:YES];
    });
  }
}

- (UIView *)heroView {
  UIView *hero = [self cardView:TKCard() radius:22];
  UILabel *title = TKLabel(@"Make TikTok yours.", 22, UIFontWeightHeavy, TKText());
  UILabel *sub = TKLabel(@"Every setting below is real and saved on this phone. "
                          "Search, or pick a section.",
                         13, UIFontWeightRegular, TKMuted());
  NSString *status = TKFeaturesSafeMode()
      ? @"Safe mode: features paused this launch"
      : TKFeaturesUpdatePaused()
          ? @"Updated: features start after this menu closes"
          : [NSString stringWithFormat:@"Running · stage %ld of 4",
             (long)TKFeaturesStage()];
  UILabel *statusLabel = TKLabel([NSString stringWithFormat:@" %@ ", status],
                                 11.5, UIFontWeightBold, TKAccent());
  statusLabel.backgroundColor = [TKAccent() colorWithAlphaComponent:0.12];
  statusLabel.layer.cornerRadius = 999;
  statusLabel.clipsToBounds = YES;
  statusLabel.numberOfLines = 1;
  statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
  UIStackView *statusRow = [[UIStackView alloc]
      initWithArrangedSubviews:@[statusLabel, [UIView new]]];
  statusRow.alignment = UIStackViewAlignmentCenter;

  NSArray *stats = @[@[@(TKSettings.shared.totalOn), @"features on"],
                     @[@(TKSettings.shared.changedCount), @"changed"],
                     @[@(TKData.sections.count), @"sections"],
                     @[[NSString stringWithFormat:@"b%@",
                         [TKVersion componentsSeparatedByString:@"."].lastObject],
                       @"version 1.0.0"]];
  NSMutableArray *statViews = [NSMutableArray array];
  for (NSArray *stat in stats) {
    UILabel *value = TKLabel([stat[0] description], 17, UIFontWeightHeavy,
        [stat[1] isEqualToString:@"features on"] ? TKAccent() : TKText());
    value.numberOfLines = 1;
    value.lineBreakMode = NSLineBreakByTruncatingTail;
    if ([stat[0] isKindOfClass:NSNumber.class])
      value.accessibilityValue = [stat[0] stringValue];
    UIStackView *sv = [[UIStackView alloc] initWithArrangedSubviews:@[
      value, TKLabel(stat[1], 11, UIFontWeightSemibold, TKFaint())]];
    sv.axis = UILayoutConstraintAxisVertical;
    sv.spacing = 1;
    [statViews addObject:sv];
  }
  UIStackView *statRow = [[UIStackView alloc] initWithArrangedSubviews:statViews];
  statRow.distribution = UIStackViewDistributionFillEqually;
  statRow.spacing = 8;

  NSArray *quick = @[@[@"nav:presets", @"Presets", @"slider.horizontal.3"],
                     @[@"nav:appearance", @"Appearance", @"paintpalette"],
                     @[@"nav:diagnostics", @"Diagnostics", @"stethoscope"],
                     @[@"nav:whatsNew", @"What's new", @"sparkles"]];
  NSMutableArray *chips = [NSMutableArray array];
  for (NSArray *q in quick) {
    UIButton *chip = [UIButton buttonWithType:UIButtonTypeCustom];
    [chip setTitle:[@" " stringByAppendingString:q[1]]
          forState:UIControlStateNormal];
    [chip setImage:TKSymbol(q[2], 14) forState:UIControlStateNormal];
    chip.titleLabel.font = TKFont(13, UIFontWeightBold);
    chip.layer.cornerRadius = 999;
    chip.layer.borderWidth = 1;
    chip.layer.borderColor = TKLine().CGColor;
    chip.backgroundColor = [UIColor colorWithWhite:1 alpha:0.06];
    [chip setTitleColor:TKText() forState:UIControlStateNormal];
    chip.tintColor = TKAccent();
    chip.accessibilityIdentifier = q[0];
    [chip.heightAnchor constraintEqualToConstant:34].active = YES;
    [self addPressAnimation:chip];
    [chip addTarget:self action:@selector(quickTapped:) forControlEvents:UIControlEventTouchUpInside];
    [chips addObject:chip];
  }
  // 2x2 grid: the old horizontal scroll cut "What's new" off the right
  // edge (beta 10 screenshot). All four chips always fully visible.
  UIStackView *chipRow1 = [[UIStackView alloc]
      initWithArrangedSubviews:@[chips[0], chips[1]]];
  UIStackView *chipRow2 = [[UIStackView alloc]
      initWithArrangedSubviews:@[chips[2], chips[3]]];
  for (UIStackView *row in @[chipRow1, chipRow2]) {
    row.spacing = 8;
    row.distribution = UIStackViewDistributionFillEqually;
  }
  UIStackView *chipScroll = [[UIStackView alloc]
      initWithArrangedSubviews:@[chipRow1, chipRow2]];
  chipScroll.axis = UILayoutConstraintAxisVertical;
  chipScroll.spacing = 8;
  UIView *divider = [UIView new];
  divider.backgroundColor = TKLine();
  [divider.heightAnchor constraintEqualToConstant:1].active = YES;
  UIStackView *inner = [[UIStackView alloc]
      initWithArrangedSubviews:@[title, sub, statusRow, divider, statRow, chipScroll]];
  inner.axis = UILayoutConstraintAxisVertical;
  inner.spacing = 10;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [hero addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:hero.topAnchor constant:16],
    [inner.bottomAnchor constraintEqualToAnchor:hero.bottomAnchor constant:-12],
    [inner.leadingAnchor constraintEqualToAnchor:hero.leadingAnchor constant:16],
    [inner.trailingAnchor constraintEqualToAnchor:hero.trailingAnchor constant:-16],
  ]];
  return hero;
}

- (UIView *)sectionCard:(NSDictionary *)section {
  UIButton *card = [UIButton buttonWithType:UIButtonTypeCustom];
  card.backgroundColor = TKCard();
  card.layer.cornerRadius = 22;
  card.layer.cornerCurve = kCACornerCurveContinuous;
  card.layer.borderWidth = 1;
  card.layer.borderColor = TKLine().CGColor;
  card.accessibilityIdentifier = section[@"id"];
  [card.heightAnchor constraintGreaterThanOrEqualToConstant:126].active = YES;
  [self addPressAnimation:card];
  [card addTarget:self action:@selector(cardTapped:) forControlEvents:UIControlEventTouchUpInside];

  UILabel *title = TKLabel(section[@"title"], 16.5, UIFontWeightBold, TKText());
  title.numberOfLines = 2;
  UILabel *desc = TKLabel(section[@"desc"], 12.5, UIFontWeightRegular, TKMuted());
  desc.numberOfLines = 2;
  NSInteger toggleCount = 0;
  for (NSDictionary *row in section[@"rows"])
    if ([row[@"type"] isEqualToString:@"t"]) toggleCount++;
  NSInteger onNow = [TKSettings.shared onCountForSection:section];
  NSString *footerText = toggleCount
      ? [NSString stringWithFormat:@"%ld of %ld on", (long)onNow, (long)toggleCount]
      : [NSString stringWithFormat:@"%lu settings",
         (unsigned long)[section[@"rows"] count]];
  UILabel *footer = TKLabel(footerText, 11.5, UIFontWeightBold,
                            onNow ? TKAccent() : TKFaint());
  UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[
    [[TKBadgeView alloc] initWithSymbol:section[@"icon"] size:38], title, desc,
    [UIView new], footer]];
  inner.axis = UILayoutConstraintAxisVertical;
  inner.alignment = UIStackViewAlignmentLeading;
  inner.spacing = 5;
  inner.userInteractionEnabled = NO;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [card addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
    [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:14],
    [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
    [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-12],
  ]];
  BOOL isNew = [section[@"isNew"] boolValue];
  if (isNew) {
    UILabel *pill = TKLabel(@" NEW ", 10.5, UIFontWeightHeavy, TKOnFill(TKAccent()));
    pill.backgroundColor = TKAccent();
    pill.layer.cornerRadius = 999;
    pill.clipsToBounds = YES;
    pill.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:pill];
    [NSLayoutConstraint activateConstraints:@[
      [pill.topAnchor constraintEqualToAnchor:card.topAnchor constant:14],
      [pill.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-14],
    ]];
  }
  card.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@",
      section[@"title"], section[@"desc"], footerText];
  [self.cards addObject:card];
  return card;
}

- (void)buildSearchResults {
  NSString *q = self.query.lowercaseString;
  NSMutableArray *rows = [NSMutableArray array];
  for (NSDictionary *section in TKData.sections) {
    for (NSDictionary *row in section[@"rows"]) {
      NSString *hay = [[NSString stringWithFormat:@"%@ %@ %@ %@",
          row[@"title"], row[@"desc"], section[@"title"], row[@"key"]]
          lowercaseString];
      if ([hay containsString:q]) [rows addObject:[self rowView:section row:row showWhere:YES]];
    }
  }
  if (!rows.count) {
    UIView *card = [self cardView:TKCard() radius:26];
    UILabel *heading = TKLabel([NSString stringWithFormat:@"Nothing for \"%@\"", self.query],
                               16, UIFontWeightBold, TKText());
    heading.textAlignment = NSTextAlignmentCenter;
    UILabel *hint = TKLabel(@"Try \"accent\", \"lock\", \"speed\" or \"hide\".",
                            13, UIFontWeightRegular, TKMuted());
    hint.textAlignment = NSTextAlignmentCenter;
    UIButton *clear = [UIButton buttonWithType:UIButtonTypeCustom];
    [clear setTitle:@"Clear search" forState:UIControlStateNormal];
    clear.titleLabel.font = TKFont(14, UIFontWeightBold);
    TKStylePill(clear, TKAccent());
    [clear.heightAnchor constraintEqualToConstant:44].active = YES;
    [clear addTarget:self action:@selector(clearSearchTapped)
        forControlEvents:UIControlEventTouchUpInside];
    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[
      [[TKBadgeView alloc] initWithSymbol:@"magnifyingglass" size:52],
      heading, hint, clear]];
    inner.axis = UILayoutConstraintAxisVertical;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.spacing = 10;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.topAnchor constraintEqualToAnchor:card.topAnchor constant:28],
      [inner.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-28],
      [inner.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:24],
      [inner.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-24],
      [clear.widthAnchor constraintGreaterThanOrEqualToConstant:150],
    ]];
    [self.stack addArrangedSubview:card];
    return;
  }
  [self.stack addArrangedSubview:TKLabel(
      [NSString stringWithFormat:@"%lu SETTING%@", (unsigned long)rows.count, rows.count == 1 ? @"" : @"S"],
      12, UIFontWeightBold, TKFaint())];
  [self.stack addArrangedSubview:[self groupView:rows]];
}

- (void)betaTapped { [TKMenuViewController presentWhatsNewFrom:self]; }
- (void)quickTapped:(UIButton *)sender {
  [self haptic];
  NSString *action = sender.accessibilityIdentifier;
  if ([action isEqualToString:@"nav:diagnostics"]) {
    [self diagnosticsSheet];
  } else if ([action isEqualToString:@"nav:whatsNew"]) {
    [TKMenuViewController presentWhatsNewFrom:self];
  } else if ([action hasPrefix:@"nav:"]) {
    TKMenuViewController *page = [[TKMenuViewController alloc]
        initWithSectionID:[action substringFromIndex:4]];
    [self.navigationController pushViewController:page
                                         animated:![self reduceMotion]];
  }
}
- (void)cardTapped:(UIButton *)sender {
  [self haptic];
  TKMenuViewController *page = [[TKMenuViewController alloc] initWithSectionID:sender.accessibilityIdentifier];
  [self.navigationController pushViewController:page animated:![self reduceMotion]];
}

- (UIView *)groupView:(NSArray<UIView *> *)rows {
  UIView *group = [self cardView:TKCard() radius:22];
  UIStackView *inner = [[UIStackView alloc]
      initWithArrangedSubviews:TKSeparatedRows(rows, 68)];
  inner.axis = UILayoutConstraintAxisVertical;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [group addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:group.topAnchor constant:7],
    [inner.bottomAnchor constraintEqualToAnchor:group.bottomAnchor constant:-7],
    [inner.leadingAnchor constraintEqualToAnchor:group.leadingAnchor constant:7],
    [inner.trailingAnchor constraintEqualToAnchor:group.trailingAnchor constant:-7],
  ]];
  return group;
}

- (UIView *)rowView:(NSDictionary *)section row:(NSDictionary *)row showWhere:(BOOL)showWhere {
  NSString *key = [NSString stringWithFormat:@"%@.%@", section[@"id"], row[@"key"]];
  UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
  button.accessibilityIdentifier = key;
  BOOL big = [TKSettings.shared boolForKey:@"accessibility.bigTargets"];
  [button.heightAnchor constraintGreaterThanOrEqualToConstant:big ? 76 : 60].active = YES;
  [button addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];

  BOOL danger = [@[@"reset", @"resetStats", @"clearSpeedMemory"]
      containsObject:row[@"key"]];
  UILabel *title = TKLabel(row[@"title"], 15.5, UIFontWeightBold,
                           danger ? [TKSettings colorFromHex:@"#ff8a7a"] : TKText());
  title.numberOfLines = 2;
  title.lineBreakMode = NSLineBreakByTruncatingTail;
  [title setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                         forAxis:UILayoutConstraintAxisHorizontal];
  NSMutableArray *titleViews = [NSMutableArray arrayWithObject:title];
  if (showWhere) {
    UILabel *where = TKLabel([NSString stringWithFormat:@" %@ ", [section[@"title"] uppercaseString]],
                             10, UIFontWeightHeavy, TKAccent());
    where.backgroundColor = [TKAccent() colorWithAlphaComponent:0.12];
    where.layer.cornerRadius = 999;
    where.clipsToBounds = YES;
    [titleViews addObject:where];
  }
  UIStackView *titleRow = [[UIStackView alloc] initWithArrangedSubviews:titleViews];
  titleRow.spacing = 7;
  titleRow.alignment = UIStackViewAlignmentCenter;
  UILabel *desc = TKLabel(row[@"desc"], 12.5, UIFontWeightRegular, TKMuted());
  desc.numberOfLines = 3;
  desc.lineBreakMode = NSLineBreakByTruncatingTail;
  [desc setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                        forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:@[
    titleRow, desc]];
  text.axis = UILayoutConstraintAxisVertical;
  text.spacing = 2;
  // Text absorbs extra width; accessories never do.
  [text setContentHuggingPriority:UILayoutPriorityDefaultLow
                          forAxis:UILayoutConstraintAxisHorizontal];
  [text setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                        forAxis:UILayoutConstraintAxisHorizontal];

  UIView *right;
  if ([row[@"type"] isEqualToString:@"t"]) {
    TKSealView *seal = [TKSealView new];
    seal.on = [TKSettings.shared boolForKey:key];
    right = seal;
  } else if ([row[@"type"] isEqualToString:@"p"]) {
    UILabel *valueLabel = TKLabel([TKSettings.shared stringForKey:key], 14,
                                  UIFontWeightSemibold, TKMuted());
    valueLabel.numberOfLines = 1;
    valueLabel.textAlignment = NSTextAlignmentRight;
    valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [valueLabel.widthAnchor constraintLessThanOrEqualToConstant:118].active = YES;
    [valueLabel setContentHuggingPriority:UILayoutPriorityRequired
                                  forAxis:UILayoutConstraintAxisHorizontal];
    [valueLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                                forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *val = [[UIStackView alloc] initWithArrangedSubviews:@[
      valueLabel, TKChevron()]];
    val.spacing = 3;
    val.alignment = UIStackViewAlignmentCenter;
    right = val;
  } else {
    NSString *value = nil;
    if ([key isEqualToString:@"about.version"]) value = TKSettings.versionLabel;
    else if ([key isEqualToString:@"about.watchStats"])
      value = [NSString stringWithFormat:@"%@ videos",
          TKSettings.shared.watchStats[@"videos"]];
    else if ([key isEqualToString:@"about.diagnostics"])
      value = [NSString stringWithFormat:@"stage %ld/4",
          (long)TKFeaturesStage()];
    else if ([key isEqualToString:@"features.bookmarks"])
      value = [NSString stringWithFormat:@"%lu saved",
          (unsigned long)TKSettings.shared.bookmarks.count];
    else if ([key isEqualToString:@"presets.myPreset"])
      value = TKSettings.shared.hasCustomPreset ? @"Saved" : @"Not saved";
    else if ([key isEqualToString:@"appearance.customAccent"])
      value = TKSettings.shared.accentHex;
    else if ([key isEqualToString:@"feed.keywordList"] ||
             [key isEqualToString:@"feed.commentKeywords"] ||
             [key isEqualToString:@"feed.commentHideWords"] ||
             [key isEqualToString:@"feed.blockedCreators"]) {
      NSString *defaultsKey = [key isEqualToString:@"feed.keywordList"]
          ? @"tokify.keywords"
          : [key isEqualToString:@"feed.commentKeywords"]
              ? @"tokify.commentKeywords"
              : [key isEqualToString:@"feed.commentHideWords"]
                  ? @"tokify.commentHideWords" : @"tokify.blockedCreators";
      NSString *words = [NSUserDefaults.standardUserDefaults
          stringForKey:defaultsKey] ?: @"";
      NSUInteger count = 0;
      for (NSString *part in [words componentsSeparatedByCharactersInSet:
               [NSCharacterSet characterSetWithCharactersInString:@",\n"]])
        if ([part stringByTrimmingCharactersInSet:
                NSCharacterSet.whitespaceCharacterSet].length) count++;
      value = count ? [NSString stringWithFormat:@"%lu saved", (unsigned long)count]
                    : @"Empty";
    }
    NSMutableArray *parts = [NSMutableArray array];
    if (value) {
      UILabel *valueLabel = TKLabel(value, 14, UIFontWeightSemibold, TKMuted());
      valueLabel.numberOfLines = 1;
      valueLabel.textAlignment = NSTextAlignmentRight;
      valueLabel.lineBreakMode = NSLineBreakByTruncatingTail;
      [valueLabel.widthAnchor constraintLessThanOrEqualToConstant:118].active = YES;
      [valueLabel setContentHuggingPriority:UILayoutPriorityRequired
                                    forAxis:UILayoutConstraintAxisHorizontal];
      [valueLabel setContentCompressionResistancePriority:UILayoutPriorityDefaultLow
                                                  forAxis:UILayoutConstraintAxisHorizontal];
      [parts addObject:valueLabel];
    }
    [parts addObject:TKChevron()];
    UIStackView *val = [[UIStackView alloc] initWithArrangedSubviews:parts];
    val.spacing = 3;
    val.alignment = UIStackViewAlignmentCenter;
    right = val;
  }
  [right setContentHuggingPriority:UILayoutPriorityRequired
                           forAxis:UILayoutConstraintAxisHorizontal];
  [right setContentCompressionResistancePriority:UILayoutPriorityRequired
                                         forAxis:UILayoutConstraintAxisHorizontal];
  TKBadgeView *badge = [[TKBadgeView alloc] initWithSymbol:row[@"icon"] size:44];
  [badge setContentHuggingPriority:UILayoutPriorityRequired
                           forAxis:UILayoutConstraintAxisHorizontal];
  [badge setContentCompressionResistancePriority:UILayoutPriorityRequired
                                         forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[
    badge, text, right]];
  inner.spacing = 12;
  inner.alignment = UIStackViewAlignmentCenter;
  inner.userInteractionEnabled = NO;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [button addSubview:inner];
  button.accessibilityLabel = [NSString stringWithFormat:@"%@. %@",
      row[@"title"], row[@"desc"]];
  if ([row[@"type"] isEqualToString:@"t"])
    button.accessibilityValue = [TKSettings.shared boolForKey:key] ? @"On" : @"Off";
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:button.topAnchor constant:9],
    [inner.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-9],
    [inner.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:10],
    [inner.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-10],
  ]];
  return button;
}

- (void)buildSection {
  NSDictionary *section = self.section;
  if (!section) return;
  NSInteger toggleCount = 0;
  for (NSDictionary *row in section[@"rows"])
    if ([row[@"type"] isEqualToString:@"t"]) toggleCount++;
  NSInteger onNow = [TKSettings.shared onCountForSection:section];
  NSString *countText = toggleCount
      ? [NSString stringWithFormat:@" %ld of %ld on ", (long)onNow, (long)toggleCount]
      : [NSString stringWithFormat:@" %lu settings ",
         (unsigned long)[section[@"rows"] count]];
  UILabel *count = TKLabel(countText, 11.5, UIFontWeightBold, TKAccent());
  count.backgroundColor = [TKAccent() colorWithAlphaComponent:0.12];
  count.layer.cornerRadius = 999;
  count.clipsToBounds = YES;
  UIStackView *countRow = [[UIStackView alloc]
      initWithArrangedSubviews:@[count, [UIView new]]];
  UILabel *title = TKLabel(section[@"title"], 30, UIFontWeightHeavy, TKText());
  title.accessibilityTraits |= UIAccessibilityTraitHeader;
  UIStackView *headText = [[UIStackView alloc] initWithArrangedSubviews:@[
    title, TKLabel(section[@"sub"], 13.5, UIFontWeightRegular, TKMuted()),
    countRow]];
  headText.axis = UILayoutConstraintAxisVertical;
  headText.spacing = 6;
  [headText setContentHuggingPriority:UILayoutPriorityDefaultLow
                              forAxis:UILayoutConstraintAxisHorizontal];
  UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[
    [[TKBadgeView alloc] initWithSymbol:section[@"icon"] size:56], headText]];
  head.spacing = 14;
  head.alignment = UIStackViewAlignmentTop;
  [self.stack addArrangedSubview:head];

  NSString *sid = section[@"id"];
  // Beta 23: restart pill exists in EVERY section. Before it only
  // lived in Presets/Appearance, so changing Default tab (the one
  // setting that truly needs a restart, in Features) showed no
  // pill at all — Dieu: "the reset the app pop up don't come".
  [self.stack addArrangedSubview:[self restartBanner]];
  if ([sid isEqualToString:@"appearance"]) {
    [self.stack addArrangedSubview:[TKPreviewView new]];
    [self.stack addArrangedSubview:[self accentPanel]];
    [self.stack addArrangedSubview:[self saturationPanel]];
  } else if ([@[@"features", @"fun", @"hide", @"avatar", @"myname", @"font"] containsObject:sid]) {
    [self.stack addArrangedSubview:[TKPreviewView new]];
  } else if ([sid isEqualToString:@"appicon"]) {
    UILabel *note = TKLabel(
        @"iOS only allows alternate icons the app bundle already ships, "
        "and the icon shape can never change. Tap a row to see what "
        "TikTok actually offers.", 13, UIFontWeightRegular, TKMuted());
    [self.stack addArrangedSubview:[self panelWithTitle:@"Heads up"
        hint:@"Blocked by iOS, not by Tokify." current:@"" content:note]];
  }

  NSMutableArray *rows = [NSMutableArray array];
  for (NSDictionary *row in section[@"rows"])
    [rows addObject:[self rowView:section row:row showWhere:NO]];
  [self.stack addArrangedSubview:[self groupView:rows]];
  UILabel *note = TKLabel(@"Colour applies instantly. Everything else applies when you close the menu.",
                          12, UIFontWeightRegular, TKFaint());
  note.textAlignment = NSTextAlignmentCenter;
  [self.stack addArrangedSubview:note];
}

- (UIView *)restartBanner {
  // Beta 14: compact pill, not a full-width banner (Dieu: "make the
  // restart now smaller"). One row: icon, short text, Restart, Later.
  UIView *banner = [UIView new];
  banner.accessibilityIdentifier = @"restartBanner";
  banner.hidden = !self.restartPending;
  banner.backgroundColor = [TKAccent() colorWithAlphaComponent:0.12];
  banner.layer.cornerRadius = 999;
  banner.layer.cornerCurve = kCACornerCurveContinuous;
  banner.layer.borderWidth = 1;
  banner.layer.borderColor = [TKAccent() colorWithAlphaComponent:0.38].CGColor;
  UILabel *text = TKLabel(@"Restart to apply", 13, UIFontWeightBold, TKText());
  text.numberOfLines = 1;
  [text setContentHuggingPriority:UILayoutPriorityDefaultLow
                          forAxis:UILayoutConstraintAxisHorizontal];
  UIButton *later = [UIButton buttonWithType:UIButtonTypeCustom];
  [later setTitle:@"Later" forState:UIControlStateNormal];
  later.titleLabel.font = TKFont(12.5, UIFontWeightBold);
  [later setTitleColor:TKMuted() forState:UIControlStateNormal];
  [later addTarget:self action:@selector(restartLater)
      forControlEvents:UIControlEventTouchUpInside];
  UIButton *now = [UIButton buttonWithType:UIButtonTypeCustom];
  [now setTitle:@"Restart now" forState:UIControlStateNormal];
  now.titleLabel.font = TKFont(12.5, UIFontWeightBold);
  TKStylePill(now, TKAccent());
  [now.heightAnchor constraintEqualToConstant:32].active = YES;
  [now.widthAnchor constraintGreaterThanOrEqualToConstant:96].active = YES;
  [now addTarget:self action:@selector(restartNow)
      forControlEvents:UIControlEventTouchUpInside];
  UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[
    [[TKBadgeView alloc] initWithSymbol:@"arrow.clockwise" size:26],
    text, later, now]];
  inner.axis = UILayoutConstraintAxisHorizontal;
  inner.spacing = 8;
  inner.alignment = UIStackViewAlignmentCenter;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [banner addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:banner.topAnchor constant:6],
    [inner.bottomAnchor constraintEqualToAnchor:banner.bottomAnchor constant:-6],
    [inner.leadingAnchor constraintEqualToAnchor:banner.leadingAnchor constant:8],
    [inner.trailingAnchor constraintEqualToAnchor:banner.trailingAnchor constant:-6],
  ]];
  return banner;
}
// Beta 23 audit: Default tab is the only setting that cannot
// apply live (it is read once at launch). Colour/theme/font and
// every toggle apply instantly or on menu close, so they must
// NOT show the restart pill any more.
- (BOOL)restartRequiredForKey:(NSString *)key {
  return [key isEqualToString:@"features.defaultTab"];
}
- (void)showRestartBanner {
  self.restartPending = YES;
  for (UIView *view in self.stack.arrangedSubviews)
    if ([view.accessibilityIdentifier isEqualToString:@"restartBanner"]) view.hidden = NO;
}
- (void)restartLater {
  self.restartPending = NO;
  for (UIView *view in self.stack.arrangedSubviews)
    if ([view.accessibilityIdentifier isEqualToString:@"restartBanner"]) view.hidden = YES;
  [self toast:@"Applies next time TikTok opens"];
}
- (void)restartNow {
  // Beta 14: actually restart. iOS has no public self-relaunch, so
  // this saves settings, clears crash markers (the exit must not be
  // read as a crash), and closes TikTok. Reopening applies. The old
  // version only showed a splash and pretended.
  UIAlertController *confirm = [UIAlertController
      alertControllerWithTitle:@"Restart TikTok?"
      message:@"Tokify will close TikTok now. Reopen it and your "
              @"settings apply. Nothing is lost."
      preferredStyle:UIAlertControllerStyleAlert];
  [confirm addAction:[UIAlertAction actionWithTitle:@"Cancel"
      style:UIAlertActionStyleCancel handler:nil]];
  [confirm addAction:[UIAlertAction actionWithTitle:@"Restart now"
      style:UIAlertActionStyleDestructive handler:^(UIAlertAction *a) {
    TKFeaturesPrepareRestart();
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
      exit(0);
    });
  }]];
  [self presentViewController:confirm animated:YES completion:nil];
}

- (UIView *)panelWithTitle:(NSString *)title hint:(NSString *)hint current:(NSString *)current
                   content:(UIView *)content {
  UIView *panel = [self cardView:TKCard() radius:28];
  UILabel *cur = TKLabel(current ?: @"", 12.5, UIFontWeightBold, TKAccent());
  cur.accessibilityIdentifier = @"panelCurrent";
  UILabel *heading = TKLabel(title, 15, UIFontWeightBold, TKText());
  [heading setContentHuggingPriority:UILayoutPriorityDefaultLow
                             forAxis:UILayoutConstraintAxisHorizontal];
  cur.numberOfLines = 1;
  cur.lineBreakMode = NSLineBreakByTruncatingTail;
  UIStackView *head = [[UIStackView alloc] initWithArrangedSubviews:@[heading, cur]];
  head.spacing = 10;
  head.alignment = UIStackViewAlignmentCenter;
  UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[
    head, TKLabel(hint, 12.5, UIFontWeightRegular, TKMuted()), content]];
  inner.axis = UILayoutConstraintAxisVertical;
  inner.spacing = 8;
  inner.translatesAutoresizingMaskIntoConstraints = NO;
  [panel addSubview:inner];
  [NSLayoutConstraint activateConstraints:@[
    [inner.topAnchor constraintEqualToAnchor:panel.topAnchor constant:16],
    [inner.bottomAnchor constraintEqualToAnchor:panel.bottomAnchor constant:-16],
    [inner.leadingAnchor constraintEqualToAnchor:panel.leadingAnchor constant:16],
    [inner.trailingAnchor constraintEqualToAnchor:panel.trailingAnchor constant:-16],
  ]];
  return panel;
}
- (UIView *)accentPanel {
  NSMutableArray *dots = [NSMutableArray array];
  for (NSArray *accent in TKSettings.accents) {
    UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
    dot.backgroundColor = [TKSettings colorFromHex:accent[1]];
    dot.layer.cornerRadius = 19;
    dot.accessibilityIdentifier = accent[1];
    dot.accessibilityLabel = [accent[0] stringByAppendingString:@" accent"];
    if ([TKSettings.shared.accentHex isEqualToString:accent[1]]) {
      [dot setImage:TKSymbol(@"checkmark", 16) forState:UIControlStateNormal];
      dot.tintColor = TKOnFill(dot.backgroundColor);
      dot.layer.borderWidth = 2;
      dot.layer.borderColor = TKText().CGColor;
    }
    [dot.widthAnchor constraintEqualToConstant:38].active = YES;
    [dot.heightAnchor constraintEqualToConstant:38].active = YES;
    [dot addTarget:self action:@selector(accentTapped:) forControlEvents:UIControlEventTouchUpInside];
    [dots addObject:dot];
  }
  UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:dots];
  row.spacing = 8;
  row.distribution = UIStackViewDistributionEqualSpacing;
  return [self panelWithTitle:@"Accent colour" hint:@"Recolours the menu and TikTok instantly."
                      current:TKSettings.shared.accentName content:row];
}
- (UIView *)saturationPanel {
  UISlider *slider = [UISlider new];
  slider.minimumValue = 0;
  slider.maximumValue = 200;
  slider.value = TKSettings.shared.saturation;
  slider.tintColor = TKAccent();
  [slider addTarget:self action:@selector(saturationChanged:) forControlEvents:UIControlEventValueChanged];
  UIStackView *ends = [[UIStackView alloc] initWithArrangedSubviews:@[
    TKLabel(@"Mono", 11, UIFontWeightSemibold, TKFaint()),
    TKLabel(@"Normal", 11, UIFontWeightSemibold, TKFaint()),
    TKLabel(@"Loud", 11, UIFontWeightSemibold, TKFaint()),
  ]];
  ends.distribution = UIStackViewDistributionEqualSpacing;
  UIStackView *content = [[UIStackView alloc] initWithArrangedSubviews:@[slider, ends]];
  content.axis = UILayoutConstraintAxisVertical;
  return [self panelWithTitle:@"Saturation" hint:@"How loud the accent colour gets in TikTok."
                      current:[NSString stringWithFormat:@"%d%%", (int)TKSettings.shared.saturation]
                      content:content];
}
- (void)accentTapped:(UIButton *)sender {
  for (NSArray *accent in TKSettings.accents) {
    if ([accent[1] isEqualToString:sender.accessibilityIdentifier]) {
      TKSettings.shared.accentHex = accent[1];
      TKSettings.shared.accentName = accent[0];
    }
  }
  [self haptic];
  // Beta 11: accent writes now notify, so the Settings card and
  // TikTok-side accent colours update on menu close like any toggle.
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
  [self rebuild];
  [self toast:@"Accent applied"];
}
- (void)saturationChanged:(UISlider *)slider {
  TKSettings.shared.saturation = slider.value;
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
  for (UIView *view in self.stack.arrangedSubviews) {
    UILabel *label = (UILabel *)[self findView:@"panelCurrent" inView:view];
    if (label && [label.text hasSuffix:@"%"])
      label.text = [NSString stringWithFormat:@"%d%%", (int)slider.value];
  }
  for (UIView *view in self.stack.arrangedSubviews) {
    if ([view isKindOfClass:TKPreviewView.class])
      [(TKPreviewView *)view applySaturation:slider.value];
  }
}
- (void)backTapped {
  [self.navigationController popViewControllerAnimated:![self reduceMotion]];
}

- (NSDictionary *)findRow:(NSString *)key section:(NSDictionary **)outSection {
  NSArray *parts = [key componentsSeparatedByString:@"."];
  if (parts.count != 2) return nil;
  for (NSDictionary *section in TKData.sections) {
    if (![section[@"id"] isEqualToString:parts[0]]) continue;
    for (NSDictionary *row in section[@"rows"]) {
      if ([row[@"key"] isEqualToString:parts[1]]) {
        if (outSection) *outSection = section;
        return row;
      }
    }
  }
  return nil;
}

- (void)rowTapped:(UIButton *)sender {
  NSString *key = sender.accessibilityIdentifier;
  NSDictionary *section = nil;
  NSDictionary *row = [self findRow:key section:&section];
  if (!row) return;
  [self haptic];
  if ([row[@"type"] isEqualToString:@"t"]) {
    BOOL on = ![TKSettings.shared boolForKey:key];
    [TKSettings.shared setBool:on forKey:key];
    if ([key isEqualToString:@"fun.zeroGravity"] && on) {
      [self.navigationController popToRootViewControllerAnimated:![self reduceMotion]];
      TKMenuViewController *home = (TKMenuViewController *)self.navigationController.viewControllers.firstObject;
      dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.35 * NSEC_PER_SEC)),
                     dispatch_get_main_queue(), ^{
        [home rebuild];
        [home applyGravityAnimated:YES];
        [home toast:@"Zero gravity. Oops."];
      });
      return;
    }
    [self rebuild];
    if ([self restartRequiredForKey:key]) [self showRestartBanner];
  } else if ([row[@"type"] isEqualToString:@"p"]) {
    if ([key hasPrefix:@"appicon."]) [self appIconSheet:key row:row];
    else [self pickerSheet:key row:row];
  } else {
    [self actionTapped:key];
  }
}

- (void)pickerSheet:(NSString *)key row:(NSDictionary *)row {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:row[@"title"] subtitle:row[@"desc"]];
  NSMutableArray *rows = [NSMutableArray array];
  NSArray *options = row[@"options"];
  if ([key isEqualToString:@"font.family"] &&
      TKSettings.customFontFamilies.count)
    options = [options arrayByAddingObjectsFromArray:
        TKSettings.customFontFamilies];
  for (NSString *option in options) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityIdentifier = option;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
    [button addTarget:self action:@selector(pickerChosen:) forControlEvents:UIControlEventTouchUpInside];
    // Stash the settings key on the button via associated title label trick:
    button.accessibilityValue = key;
    BOOL selected = [[TKSettings.shared stringForKey:key] isEqualToString:option];
    if (selected) {
      button.backgroundColor = [TKAccent() colorWithAlphaComponent:0.10];
      button.layer.cornerRadius = 20;
      button.layer.cornerCurve = kCACornerCurveContinuous;
    }
    UILabel *optionLabel = TKLabel(option, 15.5, UIFontWeightBold, TKText());
    optionLabel.numberOfLines = 2;
    NSMutableArray *texts = [NSMutableArray arrayWithObject:optionLabel];
    if ([key isEqualToString:@"font.family"]) {
      // Preview each family in its own typeface, TikTok-style sample.
      UIFont *preview = [TKSettings bundledFontForFamily:option
                                                    size:17 bold:NO];
      if (!preview && [option isEqualToString:@"Rounded"]) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:17].fontDescriptor
            fontDescriptorWithDesign:UIFontDescriptorSystemDesignRounded];
        if (d) preview = [UIFont fontWithDescriptor:d size:17];
      } else if (!preview && [option isEqualToString:@"Mono"]) {
        preview = [UIFont monospacedSystemFontOfSize:17
                                              weight:UIFontWeightRegular];
      } else if (!preview && [option isEqualToString:@"Serif"]) {
        UIFontDescriptor *d = [[UIFont systemFontOfSize:17].fontDescriptor
            fontDescriptorWithDesign:UIFontDescriptorSystemDesignSerif];
        if (d) preview = [UIFont fontWithDescriptor:d size:17];
      }
      UILabel *sample = TKLabel(@"@dieu  No One Noticed #fyp", 17,
                                UIFontWeightRegular, TKMuted());
      if (preview) sample.font = preview;
      sample.numberOfLines = 1;
      [texts addObject:sample];
    }
    if ([key isEqualToString:@"appearance.themePack"]) {
      UILabel *sample = TKLabel(@"Tab bar · Following · For You · rail",
                                13, UIFontWeightSemibold, TKAccent());
      [texts addObject:sample];
    }
    if ([option isEqualToString:row[@"default"]])
      [texts addObject:TKLabel(@"Default", 12.5, UIFontWeightRegular, TKMuted())];
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:texts];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 1;
    TKSealView *seal = [TKSealView new];
    seal.on = selected;
    [seal setContentHuggingPriority:UILayoutPriorityRequired
                            forAxis:UILayoutConstraintAxisHorizontal];
    [seal setContentCompressionResistancePriority:UILayoutPriorityRequired
                                          forAxis:UILayoutConstraintAxisHorizontal];
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow
                            forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *inner = [[UIStackView alloc] initWithArrangedSubviews:@[text, seal]];
    inner.spacing = 12;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.userInteractionEnabled = NO;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [button addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.topAnchor constraintEqualToAnchor:button.topAnchor constant:10],
      [inner.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-10],
      [inner.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:12],
      [inner.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-12],
    ]];
    [rows addObject:button];
  }
  [sheet addGroup:rows];
  UIButton *cancel = [sheet bigButton:@"Cancel" style:1];
  [cancel addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)pickerChosen:(UIButton *)sender {
  NSString *key = sender.accessibilityValue;
  NSString *value = sender.accessibilityIdentifier;
  if ([key isEqualToString:@"appearance.themePack"])
    [TKSettings.shared applyThemePack:value];
  else
    [TKSettings.shared setString:value forKey:key];
  NSDictionary *row = [self findRow:key section:nil];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    // Beta 23: colour/theme/font apply instantly; only Default
    // tab shows the restart pill.
    if ([self restartRequiredForKey:key]) {
      [self showRestartBanner];
      [self toast:@"Restart TikTok to apply Default tab"];
    } else {
      [self toast:[NSString stringWithFormat:@"%@: %@", row[@"title"], value]];
    }
  }];
}
- (void)dismissSheet {
  // Beta 15: if the sheet already went away, dismissing self would
  // forward to the presenting VC and close the whole menu.
  if (!self.presentedViewController) return;
  [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)actionTapped:(NSString *)key {
  if ([key isEqualToString:@"export.exportSettings"]) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:TKSettings.shared.exportPayload
                                                   options:NSJSONWritingPrettyPrinted error:nil];
    NSURL *url = [NSURL fileURLWithPath:
        [NSTemporaryDirectory() stringByAppendingPathComponent:@"tokify-settings.json"]];
    [data writeToURL:url atomically:YES];
    UIActivityViewController *share =
        [[UIActivityViewController alloc] initWithActivityItems:@[url] applicationActivities:nil];
    [self presentViewController:share animated:YES completion:nil];
  } else if ([key isEqualToString:@"export.shareCode"]) {
    NSString *code = TKSettings.shared.shareCode;
    UIPasteboard.generalPasteboard.string = code;
    TKSheetViewController *sheet = [TKSheetViewController new];
    [sheet loadViewIfNeeded];
    [sheet addTitle:@"Share code"
           subtitle:@"Your whole setup in one code. Anyone can paste it into Import settings."];
    UILabel *codeLabel = TKLabel(code, 11.5, UIFontWeightRegular, TKAccent());
    codeLabel.font = [UIFont monospacedSystemFontOfSize:11.5 weight:UIFontWeightRegular];
    UIView *box = [self cardView:TKCard2() radius:18];
    codeLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [box addSubview:codeLabel];
    [NSLayoutConstraint activateConstraints:@[
      [codeLabel.topAnchor constraintEqualToAnchor:box.topAnchor constant:14],
      [codeLabel.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-14],
      [codeLabel.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:14],
      [codeLabel.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-14],
    ]];
    [sheet.stack addArrangedSubview:box];
    UIButton *copy = [sheet bigButton:@"Copy code" style:0];
    [copy addTarget:self action:@selector(shareCodeCopied) forControlEvents:UIControlEventTouchUpInside];
    UIButton *done = [sheet bigButton:@"Done" style:1];
    [done addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
    [self presentViewController:sheet animated:YES completion:nil];
    [self toast:@"Share code copied"];
  } else if ([key isEqualToString:@"export.importSettings"]) {
    [self importSheet];
  } else if ([key isEqualToString:@"export.reset"]) {
    TKSheetViewController *sheet = [TKSheetViewController new];
    [sheet loadViewIfNeeded];
    [sheet addTitle:@"Reset Tokify?"
           subtitle:@"Every toggle, accent and picker goes back to the defaults. "
                    "Export first if you want this setup back."];
    UIButton *reset = [sheet bigButton:@"Reset everything" style:2];
    [reset addTarget:self action:@selector(resetConfirmed) forControlEvents:UIControlEventTouchUpInside];
    UIButton *keep = [sheet bigButton:@"Keep my settings" style:1];
    [keep addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
    [self presentViewController:sheet animated:YES completion:nil];
  } else if ([key isEqualToString:@"feed.keywordList"]) {
    [self textEditorSheet:@"Keyword list"
        subtitle:@"One word per line, or comma separated. Videos whose caption "
                 "or author matches get skipped. Empty list filters nothing."
        defaultsKey:@"tokify.keywords"
        placeholder:@"spoiler, jumpscare"];
  } else if ([key isEqualToString:@"creator.draftNotesList"]) {
    if (![TKSettings.shared boolForKey:@"creator.draftNotes"]) {
      [self toast:@"Turn Draft notes on first"];
      return;
    }
    [self textEditorSheet:@"My draft notes"
        subtitle:@"Kept in Tokify for future you. TikTok does not expose its "
                 "drafts, so notes live here, not on the drafts themselves."
        defaultsKey:@"tokify.draftNotesList"
        placeholder:@"Draft idea: ..."];
  } else if ([key hasPrefix:@"presets."]) {
    NSString *name = [key substringFromIndex:@"presets.".length];
    if ([name isEqualToString:@"savePreset"]) {
      [TKSettings.shared saveCustomPreset];
      [self rebuild];
      [self toast:@"My preset saved"];
    } else if ([name isEqualToString:@"myPreset"] &&
               !TKSettings.shared.hasCustomPreset) {
      [self toast:@"No preset saved yet — tap Save my preset"];
    } else {
      BOOL appearanceChanged = [name isEqualToString:@"myPreset"]
          ? [TKSettings.shared applyCustomPreset]
          : [TKSettings.shared applyPreset:name];
      NSDictionary *row = [self findRow:key section:nil];
      [self rebuild];
      (void)appearanceChanged; // colour applies instantly now
      [self toast:[NSString stringWithFormat:@"%@ applied", row[@"title"]]];
    }
  } else if ([key isEqualToString:@"font.uploadFont"]) {
    self.pickingFont = YES;
    // Beta 25: UTTypeFont alone greys out many .ttf/.otf files in
    // Files (their types do not conform to public.font on device).
    // Name every font type explicitly, plus data as a fallback so
    // nothing is greyed out; validation rejects non-fonts by name.
    NSMutableArray<UTType *> *types = [NSMutableArray arrayWithObject:UTTypeFont];
    for (NSString *ext in @[@"ttf", @"otf", @"ttc"]) {
      UTType *type = [UTType typeWithFilenameExtension:ext];
      if (type && ![types containsObject:type]) [types addObject:type];
    }
    for (NSString *identifier in @[@"public.truetype-ttf-font",
                                   @"public.opentype-font",
                                   @"com.apple.truetype-collection-font"]) {
      UTType *type = [UTType typeWithIdentifier:identifier];
      if (type && ![types containsObject:type]) [types addObject:type];
    }
    [types addObject:UTTypeData];
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc]
            initForOpeningContentTypes:types];
    picker.delegate = self;
    picker.allowsMultipleSelection = YES;
    UIViewController *presenter = self.navigationController ?: self;
    while (presenter.presentedViewController)
      presenter = presenter.presentedViewController;
    [presenter presentViewController:picker animated:YES completion:nil];
  } else if ([key isEqualToString:@"font.manageFonts"]) {
    [self manageFontsSheet];
  } else if ([key isEqualToString:@"features.bookmarks"]) {
    [self bookmarksSheet];
  } else if ([key isEqualToString:@"feed.commentKeywords"]) {
    [self textEditorSheet:@"Highlight comments"
        subtitle:@"One word per line, or comma separated. Comments matching "
                 "light up in your accent. Empty list highlights nothing."
        defaultsKey:@"tokify.commentKeywords"
        placeholder:@"tokify, tutorial"];
  } else if ([key isEqualToString:@"feed.commentHideWords"]) {
    [self textEditorSheet:@"Hide comments with"
        subtitle:@"One word per line, or comma separated. Comments matching "
                 "are blanked out. Empty list hides nothing."
        defaultsKey:@"tokify.commentHideWords"
        placeholder:@"spam, crypto"];
  } else if ([key isEqualToString:@"hide.startScreenshot"]) {
    [[NSNotificationCenter defaultCenter]
        postNotificationName:@"tokify.startScreenshot" object:nil];
    [self toast:@"Screenshot mode — two-finger tap to exit"];
  } else if ([key isEqualToString:@"about.diagnostics"]) {
    [self diagnosticsSheet];
  } else if ([key isEqualToString:@"about.watchStats"]) {
    [self watchStatsSheet];
  } else if ([key isEqualToString:@"about.resetStats"]) {
    TKSheetViewController *sheet = [TKSheetViewController new];
    [sheet loadViewIfNeeded];
    [sheet addTitle:@"Reset watch stats?"
        subtitle:@"Videos, time, likes and longest session go back to zero. "
                 "This cannot be undone."];
    UIButton *reset = [sheet bigButton:@"Reset stats" style:2];
    [reset addTarget:self action:@selector(resetStatsConfirmed)
        forControlEvents:UIControlEventTouchUpInside];
    UIButton *keep = [sheet bigButton:@"Keep my stats" style:1];
    [keep addTarget:self action:@selector(dismissSheet)
        forControlEvents:UIControlEventTouchUpInside];
    [self presentViewController:sheet animated:YES completion:nil];
  } else if ([key isEqualToString:@"appearance.customAccent"]) {
    [self customAccentSheet];
  } else if ([key isEqualToString:@"feed.blockedCreators"]) {
    [self textEditorSheet:@"Creator blocklist"
        subtitle:@"One username per line, or comma separated. Their videos "
                 "never show in your feed. Empty list blocks nobody."
        defaultsKey:@"tokify.blockedCreators"
        placeholder:@"someuser, anotheruser"];
  } else if ([key isEqualToString:@"playback.clearSpeedMemory"]) {
    TKSheetViewController *sheet = [TKSheetViewController new];
    [sheet loadViewIfNeeded];
    [sheet addTitle:@"Clear speed memory?"
        subtitle:@"Every remembered creator speed is forgotten. "
                 "Playback goes back to your Playback speed setting."];
    UIButton *clear = [sheet bigButton:@"Clear speed memory" style:2];
    [clear addTarget:self action:@selector(clearSpeedMemoryConfirmed)
        forControlEvents:UIControlEventTouchUpInside];
    UIButton *keep = [sheet bigButton:@"Keep it" style:1];
    [keep addTarget:self action:@selector(dismissSheet)
        forControlEvents:UIControlEventTouchUpInside];
    [self presentViewController:sheet animated:YES completion:nil];
  } else if ([key isEqualToString:@"about.whatsNew"] || [key isEqualToString:@"about.replaySetup"]) {
    [TKMenuViewController presentWhatsNewFrom:self];
  } else if ([key isEqualToString:@"about.version"]) {
    [self toast:[NSString stringWithFormat:@"Tokify %@", TKSettings.versionLabel]];
  }
}

// ------------------------------------------------------- bookmarks / stats
- (NSString *)durationText:(double)seconds {
  if (!isfinite(seconds) || seconds < 0) seconds = 0;
  if (seconds > 86400.0 * 365) seconds = 86400.0 * 365;
  long long total = (long long)seconds;
  if (total < 60) return [NSString stringWithFormat:@"%llds", total];
  if (total < 3600)
    return [NSString stringWithFormat:@"%lldm", total / 60];
  return [NSString stringWithFormat:@"%lldh %lldm", total / 3600,
          (total % 3600) / 60];
}
- (void)diagnosticsSheet {
  NSString *text = TKFeaturesDiagnostics();
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Diagnostics"
      subtitle:@"What is actually firing right now. Screenshot this "
               "or copy it if something is not working."];
  UILabel *body = TKLabel(text, 14, UIFontWeightSemibold, TKText());
  body.font = [UIFont monospacedSystemFontOfSize:13.5
                                          weight:UIFontWeightRegular];
  UIView *box = [self cardView:TKCard2() radius:18];
  body.translatesAutoresizingMaskIntoConstraints = NO;
  [box addSubview:body];
  [NSLayoutConstraint activateConstraints:@[
    [body.topAnchor constraintEqualToAnchor:box.topAnchor constant:16],
    [body.bottomAnchor constraintEqualToAnchor:box.bottomAnchor constant:-16],
    [body.leadingAnchor constraintEqualToAnchor:box.leadingAnchor constant:16],
    [body.trailingAnchor constraintEqualToAnchor:box.trailingAnchor constant:-16],
  ]];
  [sheet.stack addArrangedSubview:box];
  if (TKFeaturesHasRecovery()) {
    UIButton *retry = [sheet bigButton:@"Turn paused group back on" style:0];
    [retry addTarget:self action:@selector(retryRecovery:)
        forControlEvents:UIControlEventTouchUpInside];
  }
  UIButton *copy = [sheet bigButton:@"Copy diagnostics" style:0];
  copy.accessibilityValue = text;
  [copy addTarget:self action:@selector(copyDiagnostics:)
      forControlEvents:UIControlEventTouchUpInside];
  UIButton *done = [sheet bigButton:@"Done" style:1];
  [done addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)retryRecovery:(UIButton *)sender {
  TKFeaturesRetryRecovery();
  [self toast:@"Paused group back on"];
  [self dismissSheet];
}
- (void)copyDiagnostics:(UIButton *)sender {
  UIPasteboard.generalPasteboard.string = sender.accessibilityValue;
  [self toast:@"Diagnostics copied"];
}
- (void)watchStatsSheet {
  NSDictionary *stats = TKSettings.shared.watchStats;
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Watch stats"
      subtitle:@"Counted on this phone only. Nothing is uploaded, and "
               "stats are not in export files or share codes."];
  NSArray *rowsData = @[
    @[@"Videos watched", [stats[@"videos"] stringValue]],
    @[@"Time in app", [self durationText:[stats[@"totalSeconds"] doubleValue]]],
    @[@"Likes given", [stats[@"likes"] stringValue]],
    @[@"Longest session",
      [self durationText:[stats[@"longestSeconds"] doubleValue]]],
  ];
  NSMutableArray *rows = [NSMutableArray array];
  for (NSArray *pair in rowsData) {
    UILabel *name = TKLabel(pair[0], 15.5, UIFontWeightBold, TKText());
    [name setContentHuggingPriority:UILayoutPriorityDefaultLow
                            forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *value = TKLabel(pair[1], 15.5, UIFontWeightHeavy, TKAccent());
    value.numberOfLines = 1;
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[name, value]];
    row.spacing = 12;
    row.alignment = UIStackViewAlignmentCenter;
    [row.heightAnchor constraintGreaterThanOrEqualToConstant:48].active = YES;
    [rows addObject:row];
  }
  [sheet addGroup:rows];
  UIButton *done = [sheet bigButton:@"Done" style:0];
  [done addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)resetStatsConfirmed {
  [TKSettings.shared resetStats];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:@"Watch stats reset"];
  }];
}
- (void)bookmarksSheet {
  NSArray<NSDictionary *> *bookmarks = TKSettings.shared.bookmarks;
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Bookmarks"
      subtitle:bookmarks.count
          ? @"Saved video links, newest first. Links only — Tokify never downloads."
          : @"Nothing saved yet. Turn on Features > Bookmark button and tap "
            "the chip on a video."];
  NSMutableArray *rows = [NSMutableArray array];
  [bookmarks enumerateObjectsUsingBlock:^(NSDictionary *bookmark,
                                           NSUInteger index, BOOL *stop) {
    NSString *author = bookmark[@"author"] ?: @"";
    NSString *caption = bookmark[@"caption"] ?: @"";
    NSString *note = bookmark[@"note"] ?: @"";
    NSString *link = bookmark[@"link"] ?: @"";
    NSMutableArray *texts = [NSMutableArray arrayWithObject:
        TKLabel(author.length ? [@"@" stringByAppendingString:author]
                              : @"Saved video",
                15.5, UIFontWeightBold, TKText())];
    if (caption.length)
      [texts addObject:TKLabel(caption, 12.5, UIFontWeightRegular, TKMuted())];
    if (note.length)
      [texts addObject:TKLabel(note, 12.5, UIFontWeightRegular, TKAccent())];
    if (!link.length)
      [texts addObject:TKLabel(@"Link unavailable for this one",
                               12.5, UIFontWeightRegular, TKFaint())];
    UIStackView *text = [[UIStackView alloc] initWithArrangedSubviews:texts];
    text.axis = UILayoutConstraintAxisVertical;
    text.spacing = 2;
    [text setContentHuggingPriority:UILayoutPriorityDefaultLow
                            forAxis:UILayoutConstraintAxisHorizontal];
    NSMutableArray *buttons = [NSMutableArray array];
    for (NSString *action in @[@"Open", @"Copy", @"Delete"]) {
      if ([action isEqualToString:@"Open"] && !link.length) continue;
      UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
      [button setTitle:action forState:UIControlStateNormal];
      button.titleLabel.font = TKFont(12.5, UIFontWeightBold);
      [button setTitleColor:[action isEqualToString:@"Delete"]
                                ? [TKSettings colorFromHex:@"#ff8a7a"]
                                : TKAccent()
                   forState:UIControlStateNormal];
      button.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
      button.layer.cornerRadius = 999;
      button.accessibilityIdentifier = [NSString stringWithFormat:@"%lu",
          (unsigned long)index];
      button.accessibilityValue = action;
      [button.heightAnchor constraintEqualToConstant:32].active = YES;
      [button addTarget:self action:@selector(bookmarkAction:)
          forControlEvents:UIControlEventTouchUpInside];
      [buttons addObject:button];
    }
    UIStackView *buttonRow =
        [[UIStackView alloc] initWithArrangedSubviews:buttons];
    buttonRow.spacing = 8;
    UIStackView *row = [[UIStackView alloc]
        initWithArrangedSubviews:@[text, buttonRow]];
    row.axis = UILayoutConstraintAxisVertical;
    row.spacing = 8;
    row.alignment = UIStackViewAlignmentLeading;
    [rows addObject:row];
  }];
  if (rows.count) [sheet addGroup:rows];
  if (bookmarks.count) {
    UIButton *clear = [sheet bigButton:@"Clear all bookmarks" style:2];
    [clear addTarget:self action:@selector(clearBookmarksTapped)
        forControlEvents:UIControlEventTouchUpInside];
  }
  UIButton *done = [sheet bigButton:@"Done" style:1];
  [done addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)bookmarkAction:(UIButton *)sender {
  NSUInteger index = (NSUInteger)[sender.accessibilityIdentifier integerValue];
  NSArray<NSDictionary *> *bookmarks = TKSettings.shared.bookmarks;
  if (index >= bookmarks.count) return;
  NSDictionary *bookmark = bookmarks[index];
  NSString *action = sender.accessibilityValue;
  if ([action isEqualToString:@"Delete"]) {
    [TKSettings.shared removeBookmarkAtIndex:index];
    [self dismissViewControllerAnimated:YES completion:^{
      [self rebuild];
      [self bookmarksSheet];
    }];
  } else if ([action isEqualToString:@"Copy"]) {
    NSString *link = bookmark[@"link"];
    if ([link isKindOfClass:NSString.class] && link.length) {
      UIPasteboard.generalPasteboard.string = link;
      [self toast:@"Link copied"];
    } else {
      [self toast:@"No link saved for this one"];
    }
  } else if ([action isEqualToString:@"Open"]) {
    NSURL *url = [NSURL URLWithString:bookmark[@"link"] ?: @""];
    if (url) [UIApplication.sharedApplication openURL:url options:@{}
                                    completionHandler:nil];
  }
}
- (void)clearBookmarksTapped {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Clear all bookmarks?"
      subtitle:@"Every saved link and note is deleted. This cannot be undone."];
  UIButton *clear = [sheet bigButton:@"Clear all bookmarks" style:2];
  [clear addTarget:self action:@selector(clearBookmarksConfirmed)
      forControlEvents:UIControlEventTouchUpInside];
  UIButton *keep = [sheet bigButton:@"Keep my bookmarks" style:1];
  [keep addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)clearBookmarksConfirmed {
  [TKSettings.shared clearBookmarks];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:@"Bookmarks cleared"];
  }];
}
- (void)clearSpeedMemoryConfirmed {
  [TKSettings.shared clearSpeedMemory];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:@"Speed memory cleared"];
  }];
}

- (void)shareCodeCopied {
  UIPasteboard.generalPasteboard.string = TKSettings.shared.shareCode;
  [self toast:@"Share code copied"];
}
- (void)resetConfirmed {
  [TKSettings.shared resetAll];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:@"Tokify reset to defaults"];
  }];
}
// Free-text editor sheet (keyword list, draft notes). Persists straight to
// NSUserDefaults under the given tokify.* key and notifies the feature
// layer through the usual settings-changed notification.
// Custom accent: hex entry with live swatch + recents. Invalid hex is
// rejected inline; nothing is applied until it parses as #RRGGBB.
- (void)customAccentSheet {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Custom accent"
      subtitle:@"Any hex colour. It overrides the theme pack accent "
               "until you reapply a pack."];
  UITextField *field = [UITextField new];
  field.text = TKSettings.shared.accentHex;
  field.placeholder = @"#ff6fb5";
  field.autocapitalizationType = UITextAutocapitalizationTypeNone;
  field.autocorrectionType = UITextAutocorrectionTypeNo;
  field.keyboardType = UIKeyboardTypeASCIICapable;
  field.textColor = TKText();
  field.font = [UIFont monospacedSystemFontOfSize:17 weight:UIFontWeightBold];
  field.backgroundColor = TKCard();
  field.layer.cornerRadius = 16;
  field.layer.borderWidth = 1;
  field.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.11].CGColor;
  field.accessibilityIdentifier = @"tkHexField";
  [field.heightAnchor constraintEqualToConstant:54].active = YES;
  UIView *swatch = [UIView new];
  swatch.backgroundColor = TKAccent();
  swatch.layer.cornerRadius = 16;
  swatch.accessibilityIdentifier = @"tkHexSwatch";
  [swatch.widthAnchor constraintEqualToConstant:64].active = YES;
  [field addTarget:self action:@selector(hexFieldChanged:)
      forControlEvents:UIControlEventEditingChanged];
  UIStackView *entry = [[UIStackView alloc]
      initWithArrangedSubviews:@[field, swatch]];
  entry.spacing = 10;
  [sheet.stack addArrangedSubview:entry];
  UILabel *error = TKLabel(@"", 12.5, UIFontWeightSemibold,
                           [TKSettings colorFromHex:@"#ff8a7a"]);
  error.accessibilityIdentifier = @"tkHexError";
  [sheet.stack addArrangedSubview:error];
  NSArray<NSString *> *recents = TKSettings.shared.accentRecents;
  if (recents.count) {
    [sheet.stack addArrangedSubview:
        TKLabel(@"RECENT", 11.5, UIFontWeightBold, TKFaint())];
    NSMutableArray *dots = [NSMutableArray array];
    for (NSString *hex in recents) {
      UIButton *dot = [UIButton buttonWithType:UIButtonTypeCustom];
      dot.backgroundColor = [TKSettings colorFromHex:hex];
      dot.layer.cornerRadius = 19;
      dot.accessibilityIdentifier = hex;
      dot.accessibilityLabel = [hex stringByAppendingString:@" accent"];
      [dot.widthAnchor constraintEqualToConstant:38].active = YES;
      [dot.heightAnchor constraintEqualToConstant:38].active = YES;
      [dot addTarget:self action:@selector(recentAccentTapped:)
          forControlEvents:UIControlEventTouchUpInside];
      [self addPressAnimation:dot];
      [dots addObject:dot];
    }
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:dots];
    row.spacing = 8;
    [sheet.stack addArrangedSubview:row];
  }
  UIButton *apply = [sheet bigButton:@"Apply accent" style:0];
  [apply addTarget:self action:@selector(customAccentApplied:)
      forControlEvents:UIControlEventTouchUpInside];
  UIButton *cancel = [sheet bigButton:@"Cancel" style:1];
  [cancel addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (UIView *)findView:(NSString *)identifier inView:(UIView *)view {
  if ([view.accessibilityIdentifier isEqualToString:identifier]) return view;
  for (UIView *sub in view.subviews) {
    UIView *found = [self findView:identifier inView:sub];
    if (found) return found;
  }
  return nil;
}
- (UIView *)findInPresented:(NSString *)identifier {
  __block UIView *found = nil;
  // Weak self-reference breaks the block's retain cycle; the strong local
  // `walk` keeps it alive for the whole synchronous traversal.
  __block void (^walk)(UIView *);
  __weak void (^weakWalk)(UIView *);
  walk = ^(UIView *view) {
    if (found) return;
    if ([view.accessibilityIdentifier isEqualToString:identifier]) {
      found = view;
      return;
    }
    for (UIView *sub in view.subviews) weakWalk(sub);
  };
  weakWalk = walk;
  walk(self.presentedViewController.view);
  return found;
}
- (void)hexFieldChanged:(UITextField *)field {
  UIView *swatch = [self findInPresented:@"tkHexSwatch"];
  UILabel *error = (UILabel *)[self findInPresented:@"tkHexError"];
  NSString *clean = [field.text stringByTrimmingCharactersInSet:
      NSCharacterSet.whitespaceAndNewlineCharacterSet];
  BOOL valid = [TKSettings.shared applyCustomAccentHexPreview:clean];
  if (valid) {
    swatch.backgroundColor = [TKSettings colorFromHex:
        [clean hasPrefix:@"#"] ? clean : [@"#" stringByAppendingString:clean]];
    error.text = @"";
  } else if (clean.length) {
    error.text = @"Use 6 hex digits, like #ff6fb5.";
  }
}
- (void)customAccentApplied:(UIButton *)sender {
  UITextField *field = (UITextField *)[self findInPresented:@"tkHexField"];
  UILabel *error = (UILabel *)[self findInPresented:@"tkHexError"];
  if (![TKSettings.shared applyCustomAccentHex:field.text ?: @""]) {
    error.text = @"That is not a hex colour. Use 6 hex digits, like #ff6fb5.";
    return;
  }
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:[NSString stringWithFormat:@"Accent %@ applied",
                 TKSettings.shared.accentHex]];
  }];
}
- (void)recentAccentTapped:(UIButton *)sender {
  if (![TKSettings.shared applyCustomAccentHex:sender.accessibilityIdentifier])
    return;
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:[NSString stringWithFormat:@"Accent %@ applied",
                 TKSettings.shared.accentHex]];
  }];
}

- (void)textEditorSheet:(NSString *)title subtitle:(NSString *)subtitle
            defaultsKey:(NSString *)defaultsKey
            placeholder:(NSString *)placeholder {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:title subtitle:subtitle];
  UITextView *text = [UITextView new];
  text.backgroundColor = TKCard();
  text.textColor = TKText();
  text.font = [UIFont systemFontOfSize:15];
  text.layer.cornerRadius = 18;
  text.layer.borderWidth = 1;
  text.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.11].CGColor;
  text.accessibilityIdentifier = @"tkEditorText";
  text.text = [NSUserDefaults.standardUserDefaults stringForKey:defaultsKey]
      ?: @"";
  // Placeholder is only a hint label; it is never saved as content.
  UILabel *hint = TKLabel(placeholder, 15, UIFontWeightRegular, TKFaint());
  hint.accessibilityIdentifier = @"tkEditorHint";
  hint.hidden = text.text.length > 0;
  hint.translatesAutoresizingMaskIntoConstraints = NO;
  [text addSubview:hint];
  [NSLayoutConstraint activateConstraints:@[
    [hint.topAnchor constraintEqualToAnchor:text.topAnchor constant:10],
    [hint.leadingAnchor constraintEqualToAnchor:text.leadingAnchor constant:12],
    [hint.trailingAnchor constraintLessThanOrEqualToAnchor:text.trailingAnchor constant:-12],
  ]];
  [text.heightAnchor constraintEqualToConstant:150].active = YES;
  [sheet.stack addArrangedSubview:text];
  UIButton *save = [sheet bigButton:@"Save" style:0];
  save.accessibilityIdentifier = defaultsKey;
  save.accessibilityValue = placeholder;
  [save addTarget:self action:@selector(textEditorSaved:)
      forControlEvents:UIControlEventTouchUpInside];
  UIButton *cancel = [sheet bigButton:@"Cancel" style:1];
  [cancel addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (UITextView *)findEditorTextView:(UIView *)view {
  if ([view.accessibilityIdentifier isEqualToString:@"tkEditorText"] &&
      [view isKindOfClass:UITextView.class])
    return (UITextView *)view;
  for (UIView *sub in view.subviews) {
    UITextView *found = [self findEditorTextView:sub];
    if (found) return found;
  }
  return nil;
}
- (void)textEditorSaved:(UIButton *)sender {
  UITextView *text = [self findEditorTextView:self.presentedViewController.view];
  if (!text) return; // never wipe stored text on a missing editor
  NSString *value = text.text ?: @"";
  if (value.length > 20000) value = [value substringToIndex:20000];
  if (!sender.accessibilityIdentifier.length) return;
  [NSUserDefaults.standardUserDefaults setObject:value
                                          forKey:sender.accessibilityIdentifier];
  [[NSNotificationCenter defaultCenter]
      postNotificationName:@"tokify.settingsChanged" object:nil];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:@"Saved"];
  }];
}

// App icon: iOS only allows alternate icons the app bundle already ships,
// and the shape can never change. List what TikTok actually declares; if
// it declares nothing usable, say so instead of silently doing nothing.
- (void)appIconSheet:(NSString *)key row:(NSDictionary *)row {
  NSDictionary *icons = [NSBundle.mainBundle
      objectForInfoDictionaryKey:@"CFBundleIcons"];
  NSDictionary *alternates = icons[@"CFBundleAlternateIcons"];
  NSArray<NSString *> *names =
      [alternates isKindOfClass:NSDictionary.class]
          ? [alternates.allKeys sortedArrayUsingSelector:@selector(compare:)]
          : @[];
  BOOL supported = UIApplication.sharedApplication.supportsAlternateIcons;
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  if (!supported || !names.count) {
    [sheet addTitle:row[@"title"]
        subtitle:@"TikTok does not ship alternate icons Tokify can switch "
                 "to, and iOS never lets an app change its icon shape. "
                 "This one is blocked by iOS, not by Tokify."];
    UIButton *done = [sheet bigButton:@"Got it" style:0];
    [done addTarget:self action:@selector(dismissSheet)
        forControlEvents:UIControlEventTouchUpInside];
    [self presentViewController:sheet animated:YES completion:nil];
    return;
  }
  [sheet addTitle:row[@"title"]
      subtitle:@"Icons TikTok itself ships. iOS will ask before switching. "
               "Icon shape cannot change on iOS."];
  NSMutableArray *rows = [NSMutableArray array];
  NSMutableArray<NSString *> *choices = [NSMutableArray arrayWithObject:@""];
  [choices addObjectsFromArray:names];
  NSString *current = UIApplication.sharedApplication.alternateIconName ?: @"";
  for (NSString *name in choices) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityIdentifier = name;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
    [button addTarget:self action:@selector(appIconChosen:)
        forControlEvents:UIControlEventTouchUpInside];
    TKSealView *seal = [TKSealView new];
    seal.on = [current isEqualToString:name];
    UILabel *nameLabel = TKLabel(name.length ? name : @"Classic (default)", 15.5,
                                 UIFontWeightBold, TKText());
    [nameLabel setContentHuggingPriority:UILayoutPriorityDefaultLow
                                 forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *inner = [[UIStackView alloc]
        initWithArrangedSubviews:@[nameLabel, seal]];
    inner.spacing = 12;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.userInteractionEnabled = NO;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [button addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.topAnchor constraintEqualToAnchor:button.topAnchor constant:10],
      [inner.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-10],
      [inner.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:12],
      [inner.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-12],
    ]];
    [rows addObject:button];
  }
  [sheet addGroup:rows];
  UIButton *cancel = [sheet bigButton:@"Cancel" style:1];
  [cancel addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)appIconChosen:(UIButton *)sender {
  NSString *name = sender.accessibilityIdentifier;
  [UIApplication.sharedApplication
      setAlternateIconName:name.length ? name : nil
          completionHandler:^(NSError *error) {
    dispatch_async(dispatch_get_main_queue(), ^{
      [self dismissViewControllerAnimated:YES completion:^{
        [self toast:error ? @"iOS refused that icon" : @"Icon switched"];
      }];
    });
  }];
}

- (void)importSheet {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"Import settings"
         subtitle:@"Bring in a tokify-settings.json file, or paste a TOKIFY- share code."];
  UIButton *file = [sheet bigButton:@"Choose file" style:1];
  [file addTarget:self action:@selector(importFileTapped) forControlEvents:UIControlEventTouchUpInside];
  [sheet.stack addArrangedSubview:TKLabel(@"OR PASTE A CODE", 11.5, UIFontWeightBold, TKFaint())];
  UITextView *text = [UITextView new];
  text.backgroundColor = TKCard();
  text.textColor = TKText();
  text.font = [UIFont monospacedSystemFontOfSize:12 weight:UIFontWeightRegular];
  text.layer.cornerRadius = 18;
  text.layer.borderWidth = 1;
  text.layer.borderColor = [UIColor colorWithWhite:1 alpha:0.11].CGColor;
  text.accessibilityIdentifier = @"importCodeText";
  [text.heightAnchor constraintEqualToConstant:92].active = YES;
  [sheet.stack addArrangedSubview:text];
  UIButton *importButton = [sheet bigButton:@"Import" style:0];
  importButton.accessibilityIdentifier = @"importCodeButton";
  [importButton addTarget:self action:@selector(importCodeTapped:) forControlEvents:UIControlEventTouchUpInside];
  UIButton *cancel = [sheet bigButton:@"Cancel" style:1];
  [cancel addTarget:self action:@selector(dismissSheet) forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)importFileTapped {
  UIDocumentPickerViewController *picker =
      [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeJSON]];
  picker.delegate = self;
  [self.presentedViewController presentViewController:picker animated:YES completion:nil];
}
- (void)manageFontsSheet {
  TKSheetViewController *sheet = [TKSheetViewController new];
  [sheet loadViewIfNeeded];
  [sheet addTitle:@"My uploaded fonts"
      subtitle:@"Fonts you added from Files. Deleting one removes "
               @"its files from Tokify."];
  NSArray<NSString *> *families = TKSettings.customFontFamilies;
  if (!families.count) {
    [sheet.stack addArrangedSubview:TKLabel(
        @"No uploaded fonts yet. Use Upload font to add a .ttf or .otf.",
        14, UIFontWeightRegular, TKMuted())];
  }
  NSMutableArray *rows = [NSMutableArray array];
  for (NSString *family in families) {
    UIButton *button = [UIButton buttonWithType:UIButtonTypeCustom];
    button.accessibilityIdentifier = family;
    [button.heightAnchor constraintGreaterThanOrEqualToConstant:56].active = YES;
    [button addTarget:self action:@selector(deleteFontTapped:)
        forControlEvents:UIControlEventTouchUpInside];
    UILabel *name = TKLabel(family, 16, UIFontWeightBold, TKText());
    UIFont *preview = [TKSettings bundledFontForFamily:family
                                                  size:16 bold:NO];
    if (preview) name.font = preview;
    UILabel *del = TKLabel(@"Delete", 13, UIFontWeightBold,
                           [TKSettings colorFromHex:@"#ff8a7a"]);
    UIStackView *inner = [[UIStackView alloc]
        initWithArrangedSubviews:@[name, del]];
    inner.spacing = 12;
    inner.alignment = UIStackViewAlignmentCenter;
    inner.userInteractionEnabled = NO;
    inner.translatesAutoresizingMaskIntoConstraints = NO;
    [button addSubview:inner];
    [NSLayoutConstraint activateConstraints:@[
      [inner.topAnchor constraintEqualToAnchor:button.topAnchor constant:10],
      [inner.bottomAnchor constraintEqualToAnchor:button.bottomAnchor constant:-10],
      [inner.leadingAnchor constraintEqualToAnchor:button.leadingAnchor constant:12],
      [inner.trailingAnchor constraintEqualToAnchor:button.trailingAnchor constant:-12],
    ]];
    [rows addObject:button];
  }
  if (rows.count) [sheet addGroup:rows];
  UIButton *done = [sheet bigButton:@"Done" style:1];
  [done addTarget:self action:@selector(dismissSheet)
      forControlEvents:UIControlEventTouchUpInside];
  [self presentViewController:sheet animated:YES completion:nil];
}
- (void)deleteFontTapped:(UIButton *)sender {
  NSString *family = sender.accessibilityIdentifier;
  BOOL removed = [TKSettings deleteCustomFontFamily:family];
  if (removed &&
      [[TKSettings.shared stringForKey:@"font.family"]
          isEqualToString:family])
    [TKSettings.shared setString:@"System" forKey:@"font.family"];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:removed
        ? [NSString stringWithFormat:@"%@ deleted", family]
        : @"Could not delete that font"];
  }];
}
// Beta 26: iCloud fonts (Dieu's minecraft_font.ttf had the cloud
// icon) may not be downloaded yet — reading them gives nothing and
// beta 22 failed silently. Start the download, wait, retry for up
// to ~30s, and always toast the outcome or the exact reason.
- (void)installPickedFonts:(NSArray<NSURL *> *)urls attempt:(NSInteger)attempt {
  NSMutableArray<NSURL *> *waiting = [NSMutableArray array];
  NSMutableArray<NSString *> *added = [NSMutableArray array];
  NSString *lastError = nil;
  for (NSURL *url in urls) {
    BOOL scoped = [url startAccessingSecurityScopedResource];
    NSNumber *isUbiquitous = nil;
    [url getResourceValue:&isUbiquitous
                   forKey:NSURLIsUbiquitousItemKey error:nil];
    NSString *status = nil;
    if (isUbiquitous.boolValue)
      [url getResourceValue:&status
          forKey:NSURLUbiquitousItemDownloadingStatusKey error:nil];
    BOOL downloaded = !isUbiquitous.boolValue || !status ||
        [status isEqualToString:NSURLUbiquitousItemDownloadingStatusCurrent];
    if (!downloaded && attempt < 30) {
      [NSFileManager.defaultManager
          startDownloadingUbiquitousItemAtURL:url error:nil];
      [waiting addObject:url];
      if (scoped) [url stopAccessingSecurityScopedResource];
      continue;
    }
    NSString *error = nil;
    NSString *family = [TKSettings installCustomFontAtURL:url
                                             errorMessage:&error];
    if (scoped) [url stopAccessingSecurityScopedResource];
    if (family && ![added containsObject:family]) [added addObject:family];
    if (error) lastError = error;
  }
  if (waiting.count) {
    if (attempt == 0)
      [self toast:@"Downloading that font from iCloud..."];
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC),
        dispatch_get_main_queue(), ^{
          [weakSelf installPickedFonts:urls attempt:attempt + 1];
        });
    return;
  }
  if (added.count)
    [TKSettings.shared setString:added.firstObject forKey:@"font.family"];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    [self toast:added.count
        ? [NSString stringWithFormat:@"Font added: %@. It is selected — "
            @"close the menu to see it in TikTok",
            [added componentsJoinedByString:@", "]]
        : lastError ?: @"That file is not a usable .ttf/.otf font"];
  }];
}
- (void)documentPicker:(UIDocumentPickerViewController *)controller
    didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
  if (self.pickingFont) {
    self.pickingFont = NO;
    [self installPickedFonts:urls attempt:0];
    return;
  }
  NSURL *url = urls.firstObject;
  if (!url) return;
  BOOL scoped = [url startAccessingSecurityScopedResource];
  // Beta 15: refuse huge files before reading them into memory.
  NSNumber *size = nil;
  [url getResourceValue:&size forKey:NSURLFileSizeKey error:nil];
  NSData *data = (size && size.longLongValue > 2000000)
      ? nil : [NSData dataWithContentsOfURL:url];
  if (scoped) [url stopAccessingSecurityScopedResource];
  id payload = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
  NSString *tabBefore = [TKSettings.shared stringForKey:@"features.defaultTab"];
  BOOL ok = [TKSettings.shared importPayload:payload];
  BOOL tabChanged = ok && ![tabBefore isEqualToString:
      [TKSettings.shared stringForKey:@"features.defaultTab"]];
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    if (tabChanged) [self showRestartBanner];
    [self toast:ok ? (tabChanged ? @"Imported — restart for Default tab"
                                  : @"Settings imported")
                   : @"That file is not a Tokify export"];
  }];
}
- (void)documentPickerWasCancelled:(UIDocumentPickerViewController *)controller {
  self.pickingFont = NO;
}
- (void)importCodeTapped:(UIButton *)sender {
  UITextView *text = nil;
  for (UIView *view in sender.superview.subviews)
    if ([view.accessibilityIdentifier isEqualToString:@"importCodeText"]) text = (UITextView *)view;
  // The text view lives in the sheet stack, two levels up from the button.
  if (!text) {
    for (UIView *view in self.presentedViewController.view.subviews) {
      for (UIView *sub in view.subviews) {
        if ([sub.accessibilityIdentifier isEqualToString:@"importCodeText"]) text = (UITextView *)sub;
        for (UIView *deep in sub.subviews)
          if ([deep.accessibilityIdentifier isEqualToString:@"importCodeText"]) text = (UITextView *)deep;
      }
    }
  }
  NSString *code = [text.text stringByTrimmingCharactersInSet:
      NSCharacterSet.whitespaceAndNewlineCharacterSet];
  if (!code.length) { [self toast:@"Paste a code first"]; return; }
  NSString *tabBefore = [TKSettings.shared stringForKey:@"features.defaultTab"];
  BOOL ok = [TKSettings.shared importShareCode:code];
  BOOL tabChanged = ok && ![tabBefore isEqualToString:
      [TKSettings.shared stringForKey:@"features.defaultTab"]];
  if (!ok) { [self toast:@"That code did not read"]; return; }
  [self dismissViewControllerAnimated:YES completion:^{
    [self rebuild];
    if (tabChanged) [self showRestartBanner];
    [self toast:tabChanged ? @"Imported — restart for Default tab"
                            : @"Settings imported"];
  }];
}

- (void)toast:(NSString *)message {
  UILabel *toast = TKLabel(message, 13.5, UIFontWeightBold, TKText());
  toast.backgroundColor = TKCard2();
  toast.layer.cornerRadius = 21;
  toast.layer.cornerCurve = kCACornerCurveContinuous;
  toast.layer.borderWidth = 1;
  toast.layer.borderColor = TKLine().CGColor;
  toast.clipsToBounds = YES;
  toast.textAlignment = NSTextAlignmentCenter;
  toast.numberOfLines = 0; // beta 17: never truncate
  toast.alpha = 0;
  toast.translatesAutoresizingMaskIntoConstraints = NO;
  [self.view addSubview:toast];
  [NSLayoutConstraint activateConstraints:@[
    [toast.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
    [toast.leadingAnchor constraintGreaterThanOrEqualToAnchor:self.view.leadingAnchor constant:24],
    [toast.trailingAnchor constraintLessThanOrEqualToAnchor:self.view.trailingAnchor constant:-24],
    [toast.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-84],
    [toast.heightAnchor constraintGreaterThanOrEqualToConstant:42],
  ]];
  [UIView animateWithDuration:0.25 animations:^{ toast.alpha = 1; } completion:^(BOOL done) {
    [UIView animateWithDuration:0.25 delay:1.9 options:0
                     animations:^{ toast.alpha = 0; }
                     completion:^(BOOL finished) { [toast removeFromSuperview]; }];
  }];
}

// Zero gravity: section cards fall/rotate apart, deterministic per index,
// with a floating Reset gravity pill — same as the mockup.
- (void)applyGravityAnimated:(BOOL)animated {
  if (!self.gravityReset) {
    self.gravityReset = [UIButton buttonWithType:UIButtonTypeCustom];
    [self.gravityReset setImage:TKSymbol(@"arrow.down.to.line", 17) forState:UIControlStateNormal];
    [self.gravityReset setTitle:@" Reset gravity" forState:UIControlStateNormal];
    self.gravityReset.titleLabel.font = TKFont(15, UIFontWeightHeavy);
    TKStylePill(self.gravityReset, TKAccent());
    self.gravityReset.translatesAutoresizingMaskIntoConstraints = NO;
    [self.gravityReset addTarget:self action:@selector(gravityResetTapped)
                forControlEvents:UIControlEventTouchUpInside];
    [self.view addSubview:self.gravityReset];
    [NSLayoutConstraint activateConstraints:@[
      [self.gravityReset.centerXAnchor constraintEqualToAnchor:self.view.centerXAnchor],
      [self.gravityReset.bottomAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.bottomAnchor constant:-84],
      [self.gravityReset.heightAnchor constraintEqualToConstant:50],
      [self.gravityReset.widthAnchor constraintEqualToConstant:190],
    ]];
  }
  self.gravityReset.hidden = NO;
  NSArray<UIView *> *cards = [self.cards copy];
  [cards enumerateObjectsUsingBlock:^(UIView *card, NSUInteger i, BOOL *stop) {
    double seed = sin(i * 127.1 + 311.7) * 43758.5453;
    double r1 = fabs(sin(seed + 74.7) * 10000); r1 -= floor(r1);
    double r2 = fabs(sin(seed + 149.4) * 10000); r2 -= floor(r2);
    double r3 = fabs(sin(seed + 224.1) * 10000); r3 -= floor(r3);
    CGFloat dx = (r1 - 0.5) * 56;
    CGFloat dy = 26 + r2 * 150;
    CGFloat rot = (r3 - 0.5) * 34 * M_PI / 180;
    CGAffineTransform fall = CGAffineTransformConcat(
        CGAffineTransformMakeRotation(rot), CGAffineTransformMakeTranslation(dx, dy));
    if (animated && ![self reduceMotion]) {
      __weak UIView *weakCard = card;
      [UIView animateWithDuration:1.15 delay:i * 0.035
           usingSpringWithDamping:0.72 initialSpringVelocity:0.4 options:0
                       animations:^{ weakCard.transform = fall; } completion:nil];
    } else {
      card.transform = fall;
    }
  }];
}
- (void)gravityResetTapped {
  [TKSettings.shared setBool:NO forKey:@"fun.zeroGravity"];
  self.gravityReset.hidden = YES;
  [UIView animateWithDuration:[self reduceMotion] ? 0 : 0.65 animations:^{
    for (UIView *card in self.cards) card.transform = CGAffineTransformIdentity;
  } completion:^(BOOL done) {
    [self rebuild];
    [self toast:@"Gravity is back"];
  }];
}
@end
