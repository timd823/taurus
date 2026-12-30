// The AI companies the listener can sign in to with a key of their own: what each is asked and how, which of its models
// can read a message, and which one a message needs. Requests and readers only; SGAIAccounts.m holds the keys and sends.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAIWish.h"

typedef NS_ENUM(NSInteger, SGAIProvider) { SGAIProviderChatGPT = 0, SGAIProviderClaude, SGAIProviderGemini, SGAIProviderGrok, SGAIProviderOpenRouter };
enum { SGAIProviderCount = 5 };

// SGAITierOther can be picked, and is never taken by itself: slow, dear or cut down.
typedef NS_ENUM(NSInteger, SGAITier) { SGAITierOther = 0, SGAITierSmall, SGAITierMiddle, SGAITierLarge };

@interface SGAIModelInfo : NSObject
@property (nonatomic, copy) NSString *identifier, *name;
@property (nonatomic) SGAITier tier;
@property (nonatomic) double rank;     // the newer of two in a tier has the higher one
@property (nonatomic) BOOL effort;     // it takes how long to think
- (NSDictionary *)dictionary;
+ (instancetype)modelWithDictionary:(NSDictionary *)dictionary;
@end

NSString *SGAIProviderName(SGAIProvider provider);      // "ChatGPT"
NSString *SGAIProviderCompany(SGAIProvider provider);   // "OpenAI"
// The page a key is made on, and what is said about it there.
NSURL *SGAIProviderKeyPage(SGAIProvider provider);
NSString *SGAIProviderKeyNote(SGAIProvider provider);

// A key as it was pasted: without the spaces and quotes around it. nil for none.
NSString *SGAICleanKey(NSString *pasted);
// The provider whose keys begin like this one; NSNotFound when that does not say.
NSInteger SGAIProviderOfKey(NSString *key);

// OpenRouter's own model, which takes any of the free ones that can answer.
extern NSString *const SGAIFreeModel;
// Whether the key is good, for a provider that shows its models to anyone; nil for the others, whose list says so.
NSMutableURLRequest *SGAIKeyRequest(SGAIProvider provider, NSString *key);
NSMutableURLRequest *SGAIModelsRequest(SGAIProvider provider, NSString *key);
// The models of the reply that can read a message, the best first; nil when the reply is no list.
NSArray<SGAIModelInfo *> *SGAIModelsIn(SGAIProvider provider, id reply);

// Whether a message takes more than a small model: a question, several wishes at once, a long sentence.
BOOL SGAINeedsLargeModel(NSString *message, SGAIWish *wish);
// The picked model where it is still offered, else the one for the message. nil without models.
SGAIModelInfo *SGAIModelToUse(NSArray<SGAIModelInfo *> *models, NSString *picked, BOOL large);

// `schema` is SGAIThoughtSchema's. `plain` leaves out what a model may turn down.
NSMutableURLRequest *SGAIAskRequest(SGAIProvider provider, NSString *key, SGAIModelInfo *model, NSString *prompt, NSDictionary *schema, BOOL large, BOOL plain);
// The JSON it answered with, or nil and why not.
id SGAIAnswerIn(SGAIProvider provider, id reply, NSInteger status, NSString **problem);
