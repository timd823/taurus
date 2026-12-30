#import <UIKit/UIKit.h>

@class SGModSection;

#define SGKeySidebarBadgeText @"spotifyglass.sidebarBadgeText"
extern NSNotificationName const SGSidebarBadgeTextDidChangeNotification;

// What the root of Mod Settings lists.
NSArray<SGModSection *> *SGModSettingsSections(void);
// Hands Taurus AI every switch and choice on the pages, so its chat can change them.
void SGInstallAISettings(void);

// Redesigned UI, the one switch between the two looks, and what its ⓘ reads out.
void SGSetRedesignedUI(BOOL on);
extern NSString *const SGRedesignedUIInfo;

UIViewController *SGAppearanceSettingsPage(void);   // Appearance for the selected look and the shared sidebar badge
UIViewController *SGPlayerSettingsPage(void);
UIViewController *SGLyricsSettingsPage(void);  // its sources in either look, and the redesign's display
UIViewController *SGNavbarPage(void);       // the tab editor of whichever look is stored
