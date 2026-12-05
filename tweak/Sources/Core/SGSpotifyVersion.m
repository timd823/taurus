// Spotify's own version, kept for Spotify while the IPA shows Taurus's.
//
// The build writes Taurus's version (version.txt) as the app's CFBundleShortVersionString, so a sideloader
// reading the Taurus source (altstore-source.json) sees each new build as an update, and keeps Spotify's own
// under TaurusSpotifyVersion (scripts/pipeline.sh). Spotify reads its version through NSBundle and, in its
// core, through CFBundleGetValueForInfoDictionaryKey (an import of its binary), and tells its servers, which
// would take a 1.x client for one long out of date. So before Spotify's own code runs (its binary's
// initializers run after those of the libraries it loads, this one among them), the version goes back where
// both read it: the main bundle's info dictionary, which CF builds mutable to add keys of its own to it.
// Should that dictionary refuse the change, the two calls are answered instead: the import rebound in
// Spotify's binary (SGRebind.h) and NSBundle's two getters, for the main bundle and that key alone.
//
// The mod's own readers of Spotify's version (AutoMix, Downloads, the backup and the About page) go through
// NSBundle, so they get Spotify's too. An IPA without the key (a build from before, or `make` with an IPA of
// its own) is left as it is.
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>
#import <objc/runtime.h>
#import "SGLog.h"
#import "SGRebind.h"

static NSString *const kSpotifyVersionKey = @"TaurusSpotifyVersion";
static NSString *const kVersionKey = @"CFBundleShortVersionString";
static NSString *sg_spotifyVersion;

static CFTypeRef (*sg_realGetValue)(CFBundleRef bundle, CFStringRef key);
static IMP sg_realObjectForKey, sg_realInfoDictionary;

static CFTypeRef SGGetValueForInfoDictionaryKey(CFBundleRef bundle, CFStringRef key) {
    if (key && bundle == CFBundleGetMainBundle() && CFEqual(key, (__bridge CFStringRef)kVersionKey)) {
        return (__bridge CFTypeRef)sg_spotifyVersion;
    }
    return sg_realGetValue(bundle, key);
}

static id SGObjectForInfoDictionaryKey(NSBundle *self, SEL _cmd, NSString *key) {
    if (self == NSBundle.mainBundle && [key isEqual:kVersionKey]) return sg_spotifyVersion;
    return ((id (*)(id, SEL, NSString *))sg_realObjectForKey)(self, _cmd, key);
}

static NSDictionary *SGInfoDictionary(NSBundle *self, SEL _cmd) {
    NSDictionary *info = ((NSDictionary * (*)(id, SEL))sg_realInfoDictionary)(self, _cmd);
    if (self != NSBundle.mainBundle || !info || [info[kVersionKey] isEqual:sg_spotifyVersion]) return info;
    // The same dictionary every time, as the real getter gives: the main bundle's is read once and kept.
    static NSDictionary *patched;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary *copy = [info mutableCopy];
        copy[kVersionKey] = sg_spotifyVersion;
        patched = [copy copy];
    });
    return patched;
}

static BOOL spotifySeesItsVersion(void) {
    id viaFoundation = [NSBundle.mainBundle objectForInfoDictionaryKey:kVersionKey];
    id viaInfo = NSBundle.mainBundle.infoDictionary[kVersionKey];
    CFTypeRef viaCF = CFBundleGetValueForInfoDictionaryKey(CFBundleGetMainBundle(), (__bridge CFStringRef)kVersionKey);
    return [viaFoundation isEqual:sg_spotifyVersion] && [viaInfo isEqual:sg_spotifyVersion]
        && viaCF && CFEqual(viaCF, (__bridge CFTypeRef)sg_spotifyVersion);
}

static void answerInstead(void) {
    BOOL rebound = SGRebindImport("CFBundleGetValueForInfoDictionaryKey", (void *)SGGetValueForInfoDictionaryKey,
                                  (void **)&sg_realGetValue) && sg_realGetValue;
    Method objectForKey = class_getInstanceMethod(NSBundle.class, @selector(objectForInfoDictionaryKey:));
    Method infoDictionary = class_getInstanceMethod(NSBundle.class, @selector(infoDictionary));
    if (objectForKey) sg_realObjectForKey = method_setImplementation(objectForKey, (IMP)SGObjectForInfoDictionaryKey);
    if (infoDictionary) sg_realInfoDictionary = method_setImplementation(infoDictionary, (IMP)SGInfoDictionary);
    SGLog(@"spotify version: answered as %@ (import %@, NSBundle %@)", sg_spotifyVersion,
          rebound ? @"rebound" : @"not rebound", objectForKey && infoDictionary ? @"swizzled" : @"not swizzled");
}

__attribute__((constructor)) static void SGRestoreSpotifyVersion(void) {
    @autoreleasepool {
        CFBundleRef main = CFBundleGetMainBundle();
        CFDictionaryRef cfInfo = main ? CFBundleGetInfoDictionary(main) : NULL;
        if (!cfInfo) return;
        NSDictionary *info = (__bridge NSDictionary *)cfInfo;
        NSString *spotify = info[kSpotifyVersionKey];
        if (![spotify isKindOfClass:NSString.class] || !spotify.length) return;
        sg_spotifyVersion = [spotify copy];
        NSString *shown = info[kVersionKey];
        if ([shown isEqual:spotify]) return;
        @try {
            if ([info respondsToSelector:@selector(setObject:forKey:)]) {
                [(NSMutableDictionary *)info setObject:sg_spotifyVersion forKey:kVersionKey];
            }
        } @catch (NSException *exception) {
            SGLog(@"spotify version: the info dictionary is not mutable (%@)", exception.reason);
        }
        if (spotifySeesItsVersion()) {
            SGLog(@"spotify version: %@ for Spotify, %@ in the IPA", sg_spotifyVersion, shown);
            return;
        }
        answerInstead();
    }
}
