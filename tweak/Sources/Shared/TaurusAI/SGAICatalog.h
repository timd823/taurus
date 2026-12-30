// Asking Spotify's catalogue, and reading what it answers. The addresses, the fields and their numbers are the ones
// Spotify 9.2.2 uses itself, read out of its binary (docs/tweaks.md, Taurus AI, lists them):
//
//     searchview/v3/search                        playlists, songs and artists for words
//     playlistextender/extendp                    songs for a title such as "Hardtekk", and songs like other songs
//     playlist/v2/playlist/<id>                   what is in a playlist
//     inspiredby-mix/v2/seed_to_playlist/<uri>    the radio of a song or an artist, as a playlist
//     extended-metadata/v0/extended-metadata      a song's data (TRACK_V4), Spotify's keywords for it
//                                                 (TRACK_DESCRIPTOR) and its tempo (AUDIO_ATTRIBUTES_V2)
//
// Foundation only, so the tests run it away from the app: nothing here sends anything (SGAINetwork does). Every
// reader takes the protobuf the app asks for or the JSON the same service gives a browser, and leaves out what it
// does not know rather than fail.
#import <Foundation/Foundation.h>

// Spotify's own word for a song: a genre, a mood, a moment.
@interface SGAIKeyword : NSObject
@property (nonatomic, copy) NSString *text;     // folded (SGAIFold)
@property (nonatomic, copy) NSString *shown;
@property (nonatomic) double weight;            // 0 when none was given
@property (nonatomic) NSInteger type;           // SGAIKeywordGenre and so on, 0 unknown
@end

enum { SGAIKeywordGenre = 1, SGAIKeywordMood = 2, SGAIKeywordActivity = 3, SGAIKeywordEra = 6, SGAIKeywordAesthetic = 7, SGAIKeywordLanguage = 11 };

@interface SGAISong : NSObject
@property (nonatomic, copy) NSString *uri, *title, *album, *artwork;   // artwork is https
@property (nonatomic, copy) NSArray<NSString *> *artists, *artistURIs;
@property (nonatomic) NSInteger durationMs, year;                      // 0 when not known
@property (nonatomic) NSInteger popularity;                            // 0-100, -1 when not known
@property (nonatomic) BOOL explicitly;
@property (nonatomic) double bpm;                                      // 0 when not known
@property (nonatomic, copy) NSArray<NSString *> *languages;            // "de", "en"…, nil when not known
@property (nonatomic, copy) NSArray<SGAIKeyword *> *keywords;          // the heaviest first
- (NSString *)artistLine;
// The same for two releases of one song: the title without "(feat. …)" and "- Remastered", and the main artist.
- (NSString *)sameness;
// Takes over what `other` knows and this one does not.
- (void)learnFrom:(SGAISong *)other;
- (NSDictionary *)dictionary;
+ (instancetype)songWithDictionary:(NSDictionary *)dictionary;
@end

typedef NS_ENUM(NSInteger, SGAIHitKind) { SGAIHitOther = 0, SGAIHitSong, SGAIHitPlaylist, SGAIHitArtist, SGAIHitAlbum };

// One thing the search found, in the order it was found.
@interface SGAIHit : NSObject
@property (nonatomic) SGAIHitKind kind;
@property (nonatomic, copy) NSString *uri, *name, *image, *owner;
@property (nonatomic) NSInteger followers, count;   // a playlist's, 0 when not said
@property (nonatomic) BOOL bySpotify;
@property (nonatomic, strong) SGAISong *song;       // for SGAIHitSong
@end

#pragma mark - asking

// The kinds are Spotify's: "playlist", "track", "artist".
NSMutableURLRequest *SGAISearchRequest(NSString *words, NSArray<NSString *> *kinds, NSUInteger limit, NSString *locale);
// The public Web API's search, for when the app's own does not answer.
NSMutableURLRequest *SGAIWebSearchRequest(NSString *words, NSArray<NSString *> *kinds, NSUInteger limit);
// Songs that go with a title, with songs, or with both; never the ones in `without`. Base62 ids or track URIs.
NSMutableURLRequest *SGAIExtendRequest(NSString *title, NSArray<NSString *> *like, NSArray<NSString *> *without, NSUInteger count);
NSMutableURLRequest *SGAIPlaylistRequest(NSString *uri);
NSMutableURLRequest *SGAIWebPlaylistRequest(NSString *uri);
NSMutableURLRequest *SGAIMixRequest(NSString *seedURI);
// The data, keywords and tempo of these tracks; at most SGAIDataLimit in one go.
extern const NSUInteger SGAIDataLimit;
NSMutableURLRequest *SGAIDataRequest(NSArray<NSString *> *uris);

#pragma mark - reading; nil when the answer is none of theirs

NSArray<SGAIHit *> *SGAIReadSearch(NSData *reply);
NSArray<SGAISong *> *SGAIReadExtend(NSData *reply);
// The track URIs in a playlist, in its order; its name in `name`.
NSArray<NSString *> *SGAIReadPlaylist(NSData *reply, NSString **name);
NSString *SGAIReadMix(NSData *reply);   // a playlist's URI
NSDictionary<NSString *, SGAISong *> *SGAIReadData(NSData *reply);   // by track URI

BOOL SGAIIsTrack(NSString *uri);
// The 22 letters of a URI or of a 16 byte id.
NSString *SGAIIdentifier(NSString *uri);
NSString *SGAIIdentifierOf(NSData *gid);
