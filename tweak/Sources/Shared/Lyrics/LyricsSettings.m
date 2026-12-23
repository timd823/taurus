// The Lyrics page's parts; App/Pages.m assembles the page.
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Lyrics.h"
#import "Shared/LocalFiles/LocalLyrics.h"
#import "Shared/LockScreenLyrics/LockScreenLyrics.h"
#import "Shared/AnimatedArtwork/AnimatedArtwork.h"
#import "Shared/LyricsSources/LyricsSources.h"
#import "Shared/OfflineLyrics/OfflineLyrics.h"
#import "Headers/SPTPlayer.h"

SGModSection *SGLyricsSourcesSection(BOOL namingSource) {
    SGModRow *sources = SGPageRow(@"Sources", ^UIViewController *{ return SGLyricsSourcesPage(); });
    sources.value = ^NSString *{
        // The first one asked and how many follow it, short enough to sit beside the title.
        NSArray<NSString *> *order = SGLyricsOrder();
        if (!order.count) return @"Off";
        NSString *first = SGLyricsProviderFor(order.firstObject).name;
        return order.count == 1 ? first : [NSString stringWithFormat:@"%@ +%lu", first, (unsigned long)order.count - 1];
    };
    SGModRow *imported = SGPageRow(@"Imported LRC files", ^UIViewController *{ return SGImportedLRCPage(); });
    imported.value = ^NSString *{
        NSUInteger count = SGImportedLRCFiles().count;
        return count ? @(count).stringValue : @"None";
    };
    SGModRow *offline = SGPageRow(@"Offline Lyrics", ^UIViewController *{ return SGOfflineLyricsPage(); });
    offline.value = ^NSString *{ return SGOfflineLyricsSummary(); };
    NSMutableArray<SGModRow *> *rows = [NSMutableArray arrayWithObjects:sources, imported, offline,
        SGSwitchRow(@"Lyrics for every track", @"Even where Spotify has none", SGKeyLyricsAllTracks), nil];
    [rows addObject:SGSpicyLyricsKeyRow()];
    if (namingSource) [rows addObject:SGOptionRow(@"Show source", nil, SGKeyLyricsCredit)];
    if (SGEeveeLyricsOn()) {
        [rows addObject:SGOptionRow(@"Use these sources anyway", @"Only if EeveeSpotify's lyrics are really off", SGKeyLyricsBesideEevee)];
        return SGNotedSection(@"Sources", rows, @"EeveeSpotify's lyrics are on, so it answers Spotify's lyrics and these sources stay "
                                                @"off: both answering froze Spotify after launch. Turn its lyrics off in its own "
                                                @"settings to use these.");
    }
    return SGSection(@"Sources", rows);
}

SGModRow *SGLockScreenLyricsRow(void) {
    SGModRow *row = SGSwitchRow(@"Lock screen lyrics", @"Current line in place of the artist", SGKeyLockScreenLyrics);
    row.changed = ^(BOOL on) { SGLockScreenArtistLyricsChanged(on); };
    return row;
}

SGModRow *SGLyricsTranslationLanguageRow(void) {
    SGModRow *row = SGChoiceRow(@"Translation language", nil, SGKeyLyricsTranslationLanguage, SGLyricsTranslationLanguageNames(), 0);
    row.choiceFooter = @"Used when the lyrics come with translations. Any shows the first.";
    return row;
}

// Only the redesign's lyrics view sweeps words.
SGModRow *SGLyricsWordTimingRow(void) {
    return SGOptionRow(@"Simulate word timing", nil, SGKeyLyricsSimulateWords);
}

// Only the redesign's lyrics view draws it, and every one there is redrawn as the switch flips.
SGModRow *SGLyricsRomanisedRow(void) {
    SGModRow *row = SGOptionRow(@"Romanized lyrics", @"Lines in other alphabets, again in Latin letters", SGKeyLyricsRomanised);
    row.changed = ^(BOOL on) {
        [NSNotificationCenter.defaultCenter postNotificationName:SGLyricsRomanisedDidChangeNotification object:nil];
    };
    return row;
}

// Read wherever lines are timed, so it applies as the thumb moves.
SGModRow *SGLyricsDelayRow(void) {
    return SGSliderRow(@"General delay", @"Applies to every song", 0, 1000, 25,
                       ^double { return SGInt(SGKeyLyricsDelay, 0); },
                       ^(double value) { SGSetInt(SGKeyLyricsDelay, lround(value)); },
                       ^NSString *(double value) { return [NSString stringWithFormat:@"%ld ms", lround(value)]; });
}

SGModRow *SGLyricsTrackDelayRow(void) {
    SGModRow *row = SGPageRow(@"Current song timing", ^UIViewController *{
        NSString *trackID = SGKaraokePlayingTrack();
        if (!trackID.length) return [[SGModPage alloc] initWithTitle:@"Song timing" intro:@"Play a song first, then open this page again."
                                                        sections:@[] footer:nil];
        SPTPlayerTrack *track = SGKaraokeTrackFor(trackID);
        NSString *title = track.trackTitle ?: @"This song";
        SGModRow *adjust = SGSliderRow(@"Correction", @"Positive shows lyrics later; negative shows them earlier",
            -2000, 2000, 50, ^double { return SGKaraokeTrackDelayMs(trackID); },
            ^(double value) { SGKaraokeSetTrackDelayMs(trackID, lround(value)); },
            ^NSString *(double value) { return [NSString stringWithFormat:@"%+ld ms", lround(value)]; });
        SGModRow *reset = SGActionRow(@"Reset this song", nil, ^{ SGKaraokeSetTrackDelayMs(trackID, 0); });
        return [[SGModPage alloc] initWithTitle:@"Song timing" intro:title sections:@[SGSection(nil, @[adjust, reset])]
                                        footer:@"Saved for this song. The general delay still applies."];
    });
    row.value = ^NSString *{
        NSString *trackID = SGKaraokePlayingTrack();
        return trackID.length ? [NSString stringWithFormat:@"%+ld ms", (long)SGKaraokeTrackDelayMs(trackID)] : @"Play a song";
    };
    row.waitsOn = SGKeyLyricsTrackDelayEnabled;
    return row;
}

SGModRow *SGLyricsMatchSpeakerRow(void) {
    return SGSwitchRow(@"Match the speaker",
        @"Adds the latency of what is playing, AirPods, the car or the iPhone, so the lyrics meet the sound on each",
        SGKeyLyricsMatchSpeaker);
}

static NSString *signedMs(double value) {
    return [NSString stringWithFormat:@"%+ld ms", lround(value)];
}

static SGModRow *speakerCorrectionRow(NSString *title, NSString *speakerID) {
    return SGSliderRow(title, nil, -1000, 1000, 25,
        ^double { return SGLyricsSpeakerCorrectionMs(speakerID); },
        ^(double value) { SGLyricsSetSpeakerCorrectionMs(speakerID, lround(value)); },
        ^NSString *(double value) { return signedMs(value); });
}

SGModRow *SGLyricsSpeakersRow(void) {
    SGModRow *row = SGPageRow(@"Speakers", ^UIViewController *{
        NSString *current = SGLyricsCurrentSpeakerID();
        SGModRow *name = SGStatRow(@"Playing on", ^NSString *{ return SGLyricsCurrentSpeakerName(); });
        name.refreshOn = SGLyricsSpeakerDidChangeNotification;
        SGModRow *system = SGStatRow(@"Latency iOS reports", ^NSString *{
            return SGEnabled(SGKeyLyricsMatchSpeaker) ? [NSString stringWithFormat:@"%ld ms", (long)SGLyricsSpeakerSystemMs()] : @"Not added";
        });
        system.refreshOn = SGLyricsSpeakerDidChangeNotification;
        NSMutableArray<SGModRow *> *now = [NSMutableArray arrayWithObjects:name, system, nil];
        if (current) [now addObject:speakerCorrectionRow(@"Correction for this speaker", current)];
        NSMutableArray<SGModSection *> *sections = [NSMutableArray arrayWithObject:SGNotedSection(@"Now", now,
            @"If the lyrics still run early or late here, move the correction once: it is kept for this speaker "
            @"and used again each time Spotify plays on it. Positive shows lyrics later.")];

        NSDictionary<NSString *, NSString *> *seen = SGLyricsSpeakersSeen();
        NSArray<NSString *> *others = [[seen.allKeys filteredArrayUsingPredicate:
            [NSPredicate predicateWithFormat:@"SELF != %@", current ?: @""]] sortedArrayUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
                return [seen[a] localizedCaseInsensitiveCompare:seen[b]];
            }];
        if (others.count) {
            NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
            for (NSString *speakerID in others) [rows addObject:speakerCorrectionRow(seen[speakerID], speakerID)];
            [rows addObject:SGActionRow(@"Forget other speakers", @"Their corrections too", ^{
                for (NSString *speakerID in others) SGLyricsForgetSpeaker(speakerID);
            })];
            [sections addObject:SGSection(@"Other speakers", rows)];
        }
        return [[SGModPage alloc] initWithTitle:@"Speakers" intro:nil sections:sections
            footer:@"Applies to the lyrics page, the lock screen, the Live Activity and CarPlay. The general delay and the song's correction still add to it."];
    });
    row.value = ^NSString *{
        return [NSString stringWithFormat:@"%@ %+ld ms", SGLyricsCurrentSpeakerName(), (long)SGLyricsSpeakerDelayMs()];
    };
    return row;
}
