// The language models that can help Taurus AI read a message: Apple Intelligence on the iPhones that have it, where
// nothing leaves the phone, and Gemini on the listener's own key, where what they type goes to Google. Neither is
// needed: without one the rules (SGAIWish) read the message, on every iPhone.
#import <UIKit/UIKit.h>
#import "SGAIWish.h"

#define SGKeyAIBrain @"spotifyglass.ai.brain"
#define SGKeyAIDrawer @"spotifyglass.ai.drawer"   // its row in the side drawer, on until switched off
// Automatic takes Apple Intelligence where there is one. Gemini is only ever asked when it was picked.
typedef NS_ENUM(NSInteger, SGAIBrain) { SGAIBrainAutomatic = 0, SGAIBrainBuiltIn = 1, SGAIBrainGemini = 2 };

void SGAIThink(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *better));
// "Apple Intelligence", "Built in", "Gemini": what reads the next message.
NSString *SGAIBrainName(void);
UIViewController *SGAISettingsPage(void);

// OnDeviceMusic.swift.
@interface SGOnDeviceMusic : NSObject
+ (BOOL)available:(NSString *)languageTag;
// Up to three things to search playlists for, or nil. Main queue.
+ (void)searchesFor:(NSString *)message done:(void (^)(NSArray<NSString *> *searches))done;
@end
