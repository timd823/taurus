// Which songs suit a wish. Everything the sources list goes into one pool: the playlists people and Spotify made
// for it, the songs Spotify itself would add to a playlist of that name, the search. A song many of them hold is
// what the theme is about, and Spotify's own words for it, its language, year and tempo say how well it fits.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAICatalog.h"
#import "SGAIWish.h"

@interface SGAIPool : NSObject
- (instancetype)initWithWish:(SGAIWish *)wish seed:(uint32_t)seed;
@property (nonatomic, copy) NSSet<NSString *> *skip;             // URIs and samenesses (SGAISong) already given
@property (nonatomic, copy) NSSet<NSString *> *stale;            // the same, only that they stand behind others as good
@property (nonatomic, copy) BOOL (^blocked)(SGAISong *song);     // the listener never wants these
@property (nonatomic) NSUInteger perArtist;                      // most songs of one artist, 0 for the usual two

// What a source lists, best first. `weight` is 1 for a source all about the wish, less for one that is less so.
- (void)addSongs:(NSArray<SGAISong *> *)songs weight:(double)weight;
- (void)addTracks:(NSArray<NSString *> *)uris weight:(double)weight;
// The tracks whose data has not come yet and is worth asking for, the most promising first.
- (NSArray<NSString *> *)wanting:(NSUInteger)most;
- (void)learn:(NSDictionary<NSString *, SGAISong *> *)data;
- (NSArray<SGAISong *> *)best:(NSUInteger)count;
- (SGAISong *)songAt:(NSString *)uri;   // with all that is known of it by now
- (NSUInteger)count;
@end

// How much a playlist the search found is about the wish, 0 to 1.2: its name, who made it, how many follow it.
double SGAIPlaylistWeight(SGAIHit *hit, NSUInteger place, SGAIWish *wish);
// The playlists worth reading, the best first.
NSArray<SGAIHit *> *SGAIPlaylistsWorthReading(NSArray<SGAIHit *> *hits, SGAIWish *wish, NSUInteger most);
// The 1990s, "90s", "90er" and "neunziger" for 1990-1999; empty for years that are no decade.
NSArray<NSString *> *SGAIDecadeWords(NSInteger fromYear, NSInteger toYear);
