// Signing in to OpenRouter in the browser, which hands the app a key of the listener's own: nothing to copy or paste.
#import <UIKit/UIKit.h>

// Main queue. Neither a key nor a problem when the listener closed the page.
void SGAIOpenRouterSignIn(void (^done)(NSString *key, NSString *problem));
