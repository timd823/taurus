// CarPlay.h says what this is. Every hook is on Apple's CarPlay framework, which Spotify 9.2.2 links and
// drives (CPTemplateApplicationSceneDelegate in its binary): the interface controller Spotify sets its root
// template on, the tab bar it builds, and the shared Now Playing template whose buttons it sets.
#import <CarPlay/CarPlay.h>
#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "CarPlay.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Queues/SGQueuePlayer.h"
#import "Shared/Player/PlayerState.h"
#import "Headers/SPTPlayer.h"

static __weak CPInterfaceController *sg_controller;
static CPListTemplate *sg_lyricsTemplate;
static NSString *sg_lyricsTrack;
static NSInteger sg_lyricsLine = NSIntegerMin;
static NSUInteger sg_lyricsCount;
static NSTimer *sg_lyricsTimer;
static id sg_observer;

NSArray<NSString *> *SGCarPlayTabsSeen(void) {
    NSArray *seen = [NSUserDefaults.standardUserDefaults arrayForKey:SGKeyCarPlayTabsSeen];
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    for (id title in seen) if ([title isKindOfClass:NSString.class]) [titles addObject:title];
    return titles;
}

static NSString *hideKey(NSString *title) {
    return [SGKeyCarPlayHideTabPrefix stringByAppendingString:title];
}

// ---- Tabs ----

// Remembers the bar's titles for the page, then leaves out the ones switched off; never all of them.
static NSArray *filteredTabs(NSArray *templates) {
    NSMutableArray<NSString *> *titles = [NSMutableArray array];
    for (CPTemplate *t in templates) {
        NSString *title = [t respondsToSelector:@selector(tabTitle)] ? t.tabTitle : nil;
        if (title.length) [titles addObject:title];
    }
    if (titles.count && ![titles isEqualToArray:SGCarPlayTabsSeen()]) {
        [NSUserDefaults.standardUserDefaults setObject:titles forKey:SGKeyCarPlayTabsSeen];
    }
    NSMutableArray *kept = [NSMutableArray array];
    for (CPTemplate *t in templates) {
        NSString *title = [t respondsToSelector:@selector(tabTitle)] ? t.tabTitle : nil;
        if (title.length && SGHidden(hideKey(title))) continue;
        [kept addObject:t];
    }
    return kept.count ? kept : templates;
}

%hook CPTabBarTemplate

- (instancetype)initWithTemplates:(NSArray *)templates {
    return %orig(filteredTabs(templates));
}

- (void)updateTemplates:(NSArray *)templates {
    %orig(filteredTabs(templates));
}

%end

// ---- Lyrics ----

static void stopLyrics(void) {
    [sg_lyricsTimer invalidate];
    sg_lyricsTimer = nil;
    sg_lyricsTemplate = nil;
    sg_lyricsTrack = nil;
    sg_lyricsLine = NSIntegerMin;
}

// The lines around the sung one, as many as the car's list takes: two already sung above it, the rest to come.
static NSArray<CPListSection *> *lyricsSections(NSString *trackID, NSInteger *lineOut) {
    NSArray<SGKaraokeLine *> *lines = trackID ? SGKaraokeLinesForTrack(trackID) : nil;
    NSString *message = nil;
    if (!trackID) message = @"Nothing is playing";
    else if (!lines) {
        message = SGKaraokeLooking(trackID) ? @"Looking for the lyrics…" : @"No lyrics for this song";
        if (!SGKaraokeLooking(trackID)) SGKaraokeRequestLyrics(trackID);
    }
    if (message) {
        *lineOut = NSIntegerMin + 1;
        CPListItem *item = [[CPListItem alloc] initWithText:message detailText:nil];
        return @[[[CPListSection alloc] initWithItems:@[item]]];
    }
    BOOL timed = SGKaraokeLinesTiming(lines) != SGKaraokeTimingNone;
    NSInteger position = SGKaraokePositionMs() - SGKaraokeDelayMs();
    NSInteger current = timed ? SGKaraokeLeadLine(lines, position) : -1;
    *lineOut = current;
    NSUInteger limit = MAX((NSUInteger)6, MIN(CPListTemplate.maximumItemCount, (NSUInteger)24));
    NSInteger first = MAX((NSInteger)0, current - 2);
    NSInteger last = MIN((NSInteger)lines.count, first + (NSInteger)limit);
    NSMutableArray<CPListItem *> *items = [NSMutableArray array];
    for (NSInteger i = first; i < last; i++) {
        SGKaraokeLine *line = lines[i];
        NSString *text = SGKaraokeLineText(line);
        if (!text.length) text = @"♪";
        CPListItem *item = [[CPListItem alloc] initWithText:text detailText:line.translation];
        // The sung line carries CarPlay's playing marker, the way Apple Music marks the song that plays.
        item.playing = (i == current);
        item.playingIndicatorLocation = CPListItemPlayingIndicatorLocationLeading;
        NSInteger start = line.start;
        if (timed) item.handler = ^(id<CPSelectableListItem> selected, dispatch_block_t completion) {
            SGKaraokeSeek(start + SGKaraokeDelayMs());
            completion();
        };
        [items addObject:item];
    }
    if (!items.count) [items addObject:[[CPListItem alloc] initWithText:@"No lyrics for this song" detailText:nil]];
    return @[[[CPListSection alloc] initWithItems:items]];
}

static void refreshLyrics(BOOL force) {
    CPInterfaceController *controller = sg_controller;
    if (!sg_lyricsTemplate || !controller || ![controller.templates containsObject:sg_lyricsTemplate]) {
        stopLyrics();
        return;
    }
    NSString *trackID = SGKaraokePlayingTrack();
    NSInteger line = NSIntegerMin;
    BOOL newTrack = !(trackID == sg_lyricsTrack || [trackID isEqualToString:sg_lyricsTrack]);
    NSArray<SGKaraokeLine *> *lines = trackID ? SGKaraokeLinesForTrack(trackID) : nil;
    if (!force && !newTrack && lines.count == sg_lyricsCount) {
        // The list is rebuilt only when the sung line moves on.
        NSInteger position = SGKaraokePositionMs() - SGKaraokeDelayMs();
        // No lines yet reads as the message's mark, so the message is not rebuilt (and asked for) each tick.
        NSInteger now = !lines ? NSIntegerMin + 1
            : SGKaraokeLinesTiming(lines) != SGKaraokeTimingNone ? SGKaraokeLeadLine(lines, position) : -1;
        if (now == sg_lyricsLine) return;
    }
    NSArray<CPListSection *> *sections = lyricsSections(trackID, &line);
    sg_lyricsTrack = trackID;
    sg_lyricsLine = line;
    sg_lyricsCount = lines.count;
    [sg_lyricsTemplate updateSections:sections];
}

static void openLyrics(void) {
    CPInterfaceController *controller = sg_controller;
    if (!controller) return;
    stopLyrics();
    // "Lyrics", not the song's title: a list's title stays as made, and the list follows the next song too.
    NSString *title = @"Lyrics";
    NSInteger line = NSIntegerMin;
    NSString *trackID = SGKaraokePlayingTrack();
    sg_lyricsTemplate = [[CPListTemplate alloc] initWithTitle:title sections:lyricsSections(trackID, &line)];
    sg_lyricsTrack = trackID;
    sg_lyricsLine = line;
    sg_lyricsCount = trackID ? SGKaraokeLinesForTrack(trackID).count : 0;
    [controller pushTemplate:sg_lyricsTemplate animated:YES completion:nil];
    sg_lyricsTimer = [NSTimer scheduledTimerWithTimeInterval:0.3 repeats:YES block:^(NSTimer *timer) { refreshLyrics(NO); }];
}

// ---- Up Next ----

static void openUpNext(void) {
    CPInterfaceController *controller = sg_controller;
    if (!controller) return;
    SGSavedQueue *queue = SGQueueFromState(SGPlayerState());
    NSMutableArray<CPListItem *> *items = [NSMutableArray array];
    for (NSUInteger i = 1; i < queue.tracks.count && items.count < MAX((NSUInteger)6, MIN(CPListTemplate.maximumItemCount, (NSUInteger)30)); i++) {
        SGQueueTrack *track = queue.tracks[i];
        CPListItem *item = [[CPListItem alloc] initWithText:track.title ?: @"" detailText:track.artist];
        NSUInteger index = i;
        item.handler = ^(id<CPSelectableListItem> selected, dispatch_block_t completion) {
            SGQueuePlay(queue, index, NO, nil);
            completion();
            [controller popTemplateAnimated:YES completion:nil];
        };
        [items addObject:item];
    }
    if (!items.count) [items addObject:[[CPListItem alloc] initWithText:@"Nothing queued after this song" detailText:nil]];
    CPListTemplate *list = [[CPListTemplate alloc] initWithTitle:@"Up Next" sections:@[[[CPListSection alloc] initWithItems:items]]];
    [controller pushTemplate:list animated:YES completion:nil];
}

@interface SGCarPlayNowPlayingObserver : NSObject <CPNowPlayingTemplateObserver>
@end

@implementation SGCarPlayNowPlayingObserver
- (void)nowPlayingTemplateUpNextButtonTapped:(CPNowPlayingTemplate *)nowPlayingTemplate {
    if (SGEnabled(SGKeyCarPlayAppleMusic)) openUpNext();
}
@end

// ---- Now Playing ----

static BOOL sg_settingButtons;
// Marks the buttons made here, so a new set from Spotify or from here replaces them rather than adds more.
static char kOurButton;

// Spotify's buttons with the mod's after them: Shuffle (when Spotify has none) and Lyrics, at most five.
static NSArray *withOurButtons(NSArray *buttons) {
    NSMutableArray *all = [NSMutableArray array];
    for (id button in buttons) if (![objc_getAssociatedObject(button, &kOurButton) boolValue]) [all addObject:button];
    BOOL appleMusic = SGEnabled(SGKeyCarPlayAppleMusic);
    if (appleMusic) {
        BOOL hasShuffle = NO;
        for (id button in all) if ([button isKindOfClass:CPNowPlayingShuffleButton.class]) hasShuffle = YES;
        if (!hasShuffle && all.count < 5) {
            CPNowPlayingShuffleButton *shuffle = [[CPNowPlayingShuffleButton alloc] initWithHandler:^(CPNowPlayingButton *button) {
                id<SPTPlayer> player = SGKaraokePlayer();
                BOOL on = SGPlayerState().options.shufflingContext;
                if ([player respondsToSelector:@selector(setShufflingContext:)]) [player setShufflingContext:!on];
            }];
            objc_setAssociatedObject(shuffle, &kOurButton, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [all addObject:shuffle];
        }
    }
    if (SGEnabled(SGKeyCarPlayLyrics) && all.count < 5) {
        UIImage *image = [UIImage systemImageNamed:@"quote.bubble"];
        if (image) {
            CPNowPlayingImageButton *lyrics = [[CPNowPlayingImageButton alloc] initWithImage:image handler:^(CPNowPlayingButton *button) {
                openLyrics();
            }];
            objc_setAssociatedObject(lyrics, &kOurButton, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
            [all addObject:lyrics];
        }
    }
    return all;
}

static void dressNowPlaying(void) {
    CPNowPlayingTemplate *nowPlaying = CPNowPlayingTemplate.sharedTemplate;
    if (SGEnabled(SGKeyCarPlayAppleMusic)) {
        if (!sg_observer) {
            sg_observer = [SGCarPlayNowPlayingObserver new];
            [nowPlaying addObserver:sg_observer];
        }
        if (!nowPlaying.isUpNextButtonEnabled) {
            nowPlaying.upNextTitle = @"Up Next";
            nowPlaying.upNextButtonEnabled = YES;
        }
    }
    sg_settingButtons = YES;
    [nowPlaying updateNowPlayingButtons:withOurButtons(nowPlaying.nowPlayingButtons ?: @[])];
    sg_settingButtons = NO;
}

%hook CPNowPlayingTemplate

- (void)updateNowPlayingButtons:(NSArray *)buttons {
    %orig(sg_settingButtons ? buttons : withOurButtons(buttons));
}

%end

// ---- The controller Spotify drives ----

static void found(CPInterfaceController *controller) {
    if (sg_controller == controller) return;
    sg_controller = controller;
    SGLog(@"carplay: connected");
    dispatch_async(dispatch_get_main_queue(), ^{ dressNowPlaying(); });
}

%hook CPInterfaceController

- (void)setRootTemplate:(CPTemplate *)root animated:(BOOL)animated completion:(void (^)(BOOL, NSError *))completion {
    found(self);
    %orig;
}

- (void)pushTemplate:(CPTemplate *)pushed animated:(BOOL)animated completion:(void (^)(BOOL, NSError *))completion {
    found(self);
    %orig;
}

%end

%ctor {
    %init;
    SGRequireClasses(@[@"CPInterfaceController", @"CPTabBarTemplate", @"CPNowPlayingTemplate"]);
}
