#import "Core/SGCore.h"
#import "Queues.h"
#import "SGQueueStore.h"

NSNotificationName const SGQueuesDidChangeNotification = @"spotifyglass.queuesDidChange";

// More than this many saved queues drops the oldest; more tracks than this in one keeps the nearest.
static const NSUInteger kMostQueues = 100, kMostTracks = 500;

static NSString *stringIn(NSDictionary *dictionary, NSString *key) {
    id value = dictionary[key];
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSInteger integerIn(NSDictionary *dictionary, NSString *key) {
    id value = dictionary[key];
    return [value respondsToSelector:@selector(integerValue)] ? [value integerValue] : 0;
}

@implementation SGQueueTrack

- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"uri"] = self.uri;
    d[@"uid"] = self.uid;
    d[@"title"] = self.title;
    d[@"artist"] = self.artist;
    d[@"album"] = self.album;
    d[@"artwork"] = self.artwork;
    if (self.durationMs > 0) d[@"ms"] = @(self.durationMs);
    if (self.queued) d[@"queued"] = @YES;
    return d;
}

+ (instancetype)trackWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class] || !stringIn(dictionary, @"uri")) return nil;
    SGQueueTrack *track = [SGQueueTrack new];
    track.uri = stringIn(dictionary, @"uri");
    track.uid = stringIn(dictionary, @"uid");
    track.title = stringIn(dictionary, @"title");
    track.artist = stringIn(dictionary, @"artist");
    track.album = stringIn(dictionary, @"album");
    track.artwork = stringIn(dictionary, @"artwork");
    track.durationMs = integerIn(dictionary, @"ms");
    track.queued = [dictionary[@"queued"] respondsToSelector:@selector(boolValue)] && [dictionary[@"queued"] boolValue];
    return track;
}

@end

@implementation SGSavedQueue

- (NSDictionary *)dictionary {
    NSMutableDictionary *d = [NSMutableDictionary dictionary];
    d[@"id"] = self.identifier;
    d[@"name"] = self.name;
    d[@"saved"] = @(self.saved.timeIntervalSince1970);
    d[@"context"] = self.contextURI;
    d[@"contextName"] = self.contextName;
    d[@"contextArtwork"] = self.contextArtwork;
    d[@"shuffling"] = @(self.shuffling);
    d[@"repeatingContext"] = @(self.repeatingContext);
    d[@"repeatingTrack"] = @(self.repeatingTrack);
    d[@"automatic"] = @(self.automatic);
    d[@"position"] = @(self.positionMs);
    NSMutableArray *tracks = [NSMutableArray arrayWithCapacity:self.tracks.count];
    for (SGQueueTrack *track in self.tracks) [tracks addObject:track.dictionary];
    d[@"tracks"] = tracks;
    return d;
}

+ (instancetype)queueWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class] || !stringIn(dictionary, @"id")) return nil;
    SGSavedQueue *queue = [SGSavedQueue new];
    queue.identifier = stringIn(dictionary, @"id");
    queue.name = stringIn(dictionary, @"name") ?: @"Queue";
    id saved = dictionary[@"saved"];
    queue.saved = [NSDate dateWithTimeIntervalSince1970:[saved respondsToSelector:@selector(doubleValue)] ? [saved doubleValue] : 0];
    queue.contextURI = stringIn(dictionary, @"context");
    queue.contextName = stringIn(dictionary, @"contextName");
    queue.contextArtwork = stringIn(dictionary, @"contextArtwork");
    queue.shuffling = integerIn(dictionary, @"shuffling") != 0;
    queue.repeatingContext = integerIn(dictionary, @"repeatingContext") != 0;
    queue.repeatingTrack = integerIn(dictionary, @"repeatingTrack") != 0;
    queue.automatic = integerIn(dictionary, @"automatic") != 0;
    queue.positionMs = MAX(0, integerIn(dictionary, @"position"));
    NSMutableArray<SGQueueTrack *> *tracks = [NSMutableArray array];
    id stored = dictionary[@"tracks"];
    if ([stored isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)stored) {
            SGQueueTrack *track = [SGQueueTrack trackWithDictionary:item];
            if (track) [tracks addObject:track];
        }
    }
    if (!tracks.count) return nil;
    queue.tracks = tracks;
    return queue;
}

- (NSArray<NSString *> *)artworks {
    NSMutableArray<NSString *> *found = [NSMutableArray array];
    for (SGQueueTrack *track in self.tracks) {
        if (!track.artwork.length || [found containsObject:track.artwork]) continue;
        [found addObject:track.artwork];
        if (found.count == 4) break;
    }
    if (!found.count && self.contextArtwork.length) [found addObject:self.contextArtwork];
    return found;
}

- (NSInteger)totalMs {
    NSInteger total = 0;
    for (SGQueueTrack *track in self.tracks) total += MAX(0, track.durationMs);
    return total;
}

@end

#pragma mark - the file

static NSMutableArray<SGSavedQueue *> *sg_saved;
static SGSavedQueue *sg_previous;

static NSURL *fileURL(void) {
    NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *folder = [support URLByAppendingPathComponent:@"Taurus" isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
    return [folder URLByAppendingPathComponent:@"SavedQueues.json"];
}

static void load(void) {
    if (sg_saved) return;
    sg_saved = [NSMutableArray array];
    NSData *data = [NSData dataWithContentsOfURL:fileURL()];
    id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![root isKindOfClass:NSDictionary.class]) return;
    id saved = root[@"saved"];
    if ([saved isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)saved) {
            SGSavedQueue *queue = [SGSavedQueue queueWithDictionary:item];
            if (queue) [sg_saved addObject:queue];
        }
    }
    sg_previous = [SGSavedQueue queueWithDictionary:root[@"previous"]];
    sg_previous.automatic = YES;
}

// Written off the main thread, in the order the changes were made.
static void store(void) {
    NSMutableArray *saved = [NSMutableArray arrayWithCapacity:sg_saved.count];
    for (SGSavedQueue *queue in sg_saved) [saved addObject:queue.dictionary];
    NSMutableDictionary *root = [@{@"version": @1, @"saved": saved} mutableCopy];
    if (sg_previous) root[@"previous"] = sg_previous.dictionary;
    NSData *data = [NSJSONSerialization dataWithJSONObject:root options:0 error:nil];
    static dispatch_queue_t writer;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ writer = dispatch_queue_create("spotifyglass.queues.store", DISPATCH_QUEUE_SERIAL); });
    NSURL *url = fileURL();
    dispatch_async(writer, ^{
        NSError *error = nil;
        if (data && ![data writeToURL:url options:NSDataWritingAtomic error:&error]) SGLog(@"saved queues: not written (%@)", error.localizedDescription);
    });
    [NSNotificationCenter.defaultCenter postNotificationName:SGQueuesDidChangeNotification object:nil];
}

static SGSavedQueue *trimmed(SGSavedQueue *queue) {
    if (queue.tracks.count > kMostTracks) queue.tracks = [queue.tracks subarrayWithRange:NSMakeRange(0, kMostTracks)];
    return queue;
}

NSArray<SGSavedQueue *> *SGSavedQueues(void) {
    load();
    return [sg_saved copy];
}

SGSavedQueue *SGPreviousQueue(void) {
    load();
    return sg_previous;
}

SGSavedQueue *SGSavedQueueWithID(NSString *identifier) {
    load();
    if ([sg_previous.identifier isEqualToString:identifier]) return sg_previous;
    for (SGSavedQueue *queue in sg_saved) if ([queue.identifier isEqualToString:identifier]) return queue;
    return nil;
}

void SGSavedQueuesAdd(SGSavedQueue *queue) {
    if (!queue.tracks.count) return;
    load();
    queue.automatic = NO;
    [sg_saved insertObject:trimmed(queue) atIndex:0];
    while (sg_saved.count > kMostQueues) [sg_saved removeLastObject];
    store();
}

void SGSavedQueuesReplace(SGSavedQueue *queue) {
    load();
    if (queue.automatic && [sg_previous.identifier isEqualToString:queue.identifier]) {
        sg_previous = trimmed(queue);
        store();
        return;
    }
    for (NSUInteger i = 0; i < sg_saved.count; i++) {
        if (![sg_saved[i].identifier isEqualToString:queue.identifier]) continue;
        sg_saved[i] = trimmed(queue);
        store();
        return;
    }
}

void SGSavedQueuesRemove(NSString *identifier) {
    load();
    if ([sg_previous.identifier isEqualToString:identifier]) {
        sg_previous = nil;
        store();
        return;
    }
    NSUInteger index = [sg_saved indexOfObjectPassingTest:^BOOL(SGSavedQueue *queue, NSUInteger i, BOOL *stop) {
        return [queue.identifier isEqualToString:identifier];
    }];
    if (index == NSNotFound) return;
    [sg_saved removeObjectAtIndex:index];
    store();
}

void SGSavedQueuesKeepPrevious(SGSavedQueue *queue) {
    if (!queue.tracks.count) return;
    load();
    queue.automatic = YES;
    queue.name = @"Previous Queue";
    sg_previous = trimmed(queue);
    store();
}
