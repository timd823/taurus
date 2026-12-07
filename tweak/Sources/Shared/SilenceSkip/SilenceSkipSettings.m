// Mod Settings > Skip Silence. A header the way Apple heads a feature's page in Settings (its symbol on a tile,
// its name and a line on what it does), then a live meter of Spotify's output with the threshold marked on it,
// so the level chosen can be seen against the song playing, then the switches and what it has skipped.
#import <QuartzCore/QuartzCore.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SilenceSkip.h"

static const CGFloat kTile = 64, kBarHeight = 10;
// The meter's range, in dBFS, and how fast it falls back.
static const double kMeterFloor = -72, kFallPerTick = 1.2;
static const NSTimeInterval kMeterTick = 1.0 / 20;

static NSString *passedText(NSInteger seconds) {
    if (seconds < 60) return [NSString stringWithFormat:@"%ld s", (long)MAX(0, seconds)];
    NSInteger minutes = seconds / 60;
    if (minutes < 60) return [NSString stringWithFormat:@"%ld min", (long)minutes];
    return minutes % 60 ? [NSString stringWithFormat:@"%ld hr %ld min", (long)(minutes / 60), (long)(minutes % 60)]
                        : [NSString stringWithFormat:@"%ld hr", (long)(minutes / 60)];
}

static NSString *dbText(double db) {
    return [NSString stringWithFormat:@"%@%.0f dB", db < 0 ? @"−" : @"", fabs(db)];
}

#pragma mark - the header

@interface SGSilenceMeterView : UIView
@property (nonatomic) BOOL listening;
- (void)reload;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

@implementation SGSilenceMeterView {
    UIView *_tile, *_card, *_track, *_fill, *_tick;
    UIImageView *_glyph;
    UILabel *_title, *_text, *_caption, *_status, *_scale;
    NSTimer *_timer;
    double _shown;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _shown = kMeterFloor;
    _tile = [UIView new];
    _tile.backgroundColor = SGAccentMark();
    _tile.layer.cornerRadius = 15;
    _tile.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_tile];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"waveform.path.badge.minus"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:30 weight:UIImageSymbolWeightSemibold]]];
    _glyph.tintColor = SGOnAccent();
    _glyph.contentMode = UIViewContentModeCenter;
    [_tile addSubview:_glyph];
    _title = [UILabel new];
    _title.text = @"Skip Silence";
    _title.font = [UIFont systemFontOfSize:28 weight:UIFontWeightBold];
    _title.textColor = UIColor.whiteColor;
    _title.textAlignment = NSTextAlignmentCenter;
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    [self addSubview:_title];
    _text = [UILabel new];
    _text.text = @"Long silences in a song, at its end or before a hidden track, are passed over, so the music keeps going.";
    _text.font = [UIFont systemFontOfSize:15];
    _text.textColor = SGGrey();
    _text.textAlignment = NSTextAlignmentCenter;
    _text.numberOfLines = 0;
    [self addSubview:_text];

    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = 14;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.isAccessibilityElement = YES;
    _card.accessibilityLabel = @"Output level";
    [self addSubview:_card];
    _caption = [UILabel new];
    _caption.text = @"OUTPUT LEVEL";
    _caption.font = [UIFont systemFontOfSize:12 weight:UIFontWeightSemibold];
    _caption.textColor = SGGrey();
    [_card addSubview:_caption];
    _status = [UILabel new];
    _status.font = [UIFont systemFontOfSize:13 weight:UIFontWeightSemibold];
    _status.textAlignment = NSTextAlignmentRight;
    [_card addSubview:_status];
    _track = [UIView new];
    _track.backgroundColor = [UIColor colorWithWhite:1 alpha:0.12];
    _track.layer.cornerRadius = kBarHeight / 2;
    _track.clipsToBounds = YES;
    [_card addSubview:_track];
    _fill = [UIView new];
    _fill.layer.cornerRadius = kBarHeight / 2;
    [_track addSubview:_fill];
    _tick = [UIView new];
    _tick.backgroundColor = UIColor.whiteColor;
    _tick.layer.cornerRadius = 1;
    [_card addSubview:_tick];
    _scale = [UILabel new];
    _scale.font = [UIFont systemFontOfSize:12];
    _scale.textColor = SGGrey();
    [_card addSubview:_scale];
    [self reload];
    return self;
}

- (void)dealloc {
    [_timer invalidate];
}

- (void)setListening:(BOOL)listening {
    if (_listening == listening) return;
    _listening = listening;
    SGSilenceSkipSetMetering(listening);
    [_timer invalidate];
    _timer = nil;
    if (!listening) return;
    SGSilenceSkipTakePeakDB();
    __weak SGSilenceMeterView *weakSelf = self;
    _timer = [NSTimer timerWithTimeInterval:kMeterTick repeats:YES block:^(NSTimer *timer) { [weakSelf step]; }];
    [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
}

static CGFloat fractionOf(double db) {
    return (CGFloat)MIN(1, MAX(0, (db - kMeterFloor) / -kMeterFloor));
}

- (double)threshold {
    return SGSilenceSkipThresholdDB(SGSilenceSkipCurrentLevel());
}

- (void)reload {
    _scale.text = [NSString stringWithFormat:@"Silence below %@", dbText([self threshold])];
    [self step];
    [self setNeedsLayout];
}

- (void)step {
    double peak = _listening ? SGSilenceSkipTakePeakDB() : kMeterFloor;
    _shown = MAX(peak, _shown - kFallPerTick);
    BOOL on = SGFlag(SGKeySilenceSkip, NO);
    NSString *status = SGSilenceSkipStatus();
    _status.text = status;
    BOOL acting = on && ([status hasPrefix:@"Silence"] || [status hasPrefix:@"Finding"] || [status hasPrefix:@"Skipped"]);
    _status.textColor = acting ? SGAccentMark() : SGGrey();
    BOOL sound = _shown > [self threshold];
    _fill.backgroundColor = sound ? SGAccentMark() : [UIColor colorWithWhite:1 alpha:0.35];
    _card.accessibilityValue = [NSString stringWithFormat:@"%@, %@", _shown > kMeterFloor ? dbText(_shown) : @"silent", status];
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    CGRect track = _track.bounds;
    _fill.frame = CGRectMake(0, 0, track.size.width * fractionOf(_shown), track.size.height);
    [CATransaction commit];
}

- (CGFloat)textHeightForWidth:(CGFloat)width {
    return ceil([_text sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

- (CGFloat)heightForWidth:(CGFloat)width {
    CGFloat inner = width - self.layoutMargins.left - self.layoutMargins.right;
    return 12 + kTile + 14 + 34 + 6 + [self textHeightForWidth:inner - 24] + 20 + 96 + 12;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, left = self.layoutMargins.left, inner = width - left - self.layoutMargins.right;
    CGFloat y = 12;
    _tile.frame = CGRectMake((width - kTile) / 2, y, kTile, kTile);
    _glyph.frame = _tile.bounds;
    y += kTile + 14;
    _title.frame = CGRectMake(left, y, inner, 34);
    y += 34 + 6;
    CGFloat text = [self textHeightForWidth:inner - 24];
    _text.frame = CGRectMake(left + 12, y, inner - 24, text);
    y += text + 20;
    _card.frame = CGRectMake(left, y, inner, 96);
    CGFloat cardInner = inner - 32;
    _caption.frame = CGRectMake(16, 14, cardInner / 2, 18);
    _status.frame = CGRectMake(16 + cardInner / 2, 14, cardInner / 2, 18);
    _track.frame = CGRectMake(16, 44, cardInner, kBarHeight);
    CGFloat tickX = 16 + cardInner * fractionOf([self threshold]);
    _tick.frame = CGRectMake(tickX - 1, 44 - 5, 2, kBarHeight + 10);
    _scale.frame = CGRectMake(16, 64, cardInner, 18);
    [self step];
}

@end

#pragma mark - the page

@interface SGSilenceSkipPage : SGModPage
@property (nonatomic, strong) SGSilenceMeterView *meter;
@end

@implementation SGSilenceSkipPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.tableHeaderView = self.meter;
}

// The header keeps the height it is given, so it is sized here and handed back to the table only when that changes.
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    UITableView *table = self.tableView;
    CGFloat width = table.bounds.size.width;
    self.meter.layoutMargins = UIEdgeInsetsMake(0, table.layoutMargins.left, 0, table.layoutMargins.right);
    CGSize size = CGSizeMake(width, [self.meter heightForWidth:width]);
    if (CGSizeEqualToSize(self.meter.bounds.size, size)) return;
    self.meter.frame = (CGRect){CGPointZero, size};
    table.tableHeaderView = self.meter;
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    self.meter.listening = YES;
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];
    self.meter.listening = NO;
}

@end

static void confirmReset(void) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Reset Statistics?"
        message:@"The count of silences skipped and the time passed over start again from zero." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Reset" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGSetInt(SGKeySilenceSkipCount, 0);
        SGSetInt(SGKeySilenceSkipSaved, 0);
        [NSNotificationCenter.defaultCenter postNotificationName:SGSilenceSkipDidChangeNotification object:nil];
    }]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

UIViewController *SGSilenceSkipSettingsPage(void) {
    SGSilenceMeterView *meter = [SGSilenceMeterView new];
    __weak SGSilenceMeterView *weakMeter = meter;

    SGModRow *enabled = SGOptionRow(@"Skip Silence", nil, SGKeySilenceSkip);
    enabled.changed = ^(BOOL on) {
        SGSilenceSkipSettingsChanged();
        [weakMeter reload];
    };
    SGModRow *unavailable = SGWarningRow(@"Spotify's sound cannot be reached", @"Skip Silence cannot hear anything in this install", nil);
    unavailable.visible = ^BOOL { return !SGSilenceSkipAvailable(); };

    SGModRow *mode = SGChoiceRow(@"When Silence Is Found", nil, SGKeySilenceSkipMode, @[@"Find the Music", @"Play the Next Song"],
                                 SGSilenceSkipModeFindMusic);
    mode.choiceNotes = @[
        @"Listens ahead without being heard and plays from where the sound comes back, so a hidden track after a long pause still plays. The progress bar jumps ahead while it listens.",
        @"Moves straight on to the next song. A silence at the start of a song is still looked through to the music.",
    ];
    mode.waitsOn = SGKeySilenceSkip;
    mode.chosen = ^(NSInteger index) { SGSilenceSkipSettingsChanged(); };

    SGModRow *after = SGSliderRow(@"Skip After", @"How long a silence lasts before it is skipped", 1, 10, 1,
        ^double { return MIN(10, MAX(1, SGInt(SGKeySilenceSkipSeconds, 3))); },
        ^(double value) {
            SGSetInt(SGKeySilenceSkipSeconds, (NSInteger)llround(value));
            SGSilenceSkipSettingsChanged();
        },
        ^NSString *(double value) { return [NSString stringWithFormat:@"%.0f s", value]; });
    after.waitsOn = SGKeySilenceSkip;

    SGModRow *level = SGChoiceRow(@"Counts as Silence", nil, SGKeySilenceSkipLevel,
                                  @[@"Only True Silence", @"Near Silence", @"Very Quiet Parts"], SGSilenceSkipLevelNormal);
    level.choiceNotes = @[
        [NSString stringWithFormat:@"Below %@: only what is silent on purpose.", dbText(SGSilenceSkipThresholdDB(SGSilenceSkipLevelStrict))],
        [NSString stringWithFormat:@"Below %@: also the hiss of an old recording. Recommended.", dbText(SGSilenceSkipThresholdDB(SGSilenceSkipLevelNormal))],
        [NSString stringWithFormat:@"Below %@: also the quietest fade-outs and noises.", dbText(SGSilenceSkipThresholdDB(SGSilenceSkipLevelRelaxed))],
    ];
    level.waitsOn = SGKeySilenceSkip;
    level.chosen = ^(NSInteger index) {
        SGSilenceSkipSettingsChanged();
        [weakMeter reload];
    };

    SGModRow *skipped = SGStatRow(@"Silences Skipped", ^NSString *{ return @(MAX(0, SGInt(SGKeySilenceSkipCount, 0))).stringValue; });
    skipped.refreshOn = SGSilenceSkipDidChangeNotification;
    SGModRow *passed = SGStatRow(@"Silence Passed Over", ^NSString *{ return passedText(SGInt(SGKeySilenceSkipSaved, 0)); });
    passed.refreshOn = SGSilenceSkipDidChangeNotification;
    SGModRow *reset = SGActionRow(@"Reset Statistics", nil, ^{ confirmReset(); });

    NSArray<SGModSection *> *sections = @[
        SGNotedSection(nil, @[SGWithSymbol(enabled, @"waveform.path.badge.minus"), unavailable],
                       @"Songs only: episodes, audiobooks and ads keep their silences. Works under both looks and applies at once."),
        SGSection(nil, @[mode, after, level]),
        SGNotedSection(@"Statistics", @[skipped, passed, reset],
                       @"It listens to what this iPhone plays, so nothing is skipped while Spotify plays on another device."),
    ];
    SGSilenceSkipPage *page = [[SGSilenceSkipPage alloc] initWithTitle:@"Skip Silence" intro:nil sections:sections footer:nil];
    page.meter = meter;
    return page;
}
