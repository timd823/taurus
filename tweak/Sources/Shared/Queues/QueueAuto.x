// Previous Queue: the queue as it stood before what plays changed to another playlist, album, station or the DJ,
// kept automatically, so a queue Spotify let go of (a tap on another playlist, the DJ, a Jam) can be played again.
// The queue is read in full (fetchState, 200 tracks to come) on every new track. Where its first track had got to
// is read when the queue gives way, from the last report for that track: a state's position runs on by itself
// from the moment it was made (Headers/SPTPlayer.h), and the player reports pauses and plays, not the position.
#import "Core/SGCore.h"
#import "Shared/Player/PlayerState.h"
#import "Queues.h"
#import "SGQueuePlayer.h"
#import "SGQueueStore.h"

static const NSUInteger kAhead = 200;

static NSInteger positionMsOf(SPTPlayerState *state) {
    if (![state respondsToSelector:@selector(position)]) return 0;
    // A paused state's position runs on from when it was made; positionAsOfTimestamp holds still.
    double position = state.isPaused && [state respondsToSelector:@selector(positionAsOfTimestamp)] ? state.positionAsOfTimestamp : state.position;
    double duration = [state respondsToSelector:@selector(duration)] ? state.duration : 0;
    if (!isfinite(position) || position <= 0) return 0;
    if (isfinite(duration) && duration > 0) position = MIN(position, duration);
    return (NSInteger)llround(position * 1000);
}

@interface SGQueueKeeper : NSObject <SGPlayerStateObserver>
@end

@implementation SGQueueKeeper {
    SGSavedQueue *_latest;
    SPTPlayerState *_state;   // the last report of the context _latest was read from
    NSString *_track, *_context;
    NSUInteger _reading;   // the read under way, so an older answer arriving late is dropped
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGFlag(SGKeyQueuesKeepPrevious, YES)) return;
    NSString *track = SGURIString(state.track.URI);
    NSString *context = SGURIString(state.contextURI);
    if (!track.length || [track hasPrefix:@"spotify:ad:"]) return;
    BOOL contextChanged = _context.length && context.length && ![context isEqualToString:_context];
    if (contextChanged && _latest.tracks.count > 1) {
        if ([_latest.tracks.firstObject.uri isEqualToString:SGURIString(_state.track.URI)]) _latest.positionMs = positionMsOf(_state);
        SGLog(@"saved queues: %@ gave way to %@, its queue of %lu kept as Previous Queue (at %ld ms)", _context, context,
              (unsigned long)_latest.tracks.count, (long)_latest.positionMs);
        SGSavedQueuesKeepPrevious(_latest);
        _latest = nil;
    }
    if (context.length) _context = context;
    _state = state;
    if (!contextChanged && [track isEqualToString:_track]) return;
    _track = track;
    NSUInteger reading = ++_reading;
    __weak SGQueueKeeper *weakSelf = self;
    SGQueueCapture(kAhead, ^(SGSavedQueue *queue, NSString *problem) {
        SGQueueKeeper *keeper = weakSelf;
        if (!keeper || reading != keeper->_reading || !queue) return;
        keeper->_latest = queue;
    });
}

@end

@implementation SGQueueKeeper {
    SGSavedQueue *_latest;
    NSString *_track, *_context;
    NSUInteger _reading;   // the read under way, so an older answer arriving late is dropped
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    if (!SGFlag(SGKeyQueuesKeepPrevious, YES)) return;
    NSString *track = SGURIString(state.track.URI);
    NSString *context = SGURIString(state.contextURI);
    if (!track.length || [track hasPrefix:@"spotify:ad:"]) return;
    BOOL contextChanged = _context.length && context.length && ![context isEqualToString:_context];
    if (contextChanged && _latest.tracks.count > 1) {
        SGLog(@"saved queues: %@ gave way to %@, its queue of %lu kept as Previous Queue", _context, context,
              (unsigned long)_latest.tracks.count);
        SGSavedQueuesKeepPrevious(_latest);
        _latest = nil;
    }
    if (context.length) _context = context;
    if (!contextChanged && [track isEqualToString:_track]) {
        // The same track paused, played or moved: where it is now is where the queue would start again.
        if ([_latest.tracks.firstObject.uri isEqualToString:track] && [state respondsToSelector:@selector(position)]) {
            double position = state.position;
            if (isfinite(position) && position > 0) _latest.positionMs = (NSInteger)llround(position * 1000);
        }
        return;
    }
    _track = track;
    NSUInteger reading = ++_reading;
    __weak SGQueueKeeper *weakSelf = self;
    SGQueueCapture(kAhead, ^(SGSavedQueue *queue, NSString *problem) {
        SGQueueKeeper *keeper = weakSelf;
        if (!keeper || reading != keeper->_reading || !queue) return;
        keeper->_latest = queue;
    });
}

@end

static SGQueueKeeper *sg_keeper;

%ctor {
    sg_keeper = [SGQueueKeeper new];
    SGAddPlayerStateObserver(sg_keeper);
}
