#import "TKData.h"
@implementation TKData
+ (NSArray<NSDictionary *> *)sections {
  static NSArray *sections;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    sections = @[
      @{@"id":@"features",@"title":@"Features",@"desc":@"scroll, confirm, copy",@"icon":@"square.grid.2x2",@"isNew":@NO,@"sub":@"The everyday stuff, tuned the way you like it.",@"rows":@[
        @{@"key":@"autoScroll",@"title":@"Auto-scroll",@"desc":@"moves to the next video when one ends",@"icon":@"arrow.up.arrow.down",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"progressBar",@"title":@"Progress bar",@"desc":@"a scrub bar on every video, in accent",@"icon":@"slider.horizontal.3",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"confirmLike",@"title":@"Confirm like",@"desc":@"ask before a like goes through",@"icon":@"heart",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"confirmFollow",@"title":@"Confirm follow",@"desc":@"ask before following someone",@"icon":@"person.badge.plus",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"copyDesc",@"title":@"Copy description",@"desc":@"long-press any caption to copy it",@"icon":@"doc.on.doc",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"safariLinks",@"title":@"Open links in Safari",@"desc":@"links leave the app instead of the in-app browser",@"icon":@"safari",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"defaultTab",@"title":@"Default tab",@"desc":@"where Tokify opens",@"icon":@"house",@"type":@"p",@"default":@"For You",@"options":@[@"Following",@"For You",@"Profile"]},
        @{@"key":@"noPullRefresh",@"title":@"Disable pull-to-refresh",@"desc":@"pulling down stops reloading the feed",@"icon":@"arrow.clockwise",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"exactCounts",@"title":@"Exact counts",@"desc":@"12,408 likes instead of 12.4K",@"icon":@"number",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"showDate",@"title":@"Show upload date",@"desc":@"how long ago it was posted, by the username",@"icon":@"doc.text",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"appearance",@"title":@"Appearance",@"desc":@"accent, tab bar, profile",@"icon":@"paintpalette",@"isNew":@YES,@"sub":@"Pick an accent and watch the whole app follow.",@"rows":@[
        @{@"key":@"coloursAccent",@"title":@"TikTok colours in accent",@"desc":@"likes, follow, story ring — in accent",@"icon":@"drop",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"bgAccent",@"title":@"Backgrounds in accent",@"desc":@"backgrounds and buttons take the accent too",@"icon":@"photo",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"capsuleTabs",@"title":@"Feed tabs on a capsule",@"desc":@"Following / For You on a floating pill",@"icon":@"capsule",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"newTabBar",@"title":@"New tab bar",@"desc":@"floating capsule, the tab opens under it",@"icon":@"dock.rectangle",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"adaptive",@"title":@"Adaptive interface",@"desc":@"colours flow with the video on screen",@"icon":@"circle.lefthalf.filled",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"captionSize",@"title":@"Caption size",@"desc":@"how big video captions render",@"icon":@"textformat.size",@"type":@"p",@"default":@"Default",@"options":@[@"Small",@"Default",@"Large",@"Extra large"]},
        @{@"key":@"buttonOpacity",@"title":@"Button opacity",@"desc":@"the right rail, faded to taste",@"icon":@"circle.righthalf.filled",@"type":@"p",@"default":@"100%",@"options":@[@"60%",@"80%",@"100%"]},
      ]},
      @{@"id":@"playback",@"title":@"Playback",@"desc":@"speed, loop, gestures",@"icon":@"play.circle",@"isNew":@NO,@"sub":@"How videos play, loop and respond to your thumb.",@"rows":@[
        @{@"key":@"speed",@"title":@"Playback speed",@"desc":@"the speed every video starts at",@"icon":@"gauge",@"type":@"p",@"default":@"1x",@"options":@[@"0.5x",@"0.75x",@"1x",@"1.25x",@"1.5x",@"2x"]},
        @{@"key":@"loop",@"title":@"Loop video",@"desc":@"keep the current video going",@"icon":@"repeat",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"holdSpeed",@"title":@"Hold for 2x",@"desc":@"press and hold to speed up, release to go back",@"icon":@"bolt",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"sleepTimer",@"title":@"Sleep timer",@"desc":@"Tokify closes itself after a while",@"icon":@"bell",@"type":@"p",@"default":@"Off",@"options":@[@"Off",@"15 min",@"30 min",@"60 min"]},
        @{@"key":@"startMuted",@"title":@"Start muted",@"desc":@"open quiet, tap for sound",@"icon":@"speaker.slash",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"seekGestures",@"title":@"Seek gestures",@"desc":@"double-tap the sides to skip",@"icon":@"forward.fill",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"volumeGesture",@"title":@"Volume gesture",@"desc":@"slide the right edge for volume",@"icon":@"speaker.wave.2",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"feed",@"title":@"Feed",@"desc":@"hide LIVE, filters, comments",@"icon":@"square.3.layers.3d",@"isNew":@NO,@"sub":@"Shape the For You page around what you actually watch.",@"rows":@[
        @{@"key":@"hideLive",@"title":@"Hide LIVE",@"desc":@"no live streams in the feed",@"icon":@"dot.radiowaves.left.and.right",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"hideShop",@"title":@"Hide Shop",@"desc":@"the shop tab and product cards, gone",@"icon":@"bag",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"hideSuggested",@"title":@"Hide suggested accounts",@"desc":@"no more \"people you may know\" cards",@"icon":@"person.badge.plus",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"keywordFilter",@"title":@"Keyword filter",@"desc":@"videos matching your words get skipped",@"icon":@"line.3.horizontal.decrease.circle",@"type":@"p",@"default":@"3 words",@"options":@[@"Off",@"3 words",@"10 words",@"Custom list"]},
        @{@"key":@"keywordList",@"title":@"Keyword list",@"desc":@"your words, comma separated",@"icon":@"list.bullet",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"translucentComments",@"title":@"Translucent comments",@"desc":@"see the video through the comment sheet",@"icon":@"bubble.left",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"commentSize",@"title":@"Comment text size",@"desc":@"bigger or smaller comment text",@"icon":@"textformat.size",@"type":@"p",@"default":@"Default",@"options":@[@"Small",@"Default",@"Large"]},
      ]},
      @{@"id":@"avatar",@"title":@"Avatar",@"desc":@"shape, outline, rings",@"icon":@"person",@"isNew":@NO,@"sub":@"Profile pictures, your shape and your colours.",@"rows":@[
        @{@"key":@"shape",@"title":@"Avatar shape",@"desc":@"every profile picture, everywhere",@"icon":@"hexagon",@"type":@"p",@"default":@"Circle",@"options":@[@"Circle",@"Squircle",@"Hexagon",@"Rounded square"]},
        @{@"key":@"outline",@"title":@"Outline",@"desc":@"a clean edge around avatars",@"icon":@"circle.dashed",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"ringColour",@"title":@"Story ring colour",@"desc":@"story rings in your accent",@"icon":@"circle.circle",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"savePfp",@"title":@"Save profile picture",@"desc":@"long-press a profile pic to save it",@"icon":@"square.and.arrow.down",@"type":@"t",@"default":@YES,@"options":@[]},
      ]},
      @{@"id":@"privacy",@"title":@"Privacy",@"desc":@"app lock, streamer mode",@"icon":@"shield",@"isNew":@NO,@"sub":@"Keep your account yours, on screen and off.",@"rows":@[
        @{@"key":@"appLock",@"title":@"App lock",@"desc":@"Face ID before Tokify opens",@"icon":@"lock",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"streamer",@"title":@"Streamer mode",@"desc":@"hides your name and notifications on screen",@"icon":@"video",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"confirmShare",@"title":@"Confirm share",@"desc":@"ask before anything gets shared",@"icon":@"square.and.arrow.up",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"hideSwitcher",@"title":@"Hide in app switcher",@"desc":@"a blank card instead of your feed",@"icon":@"square.on.square",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"fun",@"title":@"Fun",@"desc":@"zero gravity, likes, motion",@"icon":@"sparkles",@"isNew":@YES,@"sub":@"No reason. Just because it can.",@"rows":@[
        @{@"key":@"zeroGravity",@"title":@"Zero gravity",@"desc":@"the menu falls apart. you were warned",@"icon":@"arrow.down.to.line",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"likeAnim",@"title":@"Like animation",@"desc":@"what a double-tap throws on screen",@"icon":@"heart",@"type":@"p",@"default":@"Cookie",@"options":@[@"Cookie",@"Burst",@"Stars",@"Classic"]},
        @{@"key":@"motionBlur",@"title":@"Motion blur",@"desc":@"scrolling smears, in a good way",@"icon":@"wind",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"promotion",@"title":@"ProMotion 120Hz",@"desc":@"force 120 frames a second",@"icon":@"bolt",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"myname",@"title":@"My name",@"desc":@"name colour, gradient, badge",@"icon":@"textformat.abc",@"isNew":@NO,@"sub":@"Your name, styled — on your screen, your way.",@"rows":@[
        @{@"key":@"nameColour",@"title":@"Name colour",@"desc":@"the colour your username renders in",@"icon":@"drop",@"type":@"p",@"default":@"Accent",@"options":@[@"Accent",@"White",@"Pink",@"Cyan",@"Gold"]},
        @{@"key":@"gradientName",@"title":@"Gradient name",@"desc":@"your name fades through the accent",@"icon":@"waveform",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"nameBadge",@"title":@"Name badge",@"desc":@"a little Tokify badge by your name",@"icon":@"rosette",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"creator",@"title":@"Creator",@"desc":@"hashtags, templates, drafts",@"icon":@"pencil",@"isNew":@YES,@"sub":@"Posting tools for people who post a lot.",@"rows":@[
        @{@"key":@"hashtagSets",@"title":@"Hashtag sets",@"desc":@"saved sets, one tap to drop in",@"icon":@"number",@"type":@"p",@"default":@"3 sets",@"options":@[@"Off",@"3 sets",@"8 sets",@"Unlimited"]},
        @{@"key":@"captionTemplates",@"title":@"Caption templates",@"desc":@"start from a caption you wrote once",@"icon":@"doc.text",@"type":@"p",@"default":@"2 templates",@"options":@[@"Off",@"2 templates",@"6 templates"]},
        @{@"key":@"draftNotes",@"title":@"Draft notes",@"desc":@"a note on every draft, so future you knows",@"icon":@"note.text",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"draftNotesList",@"title":@"My draft notes",@"desc":@"notes for future you, kept in Tokify",@"icon":@"square.and.pencil",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"uploadReminder",@"title":@"Upload reminder",@"desc":@"a nudge when a draft sits too long",@"icon":@"bell",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"font",@"title":@"Font",@"desc":@"family and size",@"icon":@"textformat",@"isNew":@NO,@"sub":@"The typeface the whole app speaks in.",@"rows":@[
        @{@"key":@"family",@"title":@"Font family",@"desc":@"menus, captions, comments — all of it",@"icon":@"textformat",@"type":@"p",@"default":@"System",@"options":@[@"System",@"Rounded",@"Mono",@"Serif"]},
        @{@"key":@"textSize",@"title":@"Text size",@"desc":@"one size up or down, everywhere",@"icon":@"textformat.size",@"type":@"p",@"default":@"Default",@"options":@[@"Small",@"Default",@"Large",@"Extra large"]},
        @{@"key":@"boldCaptions",@"title":@"Bold captions",@"desc":@"captions that hold their own on video",@"icon":@"bold",@"type":@"t",@"default":@YES,@"options":@[]},
      ]},
      @{@"id":@"appicon",@"title":@"App icon",@"desc":@"the Home Screen icon",@"icon":@"app",@"isNew":@NO,@"sub":@"What Tokify looks like before you even open it.",@"rows":@[
        @{@"key":@"iconStyle",@"title":@"Icon style",@"desc":@"the look of the Home Screen icon",@"icon":@"app",@"type":@"p",@"default":@"Classic",@"options":@[@"Classic",@"Accent",@"Mono",@"Inverted"]},
        @{@"key":@"iconShape",@"title":@"Icon shape",@"desc":@"squircle, circle, or somewhere between",@"icon":@"square.dashed",@"type":@"p",@"default":@"Squircle",@"options":@[@"Squircle",@"Circle",@"Rounded square"]},
      ]},
      @{@"id":@"hide",@"title":@"Hide interface",@"desc":@"clean mode, rails, tabs",@"icon":@"eye.slash",@"isNew":@NO,@"sub":@"Strip the chrome until it is just the video.",@"rows":@[
        @{@"key":@"cleanMode",@"title":@"Clean mode",@"desc":@"long-press to hide everything at once",@"icon":@"sparkles",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"hideTabs",@"title":@"Hide top tabs",@"desc":@"Following / For You, out of the way",@"icon":@"capsule",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"hideRail",@"title":@"Hide right rail",@"desc":@"like, comment and share, hidden",@"icon":@"list.bullet",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"hideCaption",@"title":@"Hide caption",@"desc":@"no username, no caption, just video",@"icon":@"captions.bubble",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"animations",@"title":@"Animations",@"desc":@"bounce, stagger, motion",@"icon":@"waveform",@"isNew":@NO,@"sub":@"How things move when you touch them.",@"rows":@[
        @{@"key":@"buttonBounce",@"title":@"Button bounce",@"desc":@"buttons spring back when tapped",@"icon":@"arrow.up.and.down",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"followAnim",@"title":@"Follow animation",@"desc":@"the plus becomes a check, with feeling",@"icon":@"person.badge.plus",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"listStagger",@"title":@"List stagger",@"desc":@"rows cascade in instead of appearing",@"icon":@"list.bullet",@"type":@"t",@"default":@NO,@"options":@[]},
        @{@"key":@"haptics",@"title":@"Haptic feedback",@"desc":@"a tap you can feel on every like and follow",@"icon":@"arrow.up.and.down",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"reduceMotion",@"title":@"Reduce motion",@"desc":@"calm everything down",@"icon":@"wind",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"accessibility",@"title":@"Accessibility",@"desc":@"captions, contrast, targets",@"icon":@"accessibility",@"isNew":@NO,@"sub":@"Easier to read, easier to tap.",@"rows":@[
        @{@"key":@"captionsAlways",@"title":@"Captions always on",@"desc":@"auto captions on every video",@"icon":@"captions.bubble",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"highContrast",@"title":@"High contrast text",@"desc":@"stronger text over busy video",@"icon":@"circle.lefthalf.filled",@"type":@"t",@"default":@YES,@"options":@[]},
        @{@"key":@"bigTargets",@"title":@"Bigger tap targets",@"desc":@"taller rows, more room for thumbs",@"icon":@"scope",@"type":@"t",@"default":@NO,@"options":@[]},
      ]},
      @{@"id":@"export",@"title":@"Export and import",@"desc":@"settings files and codes",@"icon":@"arrow.left.arrow.right",@"isNew":@NO,@"sub":@"Take your setup with you, or send it to a friend.",@"rows":@[
        @{@"key":@"exportSettings",@"title":@"Export settings",@"desc":@"download tokify-settings.json",@"icon":@"square.and.arrow.up",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"shareCode",@"title":@"Copy share code",@"desc":@"one code that carries your whole setup",@"icon":@"chevron.left.forwardslash.chevron.right",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"importSettings",@"title":@"Import settings",@"desc":@"from a file, or a pasted code",@"icon":@"square.and.arrow.down",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"reset",@"title":@"Reset Tokify",@"desc":@"every setting back to the defaults",@"icon":@"trash",@"type":@"a",@"default":@"",@"options":@[]},
      ]},
      @{@"id":@"about",@"title":@"About",@"desc":@"version, what's new",@"icon":@"rosette",@"isNew":@NO,@"sub":@"Tokify 1.0.0, beta 3. Built by Dieu.",@"rows":@[
        @{@"key":@"whatsNew",@"title":@"What's new",@"desc":@"the highlights for this version",@"icon":@"sparkles",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"version",@"title":@"Version",@"desc":@"the build you are running",@"icon":@"rosette",@"type":@"a",@"default":@"",@"options":@[]},
        @{@"key":@"replaySetup",@"title":@"Replay setup",@"desc":@"see the first-load sheet again",@"icon":@"arrow.clockwise",@"type":@"a",@"default":@"",@"options":@[]},
      ]},
    ];
  });
  return sections;
}
@end
