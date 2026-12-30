// The app's side of SGAIWorld: requests sent as the signed-in app (the headers Spotify sends its own), the listening
// log, the blocked artists, what plays now, and a language model when there is one (SGAIModel).
#import <Foundation/Foundation.h>
#import "SGAIEngine.h"

SGAIWorld *SGAIAppWorld(void);
