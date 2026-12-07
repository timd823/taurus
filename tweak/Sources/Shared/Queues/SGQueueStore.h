// The saved queues, kept as JSON in Application Support/Taurus/SavedQueues.json and read once, at the first ask.
#import <Foundation/Foundation.h>

@interface SGQueueTrack : NSObject
@property (nonatomic, copy) NSString *uri, *uid, *title, *artist, *album;
@property (nonatomic, copy) NSString *artwork;   // https (i.scdn.co) or a file URL, nil for none
@property (nonatomic) NSInteger durationMs;      // 0 when the player did not say
@property (nonatomic) BOOL queued;               // put in the queue by hand (provider "queue")
- (NSDictionary *)dictionary;
+ (instancetype)trackWithDictionary:(NSDictionary *)dictionary;
@end

@interface SGSavedQueue : NSObject
@property (nonatomic, copy) NSString *identifier, *name;
@property (nonatomic, strong) NSDate *saved;
// What played: its URI (spotify:playlist:…), name and picture; any of them can be nil.
@property (nonatomic, copy) NSString *contextURI, *contextName, *contextArtwork;
@property (nonatomic) BOOL shuffling, repeatingContext, repeatingTrack;
// The one kept automatically (Previous Queue) rather than saved by hand.
@property (nonatomic) BOOL automatic;
// Into the first track, the one that played when the queue was saved.
@property (nonatomic) NSInteger positionMs;
// The one that played first, then everything that was to come, nearest first.
@property (nonatomic, copy) NSArray<SGQueueTrack *> *tracks;
- (NSDictionary *)dictionary;
+ (instancetype)queueWithDictionary:(NSDictionary *)dictionary;
// Up to four different covers, for the mosaic.
- (NSArray<NSString *> *)artworks;
- (NSInteger)totalMs;
@end

// The ones saved by hand, newest first.
NSArray<SGSavedQueue *> *SGSavedQueues(void);
// Previous Queue, nil when none was kept.
SGSavedQueue *SGPreviousQueue(void);
SGSavedQueue *SGSavedQueueWithID(NSString *identifier);
void SGSavedQueuesAdd(SGSavedQueue *queue);
// Puts a queue in place of the one with the same identifier (a rename, or its tracks brought up to date).
void SGSavedQueuesReplace(SGSavedQueue *queue);
void SGSavedQueuesRemove(NSString *identifier);
void SGSavedQueuesKeepPrevious(SGSavedQueue *queue);
