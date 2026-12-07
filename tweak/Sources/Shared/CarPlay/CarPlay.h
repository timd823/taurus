// CarPlay (Mod Settings → CarPlay), under either look: Spotify 9.2.2 draws CarPlay with Apple's templates
// (its scene delegate is a CPTemplateApplicationSceneDelegate), so everything here works on Apple's public
// CarPlay classes rather than on Spotify's own.
#import <UIKit/UIKit.h>

// A Lyrics button on Now Playing that opens the song's lines, the sung one marked, following the song.
#define SGKeyCarPlayLyrics @"spotifyglass.carPlay.lyrics"
// Now Playing laid out the way Apple Music's is: Shuffle, Lyrics and Up Next (the queue to come).
#define SGKeyCarPlayAppleMusic @"spotifyglass.carPlay.appleMusic"
// The tab titles Spotify has given its CarPlay tab bar, kept so the page can offer a switch for each.
#define SGKeyCarPlayTabsSeen @"spotifyglass.carPlay.tabsSeen"
// Followed by a tab's title: that tab is left out of the bar.
#define SGKeyCarPlayHideTabPrefix @"spotifyglass.carPlay.hideTab."

// The tabs seen so far, in the bar's order.
NSArray<NSString *> *SGCarPlayTabsSeen(void);
// The CarPlay page, and what the root's row reads out beside its chevron.
UIViewController *SGCarPlaySettingsPage(void);
NSString *SGCarPlaySummary(void);
