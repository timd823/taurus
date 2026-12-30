// The page of the chat: what was said over a field that rides on the keyboard, or on Spotify's bars when it is down.
#import "Core/SGCore.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Queues/SGQueuePlayer.h"
#import "ChatViews.h"
#import "SGAIModel.h"
#import "SGAIPlay.h"
#import "TaurusAI.h"

static const CGFloat kBar = 50;

typedef NS_ENUM(NSInteger, SGAIRowKind) { SGAIRowWelcome, SGAIRowText, SGAIRowSongs, SGAIRowChips, SGAIRowStep };

@interface SGAIRow : NSObject
@property (nonatomic) SGAIRowKind kind;
@property (nonatomic, strong) SGAIMessage *message;
@property (nonatomic, copy) NSArray<SGAIChip *> *chips;
@end

@implementation SGAIRow
+ (instancetype)row:(SGAIRowKind)kind message:(SGAIMessage *)message chips:(NSArray<SGAIChip *> *)chips {
    SGAIRow *row = [self new];
    row.kind = kind;
    row.message = message;
    row.chips = chips;
    return row;
}
@end

@interface SGAIChatPage : SGPlainPage <UITableViewDataSource, UITableViewDelegate, SGPlayerStateObserver>
@end

@implementation SGAIChatPage {
    SGAIChat *_chat;
    UITableView *_table;
    SGAIInputBar *_bar;
    CAGradientLayer *_fade;
    UIView *_fadeView;
    NSArray<SGAIRow *> *_rows;
    NSHashTable<SGAIMessage *> *_opened;   // the cards that show all their songs
    NSUInteger _seen;                      // rows on screen before; the ones after them fade in
    CGFloat _keyboard;                     // how much of the window it covers
    CGFloat _bottom;
}

- (instancetype)init {
    if (!(self = [super initWithNibName:nil bundle:nil])) return nil;
    self.title = @"Taurus AI";
    _chat = SGAISharedChat();
    _opened = [NSHashTable weakObjectsHashTable];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    _table = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _table.backgroundColor = UIColor.clearColor;
    _table.separatorStyle = UITableViewCellSeparatorStyleNone;
    _table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _table.estimatedRowHeight = 0;
    _table.sectionHeaderTopPadding = 0;
    _table.dataSource = self;
    _table.delegate = self;
    [self.view addSubview:_table];
    UITapGestureRecognizer *away = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(putAway)];
    away.cancelsTouchesInView = NO;
    [_table addGestureRecognizer:away];

    // The chat goes out behind the field instead of ending at an edge.
    _fadeView = [UIView new];
    _fadeView.userInteractionEnabled = NO;
    _fade = [CAGradientLayer layer];
    _fade.colors = @[(id)[SGPageBackground() colorWithAlphaComponent:0].CGColor, (id)SGPageBackground().CGColor];
    [_fadeView.layer addSublayer:_fade];
    [self.view addSubview:_fadeView];

    _bar = [[SGAIInputBar alloc] initWithFrame:CGRectMake(0, 0, 320, kBar)];
    __weak SGAIChatPage *weakSelf = self;
    _bar.send = ^(NSString *text) { [weakSelf send:text]; };
    _bar.stop = ^{ [weakSelf stop]; };
    [self.view addSubview:_bar];

    UILabel *title = [UILabel new];
    title.text = @"Taurus AI";
    title.font = [UIFont systemFontOfSize:17 weight:UIFontWeightSemibold];
    title.textColor = UIColor.whiteColor;
    [title sizeToFit];
    self.navigationItem.titleView = title;
    UIBarButtonItem *more = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"ellipsis.circle"] menu:[UIMenu menuWithTitle:@"" children:@[
        [UIAction actionWithTitle:@"New Chat" image:[UIImage systemImageNamed:@"square.and.pencil"] identifier:nil handler:^(UIAction *action) { [weakSelf startOver]; }],
        [UIAction actionWithTitle:@"Settings" image:[UIImage systemImageNamed:@"gearshape"] identifier:nil handler:^(UIAction *action) { SGShowPage(weakSelf, SGAISettingsPage()); }],
    ]]];
    more.accessibilityLabel = @"More";
    more.tintColor = UIColor.whiteColor;
    self.navigationItem.rightBarButtonItem = more;

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(keyboardMoves:) name:UIKeyboardWillChangeFrameNotification object:nil];
    [center addObserver:self selector:@selector(keyboardMoves:) name:UIKeyboardWillHideNotification object:nil];
    SGAddPlayerStateObserver(self);
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    __weak SGAIChatPage *weakSelf = self;
    _chat.changed = ^{ [weakSelf refresh:YES]; };
    [self refresh:NO];
}

- (void)viewDidAppear:(BOOL)animated {
    [super viewDidAppear:animated];
    [self toEnd:NO];
}

#pragma mark - what was said

- (void)buildRows {
    NSMutableArray<SGAIRow *> *rows = [NSMutableArray array];
    NSArray<SGAIMessage *> *messages = _chat.messages;
    if (!messages.count) {
        [rows addObject:[SGAIRow row:SGAIRowWelcome message:nil chips:nil]];
        [rows addObject:[SGAIRow row:SGAIRowChips message:nil chips:_chat.openers]];
    }
    for (SGAIMessage *message in messages) {
        if (message.text.length) [rows addObject:[SGAIRow row:SGAIRowText message:message chips:nil]];
        if (message.songs.count) [rows addObject:[SGAIRow row:SGAIRowSongs message:message chips:nil]];
    }
    // Only the last answer still asks something.
    SGAIMessage *last = messages.lastObject;
    if (_chat.busy) [rows addObject:[SGAIRow row:SGAIRowStep message:nil chips:nil]];
    else if (last.failed) {
        SGAIChip *again = [SGAIChip chip:_chat.german ? @"Nochmal versuchen" : @"Try again" says:@"" symbol:@"arrow.clockwise"];
        [rows addObject:[SGAIRow row:SGAIRowChips message:nil chips:@[again]]];
    } else if (last.chips.count) [rows addObject:[SGAIRow row:SGAIRowChips message:nil chips:last.chips]];
    _rows = rows;
}

- (void)refresh:(BOOL)live {
    BOOL stepping = _chat.busy && _rows.lastObject.kind == SGAIRowStep;
    NSUInteger before = _rows.count;
    [self buildRows];
    _bar.busy = _chat.busy;
    _bar.hint = _chat.german ? @"Thema, Stimmung, Song oder Künstler" : @"Theme, mood, song or artist";
    if (live && stepping && _rows.count == before) {
        NSIndexPath *path = [NSIndexPath indexPathForRow:(NSInteger)before - 1 inSection:0];
        SGAIStepCell *cell = (SGAIStepCell *)[_table cellForRowAtIndexPath:path];
        if ([cell isKindOfClass:SGAIStepCell.class]) [cell show:_chat.step];
        return;
    }
    // The row that says what it does is replaced by the answer.
    _seen = !live ? NSUIntegerMax : stepping && before ? before - 1 : MIN(before, _rows.count);
    [_table reloadData];
    if (!live) return;
    [self toEnd:YES];
    if (!_chat.busy && !_chat.messages.lastObject.mine && _chat.messages.lastObject.text) {
        UIAccessibilityPostNotification(UIAccessibilityAnnouncementNotification, _chat.messages.lastObject.text);
    }
}

// The answer is read from its first line: with a long card under it, that line stays at the top rather than its end at the bottom.
- (void)toEnd:(BOOL)animated {
    if (!_rows.count || !_chat.messages.count) return;
    [_table layoutIfNeeded];
    NSUInteger from = _rows.count - 1;
    for (NSUInteger i = _rows.count; i-- > 0;) {
        if (_rows[i].kind != SGAIRowText) continue;
        from = i;
        break;
    }
    UIEdgeInsets inset = _table.adjustedContentInset;
    CGFloat end = _table.contentSize.height + inset.bottom - _table.bounds.size.height;
    CGFloat start = [_table rectForRowAtIndexPath:[NSIndexPath indexPathForRow:(NSInteger)from inSection:0]].origin.y - inset.top;
    CGFloat y = MAX(-inset.top, MIN(end, start));
    [_table setContentOffset:CGPointMake(0, y) animated:animated];
}

- (void)send:(NSString *)text {
    [_chat say:text];
}

- (void)stop {
    [_chat stop];
}

- (void)putAway {
    [_bar.field resignFirstResponder];
}

- (void)startOver {
    if (!_chat.messages.count) return;
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"Start a New Chat?" message:@"This chat is deleted. Songs you saved stay in Saved Queues." preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    SGAIChat *chat = _chat;
    __weak SGAIChatPage *weakSelf = self;
    [alert addAction:[UIAlertAction actionWithTitle:@"New Chat" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        [chat clear];
        [weakSelf toTop];
    }]];
    SGPresentDark(alert);
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)toTop {
    [_table setContentOffset:CGPointMake(0, -_table.adjustedContentInset.top) animated:NO];
}

#pragma mark - where things are

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    CGFloat width = self.view.bounds.size.width, height = self.view.bounds.size.height;
    UIWindow *window = self.view.window;
    // Spotify's bars and the keyboard are measured from the window's end, which the page may stop short of.
    CGFloat below = window ? MAX(0, window.bounds.size.height - CGRectGetMaxY([self.view convertRect:self.view.bounds toView:window])) : 0;
    CGFloat covered = MAX(0, MAX(_keyboard, MAX(SGBarsHeight(self.view), window.safeAreaInsets.bottom)) - below);
    CGFloat side = MAX(12, self.view.safeAreaInsets.left + 12);
    _bar.frame = CGRectMake(side, height - covered - kBar - 8, width - 2 * side, kBar);
    CGFloat top = _bar.frame.origin.y - 24;
    _fadeView.frame = CGRectMake(0, top, width, height - top);
    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    _fade.frame = _fadeView.bounds;
    // Gone by the middle of the field, so nothing shows between it and Spotify's bars.
    _fade.locations = @[@0, @(MIN(1, (24 + kBar / 2) / MAX(1, height - top)))];
    [CATransaction commit];
    BOOL turned = _table.bounds.size.width != width;
    if (!CGSizeEqualToSize(_table.bounds.size, self.view.bounds.size)) _table.frame = self.view.bounds;
    CGFloat bottom = MAX(0, height - _bar.frame.origin.y + 8 - self.view.safeAreaInsets.bottom);
    if (bottom != _bottom) {
        BOOL grew = bottom > _bottom;
        _bottom = bottom;
        _table.contentInset = UIEdgeInsetsMake(0, 0, bottom, 0);
        _table.verticalScrollIndicatorInsets = _table.contentInset;
        if (grew && window && _keyboard > 0) [self toEnd:NO];
    }
    if (turned) [_table reloadData];
}

- (void)keyboardMoves:(NSNotification *)note {
    UIWindow *window = self.view.window;
    if (!window) return;
    CGRect end = [window convertRect:[note.userInfo[UIKeyboardFrameEndUserInfoKey] CGRectValue] fromCoordinateSpace:window.screen.coordinateSpace];
    BOOL hides = [note.name isEqualToString:UIKeyboardWillHideNotification];
    _keyboard = hides ? 0 : MAX(0, window.bounds.size.height - CGRectGetMinY(end));
    NSTimeInterval takes = [note.userInfo[UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    UIViewAnimationOptions curve = [note.userInfo[UIKeyboardAnimationCurveUserInfoKey] unsignedIntegerValue] << 16;
    [self.view setNeedsLayout];
    [UIView animateWithDuration:takes delay:0 options:curve | UIViewAnimationOptionBeginFromCurrentState animations:^{ [self.view layoutIfNeeded]; } completion:nil];
}

// The now playing bar comes up with the first song, and the field moves over it.
- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!self.viewIfLoaded.window) return;
    NSString *playing = SGQueuePlayingURI();
    for (UITableViewCell *cell in _table.visibleCells) {
        if ([cell isKindOfClass:SGAISongsCell.class]) [(SGAISongsCell *)cell markPlaying:playing];
    }
    __weak SGAIChatPage *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.6 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf.view setNeedsLayout]; });
}

#pragma mark - the table

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_rows.count;
}

- (CGFloat)tableView:(UITableView *)table heightForRowAtIndexPath:(NSIndexPath *)path {
    SGAIRow *row = _rows[(NSUInteger)path.row];
    CGFloat width = table.bounds.size.width;
    switch (row.kind) {
        case SGAIRowWelcome: return [SGAIWelcomeCell heightFor:_chat.german width:width];
        case SGAIRowText: return [SGAITextCell heightFor:row.message.text mine:row.message.mine width:width];
        case SGAIRowSongs: return [SGAISongsCell heightFor:row.message all:[_opened containsObject:row.message]];
        case SGAIRowChips: return [SGAIChipsCell heightFor:row.chips width:width];
        case SGAIRowStep: return [SGAIStepCell height];
    }
    return 0;
}

static id cellOf(UITableView *table, Class cls) {
    NSString *name = NSStringFromClass(cls);
    return [table dequeueReusableCellWithIdentifier:name] ?: [(UITableViewCell *)[cls alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:name];
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    SGAIRow *row = _rows[(NSUInteger)path.row];
    __weak SGAIChatPage *weakSelf = self;
    switch (row.kind) {
        case SGAIRowWelcome: {
            SGAIWelcomeCell *cell = cellOf(table, SGAIWelcomeCell.class);
            [cell show:_chat.german];
            return cell;
        }
        case SGAIRowText: {
            SGAITextCell *cell = cellOf(table, SGAITextCell.class);
            [cell show:row.message.text mine:row.message.mine];
            return cell;
        }
        case SGAIRowChips: {
            SGAIChipsCell *cell = cellOf(table, SGAIChipsCell.class);
            [cell show:row.chips];
            cell.tapped = ^(SGAIChip *chip) { [weakSelf tapped:chip]; };
            return cell;
        }
        case SGAIRowStep: {
            SGAIStepCell *cell = cellOf(table, SGAIStepCell.class);
            [cell show:_chat.step];
            return cell;
        }
        case SGAIRowSongs: break;
    }
    SGAISongsCell *cell = cellOf(table, SGAISongsCell.class);
    SGAIMessage *message = row.message;
    [cell show:message all:[_opened containsObject:message] playing:SGQueuePlayingURI()];
    cell.act = ^(SGAIDeed deed, NSUInteger index) { SGAIPerformShowing(deed, message.songs, index, message.title); };
    cell.queueOne = ^(NSUInteger index) { if (index < message.songs.count) SGAIPerformShowing(SGAIDeedQueue, @[message.songs[index]], 0, nil); };
    cell.showAll = ^{ [weakSelf open:message]; };
    cell.menuFor = ^UIMenu *(NSUInteger index) { return [weakSelf menuFor:message at:index]; };
    return cell;
}

- (void)tableView:(UITableView *)table willDisplayCell:(UITableViewCell *)cell forRowAtIndexPath:(NSIndexPath *)path {
    if ((NSUInteger)path.row < _seen) {
        cell.contentView.alpha = 1;
        cell.contentView.transform = CGAffineTransformIdentity;
        return;
    }
    _seen = (NSUInteger)path.row + 1;
    cell.contentView.alpha = 0;
    if (!UIAccessibilityIsReduceMotionEnabled()) cell.contentView.transform = CGAffineTransformMakeTranslation(0, 14);
    [UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
        cell.contentView.alpha = 1;
        cell.contentView.transform = CGAffineTransformIdentity;
    } completion:nil];
}

- (void)tapped:(SGAIChip *)chip {
    [self putAway];
    if (chip.message.length) [_chat tap:chip];
    else [_chat retry];
}

- (void)open:(SGAIMessage *)message {
    [_opened addObject:message];
    _seen = NSUIntegerMax;
    [_table reloadData];
}

- (UIMenu *)menuFor:(SGAIMessage *)message at:(NSUInteger)index {
    if (index >= message.songs.count) return nil;
    SGAISong *song = message.songs[index];
    __weak SGAIChatPage *weakSelf = self;
    NSString *like = song.title.length ? [NSString stringWithFormat:_chat.german ? @"Songs wie %@ von %@" : @"Songs like %@ by %@", song.title, song.artists.firstObject ?: song.artistLine] : nil;
    NSMutableArray<UIMenuElement *> *items = [NSMutableArray array];
    [items addObject:[UIAction actionWithTitle:@"Play" image:[UIImage systemImageNamed:@"play.fill"] identifier:nil handler:^(UIAction *action) {
        SGAIPerformShowing(SGAIDeedPlay, message.songs, index, message.title);
    }]];
    [items addObject:[UIAction actionWithTitle:@"Add to Queue" image:[UIImage systemImageNamed:@"text.badge.plus"] identifier:nil handler:^(UIAction *action) {
        SGAIPerformShowing(SGAIDeedQueue, @[song], 0, nil);
    }]];
    if (like) [items addObject:[UIAction actionWithTitle:@"More Like This" image:[UIImage systemImageNamed:@"sparkles"] identifier:nil handler:^(UIAction *action) {
        [weakSelf send:like];
    }]];
    [items addObject:[UIAction actionWithTitle:@"Copy Link" image:[UIImage systemImageNamed:@"link"] identifier:nil handler:^(UIAction *action) {
        UIPasteboard.generalPasteboard.string = [@"https://open.spotify.com/track/" stringByAppendingString:SGAIIdentifier(song.uri) ?: @""];
    }]];
    return [UIMenu menuWithTitle:@"" children:items];
}

@end

UIViewController *SGTaurusAIPage(void) {
    return [SGAIChatPage new];
}
