// Doing something with the songs Taurus AI found, through the player functions of Saved Queues.
#import <UIKit/UIKit.h>
#import "SGAIAnswer.h"

// `problem` nil when it went. Main thread.
void SGAIPerform(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title, void (^done)(NSString *problem));
// The same from a tap: what was done is shown, or why not.
void SGAIPerformShowing(SGAIDeed deed, NSArray<SGAISong *> *songs, NSUInteger index, NSString *title);
