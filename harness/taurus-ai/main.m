// The chat page in a navigation controller, driven by the launch arguments (README.md).
#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "Shared/TaurusAI/ChatViews.h"
#import "Shared/TaurusAI/SGAIModel.h"
#import "Shared/TaurusAI/TaurusAI.h"

static void findViews(UIView *root, Class kind, NSMutableArray *found) {
    if ([root isKindOfClass:kind]) [found addObject:root];
    for (UIView *sub in root.subviews) findViews(sub, kind, found);
}

@interface AppDelegate : UIResponder <UIApplicationDelegate>
@property (nonatomic, strong) UIWindow *window;
@property (nonatomic, strong) UINavigationController *nav;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)options {
    NSMutableArray<NSString *> *actions = [NSMutableArray array];
    for (NSString *arg in NSProcessInfo.processInfo.arguments) {
        if ([arg containsString:@"="] || [@[@"all", @"key", @"settings"] containsObject:arg]) [actions addObject:arg];
    }
    [SGAISharedChat() clear];
    self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
    self.window.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UIViewController *root = [UIViewController new];
    self.nav = [[UINavigationController alloc] initWithRootViewController:root];
    self.window.rootViewController = self.nav;
    [self.window makeKeyAndVisible];
    [self.nav pushViewController:SGTaurusAIPage() animated:NO];

    // Spotify's tab bar by the name the runtime gives its Swift class, which SGBarsHeight looks for, with the now playing bar's height in it.
    Class bar = objc_allocateClassPair(UIView.class, "NavigationUI_TabBarImpl.TabBarView", 0);
    objc_registerClassPair(bar);
    CGRect bounds = self.window.bounds;
    UIView *tabs = [[bar alloc] initWithFrame:CGRectMake(0, bounds.size.height - 146, bounds.size.width, 146)];
    UIView *player = [[UIView alloc] initWithFrame:CGRectMake(8, 0, bounds.size.width - 16, 56)];
    player.backgroundColor = [UIColor colorWithRed:0.35 green:0.2 blue:0.3 alpha:1];
    player.layer.cornerRadius = 8;
    [tabs addSubview:player];
    [self.window addSubview:tabs];

    [actions enumerateObjectsUsingBlock:^(NSString *action, NSUInteger index, BOOL *stop) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((1 + index * 1.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [self act:action]; });
    }];
    // For pictures.sh: the last action is done and has settled.
    NSString *ready = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/ready"];
    [NSFileManager.defaultManager removeItemAtPath:ready error:nil];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)((2.5 + actions.count * 1.5) * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [NSData.data writeToFile:ready atomically:YES];
    });
    return YES;
}

- (void)act:(NSString *)action {
    NSRange equals = [action rangeOfString:@"="];
    NSString *name = equals.location == NSNotFound ? action : [action substringToIndex:equals.location];
    NSString *value = equals.location == NSNotFound ? nil : [action substringFromIndex:NSMaxRange(equals)];
    UIView *page = self.nav.topViewController.view;
    NSMutableArray *found = [NSMutableArray array];
    if ([name isEqualToString:@"say"]) [SGAISharedChat() say:value];
    if ([name isEqualToString:@"chip"]) {
        findViews(page, SGAIChipsCell.class, found);
        SGAIMessage *last = SGAISharedChat().messages.lastObject;
        NSArray<SGAIChip *> *chips = last ? last.chips : SGAISharedChat().openers;
        SGAIChipsCell *cell = found.lastObject;
        if ((NSUInteger)value.integerValue < chips.count && cell.tapped) cell.tapped(chips[(NSUInteger)value.integerValue]);
    }
    if ([name isEqualToString:@"all"]) {
        findViews(page, SGAISongsCell.class, found);
        SGAISongsCell *cell = found.lastObject;
        if (cell.showAll) cell.showAll();
    }
    // A finger on a button or a song of the last card, found where it lies on the screen, so one that something covers is missed.
    if ([name isEqualToString:@"press"] || [name isEqualToString:@"song"]) {
        findViews(page, SGAISongsCell.class, found);
        NSMutableArray<UIControl *> *controls = [NSMutableArray array];
        findViews(found.lastObject, UIControl.class, controls);
        NSInteger songsSeen = 0;
        for (UIControl *control in controls) {
            BOOL button = [control isKindOfClass:UIButton.class];
            BOOL wanted = [name isEqualToString:@"press"] ? button && [control.accessibilityLabel isEqualToString:value] : !button && songsSeen++ == value.integerValue;
            if (!wanted) continue;
            CGPoint middle = [control convertPoint:CGPointMake(CGRectGetMidX(control.bounds), CGRectGetMidY(control.bounds)) toView:self.window];
            UIView *hit = [self.window hitTest:middle withEvent:nil];
            if (hit == control || [hit isDescendantOfView:control]) [control sendActionsForControlEvents:UIControlEventTouchUpInside];
            break;
        }
    }
    if ([name isEqualToString:@"key"] || [name isEqualToString:@"type"]) {
        findViews(page, SGAIInputBar.class, found);
        SGAIInputBar *bar = found.lastObject;
        [bar.field becomeFirstResponder];
        if (value) [bar.field insertText:value];
    }
    if ([name isEqualToString:@"settings"]) [self.nav pushViewController:SGAISettingsPage() animated:NO];
    // A row of the page's first section, tapped.
    if ([name isEqualToString:@"row"]) {
        findViews(page, UITableView.class, found);
        UITableView *table = found.firstObject;
        [table.delegate tableView:table didSelectRowAtIndexPath:[NSIndexPath indexPathForRow:value.integerValue inSection:0]];
    }
    if ([name isEqualToString:@"scroll"]) {
        findViews(page, UITableView.class, found);
        [found.firstObject setContentOffset:CGPointMake(0, value.doubleValue) animated:NO];
    }
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool { return UIApplicationMain(argc, argv, nil, NSStringFromClass(AppDelegate.class)); }
}
