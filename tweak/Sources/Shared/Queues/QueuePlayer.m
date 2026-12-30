#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "SGQueuePlayer.h"

// What this file asks of Spotify's classes beyond Headers/SPTPlayer.h, each proved against 9.2.2's binary and
// its types checked at runtime before it is sent: the classes are looked up by name, never linked.
@interface SPTPlayerTrack (SGQueues)
+ (instancetype)trackWithURI:(NSURL *)uri;
@property (nonatomic, readonly) NSString *UID;
@end

@interface SPTPlayerState (SGQueues)
// context_description (the playlist's or album's name) and image_url, among others.
@property (nonatomic, readonly) NSDictionary *contextMetadata;
@end

@interface SPTPlayerContext : NSObject
+ (instancetype)contextForURI:(NSURL *)uri;
// Pages of the tracks themselves, with no URI: what a list that cannot be asked for again plays as.
+ (instancetype)contextWithTracks:(NSArray *)tracks;
@end

@interface SPTSkipToTrack : NSObject
- (instancetype)initWithTrackURI:(NSURL *)uri;
@end

@interface SPTPlayerOptionOverrides : NSObject
@property (nonatomic, strong) NSNumber *shufflingContext, *repeatingContext, *repeatingTrack;
@end

@interface SPTPlayOptions : NSObject
@property (nonatomic, copy) SPTSkipToTrack *skipTo;
// In seconds: -[SPTEsperantoPlayer playContext:options:] multiplies it by 1000 for the core.
@property (nonatomic, copy) NSNumber *seekTo;
@property (nonatomic, copy) SPTPlayerOptionOverrides *playerOptionsOverride;
@end

@protocol SGQueuePlayer <NSObject>
// The callback gets the state alone, on `queue` (the block SPTEsperantoPlayer builds calls it with one argument).
- (void)fetchState:(void (^)(SPTPlayerState *state))callback reverseCap:(unsigned long long)reverse
         futureCap:(unsigned long long)future on:(dispatch_queue_t)queue;
- (id)playContext:(SPTPlayerContext *)context options:(SPTPlayOptions *)options;
// One SPTPlayerTrack: its URI, UID and metadata become the request's ESPContextTrack.
- (id)addToQueue:(SPTPlayerTrack *)track;
@end

// The DJ's playlist starts a new session when it is asked for again, so a queue of it plays as the saved list.
static NSString *const kDJPlaylist = @"37i9dQZF1EYkqdzj48dyYq";
// How long a restored queue waits for its context to start before the hand-queued tracks go in anyway.
static const NSUInteger kArrivalPolls = 16;
static const NSTimeInterval kArrivalPoll = 0.25;

#pragma mark - checking what Spotify has

// A method's types without their offsets: "v48@0:8@?16Q24Q32@40" reads "v@:@?QQ@".
static NSString *typesOf(Method method) {
    const char *raw = method ? method_getTypeEncoding(method) : NULL;
    if (!raw) return nil;
    NSMutableString *bare = [NSMutableString string];
    for (const char *c = raw; *c; c++) {
        if (*c < '0' || *c > '9') [bare appendFormat:@"%c", *c];
    }
    return bare;
}

static BOOL instanceTakes(id object, SEL selector, NSString *types) {
    if (![object respondsToSelector:selector]) {
        SGLog(@"saved queues: %@ has no -%@", object ? NSStringFromClass([object class]) : @"nil", NSStringFromSelector(selector));
        return NO;
    }
    NSString *found = typesOf(class_getInstanceMethod(object_getClass(object), selector));
    if ([found isEqualToString:types]) return YES;
    SGLog(@"saved queues: -[%@ %@] takes %@, not %@", NSStringFromClass([object class]), NSStringFromSelector(selector), found, types);
    return NO;
}

static BOOL classTakes(Class cls, SEL selector, NSString *types) {
    NSString *found = cls ? typesOf(class_getClassMethod(cls, selector)) : nil;
    if ([found isEqualToString:types]) return YES;
    SGLog(@"saved queues: +[%@ %@] takes %@, not %@", cls ? NSStringFromClass(cls) : @"nil", NSStringFromSelector(selector), found, types);
    return NO;
}

#pragma mark - reading the queue

static NSString *stringIn(NSDictionary *metadata, NSString *key) {
    id value = [metadata isKindOfClass:NSDictionary.class] ? metadata[key] : nil;
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

// The cover the metadata names, largest first: a local file's cover on the phone, or Spotify's on i.scdn.co.
static NSString *artworkIn(NSDictionary *metadata) {
    for (NSString *field in @[@"image_xlarge_url", @"image_large_url", @"image_url"]) {
        NSString *value = stringIn(metadata, field);
        if (!value) continue;
        NSString *local = SGLocalFileCoverInURL(value);
        if (local) return [NSURL fileURLWithPath:local].absoluteString;
        if ([value hasPrefix:@"https://"]) return value;
        if ([value hasPrefix:@"spotify:image:"]) return [@"https://i.scdn.co/image/" stringByAppendingString:[value substringFromIndex:14]];
    }
    return nil;
}

static BOOL isQueued(SPTPlayerTrack *track, NSDictionary *metadata) {
    NSString *provider = [track respondsToSelector:@selector(provider)] && [track.provider isKindOfClass:NSString.class] ? track.provider : nil;
    return [provider isEqualToString:@"queue"] || [stringIn(metadata, @"is_queued") isEqualToString:@"true"];
}

static SGQueueTrack *trackFrom(id object) {
    if (![object isKindOfClass:objc_getClass("SPTPlayerTrack")]) return nil;
    SPTPlayerTrack *track = object;
    NSString *uri = SGURIString(track.URI);
    // Ads, and the markers the player puts between a context and what autoplay adds after it, are not songs.
    if (!uri.length || [uri hasPrefix:@"spotify:ad:"] || [uri hasPrefix:@"spotify:delimiter"] || [uri hasPrefix:@"spotify:meta:"]) return nil;
    NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
    SGQueueTrack *saved = [SGQueueTrack new];
    saved.uri = uri;
    saved.uid = [track respondsToSelector:@selector(UID)] && [track.UID isKindOfClass:NSString.class] && track.UID.length ? track.UID : nil;
    saved.title = [track.trackTitle isKindOfClass:NSString.class] && track.trackTitle.length ? track.trackTitle : stringIn(metadata, @"title");
    saved.artist = [track.artistName isKindOfClass:NSString.class] && track.artistName.length ? track.artistName : stringIn(metadata, @"artist_name");
    saved.album = stringIn(metadata, @"album_title");
    saved.artwork = artworkIn(metadata);
    saved.durationMs = MAX(0, [stringIn(metadata, @"duration") integerValue]);
    saved.queued = isQueued(track, metadata);
    return saved;
}

static NSString *contextNameFor(NSString *uri, NSDictionary *metadata) {
    NSString *name = stringIn(metadata, @"context_description") ?: stringIn(metadata, @"title");
    if (name) return name;
    if ([uri containsString:@":collection"]) return @"Liked Songs";
    if ([uri containsString:kDJPlaylist]) return @"DJ";
    return nil;
}

SGSavedQueue *SGQueueFromState(SPTPlayerState *state) {
    if (![state isKindOfClass:objc_getClass("SPTPlayerState")]) return nil;
    SGQueueTrack *current = trackFrom(state.track);
    if (!current) return nil;
    NSMutableArray<SGQueueTrack *> *tracks = [NSMutableArray arrayWithObject:current];
    NSArray *future = [state respondsToSelector:@selector(future)] && [state.future isKindOfClass:NSArray.class] ? state.future : @[];
    for (id item in future) {
        SGQueueTrack *track = trackFrom(item);
        if (track) [tracks addObject:track];
    }
    SGSavedQueue *queue = [SGSavedQueue new];
    queue.identifier = NSUUID.UUID.UUIDString;
    queue.saved = NSDate.date;
    queue.contextURI = SGURIString(state.contextURI);
    NSDictionary *metadata = [state respondsToSelector:@selector(contextMetadata)] && [state.contextMetadata isKindOfClass:NSDictionary.class]
        ? state.contextMetadata : nil;
    queue.contextName = contextNameFor(queue.contextURI, metadata);
    queue.contextArtwork = artworkIn(metadata);
    SPTPlayerOptions *options = [state respondsToSelector:@selector(options)] ? state.options : nil;
    queue.shuffling = [options respondsToSelector:@selector(shufflingContext)] && options.shufflingContext;
    queue.repeatingContext = [options respondsToSelector:@selector(repeatingContext)] && options.repeatingContext;
    queue.repeatingTrack = [options respondsToSelector:@selector(repeatingTrack)] && options.repeatingTrack;
    // A paused state's position runs on from when it was made; positionAsOfTimestamp holds still.
    double position = ![state respondsToSelector:@selector(position)] ? 0
        : state.isPaused && [state respondsToSelector:@selector(positionAsOfTimestamp)] ? state.positionAsOfTimestamp : state.position;
    queue.positionMs = isfinite(position) && position > 0 ? (NSInteger)llround(position * 1000) : 0;
    queue.name = queue.contextName ?: current.title ?: @"Queue";
    queue.tracks = tracks;
    return queue;
}

static SPTPlayerState *latestState(id player) {
    id state = [player respondsToSelector:@selector(state)] ? [(id<SPTPlayer>)player state] : nil;
    return [state isKindOfClass:objc_getClass("SPTPlayerState")] ? state : SGPlayerState();
}

NSString *SGQueuePlayingURI(void) {
    return SGURIString(latestState(SGKaraokePlayer()).track.URI);
}

void SGQueueCapture(NSUInteger ahead, void (^done)(SGSavedQueue *queue, NSString *problem)) {
    id player = SGKaraokePlayer();
    __block BOOL answered = NO;
    void (^answer)(SPTPlayerState *) = ^(SPTPlayerState *state) {
        if (answered) return;
        answered = YES;
        SGSavedQueue *queue = SGQueueFromState(state);
        SGLog(@"saved queues: read %lu tracks of %@", (unsigned long)queue.tracks.count, queue.contextURI ?: @"no context");
        done(queue, queue ? nil : @"Nothing is playing on this iPhone right now. Play something, then save its queue.");
    };
    if (player && instanceTakes(player, @selector(fetchState:reverseCap:futureCap:on:), @"v@:@?QQ@")) {
        [(id<SGQueuePlayer>)player fetchState:^(SPTPlayerState *state) {
            dispatch_async(dispatch_get_main_queue(), ^{
                answer([state isKindOfClass:objc_getClass("SPTPlayerState")] ? state : latestState(player));
            });
        } reverseCap:0 futureCap:ahead on:dispatch_get_main_queue()];
        // An answer that never comes leaves the state the player has, which holds fewer tracks to come.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            answer(latestState(player));
        });
        return;
    }
    answer(latestState(player));
}

#pragma mark - playing a queue again

static BOOL playableContext(NSString *uri) {
    if (!uri.length || [uri containsString:kDJPlaylist]) return NO;
    for (NSString *kind in @[@"spotify:playlist:", @"spotify:album:", @"spotify:artist:", @"spotify:show:", @"spotify:collection", @"spotify:user:"]) {
        if ([uri hasPrefix:kind]) return YES;
    }
    return NO;
}

static SPTPlayerTrack *playerTrack(NSString *uri) {
    NSURL *url = uri.length ? [NSURL URLWithString:uri] : nil;
    Class cls = objc_getClass("SPTPlayerTrack");
    return url && cls ? [cls trackWithURI:url] : nil;
}

// Once the player plays what was asked for, the hand-queued tracks go back in its queue, the ones it still has
// (Spotify keeps hand-queued tracks when what plays changes) left as they are rather than added twice.
static void queueWhenPlaying(id player, NSArray<SGQueueTrack *> *tracks, BOOL (^arrived)(SPTPlayerState *), NSUInteger polls) {
    SPTPlayerState *state = latestState(player);
    if (polls < kArrivalPolls && !arrived(state)) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kArrivalPoll * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            queueWhenPlaying(player, tracks, arrived, polls + 1);
        });
        return;
    }
    if (!instanceTakes(player, @selector(addToQueue:), @"@@:@")) return;
    NSCountedSet<NSString *> *waiting = [NSCountedSet set];
    NSArray *future = [state respondsToSelector:@selector(future)] && [state.future isKindOfClass:NSArray.class] ? state.future : @[];
    for (id item in future) {
        SGQueueTrack *track = trackFrom(item);
        if (track.queued) [waiting addObject:track.uri];
    }
    NSUInteger added = 0;
    for (SGQueueTrack *saved in tracks) {
        if ([waiting countForObject:saved.uri]) {
            [waiting removeObject:saved.uri];
            continue;
        }
        SPTPlayerTrack *track = playerTrack(saved.uri);
        if (!track) continue;
        [(id<SGQueuePlayer>)player addToQueue:track];
        added++;
    }
    SGLog(@"saved queues: %lu of %lu hand-queued tracks queued again", (unsigned long)added, (unsigned long)tracks.count);
}

void SGQueuePlay(SGSavedQueue *queue, NSUInteger index, BOOL shuffled, void (^done)(BOOL sent, NSString *problem)) {
    id player = SGKaraokePlayer();
    if (!player) {
        done(NO, @"Spotify's player has not started yet. Play something, then try again.");
        return;
    }
    if (!queue.tracks.count) {
        done(NO, @"This queue has no songs.");
        return;
    }
    if (index >= queue.tracks.count) index = 0;
    Class contextClass = objc_getClass("SPTPlayerContext"), optionsClass = objc_getClass("SPTPlayOptions"),
          skipClass = objc_getClass("SPTSkipToTrack"), overridesClass = objc_getClass("SPTPlayerOptionOverrides");
    if (!contextClass || !optionsClass || !skipClass || !overridesClass || !objc_getClass("SPTPlayerTrack") ||
        !instanceTakes(player, @selector(playContext:options:), @"@@:@@") ||
        !classTakes(objc_getClass("SPTPlayerTrack"), @selector(trackWithURI:), @"@@:@")) {
        done(NO, @"This version of Spotify cannot be asked to play a saved queue.");
        return;
    }

    SGQueueTrack *start = queue.tracks[index];
    SPTPlayOptions *options = [optionsClass new];
    SPTPlayerOptionOverrides *overrides = [overridesClass new];
    overrides.shufflingContext = @(shuffled);
    overrides.repeatingContext = @(queue.repeatingContext);
    overrides.repeatingTrack = @(queue.repeatingTrack && !shuffled);
    if ([options respondsToSelector:@selector(setPlayerOptionsOverride:)]) options.playerOptionsOverride = overrides;
    NSNumber *seek = !shuffled && index == 0 && queue.positionMs > 1000 ? @(queue.positionMs / 1000.0) : nil;

    // A playlist, album or artist plays again as itself, from the track the queue was at, when it was not
    // shuffled (a shuffle asked for again comes out in another order) and the track is one of its own.
    SPTPlayerContext *context = nil;
    NSMutableArray<SGQueueTrack *> *requeue = [NSMutableArray array];
    BOOL asItself = playableContext(queue.contextURI) && (shuffled || (!queue.shuffling && !start.queued));
    NSURL *contextURL = asItself ? [NSURL URLWithString:queue.contextURI] : nil;
    if (contextURL && classTakes(contextClass, @selector(contextForURI:), @"@@:@")) context = [contextClass contextForURI:contextURL];
    BOOL itself = context != nil;
    if (itself) {
        if (!shuffled) {
            NSURL *startURL = [NSURL URLWithString:start.uri];
            if (startURL && [skipClass instancesRespondToSelector:@selector(initWithTrackURI:)] &&
                [options respondsToSelector:@selector(setSkipTo:)]) {
                options.skipTo = [[skipClass alloc] initWithTrackURI:startURL];
            }
            if (seek && [options respondsToSelector:@selector(setSeekTo:)]) options.seekTo = seek;
        }
        for (NSUInteger i = shuffled ? 0 : index + 1; i < queue.tracks.count; i++) {
            if (queue.tracks[i].queued) [requeue addObject:queue.tracks[i]];
        }
    } else {
        // The very list that was saved, from the chosen track on, its hand-queued tracks in their places.
        if (!classTakes(contextClass, @selector(contextWithTracks:), @"@@:@")) {
            done(NO, @"This version of Spotify cannot be asked to play a list of songs.");
            return;
        }
        NSMutableArray *tracks = [NSMutableArray array];
        for (NSUInteger i = shuffled ? 0 : index; i < queue.tracks.count; i++) {
            SPTPlayerTrack *track = playerTrack(queue.tracks[i].uri);
            if (track) [tracks addObject:track];
        }
        if (tracks.count) context = [contextClass contextWithTracks:tracks];
        if (seek && [options respondsToSelector:@selector(setSeekTo:)]) options.seekTo = seek;
    }
    if (!context) {
        done(NO, @"Spotify could not make a list to play from this queue.");
        return;
    }
    SGLog(@"saved queues: playing %@ from %@ (%@), %@, %lu to queue again", itself ? queue.contextURI : @"the saved list",
          start.uri, seek ? [NSString stringWithFormat:@"at %.1fs", seek.doubleValue] : @"from its start",
          shuffled ? @"shuffled" : @"in order", (unsigned long)requeue.count);
    [(id<SGQueuePlayer>)player playContext:context options:options];
    if (requeue.count) {
        NSString *contextURI = queue.contextURI, *startURI = start.uri;
        queueWhenPlaying(player, requeue, ^BOOL(SPTPlayerState *state) {
            if (shuffled) return [SGURIString(state.contextURI) isEqualToString:contextURI];
            return [SGURIString(state.track.URI) isEqualToString:startURI];
        }, 0);
    }
    done(YES, nil);
}

void SGQueueAdd(NSArray<NSString *> *uris, void (^done)(NSUInteger added, NSString *problem)) {
    id player = SGKaraokePlayer();
    if (!player) {
        done(0, @"Spotify's player has not started yet. Play something, then try again.");
        return;
    }
    if (!instanceTakes(player, @selector(addToQueue:), @"@@:@") || !classTakes(objc_getClass("SPTPlayerTrack"), @selector(trackWithURI:), @"@@:@")) {
        done(0, @"This version of Spotify cannot be asked to queue a song.");
        return;
    }
    NSUInteger added = 0;
    for (NSString *uri in uris) {
        SPTPlayerTrack *track = playerTrack(uri);
        if (!track) continue;
        [(id<SGQueuePlayer>)player addToQueue:track];
        added++;
    }
    SGLog(@"saved queues: %lu of %lu tracks put in the queue", (unsigned long)added, (unsigned long)uris.count);
    done(added, added ? nil : @"Spotify could not take these songs.");
}
