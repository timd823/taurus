// The two ways lyrics are saved before a song plays (OfflineLyrics.h): the songs up next in the queue, looked up while
// one plays, and Save Now, which runs through the queue playing now or the songs played most. Both ask the sources
// through SGLyricsLookUp, one song at a time with a pause between, and leave a song already saved alone.
// Main queue throughout.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsSources/LyricsSources.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/ListeningStats/SGPlayLog.h"
#import "Shared/Queues/SGQueuePlayer.h"
#import "Shared/Queues/SGQueueViews.h"
#import "OfflineLyrics.h"

static NSString *const kTrackPrefix = @"spotify:track:";
// The pause between two lookups, so the sources are never asked for many songs at once.
static const NSTimeInterval kUpcomingGap = 2.5, kRunGap = 1.2;
// The longest a lookup is waited for: a source that never answers does not hold anything up.
static const NSTimeInterval kLookupTimeout = 25;
static const NSUInteger kMostPlayed = 100, kQueueAhead = 500;

static NSString *trackIDIn(NSString *uri) {
    return [uri isKindOfClass:NSString.class] && [uri hasPrefix:kTrackPrefix] && uri.length > kTrackPrefix.length
        ? [uri substringFromIndex:kTrackPrefix.length] : nil;
}

static void changed(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGOfflineLyricsDidChangeNotification object:nil];
}

static void tell(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    SGPresentDark(alert);
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

// Answers once: with the sources' answer, or with nothing lost once kLookupTimeout has gone by.
static void lookUp(SGLyricsQuery *query, void (^done)(SGLyricsResult *lyrics, BOOL failed)) {
    __block BOOL answered = NO;
    void (^once)(SGLyricsResult *, BOOL) = ^(SGLyricsResult *lyrics, BOOL failed) {
        if (answered) return;
        answered = YES;
        done(lyrics, failed);
    };
    SGLyricsLookUp(query, once);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLookupTimeout * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        once(nil, YES);
    });
}

#pragma mark - Save Now

@interface SGOfflineLyricsRun : NSObject
@property (nonatomic, copy) NSString *name;
@property (nonatomic, copy) NSArray<SGLyricsQuery *> *songs;
@property (nonatomic) NSUInteger next, found, missed, lost;
@end

@implementation SGOfflineLyricsRun
@end

static SGOfflineLyricsRun *sg_run;

BOOL SGOfflineLyricsSaving(void) {
    return sg_run != nil;
}

double SGOfflineLyricsSavingProgress(void) {
    SGOfflineLyricsRun *run = sg_run;
    return run.songs.count ? (double)run.next / (double)run.songs.count : -1;
}

NSString *SGOfflineLyricsSavingStatus(void) {
    SGOfflineLyricsRun *run = sg_run;
    if (!run) return nil;
    return [NSString stringWithFormat:@"%@ · %lu of %lu", run.name, (unsigned long)MIN(run.next + 1, run.songs.count),
            (unsigned long)run.songs.count];
}

static void runEnded(SGOfflineLyricsRun *run, NSString *problem) {
    if (sg_run != run) return;
    sg_run = nil;
    SGLog(@"offline lyrics: Save Now through %@ ended%@: %lu saved, %lu without lyrics, %lu not reached", run.name,
          problem ? @" early" : @"", (unsigned long)run.found, (unsigned long)run.missed, (unsigned long)run.lost);
    changed();
    if (problem) {
        tell(@"Saving Stopped", problem);
        return;
    }
    if (!run.found) {
        SGQueueHUD(@"quote.bubble", @"No New Lyrics");
        return;
    }
    SGQueueHUD(@"checkmark", run.found == 1 ? @"1 Song Saved" : [NSString stringWithFormat:@"%lu Songs Saved", (unsigned long)run.found]);
}

static void runStep(SGOfflineLyricsRun *run) {
    if (sg_run != run) return;
    if (run.next >= run.songs.count) {
        runEnded(run, nil);
        return;
    }
    if (!SGOfflineLyricsOnline()) {
        runEnded(run, @"The connection was lost. The lyrics saved so far stay on this iPhone.");
        return;
    }
    SGLyricsQuery *query = run.songs[run.next];
    // A song saved meanwhile, as it played, is not looked up again.
    if (SGOfflineLyricsHas(query.trackID)) {
        run.found++;
        run.next++;
        changed();
        dispatch_async(dispatch_get_main_queue(), ^{ runStep(run); });
        return;
    }
    lookUp(query, ^(SGLyricsResult *lyrics, BOOL failed) {
        if (sg_run != run) return;
        if (lyrics) run.found++;
        else if (failed) run.lost++;
        else run.missed++;
        run.next++;
        changed();
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kRunGap * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            runStep(run);
        });
    });
}

static void startRun(NSString *name, NSArray<SGLyricsQuery *> *queries) {
    if (sg_run) return;
    NSMutableArray<SGLyricsQuery *> *songs = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    for (SGLyricsQuery *query in queries) {
        if (!query.trackID.length || [seen containsObject:query.trackID]) continue;
        [seen addObject:query.trackID];
        if (!SGOfflineLyricsHas(query.trackID)) [songs addObject:query];
    }
    if (!songs.count) {
        SGQueueHUD(@"checkmark", @"Already Saved");
        return;
    }
    SGOfflineLyricsRun *run = [SGOfflineLyricsRun new];
    run.name = name;
    run.songs = songs;
    sg_run = run;
    SGLog(@"offline lyrics: Save Now through %@, %lu songs to look up, %lu already saved", name,
          (unsigned long)songs.count, (unsigned long)(seen.count - songs.count));
    changed();
    runStep(run);
}

static SGLyricsQuery *queryNamed(NSString *trackID, NSString *title, NSString *artist, NSString *album) {
    SGLyricsQuery *query = [SGLyricsQuery new];
    query.trackID = trackID;
    query.title = title.length ? title : nil;
    query.artist = artist.length ? artist : nil;
    query.album = album.length ? album : nil;
    return query;
}

// The songs Listening stats counted most, by their plays; a play with no Spotify link (the basic export's) is left out.
static NSArray<SGLyricsQuery *> *mostPlayed(void) {
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGPlay *> *named = [NSMutableDictionary dictionary];
    for (SGPlay *play in SGListeningLog().plays) {
        NSString *trackID = trackIDIn(play.uri);
        if (!trackID) continue;
        counts[trackID] = @(counts[trackID].unsignedIntegerValue + 1);
        named[trackID] = play;
    }
    NSArray<NSString *> *top = [counts keysSortedByValueUsingComparator:^NSComparisonResult(NSNumber *a, NSNumber *b) {
        return [b compare:a];
    }];
    NSMutableArray<SGLyricsQuery *> *songs = [NSMutableArray array];
    for (NSString *trackID in top) {
        if (songs.count >= kMostPlayed) break;
        SGPlay *play = named[trackID];
        [songs addObject:queryNamed(trackID, play.title, play.artist, play.album)];
    }
    return songs;
}

void SGOfflineLyricsSaveNow(SGOfflineLyricsBatch batch) {
    if (sg_run) return;
    if (!SGOfflineLyricsOn()) {
        tell(@"Save Lyrics Is Off", @"Turn on Save Lyrics first, then try again.");
        return;
    }
    if (!SGLyricsEnabled()) {
        tell(@"No Lyrics Source Is On", @"Turn on a source under Lyrics, Sources, then try again.");
        return;
    }
    if (!SGOfflineLyricsOnline()) {
        tell(@"No Internet Connection", @"Lyrics can only be saved while this iPhone is online.");
        return;
    }
    if (batch == SGOfflineLyricsBatchMostPlayed) {
        NSArray<SGLyricsQuery *> *songs = mostPlayed();
        if (!songs.count) {
            tell(@"No Plays Yet", @"Listening stats has not counted any songs yet. Play some music, then try again.");
            return;
        }
        startRun(@"Most Played", songs);
        return;
    }
    SGQueueCapture(kQueueAhead, ^(SGSavedQueue *queue, NSString *problem) {
        if (!queue.tracks.count) {
            tell(@"Nothing Is Playing", problem.length ? problem : @"Play a playlist or an album, then try again.");
            return;
        }
        NSMutableArray<SGLyricsQuery *> *songs = [NSMutableArray array];
        for (SGQueueTrack *track in queue.tracks) {
            NSString *trackID = trackIDIn(track.uri);
            if (!trackID) continue;
            SGLyricsQuery *query = queryNamed(trackID, track.title, track.artist, track.album);
            query.seconds = track.durationMs / 1000;
            query.artwork = track.artwork;
            [songs addObject:query];
        }
        if (!songs.count) {
            tell(@"No Songs in the Queue", @"Only songs have lyrics: episodes and audiobooks are left out.");
            return;
        }
        startRun(@"Current Queue", songs);
    });
}

void SGOfflineLyricsStopSaving(void) {
    SGOfflineLyricsRun *run = sg_run;
    if (!run) return;
    sg_run = nil;
    SGLog(@"offline lyrics: Save Now through %@ stopped at %lu of %lu", run.name, (unsigned long)run.next, (unsigned long)run.songs.count);
    changed();
}

#pragma mark - the songs up next

// Looked up this session, whatever they answered, so a song coming up again is not asked for twice.
static NSMutableSet<NSString *> *sg_lookedUp;
static NSMutableArray<SGLyricsQuery *> *sg_upcoming;
static BOOL sg_lookingAhead;
static NSString *sg_lastTrack;

// Not in Low Data Mode, and not beside a Save Now run, which asks the sources enough.
static BOOL mayLookAhead(void) {
    return SGOfflineLyricsOn() && SGFlag(SGKeyOfflineLyricsUpcoming, YES) && SGLyricsEnabled()
        && SGOfflineLyricsOnline() && !SGOfflineLyricsLowData() && !sg_run;
}

static SGLyricsQuery *queryFor(id object) {
    if (![object isKindOfClass:objc_getClass("SPTPlayerTrack")]) return nil;
    SPTPlayerTrack *track = object;
    NSString *trackID = trackIDIn(SGURIString(track.URI));
    if (!trackID) return nil;
    NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
    id album = metadata[@"album_title"], length = metadata[@"duration"];
    SGLyricsQuery *query = queryNamed(trackID, [track.trackTitle isKindOfClass:NSString.class] ? track.trackTitle : nil,
                                      [track.artistName isKindOfClass:NSString.class] ? track.artistName : nil,
                                      [album isKindOfClass:NSString.class] ? album : nil);
    if ([length respondsToSelector:@selector(integerValue)]) query.seconds = [length integerValue] / 1000;
    return query;
}

static void lookAheadNext(void) {
    if (sg_lookingAhead) return;
    while (sg_upcoming.count) {
        SGLyricsQuery *query = sg_upcoming.firstObject;
        [sg_upcoming removeObjectAtIndex:0];
        NSString *trackID = query.trackID;
        if ([sg_lookedUp containsObject:trackID] || SGOfflineLyricsHas(trackID) || !SGLyricsMayHave(trackID)) continue;
        if (!mayLookAhead()) {
            [sg_upcoming removeAllObjects];
            return;
        }
        [sg_lookedUp addObject:trackID];
        sg_lookingAhead = YES;
        lookUp(query, ^(SGLyricsResult *lyrics, BOOL failed) {
            // One lost to the network is asked again the next time the song comes up.
            if (failed) [sg_lookedUp removeObject:trackID];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kUpcomingGap * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                sg_lookingAhead = NO;
                lookAheadNext();
            });
        });
        return;
    }
}

@interface SGOfflineLyricsWatcher : NSObject <SGPlayerStateObserver>
@end

@implementation SGOfflineLyricsWatcher

- (void)playerStateDidChange:(SPTPlayerState *)state {
    NSString *uri = SGURIString(state.track.URI);
    if (!uri.length || [uri isEqualToString:sg_lastTrack]) return;
    sg_lastTrack = uri;
    if (!mayLookAhead()) return;
    NSArray *future = [state respondsToSelector:@selector(future)] && [state.future isKindOfClass:NSArray.class] ? state.future : @[];
    NSMutableArray<SGLyricsQuery *> *upcoming = [NSMutableArray array];
    for (id track in future) {
        if (upcoming.count >= SGOfflineLyricsUpcomingCount) break;
        SGLyricsQuery *query = queryFor(track);
        if (query) [upcoming addObject:query];
    }
    sg_upcoming = upcoming;
    // The lyrics engine asks for the song after this one itself as this one starts: the rest wait a moment, so
    // that walk is in, and saved, first.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kUpcomingGap * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        lookAheadNext();
    });
}

@end

static SGOfflineLyricsWatcher *sg_watcher;

%ctor {
    sg_lookedUp = [NSMutableSet set];
    sg_upcoming = [NSMutableArray array];
    // The index is read, and the connection watched, before the first lyrics request asks.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        SGOfflineLyricsCount();
        SGOfflineLyricsOnline();
    });
    sg_watcher = [SGOfflineLyricsWatcher new];
    SGAddPlayerStateObserver(sg_watcher);
}
