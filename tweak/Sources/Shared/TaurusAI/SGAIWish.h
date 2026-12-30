// What a message in the chat asks for, read out of plain German or English: "spiel mal was zum feiern aber ohne
// Schlager", "20 sad songs from the 2010s", "sowas wie Nina Chuba", "härter", "mehr davon". No language model is
// needed for this, so it works on every iPhone; where there is one (SGAIModel), it fills in the same wish.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAIThemes.h"

typedef NS_ENUM(NSInteger, SGAIIntent) {
    SGAIIntentSongs = 0,   // songs for words, a theme, a mood
    SGAIIntentLike,        // songs that sound like a song or an artist (`like`), or like what plays (`likePlaying`)
    SGAIIntentBy,          // songs by an artist (`like`)
    SGAIIntentMore,        // more of the last answer
    SGAIIntentForMe,       // songs for this listener's own taste
    SGAIIntentTop,         // the songs played most on this iPhone
    SGAIIntentThemes,      // themes to pick from
    SGAIIntentSurprise,    // songs, whichever
    SGAIIntentPlaying,     // what plays now, told about
    SGAIIntentPlay, SGAIIntentShuffle, SGAIIntentSave, SGAIIntentQueue,   // what to do with the last songs
    SGAIIntentHello, SGAIIntentThanks, SGAIIntentHelp, SGAIIntentWho,
    SGAIIntentUnclear,
    SGAIIntentQuestion,    // something asked that is not for music: "wie alt bist du?" (`text` is the question)
};

@interface SGAIWish : NSObject <NSCopying>
@property (nonatomic) SGAIIntent intent;
@property (nonatomic, copy) NSString *text;                   // what to look for, as typed: "traurige deutsche Lieder"
@property (nonatomic, copy) NSString *core;                   // the same without the words that say nothing, folded
@property (nonatomic, copy) NSString *name;                   // what to call it: "Hardtekk" for "gib mir hardtekk songs"
@property (nonatomic, copy) NSArray<SGAITheme *> *themes;     // the ones it names, the main one first
@property (nonatomic, copy) NSArray<NSString *> *searches;    // more to look for, from a language model
@property (nonatomic, copy) NSArray<NSString *> *picks;       // songs a language model thought of: "Timber - Pitbull"
@property (nonatomic, copy) NSString *say;                    // what a language model wants to say to it
@property (nonatomic, copy) NSString *like;
@property (nonatomic, copy) NSArray<NSString *> *seeds;       // the URIs `like` turned out to be, once it was looked for
@property (nonatomic) BOOL likePlaying;
@property (nonatomic, copy) NSArray<NSString *> *without;     // folded: artists, genres, "remix"
@property (nonatomic, copy) NSString *language;               // "de", "en"…; nil for any
@property (nonatomic, copy) NSString *languageWord;           // as typed, for the search: "deutsch"
@property (nonatomic, copy) NSString *withoutLanguage;
@property (nonatomic) NSInteger fromYear, toYear;             // 0 for open
@property (nonatomic) NSInteger push;                         // over 0 harder and faster, under 0 calmer
@property (nonatomic) NSInteger known;                        // over 0 the famous ones, under 0 the hidden ones
@property (nonatomic) BOOL clean, instrumental;
@property (nonatomic) NSInteger count;                        // 0 for the usual number
@property (nonatomic) NSInteger place;                        // for SGAIIntentPlay: the song's number in the last answer, -1 the last, 0 all
@property (nonatomic) NSInteger days;                         // for SGAIIntentTop: how far back, 0 for all of it
@property (nonatomic) BOOL playNow;                           // "spiel …", "play …"
@property (nonatomic) BOOL german;                            // the language to answer in
@property (nonatomic) BOOL refines;                           // it changed the last wish rather than made a new one
- (NSString *)title;   // the name, else the theme's, else what was typed
// Whether its words are a theme's name whole, rather than hold one: "hardtekk", not "rage against the machine".
- (BOOL)isTheme;
- (NSDictionary *)dictionary;
+ (instancetype)wishWithDictionary:(NSDictionary *)dictionary;
@end

// `last` is the wish the chat is at, nil at its start; "mehr", "ohne Rap" and "härter" change it. `german` is the
// language to answer in when the message itself does not say.
SGAIWish *SGAIUnderstand(NSString *message, SGAIWish *last, BOOL german);
// What a theme's chip asks for.
SGAIWish *SGAIWishForTheme(SGAITheme *theme, BOOL german);
// "de" for "deutsche", "german"; nil for a word that names no language.
NSString *SGAILanguageNamed(NSString *word);
// The keyword Spotify gives songs in that language: "german" for "de".
NSString *SGAILanguageKeyword(NSString *code);
