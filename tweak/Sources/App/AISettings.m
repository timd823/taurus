// The rows of Mod Settings as Taurus AI's chat changes them: each page is built once and its rows read off, so a new
// switch on any page is in the chat with nothing more to do.
#import <QuartzCore/QuartzCore.h>
#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "Shared/TaurusAI/SGAISettings.h"
#import "Shared/TaurusAI/TaurusAI.h"
#import "Pages.h"

// Pages the chat only opens: lists of songs, logs or hundreds of flags, and a song's own timing.
static BOOL onlyOpened(NSString *title) {
    static NSSet<NSString *> *closed;
    if (!closed) closed = [NSSet setWithArray:@[@"All flags", @"Labs", @"Mod", @"Listening stats", @"Saved Queues", @"Saved Songs", @"Blocked artists", @"Speakers", @"Current song timing", @"Download status",
                                                @"Imported LRC files", @"App icon", @"Licenses", @"Device logs", @"Ad and upsell flags"]];
    return [closed containsObject:title];
}

static SGAIRestart restartFor(NSString *notes) {
    NSRange said = [notes rangeOfString:@"restart" options:NSCaseInsensitiveSearch];
    if (said.location == NSNotFound) return SGAIRestartNone;
    return [notes rangeOfString:SGRestartNote].location != NSNotFound || [notes rangeOfString:@"Applies after"].location != NSNotFound ? SGAIRestartNeeded : SGAIRestartMaybe;
}

static void openPage(UIViewController *(^page)(void)) {
    UIViewController *made = page();
    if (made) SGShowPage(SGTopController(), made);
}

static SGAISetting *settingFor(SGModRow *row, NSString *page, NSString *section, UIViewController *(^build)(void)) {
    SGAISetting *setting = [SGAISetting new];
    setting.title = row.title;
    setting.detail = row.subtitle;
    setting.page = page;
    setting.identifier = [NSString stringWithFormat:@"%@/%@/%@", page, section ?: @"", row.key ?: row.title];
    setting.open = ^{ openPage(build); };
    if (row.choose) {
        setting.kind = SGAISettingChoice;
        setting.choices = row.choiceNames;
        // Through the row, which these blocks only hold weakly themselves.
        setting.value = ^NSString *{ return row.value ? row.value() : @""; };
        setting.choose = ^(NSInteger index) { row.choose(index); };
    } else if (row.number) {
        setting.kind = SGAISettingNumber;
        setting.value = ^NSString *{ return row.format ? row.format(row.number()) : [NSString stringWithFormat:@"%g", row.number()]; };
    } else if (row.key.length && !row.flag && !row.page && !row.action) {
        setting.kind = SGAISettingSwitch;
        setting.hides = row.hides;
        setting.warning = row.warning;
        setting.isOn = ^BOOL { return SGFlag(row.key, row.defaultOn); };
        // As the switch on the page does it.
        setting.turn = ^(BOOL on) {
            SGSetEnabled(row.key, on);
            if (row.changed) row.changed(on);
        };
    } else return nil;
    return setting;
}

static void collect(NSArray<SGModSection *> *sections, NSString *page, NSString *notes, UIViewController *(^build)(void), NSUInteger depth, NSMutableArray<SGAISetting *> *into, NSMutableDictionary<NSString *, NSString *> *byKey, NSMutableArray<NSArray *> *waiting) {
    for (SGModSection *section in sections) {
        for (SGModRow *row in section.rows) {
            if (!row.title.length || (row.visible && !row.visible())) continue;
            SGAISetting *setting = page ? settingFor(row, page, section.title, build) : nil;
            if (setting) {
                setting.restart = MAX(restartFor(notes), restartFor(section.footer ?: @""));
                [into addObject:setting];
                if (setting.kind == SGAISettingSwitch) byKey[row.key] = setting.identifier;
                if (row.waitsOn) [waiting addObject:@[setting, row.waitsOn]];
                continue;
            }
            if (!row.page || row.choose || [row.title isEqualToString:@"Taurus AI"]) continue;
            SGAISetting *opens = [SGAISetting new];
            opens.kind = SGAISettingPage;
            opens.title = opens.page = row.title;
            opens.identifier = [NSString stringWithFormat:@"page/%@/%@", page ?: @"", row.title];
            UIViewController *(^made)(void) = row.page;
            opens.open = ^{ openPage(made); };
            [into addObject:opens];
            if (depth >= 2 || onlyOpened(row.title)) continue;
            UIViewController *controller = made();
            if (![controller isKindOfClass:SGModPage.class]) continue;
            collect(((SGModPage *)controller).modSections, row.title, ((SGModPage *)controller).notes, made, depth + 1, into, byKey, waiting);
        }
    }
}

void SGInstallAISettings(void) {
    SGTaurusAISetSettings(^NSArray<SGAISetting *> *{
        NSMutableArray<SGAISetting *> *all = [NSMutableArray array];
        NSMutableDictionary<NSString *, NSString *> *byKey = [NSMutableDictionary dictionary];
        NSMutableArray<NSArray *> *waiting = [NSMutableArray array];
        CFTimeInterval start = CACurrentMediaTime();
        collect(SGModSettingsSections(), nil, @"", nil, 0, all, byKey, waiting);
        for (NSArray *pair in waiting) ((SGAISetting *)pair[0]).needs = byKey[pair[1]];
        SGLog(@"taurus ai: %lu settings read off the pages in %.0f ms", (unsigned long)all.count, (CACurrentMediaTime() - start) * 1000);
        return all;
    });
}
