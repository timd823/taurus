#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Shared/ArtistBlock/ArtistBlock.h"
#import "Shared/ListeningStats/ListeningStats.h"
#import "Shared/ListeningStats/SGPlayLog.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "SGAIModel.h"
#import "SGAINetwork.h"
#import "SGAIPlay.h"

// How long the first request waits for Spotify to send one of its own, whose headers are read.
static const NSTimeInterval kHeaders = 6, kRequest = 12;

static NSURLSession *session(void) {
    static NSURLSession *made;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // Nothing of the chat is left in the app's shared cache or cookies.
        NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
        config.timeoutIntervalForRequest = kRequest;
        config.HTTPMaximumConnectionsPerHost = 8;
        made = [NSURLSession sessionWithConfiguration:config];
    });
    return made;
}

static void send(NSMutableURLRequest *request, NSUInteger attempt, void (^reply)(NSData *data, NSInteger status)) {
    __block BOOL answered = NO;
    // The headers go to Spotify and nowhere else.
    NSString *host = request.URL.host.lowercaseString;
    if (![host hasSuffix:@".spotify.com"] || ![request.URL.scheme isEqualToString:@"https"]) {
        reply(nil, SGAIStatusUnreached);
        return;
    }
    SGSpclientHeaders(^(NSDictionary<NSString *, NSString *> *headers) {
        if (answered) return;
        answered = YES;
        NSMutableURLRequest *signedRequest = [request mutableCopy];
        [headers enumerateKeysAndObjectsUsingBlock:^(NSString *name, NSString *value, BOOL *stop) {
            [signedRequest setValue:value forHTTPHeaderField:name];
        }];
        [[session() dataTaskWithRequest:signedRequest completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : SGAIStatusUnreached;
            dispatch_async(dispatch_get_main_queue(), ^{
                // A token that ran out: Spotify gets itself a new one, which its next request carries.
                if (status == 401 && !attempt) {
                    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ send(request, 1, reply); });
                    return;
                }
                reply(error ? nil : data, error ? SGAIStatusUnreached : status);
            });
        }] resume];
    });
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kHeaders * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (answered) return;
        answered = YES;
        reply(nil, SGAIStatusSignedOut);
    });
}

static NSString *text(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static SGAISong *playing(void) {
    SPTPlayerTrack *track = SGPlayerState().track;
    NSString *uri = SGURIString(track.URI);
    if (![uri hasPrefix:@"spotify:track:"]) return nil;
    SGAISong *song = [SGAISong new];
    song.uri = uri;
    song.popularity = -1;
    song.title = text(track.trackTitle);
    NSMutableArray<NSString *> *names = [NSMutableArray array], *uris = [NSMutableArray array];
    for (NSDictionary *artist in SGArtistsOfTrack(track)) {
        if (!text(artist[SGArtistName]) || !text(artist[SGArtistURI])) continue;
        [names addObject:artist[SGArtistName]];
        [uris addObject:artist[SGArtistURI]];
    }
    if (!names.count && text(track.artistName)) [names addObject:track.artistName];
    song.artists = names;
    song.artistURIs = uris;
    return song;
}

static NSArray<SGAISong *> *played(NSInteger days) {
    int64_t since = days > 0 ? (int64_t)NSDate.date.timeIntervalSince1970 - days * 86400 : 0;
    NSMutableDictionary<NSString *, NSNumber *> *counts = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, SGPlay *> *plays = [NSMutableDictionary dictionary];
    for (SGPlay *play in SGListeningLog().plays) {
        if (play.end < since || ![play.uri hasPrefix:@"spotify:track:"]) continue;
        counts[play.uri] = @(counts[play.uri].integerValue + 1);
        plays[play.uri] = play;
    }
    NSArray<NSString *> *order = [counts.allKeys sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        NSComparisonResult most = [counts[b] compare:counts[a]];
        return most != NSOrderedSame ? most : plays[a].end > plays[b].end ? NSOrderedAscending : plays[a].end < plays[b].end ? NSOrderedDescending : [a compare:b];
    }];
    NSMutableArray<SGAISong *> *songs = [NSMutableArray array];
    for (NSString *uri in order) {
        if (songs.count >= 100) break;
        SGPlay *play = plays[uri];
        SGAISong *song = [SGAISong new];
        song.uri = uri;
        song.popularity = -1;
        song.title = text(play.title);
        song.album = text(play.album);
        song.artists = text(play.artist) ? @[play.artist] : @[];
        [songs addObject:song];
    }
    return songs;
}

SGAIWorld *SGAIAppWorld(void) {
    SGAIWorld *world = [SGAIWorld new];
    world.fetch = ^(NSMutableURLRequest *request, void (^reply)(NSData *, NSInteger)) { send(request, 0, reply); };
    world.after = ^(NSTimeInterval seconds, void (^run)(void)) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), run);
    };
    world.think = ^(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *)) { SGAIThink(message, wish, last, done); };
    world.patience = ^NSTimeInterval(NSString *message, SGAIWish *wish) { return SGAIPatience(message, wish); };
    world.blocked = ^BOOL(SGAISong *song) {
        if (!SGFlag(SGKeyArtistBlock, NO)) return NO;
        NSArray<NSString *> *artists = song.artistURIs;
        if (artists.count > 1 && !SGFlag(SGKeyArtistBlockFeatured, NO)) artists = @[artists.firstObject];
        for (NSString *uri in artists) {
            if (SGArtistBlocked(uri)) return YES;
        }
        return NO;
    };
    world.played = ^(NSInteger days) { return played(days); };
    world.playing = ^{ return playing(); };
    world.now = ^{
        return [NSCalendar.currentCalendar components:NSCalendarUnitHour | NSCalendarUnitWeekday | NSCalendarUnitDay | NSCalendarUnitMonth fromDate:NSDate.date];
    };
    world.control = ^(SGAIControl control, NSInteger minutes, void (^done)(NSString *)) { SGAIControlPlayer(control, minutes, done); };
    world.smart = ^BOOL { return SGAIHasModel(); };
    world.log = ^(NSString *line) { SGLog(@"taurus ai: %@", line); };
    world.locale = [NSLocale.preferredLanguages.firstObject componentsSeparatedByString:@"-"].firstObject ?: @"en";
    return world;
}
