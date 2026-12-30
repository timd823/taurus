// The listener's own AI accounts: a key per provider in the Keychain, the models that key may use, the one picked, and
// a message put to it. A key goes to its own provider and nowhere else, and is in no settings export.
#import <UIKit/UIKit.h>
#import "SGAIProviders.h"

// On the main thread, after a key, the models, the pick or the last problem changed.
extern NSNotificationName const SGAIAccountsDidChangeNotification;

BOOL SGAISignedIn(SGAIProvider provider);
// Asks the provider for its models with the key; kept only when it takes it, or cannot be reached. `problem` is nil when all is well.
void SGAISignIn(SGAIProvider provider, NSString *key, void (^done)(BOOL kept, NSString *problem));
void SGAISignOut(SGAIProvider provider);

NSArray<SGAIModelInfo *> *SGAIModels(SGAIProvider provider);
// Fetches them again when they are older than a day, or `now`.
void SGAIRefreshModels(SGAIProvider provider, BOOL now);
NSString *SGAIPickedModel(SGAIProvider provider);   // nil for automatic
void SGAIPickModel(SGAIProvider provider, NSString *identifier);
// Why the last message got no answer; nil when it did.
NSString *SGAILastProblem(SGAIProvider provider);

// `large` is SGAINeedsLargeModel's; a picked model answers either way. When none of the provider's does, OpenRouter is asked,
// if the listener is signed in there. Main queue.
void SGAIAsk(SGAIProvider provider, NSString *prompt, NSDictionary *schema, BOOL large, void (^done)(id json, NSString *problem));

// "Sign in with another AI", in German on a German iPhone.
NSString *SGAIAccountsTitle(void);
UIViewController *SGAIAccountsPage(void);
