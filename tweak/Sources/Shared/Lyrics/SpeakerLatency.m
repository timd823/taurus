// The speaker's own latency, added to the lyrics' delay so the lines meet the sound on every output:
// the iPhone, AirPods, the car. iOS reports a route's latency; a correction saved per speaker covers
// what it does not (a car stereo's own buffer, for one).
#import <AVFoundation/AVFoundation.h>
#import <QuartzCore/QuartzCore.h>
#import <stdatomic.h>
#import "Core/SGCore.h"
#import "Lyrics.h"
#import "Shared/Player/SpeedPitch.h"

NSNotificationName const SGLyricsSpeakerDidChangeNotification = @"SGLyricsSpeakerDidChangeNotification";

static _Atomic NSInteger sg_systemMs;       // what iOS reports for the route, in track time
static _Atomic NSInteger sg_correctionMs;   // the current speaker's saved correction
static NSString *sg_speakerID, *sg_speakerName;

static NSDictionary *savedCorrections(void) {
    NSDictionary *saved = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGKeyLyricsSpeakerDelays];
    return [saved isKindOfClass:NSDictionary.class] ? saved : @{};
}

static NSInteger clampMs(NSInteger ms) {
    return MAX(-2000, MIN(2000, ms));
}

static void remember(NSString *speakerID, NSString *name) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSDictionary *seen = [defaults dictionaryForKey:SGKeyLyricsSpeakersSeen];
    if ([seen isKindOfClass:NSDictionary.class] && [seen[speakerID] isEqual:name]) return;
    NSMutableDictionary *next = [seen isKindOfClass:NSDictionary.class] ? [seen mutableCopy] : [NSMutableDictionary dictionary];
    next[speakerID] = name;
    [defaults setObject:next forKey:SGKeyLyricsSpeakersSeen];
}

static void readRoute(void) {
    AVAudioSession *session = AVAudioSession.sharedInstance;
    AVAudioSessionPortDescription *port = session.currentRoute.outputs.firstObject;
    // The UID tells one car or one pair of AirPods from another; the type alone would lump them together.
    NSString *speakerID = port ? [NSString stringWithFormat:@"%@|%@", port.portType, port.UID ?: port.portName] : nil;
    NSString *name = port.portName.length ? port.portName : @"iPhone";
    double seconds = (session.outputLatency + session.IOBufferDuration + SGPlayerAudioLatency()) * SGPlayerSpeed();
    NSInteger system = isfinite(seconds) ? (NSInteger)lround(MAX(0, MIN(2, seconds)) * 1000) : 0;
    BOOL changed = ![speakerID isEqual:sg_speakerID] || system != atomic_load(&sg_systemMs);
    sg_speakerID = speakerID;
    sg_speakerName = name;
    atomic_store(&sg_systemMs, system);
    NSNumber *correction = speakerID ? savedCorrections()[speakerID] : nil;
    atomic_store(&sg_correctionMs, [correction isKindOfClass:NSNumber.class] ? clampMs(correction.integerValue) : 0);
    if (speakerID) remember(speakerID, name);
    if (changed) {
        SGLog(@"lyrics: speaker %@ (%@), system latency %ld ms, correction %ld ms", name, port.portType,
              (long)system, (long)atomic_load(&sg_correctionMs));
        [NSNotificationCenter.defaultCenter postNotificationName:SGLyricsSpeakerDidChangeNotification object:nil];
    }
}

// A Bluetooth route reports its latency a moment after it comes up, so it is read again after that.
static void readRouteSoon(void) {
    dispatch_async(dispatch_get_main_queue(), ^{ readRoute(); });
    for (NSNumber *after in @[@0.6, @2.5]) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(after.doubleValue * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ readRoute(); });
    }
}

static void startWatching(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        for (NSNotificationName name in @[AVAudioSessionRouteChangeNotification, AVAudioSessionMediaServicesWereResetNotification,
                                          UIApplicationDidBecomeActiveNotification]) {
            [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *note) { readRouteSoon(); }];
        }
        readRouteSoon();
    });
    // Read at once the first time on the main thread, outside the once: the read's notification can
    // bring a page back here, and a dispatch_once entered again from inside itself never returns.
    static atomic_bool read;
    if (NSThread.isMainThread && !atomic_exchange(&read, true)) readRoute();
}

NSInteger SGLyricsSpeakerDelayMs(void) {
    startWatching();
    // Speed and pitch add their unit's latency without the route changing, so it is read again now and then.
    static CFTimeInterval lastRead;
    CFTimeInterval now = CACurrentMediaTime();
    if (NSThread.isMainThread && now - lastRead > 5) {
        lastRead = now;
        readRoute();
    }
    NSInteger ms = atomic_load(&sg_correctionMs);
    if (SGEnabled(SGKeyLyricsMatchSpeaker)) ms += atomic_load(&sg_systemMs);
    return ms;
}

NSInteger SGLyricsSpeakerSystemMs(void) {
    startWatching();
    return atomic_load(&sg_systemMs);
}

NSString *SGLyricsCurrentSpeakerID(void) {
    startWatching();
    return sg_speakerID;
}

NSString *SGLyricsCurrentSpeakerName(void) {
    startWatching();
    return sg_speakerName ?: @"iPhone";
}

NSDictionary<NSString *, NSString *> *SGLyricsSpeakersSeen(void) {
    NSDictionary *seen = [NSUserDefaults.standardUserDefaults dictionaryForKey:SGKeyLyricsSpeakersSeen];
    return [seen isKindOfClass:NSDictionary.class] ? seen : @{};
}

NSInteger SGLyricsSpeakerCorrectionMs(NSString *speakerID) {
    NSNumber *saved = speakerID ? savedCorrections()[speakerID] : nil;
    return [saved isKindOfClass:NSNumber.class] ? clampMs(saved.integerValue) : 0;
}

void SGLyricsSetSpeakerCorrectionMs(NSString *speakerID, NSInteger ms) {
    if (!speakerID.length) return;
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSMutableDictionary *next = [savedCorrections() mutableCopy];
    ms = clampMs(ms);
    if (ms) next[speakerID] = @(ms);
    else [next removeObjectForKey:speakerID];
    if (next.count) [defaults setObject:next forKey:SGKeyLyricsSpeakerDelays];
    else [defaults removeObjectForKey:SGKeyLyricsSpeakerDelays];
    if ([speakerID isEqual:sg_speakerID]) atomic_store(&sg_correctionMs, ms);
}

void SGLyricsForgetSpeaker(NSString *speakerID) {
    SGLyricsSetSpeakerCorrectionMs(speakerID, 0);
    NSMutableDictionary *seen = [SGLyricsSpeakersSeen() mutableCopy];
    [seen removeObjectForKey:speakerID];
    [NSUserDefaults.standardUserDefaults setObject:seen forKey:SGKeyLyricsSpeakersSeen];
}
