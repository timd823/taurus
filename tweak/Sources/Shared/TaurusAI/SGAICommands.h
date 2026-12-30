// What is said in the chat that is no wish for songs: "pause", "nächster Song", "in 30 Minuten ausmachen", "lösch den
// Chat", and the small talk around it. It is read before the message is taken as something to look for.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAIAnswer.h"

// What Spotify's player can be told.
typedef NS_ENUM(NSInteger, SGAIControl) {
    SGAIControlNone = 0,
    SGAIControlPause, SGAIControlResume, SGAIControlNext, SGAIControlPrevious, SGAIControlRestart,
    SGAIControlRepeatSong, SGAIControlRepeatList, SGAIControlRepeatOff, SGAIControlShuffleOn, SGAIControlShuffleOff,
    SGAIControlTimer,        // pause in `minutes`
    SGAIControlTimerSong,    // pause when the song is over
    SGAIControlTimerOff,
};

@interface SGAICommand : NSObject
@property (nonatomic) SGAIControl control;
@property (nonatomic) NSInteger minutes;
@property (nonatomic, copy) NSString *text;              // said once it is done
@property (nonatomic, copy) NSArray<SGAIChip *> *chips;
@property (nonatomic) BOOL offers;                       // with themes to pick from
@property (nonatomic) BOOL clears;                       // empties the chat
@end

// nil for a message that is none. `songs` is whether the chat has some already: then "ja" and "nein" are about them.
SGAICommand *SGAICommandIn(NSString *message, BOOL songs, BOOL german, uint32_t seed);
