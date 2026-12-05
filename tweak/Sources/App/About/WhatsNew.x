// What's new: after an update, the first time Home appears, a sheet with what changed since the version the
// user had, read from CHANGELOG.md's sections that the build embeds (scripts/whats-new.py). A fresh install has
// the welcome tour instead and only notes its version; the About page opens the sheet again at any time.
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "App/Onboarding/Onboarding.h"
#import "About.h"
#if __has_include("App/About/SGWhatsNewNotes.h")
#import "App/About/SGWhatsNewNotes.h"
#endif
#ifndef SG_WHATS_NEW_JSON
#define SG_WHATS_NEW_JSON @"[]"
#endif

static NSString *const kLastVersionKey = @"spotifyglass.whatsNew.lastVersion";
// Sections shown at most, for someone who skipped many builds.
static const NSUInteger kMostSections = 5;

static NSArray<NSDictionary *> *allSections(void) {
    static NSArray *sections;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSData *data = [SG_WHATS_NEW_JSON dataUsingEncoding:NSUTF8StringEncoding];
        id parsed = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        sections = [parsed isKindOfClass:NSArray.class] ? parsed : @[];
    });
    return sections;
}

static NSComparisonResult compareVersions(NSString *a, NSString *b) {
    return [a compare:b options:NSNumericSearch];
}

// The sections newer than `since` up to this build, newest first; just this build's without a `since`.
static NSArray<NSDictionary *> *sectionsSince(NSString *since) {
    NSString *current = @(SG_VERSION);
    NSMutableArray *picked = [NSMutableArray array];
    for (NSDictionary *section in allSections()) {
        NSString *version = section[@"version"];
        if (![version isKindOfClass:NSString.class]) continue;
        if (compareVersions(version, current) == NSOrderedDescending) continue;
        if (since.length ? compareVersions(version, since) != NSOrderedDescending : ![version isEqualToString:current]) continue;
        [picked addObject:section];
        if (picked.count == kMostSections) break;
    }
    return picked;
}

#pragma mark - the text

// A changelog line as read on the phone: no commit links, no Markdown marks, a capital first letter.
static NSString *plainLine(NSString *line) {
    static NSRegularExpression *commit, *link, *marks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        commit = [NSRegularExpression regularExpressionWithPattern:@"\\s*\\(\\[[0-9a-f]{7,40}\\]\\([^)]*\\)\\)" options:0 error:nil];
        link = [NSRegularExpression regularExpressionWithPattern:@"\\[([^\\]]+)\\]\\([^)]*\\)" options:0 error:nil];
        marks = [NSRegularExpression regularExpressionWithPattern:@"\\*\\*|__|`" options:0 error:nil];
    });
    NSRange all = NSMakeRange(0, line.length);
    line = [commit stringByReplacingMatchesInString:line options:0 range:all withTemplate:@""];
    line = [link stringByReplacingMatchesInString:line options:0 range:NSMakeRange(0, line.length) withTemplate:@"$1"];
    line = [marks stringByReplacingMatchesInString:line options:0 range:NSMakeRange(0, line.length) withTemplate:@""];
    line = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (line.length) line = [[[line substringToIndex:1] uppercaseString] stringByAppendingString:[line substringFromIndex:1]];
    return line;
}

static NSString *symbolForHeading(NSString *heading) {
    NSString *lower = heading.lowercaseString;
    if ([lower containsString:@"feature"]) return @"sparkles";
    if ([lower containsString:@"fix"]) return @"wrench.and.screwdriver";
    if ([lower containsString:@"perform"]) return @"speedometer";
    if ([lower containsString:@"break"]) return @"exclamationmark.triangle";
    return @"list.bullet";
}

static NSString *readableDate(NSString *date) {
    if (date.length != 10) return nil;
    NSDateFormatter *reader = [NSDateFormatter new];
    reader.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    reader.dateFormat = @"yyyy-MM-dd";
    NSDate *day = [reader dateFromString:date];
    if (!day) return nil;
    return [NSDateFormatter localizedStringFromDate:day dateStyle:NSDateFormatterMediumStyle timeStyle:NSDateFormatterNoStyle];
}

#pragma mark - the sheet

@interface SGWhatsNewController : UIViewController
@property (nonatomic, copy) NSArray<NSDictionary *> *sections;
@property (nonatomic, copy) NSString *previous;
@end

@implementation SGWhatsNewController

static UILabel *label(NSString *text, UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.text = text;
    label.font = font;
    label.textColor = color;
    label.numberOfLines = 0;
    label.adjustsFontForContentSizeCategory = YES;
    return label;
}

static UIFont *font(UIFontTextStyle style, UIFontWeight weight) {
    UIFont *base = [UIFont preferredFontForTextStyle:style];
    return [UIFontMetrics.defaultMetrics scaledFontForFont:[UIFont systemFontOfSize:base.pointSize weight:weight]];
}

- (UIView *)bullet:(NSString *)text {
    UILabel *dot = label(@"•", font(UIFontTextStyleBody, UIFontWeightBold), SGAccentMark());
    [dot setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UILabel *body = label(text, font(UIFontTextStyleSubheadline, UIFontWeightRegular), [UIColor colorWithWhite:1 alpha:0.82]);
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[dot, body]];
    row.alignment = UIStackViewAlignmentFirstBaseline;
    row.spacing = 10;
    return row;
}

- (UIView *)heading:(NSString *)text {
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithTextStyle:UIFontTextStyleHeadline scale:UIImageSymbolScaleMedium];
    UIImageView *icon = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:symbolForHeading(text) withConfiguration:config]];
    icon.tintColor = SGAccentMark();
    icon.contentMode = UIViewContentModeCenter;
    [icon setContentHuggingPriority:UILayoutPriorityRequired forAxis:UILayoutConstraintAxisHorizontal];
    UIStackView *row = [[UIStackView alloc] initWithArrangedSubviews:@[icon, label(text, font(UIFontTextStyleHeadline, UIFontWeightSemibold), UIColor.whiteColor)]];
    row.alignment = UIStackViewAlignmentCenter;
    row.spacing = 8;
    return row;
}

// One version: its name and day, then its paragraphs, headings and bullets on a card.
- (UIView *)card:(NSDictionary *)section {
    UIStackView *stack = [UIStackView new];
    stack.axis = UILayoutConstraintAxisVertical;
    stack.spacing = 10;
    NSString *version = section[@"version"];
    NSString *day = readableDate(section[@"date"]);
    [stack addArrangedSubview:label([NSString stringWithFormat:@"Taurus %@", version], font(UIFontTextStyleTitle3, UIFontWeightBold), UIColor.whiteColor)];
    if (day) {
        UILabel *when = label(day, font(UIFontTextStyleFootnote, UIFontWeightMedium), [UIColor colorWithWhite:1 alpha:0.5]);
        [stack addArrangedSubview:when];
        [stack setCustomSpacing:14 afterView:when];
    }
    NSString *body = [section[@"body"] isKindOfClass:NSString.class] ? section[@"body"] : @"";
    for (NSString *raw in [body componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!line.length) continue;
        if ([line hasPrefix:@"#"]) {
            NSString *title = plainLine([line stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"# "]]);
            UIView *heading = [self heading:title];
            if (stack.arrangedSubviews.count > 2) [stack setCustomSpacing:18 afterView:stack.arrangedSubviews.lastObject];
            [stack addArrangedSubview:heading];
        } else if ([line hasPrefix:@"* "] || [line hasPrefix:@"- "]) {
            [stack addArrangedSubview:[self bullet:plainLine([line substringFromIndex:2])]];
        } else {
            [stack addArrangedSubview:label(plainLine(line), font(UIFontTextStyleSubheadline, UIFontWeightRegular), [UIColor colorWithWhite:1 alpha:0.7])];
        }
    }
    UIView *card = [UIView new];
    card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    card.layer.cornerRadius = 22;
    card.layer.cornerCurve = kCACornerCurveContinuous;
    stack.translatesAutoresizingMaskIntoConstraints = NO;
    [card addSubview:stack];
    [NSLayoutConstraint activateConstraints:@[
        [stack.topAnchor constraintEqualToAnchor:card.topAnchor constant:18],
        [stack.bottomAnchor constraintEqualToAnchor:card.bottomAnchor constant:-18],
        [stack.leadingAnchor constraintEqualToAnchor:card.leadingAnchor constant:18],
        [stack.trailingAnchor constraintEqualToAnchor:card.trailingAnchor constant:-18],
    ]];
    return card;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    self.view.backgroundColor = UIColor.blackColor;

    UIScrollView *scroll = [UIScrollView new];
    scroll.alwaysBounceVertical = YES;
    scroll.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:scroll];

    UIStackView *content = [UIStackView new];
    content.axis = UILayoutConstraintAxisVertical;
    content.spacing = 16;
    content.translatesAutoresizingMaskIntoConstraints = NO;
    [scroll addSubview:content];

    UIImageSymbolConfiguration *big = [UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightSemibold];
    UIImageView *badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"sparkles" withConfiguration:big]];
    badge.tintColor = SGAccentMark();
    badge.contentMode = UIViewContentModeLeft;
    [content addArrangedSubview:badge];
    UILabel *title = label(@"What's new in Taurus", font(UIFontTextStyleLargeTitle, UIFontWeightBold), UIColor.whiteColor);
    [content addArrangedSubview:title];
    [content setCustomSpacing:6 afterView:title];
    NSString *current = @(SG_VERSION);
    NSString *subtitle = self.previous.length && ![self.previous isEqualToString:current]
        ? [NSString stringWithFormat:@"Taurus was updated from %@ to %@.", self.previous, current]
        : [NSString stringWithFormat:@"You're on Taurus %@.", current];
    UILabel *sub = label(subtitle, font(UIFontTextStyleBody, UIFontWeightRegular), [UIColor colorWithWhite:1 alpha:0.6]);
    [content addArrangedSubview:sub];
    [content setCustomSpacing:24 afterView:sub];
    for (NSDictionary *section in self.sections) [content addArrangedSubview:[self card:section]];
    if (!self.sections.count) {
        [content addArrangedSubview:label(@"This build came without its release notes.", font(UIFontTextStyleBody, UIFontWeightRegular), [UIColor colorWithWhite:1 alpha:0.7])];
    }

    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.title = @"Continue";
    config.baseBackgroundColor = SGAccentMark();
    config.baseForegroundColor = UIColor.blackColor;
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.contentInsets = NSDirectionalEdgeInsetsMake(15, 20, 15, 20);
    config.titleTextAttributesTransformer = ^NSDictionary *(NSDictionary *attributes) {
        NSMutableDictionary *changed = [attributes mutableCopy];
        changed[NSFontAttributeName] = font(UIFontTextStyleHeadline, UIFontWeightSemibold);
        return changed;
    };
    __weak SGWhatsNewController *weakSelf = self;
    UIButton *done = [UIButton buttonWithConfiguration:config primaryAction:[UIAction actionWithHandler:^(UIAction *action) {
        [weakSelf dismissViewControllerAnimated:YES completion:nil];
    }]];
    done.translatesAutoresizingMaskIntoConstraints = NO;
    [self.view addSubview:done];

    // The bottom of the text fades out under the button.
    UIView *foot = [UIView new];
    foot.userInteractionEnabled = NO;
    foot.translatesAutoresizingMaskIntoConstraints = NO;
    CAGradientLayer *shade = [CAGradientLayer layer];
    shade.colors = @[(id)[UIColor colorWithWhite:0 alpha:0].CGColor, (id)UIColor.blackColor.CGColor];
    shade.locations = @[@0, @0.45];
    [foot.layer addSublayer:shade];
    [self.view insertSubview:foot belowSubview:done];

    UILayoutGuide *safe = self.view.safeAreaLayoutGuide;
    [NSLayoutConstraint activateConstraints:@[
        [scroll.topAnchor constraintEqualToAnchor:self.view.topAnchor],
        [scroll.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [scroll.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [scroll.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [content.topAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.topAnchor constant:40],
        [content.bottomAnchor constraintEqualToAnchor:scroll.contentLayoutGuide.bottomAnchor constant:-120],
        [content.leadingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.leadingAnchor constant:22],
        [content.trailingAnchor constraintEqualToAnchor:scroll.frameLayoutGuide.trailingAnchor constant:-22],
        [done.leadingAnchor constraintEqualToAnchor:safe.leadingAnchor constant:22],
        [done.trailingAnchor constraintEqualToAnchor:safe.trailingAnchor constant:-22],
        [done.bottomAnchor constraintEqualToAnchor:safe.bottomAnchor constant:-12],
        [foot.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [foot.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [foot.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
        [foot.topAnchor constraintEqualToAnchor:done.topAnchor constant:-40],
    ]];
    objc_setAssociatedObject(foot, @selector(viewDidLoad), shade, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    for (UIView *view in self.view.subviews) {
        CAGradientLayer *shade = objc_getAssociatedObject(view, @selector(viewDidLoad));
        if (!shade) continue;
        [CATransaction begin];
        [CATransaction setDisableActions:YES];
        shade.frame = view.bounds;
        [CATransaction commit];
    }
}

@end

#pragma mark - showing it

static void present(NSArray<NSDictionary *> *sections, NSString *previous) {
    UIViewController *top = SGTopController();
    // Presenting from an alert or over the tour lands nowhere; it waits for them to go.
    if (!top || [top isKindOfClass:UIAlertController.class] || SGOnboardingShowing()) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ present(sections, previous); });
        return;
    }
    if ([top isKindOfClass:SGWhatsNewController.class]) return;
    SGWhatsNewController *sheet = [SGWhatsNewController new];
    sheet.sections = sections;
    sheet.previous = previous;
    sheet.modalPresentationStyle = UIModalPresentationPageSheet;
    sheet.sheetPresentationController.prefersGrabberVisible = YES;
    sheet.sheetPresentationController.preferredCornerRadius = 28;
    [top presentViewController:sheet animated:YES completion:nil];
}

void SGShowWhatsNew(void) {
    NSArray *sections = sectionsSince(nil);
    if (!sections.count && allSections().count) sections = @[allSections().firstObject];
    present(sections, nil);
}

// Once per new version: what changed since the version last opened. A fresh install has the tour and only
// notes its version; an update from a build before this sheet shows this build's section alone.
static void showIfUpdated(void) {
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;
    NSString *current = @(SG_VERSION);
    NSString *last = [store stringForKey:kLastVersionKey];
    if ([last isEqualToString:current]) return;
    [store setObject:current forKey:kLastVersionKey];
    if (!last && !SGFlag(SGKeyOnboardingSeen, NO)) return;
    if (last && compareVersions(current, last) != NSOrderedDescending) return;
    NSArray *sections = sectionsSince(last);
    SGLog(@"what's new: %@ -> %@, %lu section(s)", last ?: @"before the sheet", current, (unsigned long)sections.count);
    if (sections.count) present(sections, last);
}

%hook _TtC19Home_FunkisPageImpl20FunkisViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ showIfUpdated(); });
    });
}
%end

%ctor {
    %init;
}
