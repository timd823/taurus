// The pieces the chat is drawn with. Each cell says how high it is for a width, so the table asks before it makes one.
#import <UIKit/UIKit.h>
#import "SGAIChat.h"

extern const CGFloat SGAIMargin;

// A line of the chat: the listener's in a bubble on the right, Taurus' as plain words on the left.
@interface SGAITextCell : UITableViewCell
+ (CGFloat)heightFor:(NSString *)text mine:(BOOL)mine width:(CGFloat)width;
- (void)show:(NSString *)text mine:(BOOL)mine;
@end

// What an empty chat shows above its themes.
@interface SGAIWelcomeCell : UITableViewCell
+ (CGFloat)heightFor:(BOOL)german width:(CGFloat)width;
- (void)show:(BOOL)german;
@end

// What it does right now, under three dots that move.
@interface SGAIStepCell : UITableViewCell
+ (CGFloat)height;
- (void)show:(NSString *)step;
@end

@interface SGAIChipsCell : UITableViewCell
@property (nonatomic, copy) void (^tapped)(SGAIChip *chip);
+ (CGFloat)heightFor:(NSArray<SGAIChip *> *)chips width:(CGFloat)width;
- (void)show:(NSArray<SGAIChip *> *)chips;
@end

// The songs on a card, the first few until all are asked for, with Play, Shuffle, Queue and Save under their title.
@interface SGAISongsCell : UITableViewCell
@property (nonatomic, copy) void (^act)(SGAIDeed deed, NSUInteger index);   // Play from a song, or something with all
@property (nonatomic, copy) void (^queueOne)(NSUInteger index);
@property (nonatomic, copy) void (^showAll)(void);
@property (nonatomic, copy) UIMenu *(^menuFor)(NSUInteger index);
+ (CGFloat)heightFor:(SGAIMessage *)message all:(BOOL)all;
- (void)show:(SGAIMessage *)message all:(BOOL)all playing:(NSString *)uri;
- (void)markPlaying:(NSString *)uri;
@end

// The field at the bottom: a capsule of glass with a round button that sends, or stops what is being looked for.
@interface SGAIInputBar : UIView <UITextFieldDelegate>
@property (nonatomic, readonly) UITextField *field;
@property (nonatomic, copy) void (^send)(NSString *text);
@property (nonatomic, copy) void (^stop)(void);
@property (nonatomic) BOOL busy;
@property (nonatomic, copy) NSString *hint;
@end
