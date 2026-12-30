// What the chat answers: a line or two in the listener's language, songs, themes to pick from, and what can be said
// next. The words are made here, for everyone; a language model (SGAIModel) may say it in its own.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAICatalog.h"
#import "SGAIWish.h"

// Something to tap instead of typing.
@interface SGAIChip : NSObject
@property (nonatomic, copy) NSString *label;
@property (nonatomic, copy) NSString *symbol;    // an SF Symbol, may be nil
@property (nonatomic, copy) NSString *message;   // what it says for the listener
@property (nonatomic, copy) NSString *theme;     // the name of the theme it stands for, nil for none
+ (instancetype)chip:(NSString *)label says:(NSString *)message symbol:(NSString *)symbol;
+ (instancetype)chipForTheme:(SGAITheme *)theme;
- (NSDictionary *)dictionary;
+ (instancetype)chipWithDictionary:(NSDictionary *)dictionary;
@end

typedef NS_ENUM(NSInteger, SGAIDeed) { SGAIDeedNone = 0, SGAIDeedPlay, SGAIDeedShuffle, SGAIDeedSave, SGAIDeedQueue };
typedef NS_ENUM(NSInteger, SGAIFailure) { SGAIFailureNone = 0, SGAIFailureNothing, SGAIFailureOffline, SGAIFailureSignedOut };

@interface SGAIAnswer : NSObject
@property (nonatomic, strong) SGAIWish *wish;
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSString *title;                  // over the songs: "Hardtekk"
@property (nonatomic, copy) NSArray<SGAISong *> *songs;
@property (nonatomic, copy) NSArray<SGAIChip *> *chips;
@property (nonatomic) SGAIDeed deed;                          // to be done with the last songs, or with these
@property (nonatomic) NSInteger place;                        // which of them, as in the wish: 1 for the first, -1 for the last, 0 for all
@property (nonatomic) SGAIFailure failure;
@end

// What the wish adds to its name: "auf Deutsch, aus den 90ern, ohne Rap"; empty for nothing.
NSString *SGAIDetails(SGAIWish *wish);
// "Hardtekk", "House Party · Deutsch · 90er".
NSString *SGAICardTitle(SGAIWish *wish);

NSString *SGAISayFound(SGAIWish *wish, NSUInteger count, BOOL more, uint32_t seed);
// For a song asked for by name: the song itself, and how many follow it.
NSString *SGAISayLead(SGAISong *song, NSUInteger others, BOOL german);
NSString *SGAISayFailure(SGAIFailure failure, BOOL german);
NSString *SGAISayThemes(BOOL german, uint32_t seed);
NSString *SGAISayTalk(SGAIWish *wish, uint32_t seed);            // hello, thanks, help, who, unclear
NSString *SGAISayDeed(SGAIWish *wish, NSString *title, NSUInteger count);
NSString *SGAISayPlaying(SGAISong *song, BOOL german);           // `song` nil when nothing plays
// While it looks: what it does right now.
NSString *SGAIStepSearching(SGAIWish *wish);
NSString *SGAIStepReading(NSUInteger playlists, BOOL german);
NSString *SGAIStepSorting(NSUInteger songs, BOOL german);

// What to say next to these songs: more, harder, calmer, in the own language, and the themes beside it.
NSArray<SGAIChip *> *SGAIChipsAfter(SGAIWish *wish, NSArray<SGAISong *> *songs, uint32_t seed);
// How to have a language model read the messages (SGAICommands knows what it says).
SGAIChip *SGAIConnectChip(BOOL german);
NSArray<SGAIChip *> *SGAIChipsForThemes(NSArray<SGAITheme *> *themes);
// "German" for "de", in the language to answer in.
NSString *SGAILanguageShown(NSString *code, BOOL german);
