// Offline Lyrics (Mod Settings > Offline Lyrics, and the Lyrics page), under either look: the lyrics the sources find
// (Spicy Lyrics, Apple Music's through BiniLyrics, Musixmatch and the rest) are kept on the iPhone, and stand in when
// there is no connection.
//
//     OfflineLyricsStore.m   the copies: one JSON file a song in Application Support/Taurus/OfflineLyrics, the index
//                            of them, and whether the iPhone is online
//     OfflineLyricsSaver.x   the songs up next looked up ahead, and Save Now's runs through a queue or the most played
//     OfflineLyricsPage.m    its page, the list of saved songs and a song's saved lines
//
// Every walk down the sources (Shared/LyricsSources/LyricsSources.m) that ends with lyrics saves them. A copy is used:
// - with no connection, at once, without asking a source;
// - online, when the walk could not answer: a request failed on the way, or a source never had the track's name;
// - by Spotify's own lyrics request, failing for want of a connection (LyricsHook.x), so the native look's lyrics
//   page shows the copy as it shows the sources' lines.
// The lyrics page, the lock screen's line and the Live Activity all ask through SGLyricsFetch, so they take the copy
// too. Translations made on the phone are kept apart (Shared/LyricsTranslation) and come back on their own.
//
// Threading: the index is read from any thread; files are read and written on a queue of their own.
#import <UIKit/UIKit.h>

@class SGLyricsResult, SGLyricsQuery;

#define SGKeyOfflineLyrics @"spotifyglass.offlineLyrics"                    // on until switched off
#define SGKeyOfflineLyricsUpcoming @"spotifyglass.offlineLyrics.upcoming"   // on until switched off

// How many songs ahead in the queue are looked up while one plays.
#define SGOfflineLyricsUpcomingCount 5
// The most songs kept; past it, the ones saved longest ago make room.
#define SGOfflineLyricsMostKept 3000

// Posted on the main queue when a copy was saved or deleted, the connection came or went, or Save Now moved on.
extern NSNotificationName const SGOfflineLyricsDidChangeNotification;

// Whether lyrics are saved and used; the switch applies at once.
BOOL SGOfflineLyricsOn(void);
// Whether the iPhone has a connection (YES until the system has said), and whether it is in Low Data Mode. Any thread.
BOOL SGOfflineLyricsOnline(void);
BOOL SGOfflineLyricsLowData(void);

// Keeps a track's lyrics, named by the query. Main queue; written in the background. Does nothing while switched off.
void SGOfflineLyricsSave(NSString *trackID, SGLyricsResult *lyrics, SGLyricsQuery *query);
// Whether a copy is kept and may be used: NO for every track while switched off. Any thread.
BOOL SGOfflineLyricsHas(NSString *trackID);
// The copy, on the main queue; nil when there is none or it cannot be read.
void SGOfflineLyricsLoad(NSString *trackID, void (^done)(SGLyricsResult *lyrics));

// One saved song, as the list shows it.
@interface SGOfflineLyricsEntry : NSObject
@property (nonatomic, copy, readonly) NSString *trackID, *title, *artist, *album, *provider, *artwork;
@property (nonatomic, strong, readonly) NSDate *saved;
@property (nonatomic, readonly) NSUInteger bytes;
@property (nonatomic, readonly) NSInteger timing;   // SGKaraokeTiming of its lines
@end

// Every saved song, the newest first, whether switched on or not.
NSArray<SGOfflineLyricsEntry *> *SGOfflineLyricsEntries(void);
NSUInteger SGOfflineLyricsCount(void);
unsigned long long SGOfflineLyricsBytes(void);
void SGOfflineLyricsDelete(NSArray<NSString *> *trackIDs);
void SGOfflineLyricsDeleteAll(void);

// Save Now: every song of the queue playing now, or of the 100 played most (Listening stats), that has no copy yet is
// looked up, one after another. Main queue; one run at a time.
typedef NS_ENUM(NSInteger, SGOfflineLyricsBatch) {
    SGOfflineLyricsBatchQueue,
    SGOfflineLyricsBatchMostPlayed,
};
void SGOfflineLyricsSaveNow(SGOfflineLyricsBatch batch);
void SGOfflineLyricsStopSaving(void);
BOOL SGOfflineLyricsSaving(void);
// The run going on: how far it is, 0 to 1, and what it is doing ("Current Queue · 12 of 40").
double SGOfflineLyricsSavingProgress(void);
NSString *SGOfflineLyricsSavingStatus(void);

UIViewController *SGOfflineLyricsPage(void);
// The Mod Settings row's value: how many songs are saved, or Off.
NSString *SGOfflineLyricsSummary(void);
