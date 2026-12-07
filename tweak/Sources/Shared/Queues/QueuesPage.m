// Saved Queues, drawn the way the Music app draws a library: a large title, what plays now on a card with its
// Save button, the saved queues in a grid of two across under their covers (four in a square when the queue holds
// several albums), and a queue's own page laid out as an album's, its cover large over Play and Shuffle and its
// songs in the groups the Music app's Up Next uses: what played, what was queued by hand, what came after.
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"
#import "Queues.h"
#import "SGQueuePlayer.h"
#import "SGQueueStore.h"
#import "SGQueueViews.h"

static const CGFloat kMargin = 20, kGap = 16;
// How far ahead a queue is read when it is saved.
static const NSUInteger kAhead = 500;

static UIColor *secondaryText(void) {
    return [UIColor colorWithWhite:1 alpha:0.55];
}

static UIColor *quietFill(void) {
    return [UIColor colorWithWhite:1 alpha:0.1];
}

static NSString *songsText(NSUInteger count) {
    return count == 1 ? @"1 song" : [NSString stringWithFormat:@"%lu songs", (unsigned long)count];
}

static NSString *dayText(NSDate *date) {
    if (!date) return @"";
    NSCalendar *calendar = NSCalendar.currentCalendar;
    NSDateFormatter *format = [NSDateFormatter new];
    if ([calendar isDateInToday:date] || [calendar isDateInYesterday:date]) {
        format.timeStyle = NSDateFormatterShortStyle;
        return [NSString stringWithFormat:@"%@ %@", [calendar isDateInToday:date] ? @"Today" : @"Yesterday", [format stringFromDate:date]];
    }
    format.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"d MMM" options:0 locale:NSLocale.currentLocale];
    return [format stringFromDate:date];
}

static void tell(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void askName(NSString *current, void (^chosen)(NSString *name)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Rename Queue" message:nil preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current;
        field.placeholder = @"Name";
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocapitalizationType = UITextAutocapitalizationTypeSentences;
        field.returnKeyType = UIReturnKeyDone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    __weak UIAlertController *weakAlert = alert;
    [alert addAction:[UIAlertAction actionWithTitle:@"Save" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        NSString *name = [weakAlert.textFields.firstObject.text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (name.length) chosen(name);
    }]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void saveCurrent(void (^saved)(SGSavedQueue *queue)) {
    SGQueueCapture(kAhead, ^(SGSavedQueue *queue, NSString *problem) {
        if (!queue) {
            tell(@"Nothing to Save", problem);
            return;
        }
        SGSavedQueuesAdd(queue);
        SGQueueHUD(@"checkmark", @"Queue Saved");
        if (saved) saved(queue);
    });
}

void SGSaveCurrentQueue(void) {
    saveCurrent(nil);
}

static void playQueue(SGSavedQueue *queue, NSUInteger index, BOOL shuffled) {
    SGQueuePlay(queue, index, shuffled, ^(BOOL sent, NSString *problem) {
        if (!sent) {
            tell(@"Can't Play This Queue", problem);
            return;
        }
        SGQueueHUD(shuffled ? @"shuffle" : @"play.fill", shuffled ? @"Shuffling" : @"Playing");
    });
}

// Puts what plays now in a saved queue's place, keeping its name.
static void updateToCurrent(SGSavedQueue *queue) {
    NSString *identifier = queue.identifier;
    SGQueueCapture(kAhead, ^(SGSavedQueue *current, NSString *problem) {
        if (!current) {
            tell(@"Nothing to Save", problem);
            return;
        }
        SGSavedQueue *kept = SGSavedQueueWithID(identifier);
        if (!kept) return;
        current.identifier = kept.identifier;
        current.name = kept.name;
        current.automatic = NO;
        SGSavedQueuesReplace(current);
        SGQueueHUD(@"arrow.triangle.2.circlepath", @"Queue Updated");
    });
}

static void confirmDelete(SGSavedQueue *queue) {
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Delete “%@”?", queue.name]
        message:@"The queue is removed from this iPhone. Nothing changes in Spotify." preferredStyle:UIAlertControllerStyleAlert];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    NSString *identifier = queue.identifier;
    [sheet addAction:[UIAlertAction actionWithTitle:@"Delete" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGSavedQueuesRemove(identifier);
    }]];
    SGPresentDark(sheet);
    [SGTopController() presentViewController:sheet animated:YES completion:nil];
}

// A queue's page follows the store, so a queue deleted from its own menu takes the page away with it.
static UIMenu *menuFor(SGSavedQueue *queue) {
    NSMutableArray<UIMenuElement *> *top = [NSMutableArray array];
    [top addObject:[UIAction actionWithTitle:@"Play" image:[UIImage systemImageNamed:@"play.fill"] identifier:nil handler:^(UIAction *action) {
        playQueue(queue, 0, NO);
    }]];
    [top addObject:[UIAction actionWithTitle:@"Shuffle" image:[UIImage systemImageNamed:@"shuffle"] identifier:nil handler:^(UIAction *action) {
        playQueue(queue, 0, YES);
    }]];
    NSMutableArray<UIMenuElement *> *edit = [NSMutableArray array];
    if (queue.automatic) {
        [edit addObject:[UIAction actionWithTitle:@"Save to My Queues" image:[UIImage systemImageNamed:@"plus.square.on.square"] identifier:nil handler:^(UIAction *action) {
            SGSavedQueue *copy = [SGSavedQueue queueWithDictionary:queue.dictionary];
            copy.identifier = NSUUID.UUID.UUIDString;
            copy.name = queue.contextName ?: queue.tracks.firstObject.title ?: @"Queue";
            copy.saved = NSDate.date;
            SGSavedQueuesAdd(copy);
            SGQueueHUD(@"checkmark", @"Queue Saved");
        }]];
    } else {
        [edit addObject:[UIAction actionWithTitle:@"Rename…" image:[UIImage systemImageNamed:@"pencil"] identifier:nil handler:^(UIAction *action) {
            askName(queue.name, ^(NSString *name) {
                SGSavedQueue *renamed = SGSavedQueueWithID(queue.identifier);
                if (!renamed) return;
                renamed.name = name;
                SGSavedQueuesReplace(renamed);
            });
        }]];
        [edit addObject:[UIAction actionWithTitle:@"Update to Current Queue" image:[UIImage systemImageNamed:@"arrow.triangle.2.circlepath"] identifier:nil handler:^(UIAction *action) {
            updateToCurrent(queue);
        }]];
    }
    UIAction *deleteAction = [UIAction actionWithTitle:@"Delete" image:[UIImage systemImageNamed:@"trash"] identifier:nil handler:^(UIAction *action) {
        confirmDelete(queue);
    }];
    deleteAction.attributes = UIMenuElementAttributesDestructive;
    return [UIMenu menuWithTitle:@"" children:@[
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:top],
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:edit],
        [UIMenu menuWithTitle:@"" image:nil identifier:nil options:UIMenuOptionsDisplayInline children:@[deleteAction]],
    ]];
}

static UILabel *makeLabel(CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

static UIView *sectionTitle(NSString *text, CGFloat width) {
    UIView *view = [[UIView alloc] initWithFrame:CGRectMake(0, 0, width, 44)];
    UILabel *title = makeLabel(22, UIFontWeightBold, UIColor.whiteColor);
    title.text = text;
    title.accessibilityTraits = UIAccessibilityTraitHeader;
    title.frame = CGRectMake(kMargin, 8, width - 2 * kMargin, 30);
    title.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [view addSubview:title];
    return view;
}

static UITableViewCell *plainCell(UITableView *table, NSString *identifier, Class cls) {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:identifier];
    if (!cell) {
        cell = [(UITableViewCell *)[cls alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:identifier];
        cell.backgroundColor = UIColor.clearColor;
        cell.selectionStyle = UITableViewCellSelectionStyleNone;
    }
    return cell;
}

@class SGQueueDetailPage;
SGQueueDetailPage *SGQueueDetailPageFor(NSString *identifier);

#pragma mark - what plays now

@interface SGQueueNowCell : UITableViewCell
@property (nonatomic, copy) void (^save)(void);
- (void)showQueue:(SGSavedQueue *)queue;
@end

@implementation SGQueueNowCell {
    UIView *_card;
    SGQueueArtworkView *_artwork;
    UILabel *_kicker, *_title, *_detail;
    UIButton *_button;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _card = [UIView new];
    _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    _card.layer.cornerRadius = 16;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:_card];
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 8;
    [_card addSubview:_artwork];
    _kicker = makeLabel(12, UIFontWeightSemibold, SGAccentMark());
    _kicker.text = @"NOW PLAYING";
    [_card addSubview:_kicker];
    _title = makeLabel(17, UIFontWeightSemibold, UIColor.whiteColor);
    [_card addSubview:_title];
    _detail = makeLabel(14, UIFontWeightRegular, secondaryText());
    _detail.numberOfLines = 2;
    [_card addSubview:_detail];
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleCapsule;
    config.baseBackgroundColor = SGAccentMark();
    config.baseForegroundColor = SGOnAccent();
    config.image = [UIImage systemImageNamed:@"plus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]];
    config.imagePadding = 5;
    config.contentInsets = NSDirectionalEdgeInsetsMake(8, 14, 8, 16);
    config.attributedTitle = [[NSAttributedString alloc] initWithString:@"Save" attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold]}];
    _button = [UIButton buttonWithConfiguration:config primaryAction:nil];
    _button.accessibilityLabel = @"Save Queue";
    [_button addTarget:self action:@selector(saveTapped) forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_button];
    return self;
}

- (void)saveTapped {
    if (self.save) self.save();
}

- (void)showQueue:(SGSavedQueue *)queue {
    SGQueueTrack *track = queue.tracks.firstObject;
    _button.enabled = track != nil;
    _button.alpha = track ? 1 : 0.4;
    if (!track) {
        _kicker.text = @"NOT PLAYING";
        _title.text = @"Nothing Playing";
        _detail.text = @"Play something, then save it and what comes after.";
        [_artwork showTrack:nil];
        return;
    }
    _kicker.text = @"NOW PLAYING";
    _title.text = track.title ?: @"Unknown Song";
    NSUInteger next = queue.tracks.count - 1;
    NSString *upNext = next ? [NSString stringWithFormat:@"%@ up next", songsText(next)] : @"Nothing up next";
    _detail.text = queue.contextName.length ? [NSString stringWithFormat:@"%@ · %@", upNext, queue.contextName] : upNext;
    [_artwork showTrack:track];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _card.frame = CGRectMake(kMargin, 6, width - 2 * kMargin, 96);
    CGFloat cardWidth = _card.bounds.size.width;
    _artwork.frame = CGRectMake(12, 12, 72, 72);
    CGSize button = [_button sizeThatFits:CGSizeMake(140, 40)];
    _button.frame = CGRectMake(cardWidth - 14 - button.width, (96 - button.height) / 2, button.width, button.height);
    CGFloat textX = 96, textWidth = CGRectGetMinX(_button.frame) - 10 - textX;
    _kicker.frame = CGRectMake(textX, 14, textWidth, 16);
    _title.frame = CGRectMake(textX, 31, textWidth, 22);
    CGSize detail = [_detail sizeThatFits:CGSizeMake(textWidth, 40)];
    _detail.frame = CGRectMake(textX, 53, textWidth, MIN(ceil(detail.height), 36));
}

@end

#pragma mark - the grid

@interface SGQueueCard : UIControl <UIContextMenuInteractionDelegate>
@property (nonatomic, strong) SGSavedQueue *queue;
@property (nonatomic, copy) void (^open)(SGSavedQueue *queue);
@end

@implementation SGQueueCard {
    SGQueueArtworkView *_artwork;
    UILabel *_title, *_detail;
    UIImageView *_badge;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 8;
    _artwork.userInteractionEnabled = NO;
    [self addSubview:_artwork];
    _badge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"clock.arrow.circlepath"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]]];
    _badge.tintColor = UIColor.whiteColor;
    _badge.contentMode = UIViewContentModeCenter;
    _badge.backgroundColor = [UIColor colorWithWhite:0 alpha:0.55];
    _badge.layer.cornerRadius = 14;
    _badge.clipsToBounds = YES;
    [self addSubview:_badge];
    _title = makeLabel(15, UIFontWeightMedium, UIColor.whiteColor);
    [self addSubview:_title];
    _detail = makeLabel(13, UIFontWeightRegular, secondaryText());
    [self addSubview:_detail];
    [self addTarget:self action:@selector(tapped) forControlEvents:UIControlEventTouchUpInside];
    [self addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:self]];
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    return self;
}

- (void)setQueue:(SGSavedQueue *)queue {
    _queue = queue;
    self.hidden = queue == nil;
    if (!queue) return;
    _title.text = queue.name;
    _detail.text = queue.automatic ? [NSString stringWithFormat:@"%@ · Kept %@", songsText(queue.tracks.count), dayText(queue.saved)]
                                   : [NSString stringWithFormat:@"%@ · %@", songsText(queue.tracks.count), dayText(queue.saved)];
    _badge.hidden = !queue.automatic;
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", queue.name, _detail.text];
    [_artwork showQueue:queue];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat side = self.bounds.size.width;
    _artwork.frame = CGRectMake(0, 0, side, side);
    _badge.frame = CGRectMake(side - 36, side - 36, 28, 28);
    _title.frame = CGRectMake(0, side + 7, side, 20);
    _detail.frame = CGRectMake(0, side + 27, side, 18);
}

- (void)setHighlighted:(BOOL)highlighted {
    [super setHighlighted:highlighted];
    [UIView animateWithDuration:0.15 animations:^{ self.alpha = highlighted ? 0.6 : 1; }];
}

- (void)tapped {
    if (self.queue && self.open) self.open(self.queue);
}

- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configurationForMenuAtLocation:(CGPoint)location {
    SGSavedQueue *queue = self.queue;
    if (!queue) return nil;
    return [UIContextMenuConfiguration configurationWithIdentifier:queue.identifier previewProvider:nil actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        return menuFor(queue);
    }];
}

// The cover lifts, as an album does in the Music app, rather than the whole card with its words.
- (UITargetedPreview *)coverPreview {
    UIPreviewParameters *parameters = [UIPreviewParameters new];
    parameters.visiblePath = [UIBezierPath bezierPathWithRoundedRect:_artwork.bounds cornerRadius:_artwork.cornerRadius];
    parameters.backgroundColor = UIColor.clearColor;
    return [[UITargetedPreview alloc] initWithView:_artwork parameters:parameters];
}

- (UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configuration:(UIContextMenuConfiguration *)configuration
    highlightPreviewForItemWithIdentifier:(id<NSCopying>)identifier {
    return self.window ? [self coverPreview] : nil;
}

- (UITargetedPreview *)contextMenuInteraction:(UIContextMenuInteraction *)interaction configuration:(UIContextMenuConfiguration *)configuration
    dismissalPreviewForItemWithIdentifier:(id<NSCopying>)identifier {
    return self.window ? [self coverPreview] : nil;
}

@end

@interface SGQueueGridCell : UITableViewCell
@property (nonatomic, readonly) SGQueueCard *left, *right;
@end

@implementation SGQueueGridCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _left = [SGQueueCard new];
    _right = [SGQueueCard new];
    [self.contentView addSubview:_left];
    [self.contentView addSubview:_right];
    return self;
}

+ (CGFloat)sideFor:(CGFloat)width {
    return floor((width - 2 * kMargin - kGap) / 2);
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, side = [SGQueueGridCell sideFor:width];
    _left.frame = CGRectMake(kMargin, 0, side, side + 50);
    _right.frame = CGRectMake(kMargin + side + kGap, 0, side, side + 50);
}

@end

@interface SGQueueEmptyCell : UITableViewCell
@end

@implementation SGQueueEmptyCell {
    UIImageView *_glyph;
    UILabel *_title, *_text;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"text.line.first.and.arrowtriangle.forward"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightRegular]]];
    _glyph.tintColor = secondaryText();
    _glyph.contentMode = UIViewContentModeCenter;
    [self.contentView addSubview:_glyph];
    _title = makeLabel(20, UIFontWeightSemibold, UIColor.whiteColor);
    _title.text = @"No Saved Queues";
    _title.textAlignment = NSTextAlignmentCenter;
    [self.contentView addSubview:_title];
    _text = makeLabel(15, UIFontWeightRegular, secondaryText());
    _text.text = @"Save what plays now and everything after it, and play it again later, even after Spotify has let it go.";
    _text.textAlignment = NSTextAlignmentCenter;
    _text.numberOfLines = 0;
    [self.contentView addSubview:_text];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _glyph.frame = CGRectMake(0, 20, width, 56);
    _title.frame = CGRectMake(kMargin, 86, width - 2 * kMargin, 26);
    CGSize text = [_text sizeThatFits:CGSizeMake(width - 4 * kMargin, CGFLOAT_MAX)];
    _text.frame = CGRectMake(2 * kMargin, 118, width - 4 * kMargin, text.height);
}

@end

@interface SGQueueSwitchCell : UITableViewCell
@property (nonatomic, readonly) UISwitch *toggle;
@end

@implementation SGQueueSwitchCell {
    UIView *_card;
    UILabel *_title, *_text;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    _card = [UIView new];
    _card.backgroundColor = [UIColor colorWithWhite:1 alpha:0.07];
    _card.layer.cornerRadius = 14;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    [self.contentView addSubview:_card];
    _title = makeLabel(16, UIFontWeightMedium, UIColor.whiteColor);
    _title.text = @"Keep Previous Queue";
    [_card addSubview:_title];
    _text = makeLabel(13, UIFontWeightRegular, secondaryText());
    _text.text = @"When you play something else, the queue before it is kept here.";
    _text.numberOfLines = 2;
    [_card addSubview:_text];
    _toggle = [UISwitch new];
    _toggle.onTintColor = SGAccentMark();
    [_card addSubview:_toggle];
    return self;
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width;
    _card.frame = CGRectMake(kMargin, 4, width - 2 * kMargin, 76);
    CGFloat cardWidth = _card.bounds.size.width;
    CGSize toggle = _toggle.intrinsicContentSize;
    _toggle.frame = CGRectMake(cardWidth - 16 - toggle.width, (76 - toggle.height) / 2, toggle.width, toggle.height);
    CGFloat textWidth = CGRectGetMinX(_toggle.frame) - 12 - 16;
    _title.frame = CGRectMake(16, 12, textWidth, 22);
    _text.frame = CGRectMake(16, 34, textWidth, 34);
}

@end

#pragma mark - the list of saved queues

typedef NS_ENUM(NSInteger, SGQueuesSection) {
    SGQueuesSectionNow,
    SGQueuesSectionSaved,
    SGQueuesSectionOptions,
    SGQueuesSectionCount,
};

@interface SGSavedQueuesPageController : SGPage <SGPlayerStateObserver>
@end

@implementation SGSavedQueuesPageController {
    NSArray<SGSavedQueue *> *_items;   // Previous Queue first, then the saved ones
    SGSavedQueue *_now;
    UILabel *_compactTitle;
    UIView *_header;
    NSString *_nowKey;
    NSUInteger _reading;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStyleGrouped])) return nil;
    self.title = @"Saved Queues";
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.sectionHeaderTopPadding = 0;
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 58)];
    UILabel *large = makeLabel(34, UIFontWeightBold, UIColor.whiteColor);
    large.text = @"Saved Queues";
    large.accessibilityTraits = UIAccessibilityTraitHeader;
    large.frame = CGRectMake(kMargin, 6, _header.bounds.size.width - 2 * kMargin, 42);
    large.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:large];
    self.tableView.tableHeaderView = _header;
    _compactTitle = makeLabel(17, UIFontWeightSemibold, UIColor.whiteColor);
    _compactTitle.text = @"Saved Queues";
    [_compactTitle sizeToFit];
    _compactTitle.alpha = 0;
    self.navigationItem.titleView = _compactTitle;
    SGAddPlayerStateObserver(self);
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(queuesChanged) name:SGQueuesDidChangeNotification object:nil];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reloadItems];
    [self readNow];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    _compactTitle.alpha = MIN(1, MAX(0, (offset - 30) / 18));
}

- (void)reloadItems {
    NSMutableArray<SGSavedQueue *> *items = [NSMutableArray array];
    SGSavedQueue *previous = SGPreviousQueue();
    if (previous) [items addObject:previous];
    [items addObjectsFromArray:SGSavedQueues()];
    _items = items;
    [self.tableView reloadData];
}

- (void)queuesChanged {
    [self reloadItems];
}

// What plays now, read in full so the card says how much is up next.
- (void)readNow {
    NSUInteger reading = ++_reading;
    __weak SGSavedQueuesPageController *weakSelf = self;
    SGQueueCapture(kAhead, ^(SGSavedQueue *queue, NSString *problem) {
        SGSavedQueuesPageController *page = weakSelf;
        if (!page || reading != page->_reading) return;
        page->_now = queue;
        [page.tableView reloadSections:[NSIndexSet indexSetWithIndex:SGQueuesSectionNow] withRowAnimation:UITableViewRowAnimationNone];
    });
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!self.viewIfLoaded.window) return;
    NSString *key = [NSString stringWithFormat:@"%@|%@", SGURIString(state.track.URI), SGURIString(state.contextURI)];
    if ([key isEqualToString:_nowKey]) return;
    _nowKey = key;
    [self readNow];
}

- (void)open:(SGSavedQueue *)queue {
    UIViewController *page = (UIViewController *)SGQueueDetailPageFor(queue.identifier);
    if (page) SGShowPage(self, page);
}

- (void)saveTapped {
    __weak SGSavedQueuesPageController *weakSelf = self;
    saveCurrent(^(SGSavedQueue *queue) {
        [weakSelf.tableView setContentOffset:CGPointMake(0, -weakSelf.tableView.adjustedContentInset.top) animated:YES];
    });
}

- (void)keepChanged:(UISwitch *)toggle {
    SGSetEnabled(SGKeyQueuesKeepPrevious, toggle.on);
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return SGQueuesSectionCount;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    switch (section) {
        case SGQueuesSectionNow: return 1;
        case SGQueuesSectionSaved: return _items.count ? (NSInteger)((_items.count + 1) / 2) : 1;
        case SGQueuesSectionOptions: return 1;
        default: return 0;
    }
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    switch (path.section) {
        case SGQueuesSectionNow: return 110;
        case SGQueuesSectionSaved: return _items.count ? [SGQueueGridCell sideFor:table.bounds.size.width] + 50 + 18 : 230;
        default: return 92;
    }
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (section == SGQueuesSectionSaved) return sectionTitle(@"Your Queues", table.bounds.size.width);
    if (section == SGQueuesSectionOptions) return sectionTitle(@"Options", table.bounds.size.width);
    return nil;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return section == SGQueuesSectionNow ? CGFLOAT_MIN : 50;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return section == SGQueuesSectionOptions ? 24 : CGFLOAT_MIN;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return [UIView new];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    __weak SGSavedQueuesPageController *weakSelf = self;
    if (path.section == SGQueuesSectionNow) {
        SGQueueNowCell *cell = (SGQueueNowCell *)plainCell(table, @"now", SGQueueNowCell.class);
        [cell showQueue:_now];
        cell.save = ^{ [weakSelf saveTapped]; };
        return cell;
    }
    if (path.section == SGQueuesSectionSaved) {
        if (!_items.count) return plainCell(table, @"empty", SGQueueEmptyCell.class);
        SGQueueGridCell *cell = (SGQueueGridCell *)plainCell(table, @"grid", SGQueueGridCell.class);
        NSUInteger first = (NSUInteger)path.row * 2;
        cell.left.queue = first < _items.count ? _items[first] : nil;
        cell.right.queue = first + 1 < _items.count ? _items[first + 1] : nil;
        void (^open)(SGSavedQueue *) = ^(SGSavedQueue *queue) { [weakSelf open:queue]; };
        cell.left.open = open;
        cell.right.open = open;
        return cell;
    }
    SGQueueSwitchCell *cell = (SGQueueSwitchCell *)plainCell(table, @"keep", SGQueueSwitchCell.class);
    cell.toggle.on = SGFlag(SGKeyQueuesKeepPrevious, YES);
    [cell.toggle removeTarget:nil action:NULL forControlEvents:UIControlEventValueChanged];
    [cell.toggle addTarget:self action:@selector(keepChanged:) forControlEvents:UIControlEventValueChanged];
    return cell;
}

@end

#pragma mark - a queue's own page

@interface SGQueueTrackCell : UITableViewCell
- (void)showTrack:(SGQueueTrack *)track positionMs:(NSInteger)positionMs playingNow:(BOOL)playing;
@end

@implementation SGQueueTrackCell {
    SGQueueArtworkView *_artwork;
    UILabel *_title, *_detail, *_trailing;
    UIView *_line;
}

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:style reuseIdentifier:identifier])) return nil;
    self.backgroundColor = UIColor.clearColor;
    UIView *selected = [UIView new];
    selected.backgroundColor = [UIColor colorWithWhite:1 alpha:0.08];
    self.selectedBackgroundView = selected;
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 5;
    [self.contentView addSubview:_artwork];
    _title = makeLabel(16, UIFontWeightRegular, UIColor.whiteColor);
    [self.contentView addSubview:_title];
    _detail = makeLabel(14, UIFontWeightRegular, secondaryText());
    [self.contentView addSubview:_detail];
    _trailing = makeLabel(14, UIFontWeightRegular, secondaryText());
    _trailing.textAlignment = NSTextAlignmentRight;
    [self.contentView addSubview:_trailing];
    _line = [UIView new];
    _line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    [self.contentView addSubview:_line];
    return self;
}

- (void)showTrack:(SGQueueTrack *)track positionMs:(NSInteger)positionMs playingNow:(BOOL)playing {
    _title.text = track.title ?: track.uri;
    _title.textColor = playing ? SGAccentMark() : UIColor.whiteColor;
    _detail.text = track.artist ?: @"";
    if (positionMs > 1000) {
        _trailing.text = [NSString stringWithFormat:@"at %@", SGQueueClock(positionMs)];
        _trailing.textColor = SGAccentMark();
    } else {
        _trailing.text = track.durationMs > 0 ? SGQueueClock(track.durationMs) : @"";
        _trailing.textColor = secondaryText();
    }
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@", _title.text, _detail.text];
    [_artwork showTrack:track];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _artwork.frame = CGRectMake(kMargin, (height - 50) / 2, 50, 50);
    [_trailing sizeToFit];
    CGFloat trailingWidth = MIN(_trailing.bounds.size.width, 90);
    _trailing.frame = CGRectMake(width - kMargin - trailingWidth, (height - 18) / 2, trailingWidth, 18);
    CGFloat textX = kMargin + 50 + 14, textWidth = CGRectGetMinX(_trailing.frame) - 10 - textX;
    _title.frame = CGRectMake(textX, height / 2 - 21, textWidth, 21);
    _detail.frame = CGRectMake(textX, height / 2 + 1, textWidth, 19);
    CGFloat hairline = 1 / MAX(1, self.window.screen.scale ?: UIScreen.mainScreen.scale);
    _line.frame = CGRectMake(textX, height - hairline, width - textX, hairline);
}

@end

@interface SGQueueDetailPage : SGPage
- (instancetype)initWithIdentifier:(NSString *)identifier;
@end

@implementation SGQueueDetailPage {
    NSString *_identifier;
    SGSavedQueue *_queue;
    // The tracks' places in the queue, in the three groups: what played, the hand-queued, what came after.
    NSArray<NSArray<NSNumber *> *> *_groups;
    UIView *_header;
    SGQueueArtworkView *_artwork;
    UILabel *_title, *_subtitle, *_meta, *_compactTitle;
    UIButton *_play, *_shuffle;
    CGFloat _laidOutWidth, _titleBottom;
}

- (instancetype)initWithIdentifier:(NSString *)identifier {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    _identifier = [identifier copy];
    return self;
}

// From iOS 26 a bar button sits on glass of its own, so its symbol goes without the circle.
static UIImage *moreImage(void) {
    if (@available(iOS 26.0, *)) return [UIImage systemImageNamed:@"ellipsis"];
    return [UIImage systemImageNamed:@"ellipsis.circle"];
}

static UIButton *pillButton(NSString *title, NSString *symbol) {
    UIButtonConfiguration *config = [UIButtonConfiguration filledButtonConfiguration];
    config.cornerStyle = UIButtonConfigurationCornerStyleFixed;
    config.background.cornerRadius = 12;
    config.baseBackgroundColor = quietFill();
    config.baseForegroundColor = SGAccentMark();
    config.image = [UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:15 weight:UIImageSymbolWeightBold]];
    config.imagePadding = 7;
    config.attributedTitle = [[NSAttributedString alloc] initWithString:title attributes:@{NSFontAttributeName: [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold]}];
    return [UIButton buttonWithConfiguration:config primaryAction:nil];
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    self.tableView.sectionHeaderTopPadding = 0;
    self.tableView.rowHeight = 64;
    _header = [UIView new];
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 10;
    [_header addSubview:_artwork];
    _title = makeLabel(22, UIFontWeightBold, UIColor.whiteColor);
    _title.textAlignment = NSTextAlignmentCenter;
    _title.numberOfLines = 2;
    [_header addSubview:_title];
    _subtitle = makeLabel(19, UIFontWeightRegular, SGAccentMark());
    _subtitle.textAlignment = NSTextAlignmentCenter;
    [_header addSubview:_subtitle];
    _meta = makeLabel(12, UIFontWeightSemibold, secondaryText());
    _meta.textAlignment = NSTextAlignmentCenter;
    [_header addSubview:_meta];
    _play = pillButton(@"Play", @"play.fill");
    [_play addTarget:self action:@selector(playTapped) forControlEvents:UIControlEventTouchUpInside];
    [_header addSubview:_play];
    _shuffle = pillButton(@"Shuffle", @"shuffle");
    [_shuffle addTarget:self action:@selector(shuffleTapped) forControlEvents:UIControlEventTouchUpInside];
    [_header addSubview:_shuffle];
    _compactTitle = makeLabel(17, UIFontWeightSemibold, UIColor.whiteColor);
    _compactTitle.alpha = 0;
    self.navigationItem.titleView = _compactTitle;
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadQueue) name:SGQueuesDidChangeNotification object:nil];
    [self reloadQueue];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
    CGFloat width = self.tableView.bounds.size.width;
    if (fabs(width - _laidOutWidth) > 0.5) [self layoutHeader];
}

- (void)reloadQueue {
    SGSavedQueue *queue = SGSavedQueueWithID(_identifier);
    if (!queue) {
        // Deleted, here or from the grid: there is nothing left to show.
        if (self.navigationController.topViewController == self) [self.navigationController popViewControllerAnimated:YES];
        return;
    }
    _queue = queue;
    NSMutableArray<NSNumber *> *played = [NSMutableArray arrayWithObject:@0], *queued = [NSMutableArray array], *after = [NSMutableArray array];
    for (NSUInteger i = 1; i < queue.tracks.count; i++) [(queue.tracks[i].queued ? queued : after) addObject:@(i)];
    _groups = @[played, queued, after];
    self.title = queue.name;
    _title.text = queue.name;
    _compactTitle.text = queue.name;
    [_compactTitle sizeToFit];
    CGRect compact = _compactTitle.frame;
    compact.size.width = MIN(compact.size.width, 220);
    _compactTitle.frame = compact;
    BOOL distinct = queue.contextName.length && ![queue.contextName isEqualToString:queue.name];
    _subtitle.text = distinct ? queue.contextName : queue.automatic ? @"Previous Queue" : @"Saved Queue";
    NSMutableArray<NSString *> *meta = [NSMutableArray arrayWithObject:songsText(queue.tracks.count)];
    if (queue.totalMs > 0) [meta addObject:SGQueueLength(queue.totalMs)];
    [meta addObject:dayText(queue.saved)];
    if (queue.shuffling) [meta addObject:@"Shuffled"];
    _meta.text = [[meta componentsJoinedByString:@" · "] uppercaseString];
    UIBarButtonItem *more = [[UIBarButtonItem alloc] initWithImage:moreImage() menu:menuFor(queue)];
    more.accessibilityLabel = @"More";
    self.navigationItem.rightBarButtonItem = more;
    _laidOutWidth = 0;
    [self layoutHeader];
    [self.tableView reloadData];
}

- (void)layoutHeader {
    CGFloat width = self.tableView.bounds.size.width;
    if (width <= 0 || !_queue) return;
    _laidOutWidth = width;
    CGFloat side = floor(MIN(width * 0.66, 280)), y = 12;
    _artwork.frame = CGRectMake((width - side) / 2, y, side, side);
    [_artwork showQueue:_queue];
    y += side + 18;
    CGSize title = [_title sizeThatFits:CGSizeMake(width - 2 * kMargin, CGFLOAT_MAX)];
    _title.frame = CGRectMake(kMargin, y, width - 2 * kMargin, MIN(title.height, 58));
    y += _title.bounds.size.height + 2;
    _titleBottom = y;
    _subtitle.frame = CGRectMake(kMargin, y, width - 2 * kMargin, 24);
    y += 28;
    _meta.frame = CGRectMake(kMargin, y, width - 2 * kMargin, 16);
    y += 30;
    CGFloat buttonWidth = floor((width - 2 * kMargin - 14) / 2);
    _play.frame = CGRectMake(kMargin, y, buttonWidth, 50);
    _shuffle.frame = CGRectMake(width - kMargin - buttonWidth, y, buttonWidth, 50);
    y += 50 + 22;
    _header.frame = CGRectMake(0, 0, width, y);
    self.tableView.tableHeaderView = _header;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    if (_titleBottom <= 0) return;
    CGFloat offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    _compactTitle.alpha = MIN(1, MAX(0, (offset - _titleBottom + 12) / 16));
}

- (void)playTapped {
    if (_queue) playQueue(_queue, 0, NO);
}

- (void)shuffleTapped {
    if (_queue) playQueue(_queue, 0, YES);
}

- (NSUInteger)indexAt:(NSIndexPath *)path {
    return _groups[(NSUInteger)path.section][(NSUInteger)path.row].unsignedIntegerValue;
}

- (NSInteger)numberOfSectionsInTableView:(UITableView *)table {
    return (NSInteger)_groups.count;
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_groups[(NSUInteger)section].count;
}

- (NSString *)titleOfSection:(NSInteger)section {
    switch (section) {
        case 0: return @"Was Playing";
        case 1: return @"Playing Next";
        default: return _queue.contextName.length ? [NSString stringWithFormat:@"Next from %@", _queue.contextName] : @"Up Next";
    }
}

- (UIView *)tableView:(UITableView *)table viewForHeaderInSection:(NSInteger)section {
    if (!_groups[(NSUInteger)section].count) return nil;
    UIView *view = sectionTitle([self titleOfSection:section], table.bounds.size.width);
    for (UIView *sub in view.subviews) {
        if ([sub isKindOfClass:UILabel.class]) ((UILabel *)sub).font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
    }
    view.backgroundColor = SGPageBackground();
    return view;
}

- (CGFloat)tableView:(UITableView *)table heightForHeaderInSection:(NSInteger)section {
    return _groups[(NSUInteger)section].count ? 46 : CGFLOAT_MIN;
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return _groups[(NSUInteger)section].count ? 12 : CGFLOAT_MIN;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    return [UIView new];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    SGQueueTrackCell *cell = (SGQueueTrackCell *)[table dequeueReusableCellWithIdentifier:@"track"];
    if (!cell) cell = [[SGQueueTrackCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"track"];
    NSUInteger index = [self indexAt:path];
    SGQueueTrack *track = _queue.tracks[index];
    [cell showTrack:track positionMs:index == 0 ? _queue.positionMs : 0 playingNow:[track.uri isEqualToString:SGQueuePlayingURI()] && index == 0];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    if (_queue) playQueue(_queue, [self indexAt:path], NO);
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    NSUInteger index = [self indexAt:path];
    if (_queue.tracks.count < 2) return nil;
    __weak SGQueueDetailPage *weakSelf = self;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Remove"
        handler:^(UIContextualAction *action, UIView *source, void (^done)(BOOL)) {
            [weakSelf removeTrackAt:index];
            done(YES);
        }];
    remove.image = [UIImage systemImageNamed:@"minus.circle"];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

- (void)removeTrackAt:(NSUInteger)index {
    SGSavedQueue *queue = SGSavedQueueWithID(_identifier);
    if (!queue || index >= queue.tracks.count || queue.tracks.count < 2) return;
    NSMutableArray<SGQueueTrack *> *tracks = [queue.tracks mutableCopy];
    [tracks removeObjectAtIndex:index];
    queue.tracks = tracks;
    // The first track is the one the queue starts at; the next one starts from its beginning.
    if (index == 0) queue.positionMs = 0;
    SGSavedQueuesReplace(queue);
}

@end

SGQueueDetailPage *SGQueueDetailPageFor(NSString *identifier) {
    return SGSavedQueueWithID(identifier) ? [[SGQueueDetailPage alloc] initWithIdentifier:identifier] : nil;
}

UIViewController *SGSavedQueuesPage(void) {
    return [SGSavedQueuesPageController new];
}

NSString *SGSavedQueuesSummary(void) {
    NSUInteger count = SGSavedQueues().count;
    return count ? @(count).stringValue : @"";
}
