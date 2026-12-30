#import "Core/SGCore.h"
#import "SGAIChat.h"
#import "TaurusAI.h"
#import "SGAINetwork.h"
#import "SGAIPlay.h"

static NSArray<SGAISetting *> *(^sg_settings)(void);

void SGTaurusAISetSettings(NSArray<SGAISetting *> *(^settings)(void)) {
    sg_settings = [settings copy];
}

SGAIChat *SGAISharedChat(void) {
    static SGAIChat *chat;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *folder = [support URLByAppendingPathComponent:@"Taurus" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        SGAIWorld *world = SGAIAppWorld();
        if (sg_settings) world.settings = ^NSArray<SGAISetting *> *{ return sg_settings(); };
        // Long enough to read what it says.
        world.restart = ^{
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ SGRestartSpotify(); });
        };
        chat = [[SGAIChat alloc] initWithWorld:world path:[folder URLByAppendingPathComponent:@"TaurusAI.json"].path];
        chat.perform = ^(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title, void (^done)(NSString *)) {
            SGAIPerform(deed, songs, index, title, done);
        };
    });
    return chat;
}
