// The language models that can help Taurus AI read a message: Apple Intelligence on the iPhones that have it, where
// nothing leaves the phone, and ChatGPT, Claude, Gemini, Grok or OpenRouter on a key of the listener's own, where what they type goes to that company (SGAIAccounts.h). None is
// needed: without one the rules (SGAIWish) read the message, on every iPhone.
#import <UIKit/UIKit.h>
#import "SGAIProviders.h"
#import "SGAIWish.h"

#define SGKeyAIBrain @"spotifyglass.ai.brain"
#define SGKeyAIDrawer @"spotifyglass.ai.drawer"   // its row in the side drawer, on until switched off
// Automatic takes Apple Intelligence where there is one. The others are only ever asked when picked.
typedef NS_ENUM(NSInteger, SGAIBrain) { SGAIBrainAutomatic = 0, SGAIBrainBuiltIn = 1, SGAIBrainGemini = 2, SGAIBrainChatGPT = 3, SGAIBrainClaude = 4, SGAIBrainGrok = 5, SGAIBrainOpenRouter = 6 };
SGAIBrain SGAIBrainOf(SGAIProvider provider);

void SGAIThink(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *better));
// How long SGAIThink may take for a message, in seconds.
NSTimeInterval SGAIPatience(NSString *message, SGAIWish *wish);
// Whether a company's model reads the messages, which answers questions as well.
BOOL SGAIHasModel(void);
// "Apple Intelligence", "Built in", "Gemini": what reads the next message.
NSString *SGAIBrainName(void);
UIViewController *SGAISettingsPage(void);

// OnDeviceMusic.swift.
@interface SGOnDeviceMusic : NSObject
+ (BOOL)available:(NSString *)languageTag;
// Up to three things to search playlists for, or nil. Main queue.
+ (void)searchesFor:(NSString *)message done:(void (^)(NSArray<NSString *> *searches))done;
@end
