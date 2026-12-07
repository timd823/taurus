// Skip Silence (Mod Settings > Skip Silence), under either look: a long silence in a song, at its end or before a
// hidden track, is passed over, to where the sound starts again or to the next song.
//
//     SilenceSkip.x          listening to Spotify's output and acting on what it hears
//     SilenceSkipSettings.m  its page: a level meter over the switches, as Apple's sound pages have one
//
// What is heard is Spotify's own output, the buffer bound for the speaker (Shared/Audio/SGAudioPipeline.h, the
// stage after the audio effects and before Music Haptics). On the render thread each buffer's peak is held
// against the threshold and the frames since the last one over it are counted. A timer on the main thread,
// running while a song plays, reads the count and, past the length set, acts:
//
// - Find the Music listens ahead without being heard. With the output muted, it seeks 4, 8, 16 and 32 seconds on,
//   then 45 at a time, and measures a moment of sound after each seek. Once a seek lands in sound, it halves the
//   gap between the last silent seek and that one down to a second, and plays from there.
// - Play the Next Song skips straight away.
//
// Either one skips to the next song when the silence lasts to the end. A silence at a song's start is always
// looked through, since skipping it would lose the song. Songs only: an episode, an audiobook or an ad plays as
// it is. While the player loads or buffers, nothing counts. Buffers Spotify marks as silent (nothing to play)
// count as silence but are never measured as a seek's sound.
//
// Threading: the render processor touches atomics only; everything else runs on the main thread.
#import <UIKit/UIKit.h>

#define SGKeySilenceSkip @"spotifyglass.silenceSkip"
#define SGKeySilenceSkipMode @"spotifyglass.silenceSkip.mode"          // SGSilenceSkipMode
#define SGKeySilenceSkipSeconds @"spotifyglass.silenceSkip.seconds"    // 1 to 10, 3 until set
#define SGKeySilenceSkipLevel @"spotifyglass.silenceSkip.level"        // SGSilenceSkipLevel
#define SGKeySilenceSkipCount @"spotifyglass.silenceSkip.count"
#define SGKeySilenceSkipSaved @"spotifyglass.silenceSkip.savedSeconds"

typedef NS_ENUM(NSInteger, SGSilenceSkipMode) {
    SGSilenceSkipModeFindMusic,
    SGSilenceSkipModeNextSong,
};

typedef NS_ENUM(NSInteger, SGSilenceSkipLevel) {
    SGSilenceSkipLevelStrict,
    SGSilenceSkipLevelNormal,
    SGSilenceSkipLevelRelaxed,
};

// Posted on the main queue when a silence was skipped, or a switch or the statistics changed.
extern NSNotificationName const SGSilenceSkipDidChangeNotification;

UIViewController *SGSilenceSkipSettingsPage(void);
// The Mod Settings row's value: Off, or what it does.
NSString *SGSilenceSkipSummary(void);

// Re-reads the switches; the page calls it after storing one. Changes apply at once.
void SGSilenceSkipSettingsChanged(void);
// The threshold a level sets, in dBFS, and the level set now.
double SGSilenceSkipThresholdDB(SGSilenceSkipLevel level);
SGSilenceSkipLevel SGSilenceSkipCurrentLevel(void);
// While the page shows, the output is read even with the switch off, so the meter moves.
void SGSilenceSkipSetMetering(BOOL on);
// The loudest peak since the last call, in dBFS (-120 for none), and what is happening now, for the meter.
double SGSilenceSkipTakePeakDB(void);
NSString *SGSilenceSkipStatus(void);
// NO when Spotify's output cannot be reached, so nothing can be heard.
BOOL SGSilenceSkipAvailable(void);
