// What Taurus AI knows about music by itself: the many names of over a hundred themes, genres and moments,
// what each one is (a line in German and English), what else to look for on Spotify when it is asked for, and
// which themes sit next to it. A theme that is not in here is looked for by its own words, so the list makes
// answers better and never limits them.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>

@interface SGAITheme : NSObject
@property (nonatomic, copy) NSString *name;                  // as shown: "White Girl Music"
@property (nonatomic, copy) NSString *symbol;                // an SF Symbol of iOS 16
@property (nonatomic, copy) NSArray<NSString *> *aliases;    // folded (SGAIFold): the ways it is asked for
@property (nonatomic, copy) NSArray<NSString *> *searches;   // what is looked for beside the words asked with
@property (nonatomic, copy) NSArray<NSString *> *related;    // names of other themes
@property (nonatomic, copy) NSArray<NSString *> *words;      // folded: what Spotify's own keywords for such a song say
@property (nonatomic, copy) NSArray<NSString *> *songs;      // "Nightcall - Kavinsky": a few that are it beyond doubt, nil for most
@property (nonatomic, copy) NSArray<NSString *> *against;    // folded: keywords of songs that miss it, however many playlists hold them
@property (nonatomic, copy) NSString *german, *english;      // one line each
@end

// Lower case, accents off, ß as ss, everything that is no letter or digit a space, runs of spaces one: "Après-Ski!" is "apres ski".
NSString *SGAIFold(NSString *text);

NSArray<SGAITheme *> *SGAIThemes(void);
SGAITheme *SGAIThemeNamed(NSString *name);
// The theme these words ask for: all of them one of its names, or the longest name found among them; nil for none.
SGAITheme *SGAIThemeIn(NSString *words);
// Every theme they name, the main one first: "gym phonk" is Phonk and Gym.
NSArray<SGAITheme *> *SGAIThemesIn(NSString *words);
// How many letters are to be changed, added, left out or swapped to make one of the other; `most` + 1 for more than that.
NSUInteger SGAIDistance(NSString *a, NSString *b, NSUInteger most);
// Themes to offer: White Girl Music and Hardtekk first, then what suits the hour, the day and the season (`when` has
// hour, weekday, day and month), then the rest in an order `seed` picks. Never one named in `without`.
NSArray<SGAITheme *> *SGAIThemesToOffer(NSUInteger count, NSDateComponents *when, uint32_t seed, NSSet<NSString *> *without);
