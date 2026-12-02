#import <UIKit/UIKit.h>

#define SGKeyPerformanceProfile @"spotifyglass.performance.profile"

typedef NS_ENUM(NSInteger, SGPerformanceProfile) {
    SGPerformanceAutomatic = 0,
    SGPerformanceSmooth,
    SGPerformanceEfficient,
};

extern NSNotificationName const SGPerformanceDidChangeNotification;
extern NSNotificationName const SGPerformanceTrimCachesNotification;

void SGPerformanceStart(void);
SGPerformanceProfile SGPerformanceProfileValue(void);
void SGSetPerformanceProfile(SGPerformanceProfile profile);
BOOL SGPerformanceConstrained(void);
float SGPerformanceMaximumFPS(float preferred);
float SGPerformanceDecorativeFPS(void);
NSTimeInterval SGPerformanceLiveActivityInterval(BOOL lyrics, BOOL paused);
NSString *SGPerformanceSummary(void);
void SGPerformanceTrimCaches(void);

UIViewController *SGPerformanceSettingsPage(void);
