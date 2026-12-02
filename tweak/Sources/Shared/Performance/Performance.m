#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Performance.h"

NSNotificationName const SGPerformanceDidChangeNotification = @"spotifyglass.performance.didChange";
NSNotificationName const SGPerformanceTrimCachesNotification = @"spotifyglass.performance.trimCaches";

@interface SGPerformanceMonitor : NSObject
@property (nonatomic) BOOL changePending;
@end

@implementation SGPerformanceMonitor

- (instancetype)init {
    if (!(self = [super init])) return nil;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(changed:) name:NSProcessInfoPowerStateDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(changed:) name:NSProcessInfoThermalStateDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(memory:) name:UIApplicationDidReceiveMemoryWarningNotification object:nil];
    return self;
}

- (void)changed:(NSNotification *)note {
    @synchronized (self) {
        if (_changePending) return;
        _changePending = YES;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        self.changePending = NO;
        [NSNotificationCenter.defaultCenter postNotificationName:SGPerformanceDidChangeNotification object:nil];
    });
}

- (void)memory:(NSNotification *)note {
    SGLog(@"performance: memory warning, trimming Taurus caches");
    SGPerformanceTrimCaches();
}

@end

static SGPerformanceMonitor *sg_monitor;

void SGPerformanceStart(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        void (^start)(void) = ^{ sg_monitor = [SGPerformanceMonitor new]; };
        if (NSThread.isMainThread) start();
        else dispatch_async(dispatch_get_main_queue(), start);
    });
}

SGPerformanceProfile SGPerformanceProfileValue(void) {
    NSInteger value = SGInt(SGKeyPerformanceProfile, SGPerformanceAutomatic);
    return MIN(SGPerformanceEfficient, MAX(SGPerformanceAutomatic, value));
}

void SGSetPerformanceProfile(SGPerformanceProfile profile) {
    SGSetInt(SGKeyPerformanceProfile, MIN(SGPerformanceEfficient, MAX(SGPerformanceAutomatic, profile)));
    [NSNotificationCenter.defaultCenter postNotificationName:SGPerformanceDidChangeNotification object:nil];
}

BOOL SGPerformanceConstrained(void) {
    NSProcessInfo *info = NSProcessInfo.processInfo;
    return info.lowPowerModeEnabled || info.thermalState >= NSProcessInfoThermalStateSerious;
}

float SGPerformanceMaximumFPS(float preferred) {
    SGPerformanceProfile profile = SGPerformanceProfileValue();
    NSProcessInfoThermalState thermal = NSProcessInfo.processInfo.thermalState;
    float cap = preferred;
    if (profile == SGPerformanceEfficient) cap = MIN(cap, 30);
    if (profile == SGPerformanceAutomatic && SGPerformanceConstrained()) cap = MIN(cap, 30);
    // Critical heat always wins over a preference: keeping playback stable matters more than decoration.
    if (thermal >= NSProcessInfoThermalStateCritical) cap = MIN(cap, 15);
    return MAX(4, cap);
}

float SGPerformanceDecorativeFPS(void) {
    switch (SGPerformanceProfileValue()) {
        case SGPerformanceSmooth: return SGPerformanceMaximumFPS(30);
        case SGPerformanceEfficient: return SGPerformanceMaximumFPS(8);
        default: return SGPerformanceMaximumFPS(SGPerformanceConstrained() ? 10 : 15);
    }
}

NSTimeInterval SGPerformanceLiveActivityInterval(BOOL lyrics, BOOL paused) {
    if (paused || !lyrics) return 1;
    switch (SGPerformanceProfileValue()) {
        case SGPerformanceSmooth: return SGPerformanceConstrained() ? 0.5 : 0.25;
        case SGPerformanceEfficient: return 0.5;
        default: return SGPerformanceConstrained() ? 0.5 : 1.0 / 3.0;
    }
}

NSString *SGPerformanceSummary(void) {
    NSProcessInfo *info = NSProcessInfo.processInfo;
    if (info.thermalState >= NSProcessInfoThermalStateCritical) return @"Cooling down";
    if (info.thermalState >= NSProcessInfoThermalStateSerious) return @"Device warm";
    SGPerformanceProfile profile = SGPerformanceProfileValue();
    if (profile == SGPerformanceSmooth) return @"Smooth";
    if (profile == SGPerformanceEfficient) return @"Efficient";
    if (info.lowPowerModeEnabled) return @"Automatic · Low Power";
    return @"Automatic";
}

void SGPerformanceTrimCaches(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGPerformanceTrimCachesNotification object:nil];
    [NSNotificationCenter.defaultCenter postNotificationName:SGPerformanceDidChangeNotification object:nil];
}

static NSArray<NSString *> *profileNames(void) {
    return @[@"Automatic", @"Smooth", @"Efficient"];
}

UIViewController *SGPerformanceSettingsPage(void) {
    SGModRow *profile = SGChoiceRow(@"Profile", @"Changes animation and background refresh rates immediately",
                                    SGKeyPerformanceProfile, profileNames(), SGPerformanceAutomatic);
    profile.choiceNotes = @[
        @"Full quality normally; Taurus reduces background work in Low Power Mode or when the iPhone gets warm.",
        @"Keeps the smoothest Taurus animations whenever the iPhone can safely do so.",
        @"Caps decorative work and updates less often to save battery and reduce heat.",
    ];
    profile.chosen = ^(NSInteger index) { SGSetPerformanceProfile(index); };

    SGModRow *status = SGStatRow(@"Current state", ^NSString *{ return SGPerformanceSummary(); });
    status.refreshOn = SGPerformanceDidChangeNotification;
    SGModRow *trim = SGActionRow(@"Clear Taurus image caches", @"Releases reusable artwork and background images", ^{
        SGPerformanceTrimCaches();
    });
    return [[SGModPage alloc] initWithTitle:@"Performance" intro:@"Taurus 1.0 adapts its visual work without changing Spotify's audio quality."
        sections:@[
            SGSection(nil, @[SGWithSymbol(profile, @"gauge.high"), SGWithSymbol(status, @"speedometer")]),
            SGNotedSection(@"Memory", @[SGWithSymbol(trim, @"trash.slash")],
                           @"iOS also asks Taurus to clear these caches automatically when memory is tight."),
        ] footer:nil];
}
