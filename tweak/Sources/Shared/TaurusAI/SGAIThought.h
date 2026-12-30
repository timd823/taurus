// What a language model is asked about a message, and what is taken over from its answer: words to search for, songs it
// thought of (looked up on Spotify before anyone sees them) and a sentence. The rules' wish stays under it, so an answer
// that makes no sense changes little.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAIWish.h"

// For a large model: `name`, `searches`, `songs` and `reply`, as SGAIThoughtSchema says.
NSString *SGAIThoughtPrompt(NSString *message, SGAIWish *wish, SGAIWish *last);
NSDictionary *SGAIThoughtSchema(void);
// `wish` with the thought in it; nil when there was nothing to take.
SGAIWish *SGAIWishWithThought(SGAIWish *wish, id thought);
