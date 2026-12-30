#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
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

void SGAIPerformShowing(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title) {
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
            case SGAIDeedPlay: [[UIImpactFeedbackGenerator new] impactOccurred]; break;
            case SGAIDeedShuffle: SGQueueHUD(@"shuffle", @"Shuffling"); break;
            case SGAIDeedQueue: SGQueueHUD(@"text.line.last.and.arrowtriangle.forward", songs.count == 1 ? @"Added to Queue" : [NSString stringWithFormat:@"%lu Songs Added", (unsigned long)songs.count]); break;
            case SGAIDeedSave: SGQueueHUD(@"checkmark", @"Saved to Saved Queues"); break;
            case SGAIDeedNone: break;
        }
    });
}
