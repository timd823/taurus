// Mod Settings > Offline Lyrics, and Lyrics > Offline Lyrics. A header the way Apple heads a feature's page in
// Settings, what is saved counted on a card the way iPhone Storage counts an app's, then the switches, Save Now and
// the saved songs: a list laid out as the Music app lays out downloaded songs, and a song's saved lines on a page of
// their own, set large and bold as the Music app sets lyrics.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsSources/LyricsSources.h"
#import "Shared/Queues/SGQueueStore.h"
#import "Shared/Queues/SGQueueViews.h"
#import "OfflineLyrics.h"

static const CGFloat kTile = 64, kCardHeight = 120, kMargin = 20;

static UILabel *makeLabel(CGFloat size, UIFontWeight weight, UIColor *color) {
    UILabel *label = [UILabel new];
    label.font = [UIFont systemFontOfSize:size weight:weight];
    label.textColor = color;
    return label;
}

static UIColor *secondaryText(void) {
    return [UIColor colorWithWhite:1 alpha:0.55];
}

static NSString *bytesText(unsigned long long bytes) {
    return [NSByteCountFormatter stringFromByteCount:(long long)bytes countStyle:NSByteCountFormatterCountStyleFile];
}

static NSString *countText(NSUInteger count) {
    return [NSNumberFormatter localizedStringFromNumber:@(count) numberStyle:NSNumberFormatterDecimalStyle];
}

static NSString *timingText(NSInteger timing) {
    if (timing == (NSInteger)SGKaraokeTimingWords) return @"Word Synced";
    if (timing == (NSInteger)SGKaraokeTimingLine) return @"Line Synced";
    return @"Plain Text";
}

static NSString *dayText(NSDate *date) {
    if (!date) return @"";
    NSCalendar *calendar = NSCalendar.currentCalendar;
    if ([calendar isDateInToday:date]) return @"Today";
    if ([calendar isDateInYesterday:date]) return @"Yesterday";
    NSDateFormatter *format = [NSDateFormatter new];
    format.dateFormat = [NSDateFormatter dateFormatFromTemplate:@"d MMM yyyy" options:0 locale:NSLocale.currentLocale];
    return [format stringFromDate:date];
}

static void announce(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGOfflineLyricsDidChangeNotification object:nil];
}

static void confirm(NSString *title, NSString *message, NSString *action, void (^done)(void)) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:action style:UIAlertActionStyleDestructive handler:^(UIAlertAction *chosen) { done(); }]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

#pragma mark - the header

@interface SGOfflineLyricsHeader : UIView
- (void)reload;
- (CGFloat)heightForWidth:(CGFloat)width;
@end

@implementation SGOfflineLyricsHeader {
    UIView *_tile, *_card, *_divider, *_dot;
    UIImageView *_glyph;
    UILabel *_title, *_text, *_count, *_countCaption, *_size, *_sizeCaption, *_status;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if (!(self = [super initWithFrame:frame])) return nil;
    _tile = [UIView new];
    _tile.backgroundColor = SGAccentMark();
    _tile.layer.cornerRadius = 15;
    _tile.layer.cornerCurve = kCACornerCurveContinuous;
    [self addSubview:_tile];
    _glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"text.quote"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:28 weight:UIImageSymbolWeightSemibold]]];
    _glyph.tintColor = SGOnAccent();
    _glyph.contentMode = UIViewContentModeCenter;
    [_tile addSubview:_glyph];
    _title = makeLabel(28, UIFontWeightBold, UIColor.whiteColor);
    _title.text = @"Offline Lyrics";
    _title.textAlignment = NSTextAlignmentCenter;
    _title.accessibilityTraits = UIAccessibilityTraitHeader;
    [self addSubview:_title];
    _text = makeLabel(15, UIFontWeightRegular, SGGrey());
    _text.text = @"Lyrics from your sources, Spicy Lyrics and Apple Music's among them, are kept on this iPhone and show by themselves when there is no connection.";
    _text.textAlignment = NSTextAlignmentCenter;
    _text.numberOfLines = 0;
    [self addSubview:_text];

    _card = [UIView new];
    _card.backgroundColor = SGCardBackground();
    _card.layer.cornerRadius = 14;
    _card.layer.cornerCurve = kCACornerCurveContinuous;
    _card.isAccessibilityElement = YES;
    _card.accessibilityLabel = @"Saved lyrics";
    [self addSubview:_card];
    _count = makeLabel(28, UIFontWeightBold, UIColor.whiteColor);
    _count.font = [UIFont monospacedDigitSystemFontOfSize:28 weight:UIFontWeightBold];
    _count.adjustsFontSizeToFitWidth = YES;
    _count.minimumScaleFactor = 0.6;
    _countCaption = makeLabel(12, UIFontWeightSemibold, SGGrey());
    _size = makeLabel(28, UIFontWeightBold, UIColor.whiteColor);
    _size.adjustsFontSizeToFitWidth = YES;
    _size.minimumScaleFactor = 0.6;
    _sizeCaption = makeLabel(12, UIFontWeightSemibold, SGGrey());
    _sizeCaption.text = @"ON THIS IPHONE";
    _divider = [UIView new];
    _divider.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    _dot = [UIView new];
    _dot.layer.cornerRadius = 4;
    _status = makeLabel(13, UIFontWeightSemibold, UIColor.whiteColor);
    _status.adjustsFontSizeToFitWidth = YES;
    _status.minimumScaleFactor = 0.8;
    for (UIView *view in @[_count, _countCaption, _size, _sizeCaption, _divider, _dot, _status]) [_card addSubview:view];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reload) name:SGOfflineLyricsDidChangeNotification object:nil];
    [self reload];
    return self;
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)reload {
    NSUInteger count = SGOfflineLyricsCount();
    _count.text = countText(count);
    _countCaption.text = count == 1 ? @"SONG" : @"SONGS";
    _size.text = bytesText(SGOfflineLyricsBytes());
    UIColor *dot;
    NSString *status;
    if (!SGOfflineLyricsOn()) {
        dot = SGGrey();
        status = @"Off · saved lyrics are not used";
    } else if (SGOfflineLyricsSaving()) {
        dot = SGAccentMark();
        status = [NSString stringWithFormat:@"Saving · %@", SGOfflineLyricsSavingStatus() ?: @""];
    } else if (!SGOfflineLyricsOnline()) {
        dot = UIColor.systemOrangeColor;
        status = @"No connection · saved lyrics are shown";
    } else {
        dot = UIColor.systemGreenColor;
        status = @"Online · lyrics are saved as songs play";
    }
    _dot.backgroundColor = dot;
    _status.text = status;
    _card.accessibilityValue = [NSString stringWithFormat:@"%@ %@, %@, %@", _count.text, _countCaption.text.lowercaseString, _size.text, status];
}

- (CGFloat)textHeightForWidth:(CGFloat)width {
    return ceil([_text sizeThatFits:CGSizeMake(width, CGFLOAT_MAX)].height);
}

- (CGFloat)heightForWidth:(CGFloat)width {
    CGFloat inner = width - self.layoutMargins.left - self.layoutMargins.right;
    return 12 + kTile + 14 + 34 + 6 + [self textHeightForWidth:inner - 24] + 20 + kCardHeight + 12;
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
    _card.frame = CGRectMake(left, y, inner, kCardHeight);
    CGFloat column = (inner - 32) / 2;
    _count.frame = CGRectMake(16, 14, column - 8, 34);
    _countCaption.frame = CGRectMake(16, 50, column - 8, 16);
    _size.frame = CGRectMake(16 + column, 14, column, 34);
    _sizeCaption.frame = CGRectMake(16 + column, 50, column, 16);
    CGFloat hairline = 1 / MAX(1, self.window.screen.scale ?: UIScreen.mainScreen.scale);
    _divider.frame = CGRectMake(16, 80, inner - 32, hairline);
    _dot.frame = CGRectMake(16, 93, 8, 8);
    _status.frame = CGRectMake(32, 88, inner - 48, 18);
}

@end

#pragma mark - a song's saved lines

@interface SGOfflineLyricsLinesPage : SGPage
- (instancetype)initWithEntry:(SGOfflineLyricsEntry *)entry;
@end

@implementation SGOfflineLyricsLinesPage {
    SGOfflineLyricsEntry *_entry;
    // Each line as the page shows it: its text, and under it what is sung beside it and its translation.
    NSArray<NSArray<NSString *> *> *_lines;
    BOOL _unreadable;
    UIView *_header;
    SGQueueArtworkView *_artwork;
    UILabel *_title, *_artist, *_meta, *_compactTitle;
    CGFloat _laidOutWidth;
}

- (instancetype)initWithEntry:(SGOfflineLyricsEntry *)entry {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    _entry = entry;
    _lines = @[];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *table = self.tableView;
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.rowHeight = UITableViewAutomaticDimension;
    table.estimatedRowHeight = 44;
    table.allowsSelection = NO;
    _header = [UIView new];
    _artwork = [SGQueueArtworkView new];
    _artwork.cornerRadius = 8;
    SGQueueTrack *cover = [SGQueueTrack new];
    cover.artwork = _entry.artwork;
    [_artwork showTrack:cover];
    [_header addSubview:_artwork];
    _title = makeLabel(20, UIFontWeightBold, UIColor.whiteColor);
    _title.numberOfLines = 2;
    _title.text = _entry.title ?: @"Unknown Song";
    [_header addSubview:_title];
    _artist = makeLabel(16, UIFontWeightRegular, SGAccentMark());
    _artist.text = _entry.artist ?: @"";
    [_header addSubview:_artist];
    _meta = makeLabel(11, UIFontWeightSemibold, secondaryText());
    _meta.numberOfLines = 2;
    NSMutableArray<NSString *> *meta = [NSMutableArray array];
    if (_entry.provider.length) [meta addObject:_entry.provider];
    [meta addObject:timingText(_entry.timing)];
    [meta addObject:bytesText(_entry.bytes)];
    [meta addObject:[NSString stringWithFormat:@"Saved %@", dayText(_entry.saved)]];
    _meta.text = [meta componentsJoinedByString:@" · "].uppercaseString;
    [_header addSubview:_meta];
    _compactTitle = makeLabel(17, UIFontWeightSemibold, UIColor.whiteColor);
    _compactTitle.text = _entry.title;
    _compactTitle.alpha = 0;
    [_compactTitle sizeToFit];
    self.navigationItem.titleView = _compactTitle;
    UIBarButtonItem *remove = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"trash"] style:UIBarButtonItemStylePlain
                                                              target:self action:@selector(deleteTapped)];
    remove.accessibilityLabel = @"Delete Saved Lyrics";
    self.navigationItem.rightBarButtonItem = remove;
    __weak SGOfflineLyricsLinesPage *weakSelf = self;
    SGOfflineLyricsLoad(_entry.trackID, ^(SGLyricsResult *lyrics) {
        [weakSelf showLyrics:lyrics];
    });
}

- (void)showLyrics:(SGLyricsResult *)lyrics {
    NSMutableArray<NSArray<NSString *> *> *lines = [NSMutableArray array];
    if (lyrics.karaokeLines.count) {
        for (SGKaraokeLine *line in lyrics.karaokeLines) {
            NSString *text = SGKaraokeLineText(line);
            if (!text.length) continue;
            NSMutableArray<NSString *> *under = [NSMutableArray array];
            NSString *backing = line.backing ? SGKaraokeLineText(line.backing) : nil;
            if (backing.length) [under addObject:[NSString stringWithFormat:@"(%@)", backing]];
            if (line.translation.length) [under addObject:line.translation];
            [lines addObject:@[text, [under componentsJoinedByString:@"\n"]]];
        }
    } else {
        for (NSString *text in lyrics.texts) {
            if (text.length && ![text isEqualToString:@"♪"]) [lines addObject:@[text, @""]];
        }
    }
    _lines = lines;
    _unreadable = !lyrics;
    [self.tableView reloadData];
}

- (void)deleteTapped {
    NSString *trackID = _entry.trackID;
    __weak SGOfflineLyricsLinesPage *weakSelf = self;
    confirm(@"Delete Saved Lyrics?", @"The song's lyrics are saved again the next time it plays online.", @"Delete", ^{
        SGOfflineLyricsDelete(@[trackID]);
        [weakSelf.navigationController popViewControllerAnimated:YES];
    });
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
    CGFloat width = self.tableView.bounds.size.width;
    if (fabs(width - _laidOutWidth) <= 0.5) return;
    _laidOutWidth = width;
    const CGFloat side = 88, gap = 16;
    CGFloat textX = kMargin + side + gap, textWidth = width - textX - kMargin;
    CGFloat titleHeight = MIN(ceil([_title sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height), 52);
    CGFloat metaHeight = MIN(ceil([_meta sizeThatFits:CGSizeMake(textWidth, CGFLOAT_MAX)].height), 30);
    CGFloat textHeight = titleHeight + 2 + 20 + 6 + metaHeight;
    CGFloat height = MAX(side, textHeight) + 32;
    _artwork.frame = CGRectMake(kMargin, 8, side, side);
    CGFloat y = 8 + MAX(0, (side - textHeight) / 2);
    _title.frame = CGRectMake(textX, y, textWidth, titleHeight);
    _artist.frame = CGRectMake(textX, y + titleHeight + 2, textWidth, 20);
    _meta.frame = CGRectMake(textX, y + titleHeight + 2 + 20 + 6, textWidth, metaHeight);
    _header.frame = CGRectMake(0, 0, width, height);
    self.tableView.tableHeaderView = _header;
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    _compactTitle.alpha = MIN(1, MAX(0, (offset - 40) / 18));
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_lines.count;
}

- (UIView *)tableView:(UITableView *)table viewForFooterInSection:(NSInteger)section {
    if (!_unreadable) return nil;
    return SGSectionFooter(table, @"These lyrics could not be read. They are looked up again the next time the song plays online.");
}

- (CGFloat)tableView:(UITableView *)table heightForFooterInSection:(NSInteger)section {
    return _unreadable ? SGSectionFooterHeight(table, @"These lyrics could not be read. They are looked up again the next time the song plays online.") : CGFLOAT_MIN;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    UITableViewCell *cell = [table dequeueReusableCellWithIdentifier:@"line"];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"line"];
        cell.backgroundColor = UIColor.clearColor;
    }
    NSArray<NSString *> *line = _lines[(NSUInteger)path.row];
    UIListContentConfiguration *content = [UIListContentConfiguration cellConfiguration];
    content.text = line[0];
    content.textProperties.font = [UIFont systemFontOfSize:24 weight:UIFontWeightBold];
    content.textProperties.color = [UIColor colorWithWhite:1 alpha:0.92];
    content.secondaryText = line[1].length ? line[1] : nil;
    content.secondaryTextProperties.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
    content.secondaryTextProperties.color = secondaryText();
    content.textToSecondaryTextVerticalPadding = 4;
    content.directionalLayoutMargins = NSDirectionalEdgeInsetsMake(9, kMargin - 4, 9, kMargin - 4);
    cell.contentConfiguration = content;
    return cell;
}

@end

#pragma mark - the saved songs

@interface SGOfflineLyricsSongCell : UITableViewCell
- (void)showEntry:(SGOfflineLyricsEntry *)entry;
@end

@implementation SGOfflineLyricsSongCell {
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
    _trailing = makeLabel(13, UIFontWeightRegular, secondaryText());
    _trailing.textAlignment = NSTextAlignmentRight;
    [self.contentView addSubview:_trailing];
    _line = [UIView new];
    _line.backgroundColor = [UIColor colorWithWhite:1 alpha:0.1];
    [self.contentView addSubview:_line];
    return self;
}

- (void)showEntry:(SGOfflineLyricsEntry *)entry {
    _title.text = entry.title ?: @"Unknown Song";
    NSMutableArray<NSString *> *detail = [NSMutableArray array];
    if (entry.artist.length) [detail addObject:entry.artist];
    if (entry.provider.length) [detail addObject:entry.provider];
    _detail.text = [detail componentsJoinedByString:@" · "];
    _trailing.text = timingText(entry.timing);
    _trailing.textColor = entry.timing == (NSInteger)SGKaraokeTimingWords ? SGAccentMark() : secondaryText();
    SGQueueTrack *cover = [SGQueueTrack new];
    cover.artwork = entry.artwork;
    [_artwork showTrack:cover];
    self.accessibilityLabel = [NSString stringWithFormat:@"%@, %@, %@", _title.text, _detail.text, _trailing.text];
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat width = self.contentView.bounds.size.width, height = self.contentView.bounds.size.height;
    _artwork.frame = CGRectMake(kMargin, (height - 48) / 2, 48, 48);
    [_trailing sizeToFit];
    CGFloat trailingWidth = MIN(_trailing.bounds.size.width, 100);
    _trailing.frame = CGRectMake(width - kMargin - trailingWidth, (height - 18) / 2, trailingWidth, 18);
    CGFloat textX = kMargin + 48 + 14, textWidth = CGRectGetMinX(_trailing.frame) - 10 - textX;
    _title.frame = CGRectMake(textX, height / 2 - 21, textWidth, 21);
    _detail.frame = CGRectMake(textX, height / 2 + 1, textWidth, 19);
    CGFloat hairline = 1 / MAX(1, self.window.screen.scale ?: UIScreen.mainScreen.scale);
    _line.frame = CGRectMake(textX, height - hairline, width - textX, hairline);
}

@end

typedef NS_ENUM(NSInteger, SGOfflineLyricsOrder) {
    SGOfflineLyricsOrderRecent,
    SGOfflineLyricsOrderTitle,
    SGOfflineLyricsOrderArtist,
};

@interface SGOfflineLyricsListPage : SGPage <UISearchBarDelegate>
@end

@implementation SGOfflineLyricsListPage {
    NSArray<SGOfflineLyricsEntry *> *_shown;
    NSString *_filter;
    SGOfflineLyricsOrder _order;
    UIView *_header;
    UISearchBar *_search;
    UILabel *_compactTitle, *_emptyTitle, *_emptyText;
    UIView *_empty;
}

- (instancetype)init {
    if (!(self = [super initWithStyle:UITableViewStylePlain])) return nil;
    self.title = @"Saved Lyrics";
    _shown = @[];
    return self;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    UITableView *table = self.tableView;
    table.separatorStyle = UITableViewCellSeparatorStyleNone;
    table.rowHeight = 64;
    table.keyboardDismissMode = UIScrollViewKeyboardDismissModeOnDrag;
    _header = [[UIView alloc] initWithFrame:CGRectMake(0, 0, self.view.bounds.size.width, 104)];
    UILabel *large = makeLabel(34, UIFontWeightBold, UIColor.whiteColor);
    large.text = @"Saved Lyrics";
    large.accessibilityTraits = UIAccessibilityTraitHeader;
    large.frame = CGRectMake(kMargin, 6, _header.bounds.size.width - 2 * kMargin, 42);
    large.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:large];
    _search = [UISearchBar new];
    _search.searchBarStyle = UISearchBarStyleMinimal;
    _search.placeholder = @"Songs, Artists or Sources";
    _search.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    _search.delegate = self;
    _search.frame = CGRectMake(kMargin - 8, 54, _header.bounds.size.width - 2 * (kMargin - 8), 44);
    _search.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_header addSubview:_search];
    table.tableHeaderView = _header;

    _empty = [UIView new];
    UIImageView *glyph = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"quote.bubble"
        withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:44 weight:UIImageSymbolWeightRegular]]];
    glyph.tintColor = secondaryText();
    glyph.contentMode = UIViewContentModeCenter;
    glyph.tag = 1;
    [_empty addSubview:glyph];
    _emptyTitle = makeLabel(22, UIFontWeightBold, UIColor.whiteColor);
    _emptyTitle.textAlignment = NSTextAlignmentCenter;
    [_empty addSubview:_emptyTitle];
    _emptyText = makeLabel(15, UIFontWeightRegular, secondaryText());
    _emptyText.textAlignment = NSTextAlignmentCenter;
    _emptyText.numberOfLines = 0;
    [_empty addSubview:_emptyText];

    _compactTitle = makeLabel(17, UIFontWeightSemibold, UIColor.whiteColor);
    _compactTitle.text = @"Saved Lyrics";
    [_compactTitle sizeToFit];
    _compactTitle.alpha = 0;
    self.navigationItem.titleView = _compactTitle;
    [self updateOrderMenu];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(reloadEntries) name:SGOfflineLyricsDidChangeNotification object:nil];
    [self reloadEntries];
}

- (void)dealloc {
    [NSNotificationCenter.defaultCenter removeObserver:self];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];
    SGInsetForBars(self.tableView);
    UITableView *table = self.tableView;
    // The background does not scroll or sit under the bars' inset as the rows do: placed under the header as it shows.
    CGFloat width = table.bounds.size.width, top = table.adjustedContentInset.top + CGRectGetMaxY(_header.frame);
    CGFloat textHeight = ceil([_emptyText sizeThatFits:CGSizeMake(width - 80, CGFLOAT_MAX)].height);
    _empty.frame = CGRectMake(0, top + 40, width, 70 + 34 + textHeight);
    [_empty viewWithTag:1].frame = CGRectMake(0, 0, width, 56);
    _emptyTitle.frame = CGRectMake(40, 66, width - 80, 28);
    _emptyText.frame = CGRectMake(40, 100, width - 80, textHeight);
}

- (void)scrollViewDidScroll:(UIScrollView *)scrollView {
    CGFloat offset = scrollView.contentOffset.y + scrollView.adjustedContentInset.top;
    _compactTitle.alpha = MIN(1, MAX(0, (offset - 30) / 18));
}

- (void)updateOrderMenu {
    __weak SGOfflineLyricsListPage *weakSelf = self;
    NSArray<NSString *> *names = @[@"Recently Saved", @"Title", @"Artist"];
    NSMutableArray<UIAction *> *actions = [NSMutableArray array];
    [names enumerateObjectsUsingBlock:^(NSString *name, NSUInteger index, BOOL *stop) {
        UIAction *action = [UIAction actionWithTitle:name image:nil identifier:nil handler:^(UIAction *chosen) {
            [weakSelf orderBy:(SGOfflineLyricsOrder)index];
        }];
        action.state = (NSUInteger)self->_order == index ? UIMenuElementStateOn : UIMenuElementStateOff;
        [actions addObject:action];
    }];
    UIMenu *menu = [UIMenu menuWithTitle:@"Sort By" children:actions];
    UIBarButtonItem *sort = [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"arrow.up.arrow.down"] menu:menu];
    sort.accessibilityLabel = @"Sort";
    self.navigationItem.rightBarButtonItem = sort;
}

- (void)orderBy:(SGOfflineLyricsOrder)order {
    _order = order;
    [self updateOrderMenu];
    [self reloadEntries];
}

static BOOL matches(SGOfflineLyricsEntry *entry, NSString *filter) {
    for (NSString *text in @[entry.title ?: @"", entry.artist ?: @"", entry.album ?: @"", entry.provider ?: @""]) {
        if ([text rangeOfString:filter options:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch].location != NSNotFound) return YES;
    }
    return NO;
}

- (void)reloadEntries {
    NSArray<SGOfflineLyricsEntry *> *entries = SGOfflineLyricsEntries();
    BOOL anything = entries.count > 0;
    if (_filter.length) {
        NSMutableArray<SGOfflineLyricsEntry *> *found = [NSMutableArray array];
        for (SGOfflineLyricsEntry *entry in entries) {
            if (matches(entry, _filter)) [found addObject:entry];
        }
        entries = found;
    }
    if (_order != SGOfflineLyricsOrderRecent) {
        BOOL byArtist = _order == SGOfflineLyricsOrderArtist;
        entries = [entries sortedArrayUsingComparator:^NSComparisonResult(SGOfflineLyricsEntry *a, SGOfflineLyricsEntry *b) {
            NSString *x = (byArtist ? a.artist : a.title) ?: @"", *y = (byArtist ? b.artist : b.title) ?: @"";
            NSComparisonResult result = [x localizedStandardCompare:y];
            return result != NSOrderedSame ? result : [(a.title ?: @"") localizedStandardCompare:b.title ?: @""];
        }];
    }
    // A song deleted with a swipe is already gone from the list; reloading now would cut its animation short.
    NSArray *before = [_shown valueForKey:@"trackID"], *after = [entries valueForKey:@"trackID"];
    _shown = entries;
    _emptyTitle.text = anything ? @"No Results" : @"No Saved Lyrics";
    _emptyText.text = anything ? @"Try another song, artist or source." : @"Lyrics are saved as songs play, or all at once with Save Now.";
    _search.hidden = !anything;
    self.tableView.backgroundView = nil;
    if (!entries.count) {
        UIView *background = [UIView new];
        [background addSubview:_empty];
        self.tableView.backgroundView = background;
    }
    [self.view setNeedsLayout];
    if (![before isEqualToArray:after]) [self.tableView reloadData];
}

- (void)searchBar:(UISearchBar *)searchBar textDidChange:(NSString *)text {
    _filter = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    [self reloadEntries];
}

- (void)searchBarSearchButtonClicked:(UISearchBar *)searchBar {
    [searchBar resignFirstResponder];
}

- (NSInteger)tableView:(UITableView *)table numberOfRowsInSection:(NSInteger)section {
    return (NSInteger)_shown.count;
}

- (UITableViewCell *)tableView:(UITableView *)table cellForRowAtIndexPath:(NSIndexPath *)path {
    SGOfflineLyricsSongCell *cell = (SGOfflineLyricsSongCell *)[table dequeueReusableCellWithIdentifier:@"song"];
    if (!cell) cell = [[SGOfflineLyricsSongCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"song"];
    [cell showEntry:_shown[(NSUInteger)path.row]];
    return cell;
}

- (void)tableView:(UITableView *)table didSelectRowAtIndexPath:(NSIndexPath *)path {
    [table deselectRowAtIndexPath:path animated:YES];
    [_search resignFirstResponder];
    SGOfflineLyricsEntry *entry = _shown[(NSUInteger)path.row];
    [self.navigationController pushViewController:[[SGOfflineLyricsLinesPage alloc] initWithEntry:entry] animated:YES];
}

- (UISwipeActionsConfiguration *)tableView:(UITableView *)table trailingSwipeActionsConfigurationForRowAtIndexPath:(NSIndexPath *)path {
    __weak SGOfflineLyricsListPage *weakSelf = self;
    NSString *trackID = _shown[(NSUInteger)path.row].trackID;
    UIContextualAction *remove = [UIContextualAction contextualActionWithStyle:UIContextualActionStyleDestructive title:@"Delete"
        handler:^(UIContextualAction *action, UIView *source, void (^done)(BOOL)) {
            [weakSelf removeTrack:trackID];
            done(YES);
        }];
    remove.image = [UIImage systemImageNamed:@"trash"];
    return [UISwipeActionsConfiguration configurationWithActions:@[remove]];
}

- (void)removeTrack:(NSString *)trackID {
    NSUInteger index = [_shown indexOfObjectPassingTest:^BOOL(SGOfflineLyricsEntry *entry, NSUInteger i, BOOL *stop) {
        return [entry.trackID isEqualToString:trackID];
    }];
    if (index == NSNotFound) return;
    NSMutableArray<SGOfflineLyricsEntry *> *shown = [_shown mutableCopy];
    [shown removeObjectAtIndex:index];
    _shown = shown;
    [self.tableView deleteRowsAtIndexPaths:@[[NSIndexPath indexPathForRow:(NSInteger)index inSection:0]] withRowAnimation:UITableViewRowAnimationAutomatic];
    SGOfflineLyricsDelete(@[trackID]);
}

@end

#pragma mark - the page

@interface SGOfflineLyricsSettingsPage : SGModPage
@property (nonatomic, strong) SGOfflineLyricsHeader *header;
@end

@implementation SGOfflineLyricsSettingsPage

- (void)viewDidLoad {
    [super viewDidLoad];
    self.tableView.tableHeaderView = self.header;
}

// The header keeps the height it is given, so it is sized here and handed back to the table only when that changes.
- (void)viewWillLayoutSubviews {
    [super viewWillLayoutSubviews];
    UITableView *table = self.tableView;
    CGFloat width = table.bounds.size.width;
    self.header.layoutMargins = UIEdgeInsetsMake(0, table.layoutMargins.left, 0, table.layoutMargins.right);
    CGSize size = CGSizeMake(width, [self.header heightForWidth:width]);
    if (CGSizeEqualToSize(self.header.bounds.size, size)) return;
    self.header.frame = (CGRect){CGPointZero, size};
    table.tableHeaderView = self.header;
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self.header reload];
}

@end

UIViewController *SGOfflineLyricsPage(void) {
    SGOfflineLyricsHeader *header = [SGOfflineLyricsHeader new];

    SGModRow *save = SGSwitchRow(@"Save Lyrics", @"As songs play", SGKeyOfflineLyrics);
    save.changed = ^(BOOL on) { announce(); };
    SGModRow *upcoming = SGSwitchRow(@"Save Songs Up Next", [NSString stringWithFormat:@"The next %d in the queue, ahead of time", SGOfflineLyricsUpcomingCount],
                                     SGKeyOfflineLyricsUpcoming);
    upcoming.visible = ^BOOL { return SGOfflineLyricsOn(); };
    SGModRow *noSource = SGWarningRow(@"No lyrics source is on", @"Turn one on under Lyrics, Sources", nil);
    noSource.visible = ^BOOL { return !SGLyricsEnabled(); };

    SGModRow *queue = SGActionRow(@"Current Queue", @"Every song of what plays now", ^{ SGOfflineLyricsSaveNow(SGOfflineLyricsBatchQueue); });
    queue.visible = ^BOOL { return !SGOfflineLyricsSaving(); };
    queue.refreshOn = SGOfflineLyricsDidChangeNotification;
    SGModRow *most = SGActionRow(@"Most Played", @"Your 100 most played songs", ^{ SGOfflineLyricsSaveNow(SGOfflineLyricsBatchMostPlayed); });
    most.visible = ^BOOL { return !SGOfflineLyricsSaving(); };
    SGModRow *saving = SGStatRow(@"Saving", ^NSString *{ return SGOfflineLyricsSavingStatus() ?: @""; });
    saving.progress = ^double { return SGOfflineLyricsSavingProgress(); };
    saving.visible = ^BOOL { return SGOfflineLyricsSaving(); };
    saving.refreshOn = SGOfflineLyricsDidChangeNotification;
    SGModRow *stop = SGActionRow(@"Stop Saving", nil, ^{ SGOfflineLyricsStopSaving(); });
    stop.visible = ^BOOL { return SGOfflineLyricsSaving(); };

    SGModRow *songs = SGPageRow(@"Saved Songs", ^UIViewController *{ return [SGOfflineLyricsListPage new]; });
    songs.value = ^NSString *{ return countText(SGOfflineLyricsCount()); };
    SGModRow *storage = SGStatRow(@"Storage", ^NSString *{ return bytesText(SGOfflineLyricsBytes()); });
    storage.refreshOn = SGOfflineLyricsDidChangeNotification;
    SGModRow *deleteAll = SGActionRow(@"Delete All Saved Lyrics", nil, ^{
        confirm(@"Delete All Saved Lyrics?", @"Songs are saved again as they play online.", @"Delete All", ^{ SGOfflineLyricsDeleteAll(); });
    });
    deleteAll.color = SGRed();
    deleteAll.visible = ^BOOL { return SGOfflineLyricsCount() > 0; };

    NSArray<SGModSection *> *sections = @[
        SGNotedSection(nil, @[SGWithSymbol(save, @"arrow.down.circle"),
                              SGWithSymbol(upcoming, @"text.line.first.and.arrowtriangle.forward"), noSource],
                       @"Lyrics are saved from your sources, Spicy Lyrics and Apple Music's through BiniLyrics among them. With no "
                       @"connection they show by themselves, under both looks: on the lyrics page, the lock screen and the Live "
                       @"Activity. Songs up next wait while Low Data Mode is on."),
        SGNotedSection(@"Save Now", @[SGWithSymbol(queue, @"list.bullet"), SGWithSymbol(most, @"chart.bar"),
                                      SGWithSymbol(saving, @"arrow.down.circle.dotted"), SGWithSymbol(stop, @"stop.circle")],
                       @"Looks up every song without saved lyrics, one after another. Keep Spotify open until it is done."),
        SGNotedSection(@"Saved", @[SGWithSymbol(songs, @"music.note.list"), storage, deleteAll],
                       [NSString stringWithFormat:@"Up to %@ songs are kept; the ones saved longest ago make room. Saved lyrics "
                                                  @"stay out of iCloud backups.", countText(SGOfflineLyricsMostKept)]),
    ];
    SGOfflineLyricsSettingsPage *page = [[SGOfflineLyricsSettingsPage alloc] initWithTitle:@"Offline Lyrics" intro:nil sections:sections footer:nil];
    page.header = header;
    return page;
}

NSString *SGOfflineLyricsSummary(void) {
    if (!SGOfflineLyricsOn()) return @"Off";
    NSUInteger count = SGOfflineLyricsCount();
    return count ? countText(count) : @"On";
}
