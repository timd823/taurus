// Reading the queue off Spotify's player, and playing a saved one again (Queues.h says how).
#import <Foundation/Foundation.h>
#import "SGQueueStore.h"

@class SPTPlayerState;

// The queue playing now, as far ahead as `ahead` tracks; nil with a reason when nothing plays. Main queue.
void SGQueueCapture(NSUInteger ahead, void (^done)(SGSavedQueue *queue, NSString *problem));
// The queue a state the player reported holds, without asking for more; nil when it holds no track.
SGSavedQueue *SGQueueFromState(SPTPlayerState *state);
// Plays `queue` again from its track at `index`: 0 is the one that played, at the position it had. Shuffled
// plays all of it shuffled instead. `done` says whether it was sent to the player, or why not.
void SGQueuePlay(SGSavedQueue *queue, NSUInteger index, BOOL shuffled, void (^done)(BOOL sent, NSString *problem));
// Puts these tracks (URIs) in Spotify's queue, after what was put there before. Answers how many went.
void SGQueueAdd(NSArray<NSString *> *uris, void (^done)(NSUInteger added, NSString *problem));
// The track playing now, by URI; nil when none.
NSString *SGQueuePlayingURI(void);
