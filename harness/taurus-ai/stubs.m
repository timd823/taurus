// What the page needs from the rest of the tweak and from Spotify, made up.
#import <UIKit/UIKit.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsTranslation/LyricsTranslation.h"
#import "Shared/Player/PlayerState.h"
#import "Shared/Queues/Queues.h"
#import "Shared/Queues/SGQueuePlayer.h"
#import "Shared/TaurusAI/SGAIChat.h"
#import "Shared/TaurusAI/SGAIModel.h"
#import "Shared/TaurusAI/SGAIPlay.h"
#import "Shared/TaurusAI/SGAISettings.h"

static BOOL has(NSString *argument) {
    return [NSProcessInfo.processInfo.arguments containsObject:argument];
}

// playlistextender's answer, the one source this Spotify has.
static NSData *songsFor(NSURLRequest *request) {
    NSDictionary *asked = [NSJSONSerialization JSONObjectWithData:request.HTTPBody options:0 error:nil];
    NSArray<NSString *> *titles = @[@"Tekk My Breath Away", @"Kellerlicht", @"Bassdrum Romantik", @"Nachtschicht im Bunker", @"Schneller als der Schall und trotzdem viel zu spät", @"170", @"Komm wir gehen", @"Rohbau"];
    NSArray<NSString *> *artists = @[@"DJ Beispiel", @"Tekk Nine", @"Muster & Partner", @"Die Vorstadt, Lena Probe, MC Platzhalter"];
    NSMutableArray *songs = [NSMutableArray array];
    for (NSUInteger i = 0; i < 40; i++) {
        [songs addObject:@{@"id": [NSString stringWithFormat:@"%022lu", (unsigned long)(i + 1 + [asked[@"title"] hash] % 1000 * 100)],
                           @"name": i < titles.count ? titles[i] : [NSString stringWithFormat:@"%@ %lu", asked[@"title"], (unsigned long)i],
                           @"artists": @[@{@"id": [NSString stringWithFormat:@"%022lu", (unsigned long)(5000 + i)], @"name": [NSString stringWithFormat:@"%@%@", artists[i % 4], i > 3 ? @(i) : @""]}],
                           @"album": @{@"name": @"Album"}}];
    }
    return [NSJSONSerialization dataWithJSONObject:@{@"recommendedTracks": songs} options:0 error:nil];
}

// A few rows as App/AISettings.m reads them off Mod Settings.
static NSArray<SGAISetting *> *someSettings(void) {
    static NSMutableSet<NSString *> *on;
    if (!on) on = [NSMutableSet set];
    NSMutableArray<SGAISetting *> *all = [NSMutableArray array];
    for (NSString *page in @[@"Appearance", @"Player", @"Lyrics", @"Premium, ads & privacy", @"AutoMix", @"Skip Silence", @"CarPlay"]) {
        SGAISetting *setting = [SGAISetting new];
        setting.kind = SGAISettingPage;
        setting.title = setting.page = page;
        setting.identifier = [@"page/" stringByAppendingString:page];
        setting.open = ^{};
        [all addObject:setting];
    }
    for (NSArray<NSString *> *row in @[@[@"Premium, ads & privacy", @"Hide ads"], @[@"AutoMix", @"AutoMix"], @[@"Lyrics", @"Lock screen lyrics"], @[@"Lyrics", @"Romanized lyrics"]]) {
        SGAISetting *setting = [SGAISetting new];
        setting.page = row[0];
        setting.title = row[1];
        setting.identifier = [row componentsJoinedByString:@"/"];
        setting.restart = SGAIRestartNeeded;
        setting.isOn = ^BOOL { return [on containsObject:row[1]]; };
        setting.turn = ^(BOOL turned) { turned ? [on addObject:row[1]] : [on removeObject:row[1]]; };
        setting.open = ^{};
        [all addObject:setting];
    }
    return all;
}

// What Spotify's player would have been told, a line each, for pictures.sh to look at.
static void SGHarnessNote(NSString *line) {
    NSLog(@"[harness] %@", line);
    NSString *path = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/told"];
    NSString *before = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] ?: @"";
    [[before stringByAppendingFormat:@"%@\n", line] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
}

SGAIChat *SGAISharedChat(void) {
    static SGAIChat *chat;
    if (chat) return chat;
    SGAIWorld *world = [SGAIWorld new];
    world.locale = has(@"en") ? @"en" : @"de";
    world.after = ^(NSTimeInterval seconds, void (^run)(void)) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(seconds * NSEC_PER_SEC)), dispatch_get_main_queue(), run);
    };
    world.fetch = ^(NSMutableURLRequest *request, void (^reply)(NSData *, NSInteger)) {
        NSData *data = !has(@"offline") && [request.URL.path containsString:@"playlistextender"] ? songsFor(request) : nil;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((has(@"slow") ? 60 : 0.1) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            reply(data, data ? 200 : has(@"offline") ? SGAIStatusUnreached : 404);
        });
    };
    world.now = ^{
        NSDateComponents *now = [NSDateComponents new];
        now.hour = 20, now.weekday = 6, now.day = 10, now.month = 10;
        return now;
    };
    world.log = ^(NSString *line) { NSLog(@"[harness] %@", line); };
    world.settings = ^{ return someSettings(); };
    world.restart = ^{ NSLog(@"[harness] restart"); };
    world.control = ^(SGAIControl control, NSInteger minutes, void (^done)(NSString *)) {
        SGHarnessNote([NSString stringWithFormat:@"control %ld, %ld minutes", (long)control, (long)minutes]);
        done(nil);
    };
    world.smart = ^BOOL { return has(@"signedin"); };
    chat = [[SGAIChat alloc] initWithWorld:world path:nil];
    return chat;
}

void SGAIPerformShowing(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title) {
    SGHarnessNote([NSString stringWithFormat:@"deed %ld, %lu songs from %lu", (long)deed, (unsigned long)songs.count, (unsigned long)index]);
}

NSString *SGQueuePlayingURI(void) {
    for (SGAIMessage *message in SGAISharedChat().messages.reverseObjectEnumerator) {
        if (message.songs.count > 2) return message.songs[2].uri;
    }
    return nil;
}

void SGAddPlayerStateObserver(id<SGPlayerStateObserver> observer) {}

// "signedin" is signed in to Gemini, with a made-up list of models that is too fresh to be fetched again.
static NSString *sg_key;
NSString *SGGeminiKey(void) { return sg_key; }
BOOL SGGeminiSetKey(NSString *key) {
    sg_key = [key copy];
    return YES;
}

__attribute__((constructor)) static void signIn(void) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    BOOL signedIn = [NSProcessInfo.processInfo.arguments containsObject:@"signedin"];
    sg_key = signedIn ? @"made-up" : nil;
    [defaults setInteger:signedIn ? 2 : 0 forKey:@"spotifyglass.ai.brain"];
    [defaults setObject:NSDate.date forKey:@"spotifyglass.ai.modelsAt.gemini"];
    [defaults setObject:!signedIn ? @[] : @[@{@"id": @"gemini-flash-latest", @"name": @"Gemini Flash Latest", @"tier": @1, @"rank": @1000, @"effort": @YES},
                                            @{@"id": @"gemini-pro-latest", @"name": @"Gemini Pro Latest", @"tier": @3, @"rank": @1000, @"effort": @YES}]
                 forKey:@"spotifyglass.ai.models.gemini"];
}

@implementation SGOnDeviceMusic
+ (BOOL)available:(NSString *)languageTag { return NO; }
+ (void)searchesFor:(NSString *)message done:(void (^)(NSArray<NSString *> *searches))done { done(nil); }
@end
