// SilenceSkip.h says what this does and how.
#import <AudioToolbox/AudioToolbox.h>
#import <QuartzCore/QuartzCore.h>
#import <mach/mach_time.h>
#import <stdatomic.h>
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Audio/SGAudioPipeline.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "Shared/Player/PlayerState.h"
#import "SilenceSkip.h"

// Proved against 9.2.2's binary (SPTPlayerState: buffering, getter isBuffering): the player waiting for data.
@interface SPTPlayerState (SGSilenceSkip)
@property (nonatomic, readonly, getter=isBuffering) BOOL buffering;
@end

NSNotificationName const SGSilenceSkipDidChangeNotification = @"spotifyglass.silenceSkipDidChange";

// The timer's pace while a song plays, and a look's while it waits on the player.
static const NSTimeInterval kTick = 0.2, kPoll = 0.05;
// Listening ahead: the first step from where the silence was found, the longest it doubles to, and the gap
// between a silent seek and a sounding one small enough to stop halving.
static const double kFirstStep = 4, kLongestStep = 45, kFinestStep = 1;
// After a seek: at least this long before measuring, and at most this long waiting for the player to get
// there; then this much sound is measured, unless nothing plays for kMeasureTimeout.
static const double kSettle = 0.35, kSettleLongest = 2, kMeasure = 0.3, kMeasureTimeout = 3;
// The most seeks, and the longest a look may take, before it gives up.
static const NSUInteger kMostProbes = 40;
static const double kLongestLook = 45;
// Nothing is done with less than this left of the song: it ends by itself.
static const double kLeastLeft = 1.5;
// A silence that began this close to the song's start is the song's intro.
static const double kIntroSlack = 1.5;
// Once the music is found, the output stays muted this long, so what is still in the buffers goes unheard.
static const double kUnmuteAfter = 0.3;
// The mute comes in and goes out over this long, so neither clicks.
static const double kRamp = 0.02;
// After a look, nothing more until the sound comes back, or until the silence has gone on this long past the
// length set (another look, from further on).
static const double kRetryAfter = 5;
static const double kFloorDB = -120;

#pragma mark - shared with the render thread

static atomic_bool sg_on, sg_metering, sg_probing;
// The output's rate, and its layout packed into one word as MusicHaptics.x packs it: flags in the low 32 bits,
// then channels, then bytes per sample.
static atomic_uint_fast64_t sg_rateBits, sg_layout;
// Every frame of the music's output heard, and the frames since the last one over the threshold.
static atomic_uint_fast64_t sg_frames, sg_silentFrames;
// What a seek's measure has counted, and its loudest peak.
static atomic_uint_fast64_t sg_probeFrames;
// Floats as their bits: the threshold (a linear peak), the loudest peak since the meter last read it, and a
// measure's loudest.
static atomic_uint sg_thresholdBits, sg_peakBits, sg_probePeakBits;
// Muted until this mach time; 0 for not muted.
static atomic_uint_fast64_t sg_muteUntil;
static float sg_gain = 1;   // the render thread's own

static double sg_secondsPerTick;
static BOOL sg_available;
// The switches, read on the main thread.
static BOOL sg_settingOn;
static SGSilenceSkipMode sg_mode;
static double sg_seconds = 3;

static void storeDouble(atomic_uint_fast64_t *slot, double value) {
    uint64_t bits;
    memcpy(&bits, &value, sizeof bits);
    atomic_store(slot, bits);
}

static double loadDouble(atomic_uint_fast64_t *slot) {
    uint64_t bits = atomic_load(slot);
    double value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

static inline unsigned floatBits(float value) {
    unsigned bits;
    memcpy(&bits, &value, sizeof bits);
    return bits;
}

static inline float bitsFloat(unsigned bits) {
    float value;
    memcpy(&value, &bits, sizeof value);
    return value;
}

// Keeps the larger of what the slot holds and `value`: the render thread raises it, the main thread takes it.
static inline void raiseTo(atomic_uint *slot, float value) {
    unsigned old = atomic_load_explicit(slot, memory_order_relaxed);
    while (value > bitsFloat(old) &&
           !atomic_compare_exchange_weak_explicit(slot, &old, floatBits(value), memory_order_relaxed, memory_order_relaxed)) {
    }
}

static inline float sampleAt(const void *data, UInt32 index, UInt32 bytes, BOOL isFloat, UInt32 fraction) {
    if (bytes == 4) {
        if (isFloat) return ((const float *)data)[index];
        int32_t value = ((const int32_t *)data)[index];
        return fraction ? (float)((double)value / (double)(1u << fraction)) : (float)(value / 2147483648.0);
    }
    return ((const int16_t *)data)[index] / 32768.0f;
}

static inline void scaleAt(void *data, UInt32 index, UInt32 bytes, BOOL isFloat, float gain) {
    if (bytes == 4) {
        if (isFloat) ((float *)data)[index] *= gain;
        else ((int32_t *)data)[index] = (int32_t)((double)((int32_t *)data)[index] * gain);
        return;
    }
    ((int16_t *)data)[index] = (int16_t)(((int16_t *)data)[index] * gain);
}

#pragma mark - the render thread

// Spotify's output after the audio effects, in the RemoteIO unit's output format (read in readFormat, as Music
// Haptics reads it); buffers not laid out as it says are left alone. The peak is taken before the mute, so a
// look measures what plays while nothing is heard.
static OSStatus rendered(void *refCon, AudioUnitRenderActionFlags *flags, const AudioTimeStamp *timestamp, UInt32 bus,
                         UInt32 frames, AudioBufferList *data) {
    if (!(*flags & kAudioUnitRenderAction_PostRender) || bus != 0 || !data || !data->mNumberBuffers || !frames) return noErr;
    uint64_t muteUntil = atomic_load_explicit(&sg_muteUntil, memory_order_relaxed);
    BOOL listening = atomic_load_explicit(&sg_on, memory_order_relaxed) || atomic_load_explicit(&sg_metering, memory_order_relaxed);
    if (!listening && !muteUntil && sg_gain >= 1) return noErr;

    uint64_t layout = atomic_load_explicit(&sg_layout, memory_order_relaxed);
    UInt32 formatFlags = (UInt32)layout, channels = (UInt32)(layout >> 32) & 0xffff, bytes = (UInt32)(layout >> 48);
    BOOL isFloat = (formatFlags & kAudioFormatFlagIsFloat) != 0;
    BOOL split = (formatFlags & kAudioFormatFlagIsNonInterleaved) != 0;
    UInt32 fraction = (formatFlags & kLinearPCMFormatFlagsSampleFractionMask) >> kLinearPCMFormatFlagsSampleFractionShift;
    double rate = loadDouble(&sg_rateBits);
    if ((bytes != 2 && bytes != 4) || channels < 1 || rate <= 0) return noErr;
    BOOL fits = split ? data->mNumberBuffers == channels : data->mNumberBuffers == 1 && data->mBuffers[0].mNumberChannels == channels;
    for (UInt32 b = 0; fits && b < data->mNumberBuffers; b++) {
        fits = data->mBuffers[b].mData && data->mBuffers[b].mDataByteSize == frames * bytes * (split ? 1 : channels);
    }
    if (!fits) return noErr;
    UInt32 perFrame = split ? 1 : channels;

    if (listening) {
        // A buffer Spotify marks silent had nothing to play: silence to the ear, but no seek's sound.
        BOOL marked = (*flags & kAudioUnitRenderAction_OutputIsSilence) != 0;
        float peak = 0;
        if (!marked) {
            for (UInt32 b = 0; b < data->mNumberBuffers; b++) {
                const void *samples = data->mBuffers[b].mData;
                for (UInt32 i = 0, count = frames * perFrame; i < count; i++) {
                    float value = fabsf(sampleAt(samples, i, bytes, isFloat, fraction));
                    if (value > peak) peak = value;
                }
            }
        }
        atomic_fetch_add_explicit(&sg_frames, frames, memory_order_relaxed);
        if (peak > bitsFloat(atomic_load_explicit(&sg_thresholdBits, memory_order_relaxed))) {
            atomic_store_explicit(&sg_silentFrames, 0, memory_order_relaxed);
        } else {
            atomic_fetch_add_explicit(&sg_silentFrames, frames, memory_order_relaxed);
        }
        raiseTo(&sg_peakBits, peak);
        if (!marked && atomic_load_explicit(&sg_probing, memory_order_relaxed)) {
            atomic_fetch_add_explicit(&sg_probeFrames, frames, memory_order_relaxed);
            raiseTo(&sg_probePeakBits, peak);
        }
    }

    uint64_t now = timestamp && (timestamp->mFlags & kAudioTimeStampHostTimeValid) ? timestamp->mHostTime : mach_absolute_time();
    float target = muteUntil && now < muteUntil ? 0 : 1;
    float gain = sg_gain;
    if (gain == target) {
        if (target == 0) {
            for (UInt32 b = 0; b < data->mNumberBuffers; b++) memset(data->mBuffers[b].mData, 0, data->mBuffers[b].mDataByteSize);
        }
        return noErr;
    }
    float step = (float)(1 / MAX(1.0, kRamp * rate));
    for (UInt32 f = 0; f < frames; f++) {
        gain = gain < target ? fminf(target, gain + step) : fmaxf(target, gain - step);
        for (UInt32 b = 0; b < data->mNumberBuffers; b++) {
            void *samples = data->mBuffers[b].mData;
            for (UInt32 c = 0; c < perFrame; c++) scaleAt(samples, f * perFrame + c, bytes, isFloat, gain);
        }
    }
    sg_gain = gain;
    return noErr;
}

// The format the notify's buffers are in: the RemoteIO unit's output side, the hardware's. A format this
// cannot read leaves the buffers alone.
static void readFormat(AudioUnit unit) {
    AudioStreamBasicDescription format = {0};
    UInt32 size = sizeof format;
    OSStatus status = AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 0, &format, &size);
    UInt32 bytes = format.mBitsPerChannel / 8;
    BOOL takes = status == noErr && format.mFormatID == kAudioFormatLinearPCM && format.mSampleRate > 0 && format.mChannelsPerFrame >= 1
                 && (bytes == 2 || bytes == 4) && ((format.mFormatFlags & kAudioFormatFlagIsFloat) || (format.mFormatFlags & kAudioFormatFlagIsSignedInteger));
    if (!takes) {
        atomic_store(&sg_layout, 0);
        return;
    }
    storeDouble(&sg_rateBits, format.mSampleRate);
    atomic_store(&sg_layout, (uint64_t)format.mFormatFlags | (uint64_t)(format.mChannelsPerFrame & 0xffff) << 32 | (uint64_t)bytes << 48);
}

#pragma mark - the main thread

static void muteFor(double seconds) {
    atomic_store(&sg_muteUntil, mach_absolute_time() + (uint64_t)(seconds / sg_secondsPerTick));
}

static void unmuteNow(void) {
    atomic_store(&sg_muteUntil, 0);
}

static id<SPTPlayer> thePlayer(void) {
    return SGKaraokePlayer();
}

// A paused state's position would run on from when it was made; positionAsOfTimestamp holds still.
static double positionOf(SPTPlayerState *state) {
    if (![state respondsToSelector:@selector(position)]) return 0;
    double position = state.isPaused && [state respondsToSelector:@selector(positionAsOfTimestamp)] ? state.positionAsOfTimestamp : state.position;
    return isfinite(position) ? MAX(0, position) : 0;
}

static double durationOf(SPTPlayerState *state) {
    double duration = [state respondsToSelector:@selector(duration)] ? state.duration : 0;
    return isfinite(duration) ? MAX(0, duration) : 0;
}

static BOOL waitingForData(SPTPlayerState *state) {
    if ([state respondsToSelector:@selector(isLoading)] && state.isLoading) return YES;
    return [state respondsToSelector:@selector(isBuffering)] && state.isBuffering;
}

// Songs only: an episode, an audiobook's chapter or an ad keeps its silences.
static BOOL isSong(NSString *uri) {
    return [uri hasPrefix:@"spotify:track:"] || (uri.length && SGLocalFileIs(uri));
}

static NSString *lengthText(double seconds) {
    NSInteger whole = (NSInteger)llround(MAX(0, seconds));
    if (whole < 60) return [NSString stringWithFormat:@"%ld s", (long)whole];
    return [NSString stringWithFormat:@"%ld:%02ld", (long)(whole / 60), (long)(whole % 60)];
}

static void post(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGSilenceSkipDidChangeNotification object:nil];
}

@interface SGSilenceSkipper : NSObject <SGPlayerStateObserver>
- (NSString *)status;
- (void)settingsChanged;
@end

@implementation SGSilenceSkipper {
    NSTimer *_timer;
    NSString *_track;
    uint64_t _countFrom;   // the frame a silence counts from: the song's start, or the player's last stop or wait
    BOOL _waiting;         // after acting, nothing more until sound is heard after _waitFrom
    uint64_t _waitFrom;
    // A look ahead, while _looking; _look tells a late step of an older one to stop.
    BOOL _looking;
    NSUInteger _look, _probes;
    double _from, _lo, _hi, _step, _duration, _target;
    CFTimeInterval _lookStarted, _actedAt;
    double _actedSeconds;
}

- (void)playerStateDidChange:(SPTPlayerState *)state {
    [self follow:state];
}

// The timer runs while a song plays with the switch on; a look runs on its own and ends with the song or a pause.
- (void)follow:(SPTPlayerState *)state {
    NSString *uri = SGURIString(state.track.URI);
    if (![uri isEqualToString:_track] && (uri || _track)) {
        _track = uri;
        _countFrom = atomic_load(&sg_frames);
        _waiting = NO;
        if (_looking) [self stopLooking:@"the song changed"];
    }
    if (_looking && (state.isPaused || !sg_settingOn)) [self stopLooking:state.isPaused ? @"paused" : @"switched off"];
    BOOL run = sg_settingOn && sg_available && state && !state.isPaused && isSong(uri);
    if (run && !_timer) {
        __weak SGSilenceSkipper *weakSelf = self;
        _timer = [NSTimer timerWithTimeInterval:kTick repeats:YES block:^(NSTimer *timer) { [weakSelf tick]; }];
        _timer.tolerance = 0.05;
        [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes];
    } else if (!run && _timer) {
        [_timer invalidate];
        _timer = nil;
    }
}

- (void)settingsChanged {
    if (!sg_settingOn && _looking) [self stopLooking:@"switched off"];
    [self follow:SGPlayerState()];
}

- (void)tick {
    if (_looking) return;
    SPTPlayerState *state = SGPlayerState();
    NSString *uri = SGURIString(state.track.URI);
    if (![uri isEqualToString:_track]) {
        [self follow:state];
        return;
    }
    uint64_t frames = atomic_load(&sg_frames), silent = atomic_load(&sg_silentFrames);
    if (!state || state.isPaused || waitingForData(state) || !isSong(uri)) {
        // What was not heard as the song playing does not count.
        _countFrom = frames;
        return;
    }
    double rate = loadDouble(&sg_rateBits);
    if (rate <= 0) return;
    if (_waiting) {
        BOOL heard = silent < frames - _waitFrom;
        BOOL stuck = (frames - _waitFrom) / rate > sg_seconds + kRetryAfter;
        if (!heard && !stuck) return;
        _waiting = NO;
    }
    double seconds = MIN(silent, frames - _countFrom) / rate;
    if (seconds < sg_seconds) return;
    double position = positionOf(state), duration = durationOf(state);
    if (duration <= 0 || duration - position <= kLeastLeft) return;
    // A silence that started with the song is looked through either way: skipping it would lose the song.
    BOOL intro = position <= seconds + kIntroSlack;
    if (sg_mode == SGSilenceSkipModeNextSong && !intro) {
        [self skipFrom:position duration:duration silence:seconds];
        return;
    }
    [self lookFrom:position duration:duration silence:seconds];
}

- (void)waitForSound {
    _waiting = YES;
    _waitFrom = atomic_load(&sg_frames);
}

- (void)acted:(double)seconds {
    _actedAt = CACurrentMediaTime();
    _actedSeconds = MAX(0, seconds);
    SGSetInt(SGKeySilenceSkipCount, SGInt(SGKeySilenceSkipCount, 0) + 1);
    SGSetInt(SGKeySilenceSkipSaved, SGInt(SGKeySilenceSkipSaved, 0) + (NSInteger)llround(_actedSeconds));
    post();
}

- (void)skipFrom:(double)position duration:(double)duration silence:(double)seconds {
    id<SPTPlayer> player = thePlayer();
    [self waitForSound];
    if (![player respondsToSelector:@selector(skipToNextTrackWithOptions:)]) {
        SGLog(@"skip silence: the player cannot skip to the next song");
        return;
    }
    SGLog(@"skip silence: %.1f s of silence at %.1f of %.1f s in %@, on to the next song", seconds, position, duration, _track);
    [player skipToNextTrackWithOptions:nil];
    [self acted:duration - position];
}

#pragma mark listening ahead

- (void)lookFrom:(double)position duration:(double)duration silence:(double)seconds {
    id<SPTPlayer> player = thePlayer();
    if (![player respondsToSelector:@selector(seekTo:)]) {
        SGLog(@"skip silence: the player cannot seek");
        [self waitForSound];
        return;
    }
    _looking = YES;
    NSUInteger look = ++_look;
    _from = _lo = position;
    _hi = -1;
    _step = kFirstStep;
    _duration = duration;
    _probes = 0;
    _lookStarted = CACurrentMediaTime();
    SGLog(@"skip silence: %.1f s of silence at %.1f of %.1f s in %@, listening ahead", seconds, position, duration, _track);
    post();
    [self probe:look];
}

// The next seek: doubling out from the last silent one until one lands in sound, then halving between the two.
- (void)probe:(NSUInteger)look {
    if (look != _look || !_looking) return;
    double target;
    if (_hi < 0) {
        target = MIN(_lo + _step, _duration - kLeastLeft);
        _step = MIN(_step * 2, kLongestStep);
    } else {
        target = (_lo + _hi) / 2;
    }
    _target = target;
    _probes++;
    atomic_store(&sg_probing, false);
    muteFor(kSettleLongest + kMeasureTimeout + 1);
    [thePlayer() seekTo:target];
    [self settle:look since:CACurrentMediaTime()];
}

// Measured once the player says it is there and has had a moment, or after kSettleLongest whatever it says.
- (void)settle:(NSUInteger)look since:(CFTimeInterval)seeked {
    if (look != _look || !_looking) return;
    SPTPlayerState *state = SGPlayerState();
    CFTimeInterval elapsed = CACurrentMediaTime() - seeked;
    BOOL there = state && !waitingForData(state) && fabs(positionOf(state) - _target) < 1.5;
    if ((elapsed >= kSettle && there) || elapsed >= kSettleLongest) {
        atomic_store(&sg_probeFrames, 0);
        atomic_store(&sg_probePeakBits, 0);
        atomic_store(&sg_probing, true);
        [self measure:look since:CACurrentMediaTime()];
        return;
    }
    __weak SGSilenceSkipper *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPoll * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf settle:look since:seeked];
    });
}

- (void)measure:(NSUInteger)look since:(CFTimeInterval)started {
    if (look != _look || !_looking) return;
    double rate = loadDouble(&sg_rateBits);
    if (rate > 0 && atomic_load(&sg_probeFrames) >= (uint64_t)(kMeasure * rate)) {
        atomic_store(&sg_probing, false);
        float peak = bitsFloat(atomic_load(&sg_probePeakBits));
        [self heard:peak > bitsFloat(atomic_load(&sg_thresholdBits)) peak:peak look:look];
        return;
    }
    if (CACurrentMediaTime() - started > kMeasureTimeout) {
        [self giveUp:@"nothing played after a seek"];
        return;
    }
    __weak SGSilenceSkipper *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kPoll * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf measure:look since:started];
    });
}

- (void)heard:(BOOL)sound peak:(float)peak look:(NSUInteger)look {
    SGLog(@"skip silence: %@ at %.1f s (%.0f dB)", sound ? @"sound" : @"silence", _target, 20 * log10f(MAX(peak, 1e-6f)));
    if (sound) _hi = _target;
    else _lo = _target;
    BOOL timeUp = _probes >= kMostProbes || CACurrentMediaTime() - _lookStarted > kLongestLook;
    if (_hi < 0) {
        if (_lo >= _duration - kLeastLeft - 0.01) {
            [self silentToTheEnd];
            return;
        }
        if (timeUp) {
            [self giveUp:@"no sound found in time"];
            return;
        }
    } else if (_hi - _lo <= kFinestStep || timeUp) {
        [self landAt:_lo];
        return;
    }
    [self probe:look];
}

- (void)stopLooking:(NSString *)why {
    if (why) SGLog(@"skip silence: stopped listening ahead (%@)", why);
    _looking = NO;
    _look++;
    atomic_store(&sg_probing, false);
    unmuteNow();
    post();
}

// The music comes back between the last silent seek and the first sounding one: it plays from the silent one.
- (void)landAt:(double)position {
    double from = _from, found = _hi;
    _looking = NO;
    _look++;
    atomic_store(&sg_probing, false);
    [thePlayer() seekTo:position];
    muteFor(kUnmuteAfter);
    SGLog(@"skip silence: the sound comes back by %.1f s, playing from %.1f s after %lu seeks", found, position, (unsigned long)_probes);
    [self acted:position - from];
    [self waitForSound];
}

- (void)silentToTheEnd {
    double from = _from, duration = _duration;
    [self stopLooking:nil];
    SGLog(@"skip silence: silent from %.1f s to the end of %@, on to the next song", from, _track);
    id<SPTPlayer> player = thePlayer();
    if ([player respondsToSelector:@selector(skipToNextTrackWithOptions:)]) {
        [player skipToNextTrackWithOptions:nil];
        [self acted:duration - from];
    }
    [self waitForSound];
}

- (void)giveUp:(NSString *)why {
    [self stopLooking:why];
    [self waitForSound];
}

- (NSString *)status {
    if (_looking) return @"Finding the music…";
    if (_actedAt > 0 && CACurrentMediaTime() - _actedAt < 4) return [NSString stringWithFormat:@"Skipped %@ of silence", lengthText(_actedSeconds)];
    SPTPlayerState *state = SGPlayerState();
    if (!state || state.isPaused || !isSong(SGURIString(state.track.URI))) return @"Waiting for a song";
    double rate = loadDouble(&sg_rateBits);
    uint64_t frames = atomic_load(&sg_frames), silent = atomic_load(&sg_silentFrames);
    double seconds = rate > 0 && frames >= _countFrom ? MIN(silent, frames - _countFrom) / rate : 0;
    if (seconds >= 0.5) return [NSString stringWithFormat:@"Silence · %.1f s", seconds];
    return @"Listening";
}

@end

static SGSilenceSkipper *sg_skipper;

#pragma mark - the switches

double SGSilenceSkipThresholdDB(SGSilenceSkipLevel level) {
    switch (level) {
        case SGSilenceSkipLevelStrict: return -66;
        case SGSilenceSkipLevelRelaxed: return -42;
        default: return -54;
    }
}

SGSilenceSkipLevel SGSilenceSkipCurrentLevel(void) {
    NSInteger level = SGInt(SGKeySilenceSkipLevel, SGSilenceSkipLevelNormal);
    return level >= SGSilenceSkipLevelStrict && level <= SGSilenceSkipLevelRelaxed ? (SGSilenceSkipLevel)level : SGSilenceSkipLevelNormal;
}

static void readSettings(void) {
    sg_settingOn = SGFlag(SGKeySilenceSkip, NO);
    sg_mode = SGInt(SGKeySilenceSkipMode, SGSilenceSkipModeFindMusic) == SGSilenceSkipModeNextSong ? SGSilenceSkipModeNextSong : SGSilenceSkipModeFindMusic;
    sg_seconds = MIN(10, MAX(1, SGInt(SGKeySilenceSkipSeconds, 3)));
    atomic_store(&sg_thresholdBits, floatBits(powf(10, (float)SGSilenceSkipThresholdDB(SGSilenceSkipCurrentLevel()) / 20)));
    atomic_store(&sg_on, sg_settingOn && sg_available);
}

void SGSilenceSkipSettingsChanged(void) {
    readSettings();
    [sg_skipper settingsChanged];
    post();
}

void SGSilenceSkipSetMetering(BOOL on) {
    atomic_store(&sg_metering, on && sg_available);
}

double SGSilenceSkipTakePeakDB(void) {
    float peak = bitsFloat(atomic_exchange(&sg_peakBits, 0));
    return peak > 1e-6f ? 20 * log10(peak) : kFloorDB;
}

NSString *SGSilenceSkipStatus(void) {
    if (!sg_available) return @"Unavailable";
    if (!sg_settingOn) return @"Off";
    return sg_skipper ? [sg_skipper status] : @"Off";
}

BOOL SGSilenceSkipAvailable(void) {
    return sg_available;
}

NSString *SGSilenceSkipSummary(void) {
    return SGFlag(SGKeySilenceSkip, NO) ? @"On" : @"Off";
}

%ctor {
    mach_timebase_info_data_t timebase;
    mach_timebase_info(&timebase);
    sg_secondsPerTick = (double)timebase.numer / timebase.denom / 1e9;
    static const SGAudioProcessor processor = {readFormat, rendered};
    sg_available = SGAudioPipelineRegister(SGAudioStageSilence, &processor);
    readSettings();
    if (!sg_available) {
        SGLog(@"skip silence: Spotify's output cannot be reached, Skip Silence is inactive");
        return;
    }
    sg_skipper = [SGSilenceSkipper new];
    SGAddPlayerStateObserver(sg_skipper);
}
