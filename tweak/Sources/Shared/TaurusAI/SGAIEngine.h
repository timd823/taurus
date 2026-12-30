// From a wish to an answer: what to ask Spotify for, in which order, and what to do when a part of it does not
// answer. Every source is one of several, so a service that is gone or changed makes answers thinner, not empty.
//
// It asks through SGAIWorld, which SGAINetwork fills with the app's (requests, timers, the listening log, the blocked
// artists) and the tests with their own. Foundation only and on the main thread throughout.
#import <Foundation/Foundation.h>
#import "SGAIAnswer.h"
#import "SGAICatalog.h"
#import "SGAICommands.h"
#import "SGAISettings.h"
#import "SGAIWish.h"

// What a request came back with when it was no answer: no network or too late, and Spotify's headers never seen.
enum { SGAIStatusUnreached = 0, SGAIStatusSignedOut = -1 };

@interface SGAIWorld : NSObject
@property (nonatomic, copy) void (^fetch)(NSMutableURLRequest *request, void (^reply)(NSData *data, NSInteger status));
@property (nonatomic, copy) void (^after)(NSTimeInterval seconds, void (^run)(void));
// A language model reads the message better than the rules can: `done` gets its wish, or nil to go by the rules'.
// nil where there is none.
@property (nonatomic, copy) void (^think)(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *better));
// How long it may take, in seconds; 9 where this is nil.
@property (nonatomic, copy) NSTimeInterval (^patience)(NSString *message, SGAIWish *wish);
@property (nonatomic, copy) BOOL (^blocked)(SGAISong *song);
@property (nonatomic, copy) NSArray<SGAISong *> *(^played)(NSInteger days);   // most played first; 0 for all days
@property (nonatomic, copy) SGAISong *(^playing)(void);
@property (nonatomic, copy) NSDateComponents *(^now)(void);
@property (nonatomic, copy) void (^log)(NSString *line);
@property (nonatomic, copy) NSString *locale;
// What the chat can switch, and what restarts Spotify; nil where there are no settings.
@property (nonatomic, copy) NSArray<SGAISetting *> *(^settings)(void);
@property (nonatomic, copy) void (^restart)(void);
// Tells Spotify's player something; `problem` nil when it went. nil where there is no player.
@property (nonatomic, copy) void (^control)(SGAIControl control, NSInteger minutes, void (^done)(NSString *problem));
// Whether a language model reads the messages; without one a question gets the way to have one with it.
@property (nonatomic, copy) BOOL (^smart)(void);
@end

@interface SGAIEngine : NSObject
- (instancetype)initWithWorld:(SGAIWorld *)world;
// The URIs and samenesses of the songs given in this chat; the next answers leave them out.
@property (nonatomic, strong) NSMutableSet<NSString *> *given;
// The themes offered in this chat, so the next offer has others.
@property (nonatomic, strong) NSMutableSet<NSString *> *offered;
@property (nonatomic) uint32_t seed;
// `last` is the wish the chat is at. `step` says what it does meanwhile; `done` comes once, unless it is stopped.
- (void)answer:(NSString *)message wish:(SGAIWish *)wish last:(SGAIWish *)last step:(void (^)(NSString *step))step
          done:(void (^)(SGAIAnswer *answer))done;
- (void)stop;
- (BOOL)busy;
@end
