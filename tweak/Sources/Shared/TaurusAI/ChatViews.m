#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Queues/SGQueueViews.h"
#import "ChatViews.h"

const CGFloat SGAIMargin = 16;
static const CGFloat kRow = 58, kCardHead = 104, kCardFoot = 8, kShowAll = 44, kFirst = 5, kChip = 38, kChipGap = 8;

static UIColor *quiet(void) {
    return [UIColor colorWithWhite:1 alpha:0.6];
}

static UIFont *textFont(void) {
    return [UIFont systemFontOfSize:16];
}

static UIFont *chipFont(void) {
    return [UIFont systemFontOfSize:15 weight:UIFontWeightMedium];
}

// The symbol, or a note where this iOS has none of that name.
static UIImage *symbol(NSString *name, CGFloat size, UIImageSymbolWeight weight) {
    UIImageSymbolConfiguration *config = [UIImageSymbolConfiguration configurationWithPointSize:size weight:weight];
    return (name ? [UIImage systemImageNamed:name withConfiguration:config] : nil) ?: [UIImage systemImageNamed:@"music.note" withConfiguration:config];
}

static UILabel *makeLabel(UIFont *font, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = font;
    label.textColor = color;
    return label;
}

static void bare(UITableViewCell *cell) {
    cell.backgroundColor = UIColor.clearColor;
    cell.selectionStyle = UITableViewCellSelectionStyleNone;
}

static CGSize sizeOf(NSString *text, UIFont *font, CGFloat width) {
    CGRect box = [text boundingRectWithSize:CGSizeMake(width, CGFLOAT_MAX) options:NSStringDrawingUsesLineFragmentOrigin attributes:@{NSFontAttributeName: font} context:nil];
    return CGSizeMake(ceil(box.size.width), ceil(box.size.height));
}

#pragma mark - words

@implementation SGAITextCell {
    UIView *_bubble;
    UILabel *_label;
    BOOL _mine;
}

static CGFloat textWidth(BOOL mine, CGFloat width) {
    return mine ? floor(width * 0.76) - 28 : width - 2 * SGAIMargin - 8;
}

+ (CGFloat)heightFor:(NSString *)text mine:(BOOL)mine width:(CGFloat)width {
    return sizeOf(text ?: @"", textFont(), textWidth(mine, width)).height + (mine ? 32 : 14);
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    bare(self);
    _bubble = [UIView new];
    _bubble.layer.cornerRadius = 19;
    _bubble.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:_bubble];
    _label = makeLabel(textFont(), UIColor.whiteColor);
    _label.numberOfLines = 0;
    [self.contentView addSubview:_label];
    return self;
}

- (void)show:(NSString *)text mine:(BOOL)mine {
    _mine = mine;
    _label.text = text;
    _label.textColor = mine ? SGOnAccent() : UIColor.whiteColor;
    _bubble.backgroundColor = SGAccentMark();
    _bubble.hidden = !mine;
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    CGSize text = sizeOf(_label.text ?: @"", textFont(), textWidth(_mine, width));
    if (!_mine) {
        _label.frame = CGRectMake(SGAIMargin + 4, 7, textWidth(NO, width), text.height);
        return;
    }
    _bubble.frame = CGRectMake(width - SGAIMargin - text.width - 28, 6, text.width + 28, text.height + 20);
    _label.frame = CGRectMake(_bubble.frame.origin.x + 14, 16, text.width, text.height);
}

@end

#pragma mark - an empty chat

@implementation SGAIWelcomeCell {
    UIImageView *_glyph;
    UILabel *_title, *_text;
}

static NSString *welcomeText(BOOL german) {
    return german ? @"Schreib ein Thema, eine Stimmung, einen Song oder einen Künstler. Taurus AI sucht dir dazu echte Songs auf Spotify."
                  : @"Type a theme, a mood, a song or an artist. Taurus AI finds real songs on Spotify for it.";
}

+ (CGFloat)heightFor:(BOOL)german width:(CGFloat)width {
    return 158 + sizeOf(welcomeText(german), textFont(), width - 64).height;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    bare(self);
    _glyph = [[UIImageView alloc] initWithImage:symbol(@"sparkles", 44, UIImageSymbolWeightSemibold)];
    _glyph.tintColor = SGAccentMark();
    _glyph.contentMode = UIViewContentModeCenter;
    [self.contentView addSubview:_glyph];
    _title = makeLabel([UIFont systemFontOfSize:26 weight:UIFontWeightBold], UIColor.whiteColor);
    _title.textAlignment = NSTextAlignmentCenter;
    _title.adjustsFontSizeToFitWidth = YES;
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    [self.contentView addSubview:_title];
    _text = makeLabel(textFont(), quiet());
    _text.textAlignment = NSTextAlignmentCenter;
    _text.numberOfLines = 0;
    [self.contentView addSubview:_text];
    return self;
}

- (void)show:(BOOL)german {
    _title.text = german ? @"Worauf hast du Lust?" : @"What are you in the mood for?";
    _text.text = welcomeText(german);
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _glyph.frame = CGRectMake(0, 24, width, 56);
    _title.frame = CGRectMake(24, 92, width - 48, 34);
    _text.frame = CGRectMake(32, 132, width - 64, sizeOf(_text.text ?: @"", textFont(), width - 64).height);
}

@end

#pragma mark - at work

@implementation SGAIStepCell {
    NSArray<UIView *> *_dots;
    UILabel *_label;
}

+ (CGFloat)height {
    return 40;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    bare(self);
    NSMutableArray<UIView *> *dots = [NSMutableArray array];
    for (NSUInteger i = 0; i < 3; i++) {
        UIView *dot = [[UIView alloc] initWithFrame:CGRectMake(SGAIMargin + 4 + i * 11, 17, 7, 7)];
        dot.backgroundColor = SGAccentMark();
        dot.layer.cornerRadius = 3.5;
        [self.contentView addSubview:dot];
        [dots addObject:dot];
    }
    _dots = dots;
    _label = makeLabel([UIFont systemFontOfSize:15], quiet());
    [self.contentView addSubview:_label];
    return self;
}

- (void)show:(NSString *)step {
    _label.text = step;
    self.accessibilityLabel = step;
    [self move];
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    if (self.window) [self move];
}

// Core Animation drops what moves when the app leaves the screen, so it is put on again whenever it is gone.
- (void)move {
    if (UIAccessibilityIsReduceMotionEnabled()) return;
    [_dots enumerateObjectsUsingBlock:^(UIView *dot, NSUInteger index, BOOL *stop) {
        if ([dot.layer animationForKey:@"pulse"]) return;
        CABasicAnimation *pulse = [CABasicAnimation animationWithKeyPath:@"opacity"];
        pulse.fromValue = @1;
        pulse.toValue = @0.2;
        pulse.duration = 0.55;
        pulse.autoreverses = YES;
        pulse.repeatCount = HUGE_VALF;
        pulse.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        pulse.beginTime = CACurrentMediaTime() + index * 0.18;
        [dot.layer addAnimation:pulse forKey:@"pulse"];
    }];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _label.frame = CGRectMake(SGAIMargin + 48, 9, self.contentView.bounds.size.width - 2 * SGAIMargin - 48, 23);
}

@end

#pragma mark - chips

@interface SGAIChipButton : UIControl
@property (nonatomic, strong) SGAIChip *chip;
@end

@implementation SGAIChipButton {
    UIImageView *_glyph;
    UILabel *_label;
}

+ (CGFloat)widthFor:(SGAIChip *)chip most:(CGFloat)most {
    return MIN(most, sizeOf(chip.label, chipFont(), CGFLOAT_MAX).width + 52);
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    self.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    self.layer.cornerRadius = kChip / 2;
    self.layer.cornerCurve = kCACornerCurveContinuous;
    _glyph = [UIImageView new];
    _glyph.contentMode = UIViewContentModeCenter;
    _glyph.tintColor = SGAccentMark();
    [self addSubview:_glyph];
    _label = makeLabel(chipFont(), UIColor.whiteColor);
    [self addSubview:_label];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)setChip:(SGAIChip *)chip {
    _chip = chip;
    _label.text = chip.label;
    _glyph.image = symbol(chip.symbol, 14, UIImageSymbolWeightSemibold);
    // Three people or a tape are wider than the rest, and would reach into the word.
    _glyph.contentMode = _glyph.image.size.width > 20 ? UIViewContentModeScaleAspectFit : UIViewContentModeCenter;
    self.accessibilityLabel = chip.label;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    _glyph.frame = CGRectMake(12, 0, 20, kChip);
    _label.frame = CGRectMake(37, 0, self.bounds.size.width - 51, kChip);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{
        self.backgroundColor = [UIColor colorWithWhite:1 alpha:highlighted ? 0.24 : 0.1];
        self.transform = highlighted ? CGAffineTransformMakeScale(0.96, 0.96) : CGAffineTransformIdentity;
    }];
}

@end

@implementation SGAIChipsCell {
    NSMutableArray<SGAIChipButton *> *_buttons;
    NSArray<SGAIChip *> *_chips;
}

// Left to right, on to the next line when one is full.
static CGFloat flow(NSArray<SGAIChip *> *chips, CGFloat width, void (^place)(NSUInteger index, CGRect frame)) {
    CGFloat x = SGAIMargin, y = 8, most = width - 2 * SGAIMargin;
    for (NSUInteger i = 0; i < chips.count; i++) {
        CGFloat wide = [SGAIChipButton widthFor:chips[i] most:most];
        if (x > SGAIMargin && x + wide > width - SGAIMargin) {
            x = SGAIMargin;
            y += kChip + kChipGap;
        }
        if (place) place(i, CGRectMake(x, y, wide, kChip));
        x += wide + kChipGap;
    }
    return y + kChip + 8;
}

+ (CGFloat)heightFor:(NSArray<SGAIChip *> *)chips width:(CGFloat)width {
    return chips.count ? flow(chips, width, nil) : 0;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    bare(self);
    _buttons = [NSMutableArray array];
    return self;
}

- (void)show:(NSArray<SGAIChip *> *)chips {
    _chips = [chips copy];
    while (_buttons.count < chips.count) {
        SGAIChipButton *button = [SGAIChipButton new];
        [button addTarget:self action:@selector(tap:) forControlEvents:UIControlEventTouchUpInside];
        [self.contentView addSubview:button];
        [_buttons addObject:button];
    }
    [_buttons enumerateObjectsUsingBlock:^(SGAIChipButton *button, NSUInteger index, BOOL *stop) {
        button.hidden = index >= chips.count;
        if (index < chips.count) button.chip = chips[index];
    }];
    [self setNeedsLayout];
}

- (void)tap:(SGAIChipButton *)button {
    if (self.tapped && button.chip) self.tapped(button.chip);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    flow(_chips, self.contentView.bounds.size.width, ^(NSUInteger index, CGRect frame) {
        // Not `frame`: a chip held down is scaled.
        self->_buttons[index].bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
        self->_buttons[index].center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
    });
}

@end

#pragma mark - songs

@interface SGAISongRow : UIControl <UIContextMenuInteractionDelegate>
@property (nonatomic) NSUInteger index;
@property (nonatomic, copy) void (^queue)(NSUInteger index);
@property (nonatomic, copy) UIMenu *(^menu)(NSUInteger index);
@property (nonatomic, copy) NSString *uri;
@property (nonatomic) BOOL playing;
- (void)show:(SGAISong *)song;
@end

@implementation SGAISongRow {
    SGQueueArtworkView *_artwork;
    UILabel *_title, *_artist;
    UIButton *_add;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 6;
    _artwork.userInteractionEnabled = NO;
    [self addSubview:_artwork];
    _title = makeLabel([UIFont systemFontOfSize:16 weight:UIFontWeightMedium], UIColor.whiteColor);
    [self addSubview:_title];
    _artist = makeLabel([UIFont systemFontOfSize:14], quiet());
    [self addSubview:_artist];
    _add = [UIButton buttonWithType:UIButtonTypeSystem];
    [_add setImage:symbol(@"text.badge.plus", 17, UIImageSymbolWeightMedium) forState:UIControlStateNormal];
    _add.tintColor = quiet();
    _add.accessibilityLabel = @"Add to Queue";
    [_add addTarget:self action:@selector(add) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_add];
    [self addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:self]];
    return self;
}

- (void)show:(SGAISong *)song {
    self.uri = song.uri;
    _title.text = song.title ?: @"Unknown Song";
    _artist.text = song.artistLine;
    SGQueueTrack *track = [SGQueueTrack new];
    track.artwork = song.artwork;
    [_artwork showTrack:track];
}

- (void)setPlaying:(BOOL)playing {
    _playing = playing;
    _title.textColor = playing ? SGAccentMark() : UIColor.whiteColor;
}

- (void)add {
    if (self.queue) self.queue(self.index);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, words = width - 14 - 44 - 12 - 50;
    _artwork.frame = CGRectMake(14, 7, 44, 44);
    _title.frame = CGRectMake(70, 9, words, 21);
    _artist.frame = CGRectMake(70, 30, words, 18);
    _add.frame = CGRectMake(width - 50, 5, 48, 48);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{ self.backgroundColor = [UIColor colorWithWhite:1 alpha:highlighted ? 0.08 : 0]; }];
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    if (!self.menu) return nil;
    __weak SGAISongRow *weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return weakSelf.menu(weakSelf.index);
    }];
}

@end

@implementation SGAISongsCell {
    UIView *_card;
    SGQueueArtworkView *_cover;
    UILabel *_title, *_detail;
    NSArray<UIButton *> *_actions;
    UIButton *_all;
    NSMutableArray<SGAISongRow *> *_rows;
    NSUInteger _shown;
    BOOL _more;
}

static NSUInteger shownOf(NSUInteger count, BOOL all) {
    // One or two more are shown rather than a button for them.
    return all || count <= (NSUInteger)kFirst + 2 ? count : (NSUInteger)kFirst;
}

+ (CGFloat)heightFor:(SGAIMessage *)message all:(BOOL)all {
    NSUInteger shown = shownOf(message.songs.count, all);
    return 12 + kCardHead + shown * kRow + (shown < message.songs.count ? kShowAll : 0) + kCardFoot;
}

static UIButton *action(NSString *name, NSString *title, NSString *said, BOOL strong) {
    UIButtonConfiguration *config = strong ? [UIButtonConfiguration filledButtonConfiguration] : [UIButtonConfiguration grayButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseBackgroundColor = strong ? SGAccentMark() : [UIColor colorWithWhite:1 alpha:0.12];
    config.baseForegroundColor = strong ? SGOnAccent() : UIColor.whiteColor;
    config.image = symbol(name, 13, UIImageSymbolWeightBold);
    config.imagePadding = 5;
    config.contentInsets = NSDirectionalEdgeInsetsMake(0, 8, 0, 8);
    if (title) config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:14 weight:UIFontWeightSemibold]}];
    UIButton *button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    button.accessibilityLabel = said;
    return button;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    bare(self);
    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = 20;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.clipsToBounds = YES;
    [self.contentView addSubview:_card];
    _title = makeLabel([UIFont systemFontOfSize:19 weight:UIFontWeightBold], UIColor.whiteColor);
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    [_card addSubview:_title];
    _detail = makeLabel([UIFont systemFontOfSize:14], quiet());
    _detail.textAlignment = NSTextAlignmentRight;
    [_card addSubview:_detail];
    _actions = @[action(@"play.fill", @"Play", @"Play", YES), action(@"shuffle", @"Shuffle", @"Shuffle", NO),
                 action(@"text.line.last.and.arrowtriangle.forward", nil, @"Add All to Queue", NO), action(@"square.and.arrow.down", nil, @"Save to Saved Queues", NO)];
    NSArray<NSNumber *> *deeds = @[@(SGAIDeedPlay), @(SGAIDeedShuffle), @(SGAIDeedQueue), @(SGAIDeedSave)];
    [_actions enumerateObjectsUsingBlock:^(UIButton *button, NSUInteger index, BOOL *stop) {
        button.tag = deeds[index].integerValue;
        [button addTarget:self action:@selector(acted:) forControlEvents:UIControlEventTouchUpInside];
        [self->_card addSubview:button];
    }];
    _all = [UIButton buttonWithType:UIButtonTypeSystem];
    _all.tintColor = SGAccentMark();
    _all.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
    [_all addTarget:self action:@selector(allTapped) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_all];
    _rows = [NSMutableArray array];
    return self;
}

- (void)acted:(UIButton *)button {
    if (self.act) self.act((SGAIDeed)button.tag, 0);
}

- (void)allTapped {
    if (self.showAll) self.showAll();
}

- (void)rowTapped:(SGAISongRow *)row {
    if (self.act) self.act(SGAIDeedPlay, row.index);
}

- (void)show:(SGAIMessage *)message all:(BOOL)all playing:(NSString *)uri {
    NSArray<SGAISong *> *songs = message.songs;
    _shown = shownOf(songs.count, all);
    _more = _shown < songs.count;
    _title.text = message.title ?: @"Taurus AI";
    _detail.text = songs.count == 1 ? @"1 song" : [NSString stringWithFormat:@"%lu songs", (unsigned long)songs.count];
    [_all setTitle:[NSString stringWithFormat:@"Show All %lu", (unsigned long)songs.count] forState:UIControlStateNormal];
    _all.hidden = !_more;
    __weak SGAISongsCell *weakSelf = self;
    while (_rows.count < _shown) {
        SGAISongRow *row = [SGAISongRow new];
        row.index = _rows.count;
        row.queue = ^(NSUInteger index) { if (weakSelf.queueOne) weakSelf.queueOne(index); };
        row.menu = ^UIMenu *(NSUInteger index) { return weakSelf.menuFor ? weakSelf.menuFor(index) : nil; };
        [row addTarget:self action:@selector(rowTapped:) forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:row];
        [_rows addObject:row];
    }
    [_rows enumerateObjectsUsingBlock:^(SGAISongRow *row, NSUInteger index, BOOL *stop) {
        row.hidden = index >= self->_shown;
        if (index < self->_shown) [row show:songs[index]];
    }];
    [self markPlaying:uri];
    [self setNeedsLayout];
}

- (void)markPlaying:(NSString *)uri {
    for (SGAISongRow *row in _rows) row.playing = uri.length && [row.uri isEqualToString:uri];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width - 2 * SGAIMargin;
    _card.frame = CGRectMake(SGAIMargin, 6, width, kCardHead + _shown * kRow + (_more ? kShowAll : 0) + kCardFoot);
    CGFloat detail = ceil([_detail sizeThatFits:CGSizeMake(width, 20)].width);
    _detail.frame = CGRectMake(width - 14 - detail, 17, detail, 20);
    _title.frame = CGRectMake(14, 14, width - 38 - detail, 25);
    // Play and Shuffle share what the two round ones leave.
    CGFloat round = 44, height = 36, gap = 8, wide = floor((width - 28 - 2 * round - 3 * gap) / 2), x = 14;
    for (NSUInteger i = 0; i < _actions.count; i++) {
        CGFloat w = i < 2 ? wide : round;
        _actions[i].frame = CGRectMake(x, 52, w, height);
        x += w + gap;
    }
    for (NSUInteger i = 0; i < _shown; i++) _rows[i].frame = CGRectMake(0, kCardHead + i * kRow, width, kRow);
    _all.frame = CGRectMake(0, kCardHead + _shown * kRow, width, kShowAll);
}

@end

#pragma mark - the field

@implementation SGAIInputBar {
    UIVisualEffectView *_glass;
    UIButton *_button;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _glass = [[UIVisualEffectView alloc] initWithEffect:SGGlassEffect()];
    _glass.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _glass.userInteractionEnabled = NO;
    [self addSubview:_glass];
    _field = [UITextField new];
    _field.font = [UIFont systemFontOfSize:17];
    _field.textColor = UIColor.whiteColor;
    _field.tintColor = SGAccentMark();
    _field.keyboardAppearance = UIKeyboardAppearanceDark;
    _field.returnKeyType = UIReturnKeySend;
    _field.enablesReturnKeyAutomatically = YES;
    _field.delegate = self;
    self.hint = @"Theme, mood, song or artist";
    [_field addTarget:self action:@selector(refresh) forControlEvents:UIControlEventEditingChanged];
    [self addSubview:_field];
    _button = [UIButton buttonWithType:UIButtonTypeSystem];
    _button.layer.cornerRadius = 18;
    [_button addTarget:self action:@selector(pressed) forControlEvents:UIControlEventTouchUpInside];
    [self addSubview:_button];
    [self refresh];
    return self;
}

- (void)setBusy:(BOOL)busy {
    _busy = busy;
    [self refresh];
}

- (void)setHint:(NSString *)hint {
    _hint = [hint copy];
    _field.accessibilityLabel = hint;
    _field.attributedPlaceholder = [[NSAttributedString alloc] initWithString:hint attributes:@{NSForegroundColorAttributeName: quiet()}];
}

- (NSString *)typed {
    return [_field.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

- (void)refresh {
    BOOL ready = self.typed.length > 0, stops = self.busy && !ready;
    [_button setImage:symbol(stops ? @"stop.fill" : @"arrow.up", stops ? 13 : 16, UIImageSymbolWeightBold) forState:UIControlStateNormal];
    _button.accessibilityLabel = stops ? @"Stop" : @"Send";
    _button.enabled = ready || stops;
    _button.backgroundColor = _button.enabled ? SGAccentMark() : [UIColor colorWithWhite:1 alpha:0.12];
    _button.tintColor = _button.enabled ? SGOnAccent() : quiet();
}

- (void)pressed {
    NSString *text = self.typed;
    if (text.length) {
        _field.text = nil;
        if (self.send) self.send(text);
    } else if (self.busy && self.stop) self.stop();
    [self refresh];
}

- (BOOL)textFieldShouldReturn:(UITextField *)field {
    if (self.typed.length) [self pressed];
    return NO;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.bounds.size.width, height = self.bounds.size.height;
    _glass.frame = self.bounds;
    SGShapeGlass(_glass, height / 2, YES);
    _field.frame = CGRectMake(20, 0, width - 20 - 52, height);
    _button.frame = CGRectMake(width - 36 - 7, (height - 36) / 2, 36, 36);
}

// The whole capsule takes a tap, not only the words in it.
- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    [_field becomeFirstResponder];
}

@end
