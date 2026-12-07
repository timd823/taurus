// The CarPlay page (App/ModSettings.x links it from the root, under either look).
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "CarPlay.h"
#import "Shared/Lyrics/Lyrics.h"

NSString *SGCarPlaySummary(void) {
    NSUInteger hidden = 0;
    for (NSString *title in SGCarPlayTabsSeen()) if (SGHidden([SGKeyCarPlayHideTabPrefix stringByAppendingString:title])) hidden++;
    if (hidden) return [NSString stringWithFormat:@"%lu tab%@ hidden", (unsigned long)hidden, hidden == 1 ? @"" : @"s"];
    return SGEnabled(SGKeyCarPlayLyrics) ? @"Lyrics" : @"";
}

UIViewController *SGCarPlaySettingsPage(void) {
    SGModRow *lyrics = SGWithSymbol(SGSwitchRow(@"Lyrics in the car",
        @"A Lyrics button on Now Playing opens the song's lines, the sung one marked; tap a line to play from it",
        SGKeyCarPlayLyrics), @"quote.bubble");
    SGModRow *line = SGLockScreenLyricsRow();
    line.subtitle = @"The line being sung in place of the artist, on the lock screen and on CarPlay's Now Playing";

    SGModRow *appleMusic = SGWithSymbol(SGSwitchRow(@"Apple Music style",
        @"Now Playing with Shuffle, Lyrics and Up Next, the queue to come, laid out the way Apple Music's are",
        SGKeyCarPlayAppleMusic), @"music.note");

    NSMutableArray<SGModRow *> *tabs = [NSMutableArray array];
    for (NSString *title in SGCarPlayTabsSeen()) {
        [tabs addObject:SGHideRow([NSString stringWithFormat:@"Hide %@", title], nil,
                                  [SGKeyCarPlayHideTabPrefix stringByAppendingString:title])];
    }
    if (!tabs.count) [tabs addObject:SGStatRow(@"No tabs seen yet", ^NSString *{ return @""; })];

    NSArray<SGModSection *> *sections = @[
        SGNotedSection(@"Lyrics", @[lyrics, line], nil),
        SGNotedSection(@"Now Playing", @[appleMusic],
            @"CarPlay draws its screens itself, so the look is the car's; Taurus sets what is on them."),
        SGNotedSection(@"Tabs", tabs,
            @"Spotify's tabs in the car, listed once Spotify has shown them there. At least one always stays. "
            @"Applies the next time the iPhone connects to CarPlay."),
    ];
    return [[SGModPage alloc] initWithTitle:@"CarPlay"
                                      intro:nil
                                   sections:sections
                                     footer:@"Spotify shows in CarPlay only when the certificate that signed this IPA allows CarPlay "
                                            @"(the CarPlay audio entitlement). If Spotify does not appear in your car, the certificate lacks it."];
}
