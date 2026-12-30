#import "SGAIChat.h"
#import "SGAINetwork.h"
#import "SGAIPlay.h"

SGAIChat *SGAISharedChat(void) {
    static SGAIChat *chat;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        NSURL *folder = [support URLByAppendingPathComponent:@"Taurus" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:nil];
        chat = [[SGAIChat alloc] initWithWorld:SGAIAppWorld() path:[folder URLByAppendingPathComponent:@"TaurusAI.json"].path];
        chat.perform = ^(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title, void (^done)(NSString *)) {
            SGAIPerform(deed, songs, index, title, done);
        };
    });
    return chat;
}
