#import <objc/runtime.h>
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Settings/SGPageStyle.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Player/SleepTimer.h"
#import "Shared/Queues/Queues.h"
#import "Shared/Queues/SGQueuePlayer.h"
#import "Shared/Queues/SGQueueStore.h"
#import "Shared/Queues/SGQueueViews.h"
#import "SGAIPlay.h"

static SGSavedQueue *queueOf(NSArray<SGAISong *> *songs, NSString *title) {
    NSMutableArray<SGQueueTrack *> *tracks = [NSMutableArray array];
    for (SGAISong *song in songs) {
        SGQueueTrack *track = [SGQueueTrack new];
        track.uri = song.uri;
        track.title = song.title;
        track.artist = song.artistLine;
        track.album = song.album;
        track.artwork = song.artwork;
        track.durationMs = song.durationMs;
        [tracks addObject:track];
    }
    SGSavedQueue *queue = [SGSavedQueue new];
    queue.identifier = NSUUID.UUID.UUIDString;
    queue.saved = NSDate.date;
    // No context: Spotify plays the very list.
    queue.name = title.length ? title : @"Taurus AI";
    queue.contextName = @"Taurus AI";
    queue.tracks = tracks;
    return queue;
}

void SGAIPerform(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title, void (^done)(NSString *problem)) {
    SGLog(@"taurus ai: deed %ld with %lu songs from %lu", (long)deed, (unsigned long)songs.count, (unsigned long)index);
    if (deed == SGAIDeedPlay || deed == SGAIDeedShuffle) {
        SGQueuePlay(queueOf(songs, title), index, deed == SGAIDeedShuffle, ^(BOOL sent, NSString *problem) { done(sent ? nil : problem ?: @""); });
    } else if (deed == SGAIDeedQueue) {
        SGQueueAdd([songs valueForKey:@"uri"], ^(NSUInteger added, NSString *problem) { done(added ? nil : problem ?: @""); });
    } else {
        if (deed == SGAIDeedSave) SGSavedQueuesAdd(queueOf(songs, title));
        done(nil);
    }
}

// SPTask, which the player's commands answer with.
@protocol SGAITask
- (id)addErrorCallback:(void (^)(id error))callback on:(dispatch_queue_t)queue;
@end

// How long a refusal is waited for. The player answers from its own process within a few hundredths of a second.
static const NSTimeInterval kRefusal = 0.6;

// `done` once: with what the player refused, or with nil when it has said nothing against it.
static void afterRefusal(id task, void (^done)(NSString *problem)) {
    __block BOOL told = NO;
    void (^once)(NSString *) = ^(NSString *problem) {
        if (told) return;
        told = YES;
        done(problem);
    };
    SEL hear = @selector(addErrorCallback:on:);
    Method method = [task respondsToSelector:hear] ? class_getInstanceMethod(object_getClass(task), hear) : NULL;
    if (method && method_getNumberOfArguments(method) == 4) {
        [(id<SGAITask>)task addErrorCallback:^(id error) {
            NSString *said = [error isKindOfClass:NSError.class] ? [(NSError *)error localizedDescription] : nil;
            dispatch_async(dispatch_get_main_queue(), ^{ once(said.length ? said : @"Spotify refused it."); });
        } on:dispatch_get_main_queue()];
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kRefusal * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ once(nil); });
}

void SGAIControlPlayer(SGAIControl control, NSInteger minutes, void (^done)(NSString *problem)) {
    id<SPTPlayer> player = SGKaraokePlayer();
    SPTPlayerState *state = SGPlayerState();
    SGLog(@"taurus ai: control %ld", (long)control);
    if (control == SGAIControlTimerOff) {
        SGSetSleepTimer(SGSleepTimerOff, 0);
        done(nil);
        return;
    }
    if (!player || !state.track) {
        done(@"Nothing is playing on this iPhone.");
        return;
    }
    if (control == SGAIControlTimer || control == SGAIControlTimerSong) {
        SGSetSleepTimer(control == SGAIControlTimer ? SGSleepTimerAtTime : SGSleepTimerEndOfTrack, minutes * 60);
        done(nil);
        return;
    }
    if (control == SGAIControlRestart) {
        [player seekTo:0];
        if (state.isPaused) [player resume:nil];
        done(nil);
        return;
    }
    SEL needs = control == SGAIControlPause ? @selector(pause:) : control == SGAIControlResume ? @selector(resume:)
        : control == SGAIControlNext ? @selector(skipToNextTrackWithOptions:) : control == SGAIControlPrevious ? @selector(skipToPreviousTrackWithOptions:)
        : control == SGAIControlShuffleOn || control == SGAIControlShuffleOff ? @selector(setShufflingContext:) : @selector(setRepeatingTrack:);
    if (![(id)player respondsToSelector:needs] || ![(id)player respondsToSelector:@selector(setRepeatingContext:)]) {
        done(@"This version of Spotify cannot be told that.");
        return;
    }
    id task = nil;
    switch (control) {
        case SGAIControlPause: task = [player pause:nil]; break;
        case SGAIControlResume: task = [player resume:nil]; break;
        case SGAIControlNext: task = [player skipToNextTrackWithOptions:nil]; break;
        case SGAIControlPrevious: task = [player skipToPreviousTrackWithOptions:nil]; break;
        case SGAIControlRepeatSong: task = [player setRepeatingTrack:YES]; break;
        case SGAIControlRepeatList: case SGAIControlRepeatOff:
            [player setRepeatingTrack:NO];
            task = [player setRepeatingContext:control == SGAIControlRepeatList];
            break;
        case SGAIControlShuffleOn: case SGAIControlShuffleOff: task = [player setShufflingContext:control == SGAIControlShuffleOn]; break;
        default: break;
    }
    afterRefusal(task, done);
}

void SGAIPerformShowing(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title) {
    // The tap is felt at once; whether a song starts takes the player a moment.
    if (deed == SGAIDeedPlay || deed == SGAIDeedShuffle) [[UIImpactFeedbackGenerator new] impactOccurred];
    SGAIPerform(deed, songs, index, title, ^(NSString *problem) {
        if (problem) {
            UIAlertController *alert = [UIAlertController alertControllerWithTitle:@"That Did Not Work" message:problem preferredStyle:UIAlertControllerStyleAlert];
            [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
            SGPresentDark(alert);
            [SGTopController() presentViewController:alert animated:YES completion:nil];
            return;
        }
        switch (deed) {
            // A song that starts is heard: no word over it.
            case SGAIDeedPlay: break;
            case SGAIDeedShuffle: SGQueueHUD(@"shuffle", @"Shuffling"); break;
            case SGAIDeedQueue: SGQueueHUD(@"text.line.last.and.arrowtriangle.forward", songs.count == 1 ? @"Added to Queue" : [NSString stringWithFormat:@"%lu Songs Added", (unsigned long)songs.count]); break;
            case SGAIDeedSave: SGQueueHUD(@"checkmark", @"Saved to Saved Queues"); break;
            case SGAIDeedNone: break;
        }
    });
}
