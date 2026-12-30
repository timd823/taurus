// The chat itself: what was said, the songs that came with it, and what a message does to them. It is kept as JSON on
// the phone and read again at the next launch. The page (ChatPage.m) draws it.
//
// Foundation only, so the tests run it away from the app. Main thread only.
#import <Foundation/Foundation.h>
#import "SGAIEngine.h"

@interface SGAIMessage : NSObject
@property (nonatomic) BOOL mine;                              // the listener's
@property (nonatomic, copy) NSString *text, *title;           // the title is the songs'
@property (nonatomic, copy) NSArray<SGAISong *> *songs;
@property (nonatomic, copy) NSArray<SGAIChip *> *chips;
@property (nonatomic) BOOL failed;                            // could not be asked: it can be tried again
- (NSDictionary *)dictionary;
+ (instancetype)messageWithDictionary:(NSDictionary *)dictionary;
@end

@interface SGAIChat : NSObject
// `path` nil keeps nothing.
- (instancetype)initWithWorld:(SGAIWorld *)world path:(NSString *)path;
@property (nonatomic, readonly) NSArray<SGAIMessage *> *messages;
@property (nonatomic, copy, readonly) NSString *step;         // what it does right now, nil when it does nothing
@property (nonatomic) BOOL german;                            // the language to answer in until a message says
// Something was added, or the step changed.
@property (nonatomic, copy) void (^changed)(void);
// Plays, shuffles, saves or queues songs, from `index` on for Play; `problem` nil when it went.
@property (nonatomic, copy) void (^perform)(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title, void (^done)(NSString *problem));
- (void)say:(NSString *)message;
- (void)tap:(SGAIChip *)chip;
- (void)retry;        // the listener's last message once more
- (void)stop;
- (void)clear;
- (BOOL)busy;
// What a chat with nothing in it offers. The same until the next clear.
- (NSArray<SGAIChip *> *)openers;
@end

// The app's (SGAIShared.m).
SGAIChat *SGAISharedChat(void);
