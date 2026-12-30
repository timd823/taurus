// The settings side of the chat: "Werbung ausschalten", "stell den Stil auf Crossfade", "wo finde ich die Lyrics?".
// It knows no setting itself. App/ hands it the rows of Mod Settings (SGTaurusAISetSettings), and it reads which one a
// message means, in German or English. Whatever is in doubt is asked back, never switched.
//
// Foundation only, so the tests run it away from the app.
#import <Foundation/Foundation.h>
#import "SGAIAnswer.h"

typedef NS_ENUM(NSInteger, SGAISettingKind) { SGAISettingSwitch = 0, SGAISettingChoice, SGAISettingNumber, SGAISettingPage };
typedef NS_ENUM(NSInteger, SGAIRestart) { SGAIRestartNone = 0, SGAIRestartMaybe, SGAIRestartNeeded };

@interface SGAISetting : NSObject
@property (nonatomic) SGAISettingKind kind;
@property (nonatomic, copy) NSString *title, *detail;     // as on the page: "Hide ads"
@property (nonatomic, copy) NSString *page;               // the page it is on: "Lyrics", a page's own title for a page
@property (nonatomic, copy) NSString *identifier;         // the same at every launch
@property (nonatomic) BOOL hides;                         // on takes something away, and the title may only name it: "Shuffle"
@property (nonatomic) SGAIRestart restart;
@property (nonatomic, copy) NSString *warning;            // read out before it goes on
@property (nonatomic, copy) NSString *needs;              // the identifier of the switch it waits on
@property (nonatomic, copy) NSArray<NSString *> *choices;
@property (nonatomic, copy) BOOL (^isOn)(void);
@property (nonatomic, copy) void (^turn)(BOOL on);
@property (nonatomic, copy) NSString *(^value)(void);     // what a choice or a number is at, as shown
@property (nonatomic, copy) void (^choose)(NSInteger index);
@property (nonatomic, copy) void (^open)(void);           // its page
@end

// What to say to a message about the settings, and what is done after it is said.
@interface SGAITalk : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, copy) NSArray<SGAIChip *> *chips;
@property (nonatomic, copy) NSString *setting;            // the identifier of the one it was about
@property (nonatomic, copy) void (^act)(void);            // nil for nothing to do
@end

// nil when the message is not about a setting. `before` is the setting the last answer was about, `open` whether that
// answer was about settings at all: then "AutoMix" alone, or "wieder aus", is enough.
SGAITalk *SGAITalkAbout(NSString *message, NSArray<SGAISetting *> *settings, NSString *before, BOOL open, BOOL german, void (^restart)(void));
// Whether the message is worth building the list of settings for.
BOOL SGAIMayBeSetting(NSString *message, BOOL open);
// "Change settings", which asks which one.
SGAIChip *SGAISettingsChip(BOOL german);
