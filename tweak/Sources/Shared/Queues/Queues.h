// Saved Queues (Mod Settings > Saved Queues, and Save Queue in the redesigned player's ⋯), under either look:
// what plays now and everything after it, kept on the phone and played again later.
//
//     SGQueueStore.m    the saved queues and the one kept automatically, as JSON in Application Support
//     QueuePlayer.m     reading the queue off Spotify's player and playing a saved one again
//     QueueAuto.x       Previous Queue: the queue as it was before what plays changed, kept automatically
//     QueuesPage.m      the grid of saved queues and a queue's own page, in the Music app's manner
//
// Spotify's player (SPTEsperantoPlayer, proved against 9.2.2's binary) hands out its state with as many tracks
// to come as asked for (fetchState:reverseCap:futureCap:on:), the hand-queued ones with provider "queue". A
// queue plays again through the same calls Spotify's own features use: playContext:options: with the
// context's URI, the track to start at (SPTSkipToTrack) and the position (SPTPlayOptions.seekTo, in seconds),
// then addToQueue: for each hand-queued track. A context that cannot be asked for again by its URI (the DJ, a
// radio station) or one that was shuffled plays as the very list that was saved instead.
//
// Threading: main thread only.
#import <UIKit/UIKit.h>

// Previous Queue: keeps the queue that played before the context changed, on until switched off.
#define SGKeyQueuesKeepPrevious @"spotifyglass.queues.keepPrevious"

// Posted on the main queue when a queue is saved, renamed, removed or kept automatically.
extern NSNotificationName const SGQueuesDidChangeNotification;

UIViewController *SGSavedQueuesPage(void);
// What the Mod Settings row shows beside its chevron: the number saved.
NSString *SGSavedQueuesSummary(void);
// Saves the queue playing now, then says so on screen (the player's ⋯ item).
void SGSaveCurrentQueue(void);
