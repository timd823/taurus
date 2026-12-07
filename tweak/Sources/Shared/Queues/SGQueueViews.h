// The pieces the Saved Queues pages are drawn with, in the Music app's manner: a cover, or four in a square as
// the Music app draws a playlist of several albums, and the confirmation that rises in the middle of the screen.
#import <UIKit/UIKit.h>
#import "SGQueueStore.h"

// A cover from i.scdn.co or a file on the phone, scaled for `points` and kept; nil when it does not come. Main queue.
void SGQueueImage(NSString *address, CGFloat points, void (^done)(UIImage *image));

@interface SGQueueArtworkView : UIView
@property (nonatomic) CGFloat cornerRadius;
// Four different covers in a square, else the first; a tinted note until they come.
- (void)showQueue:(SGSavedQueue *)queue;
- (void)showTrack:(SGQueueTrack *)track;
@end

// A rounded square of glass in the middle of the screen, a symbol over a few words, gone after a moment.
void SGQueueHUD(NSString *symbol, NSString *text);
// Times as the Music app writes them: "3:41", and "1 hr 32 min" or "24 min" for a whole queue.
NSString *SGQueueClock(NSInteger ms);
NSString *SGQueueLength(NSInteger ms);
