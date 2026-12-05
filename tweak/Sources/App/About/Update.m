// GitHub Releases for Taurus. The settings page checks quietly when it opens and caches the result, and
// "Search for updates" lists every build there, releases and pre-releases, to install one.
#import "Core/SGCore.h"
#import "Settings/SGPageStyle.h"
#import "About.h"

static NSString *const kGitHubURL = @"https://api.github.com/repos/timd823/taurus/releases?per_page=30";
NSString *const SGUpdateCheckedNotification = @"spotifyglass.update.checked.notification";

static NSString *const kLatestRelease = @"spotifyglass.update.taurus.latest";

static BOOL sg_running;

@implementation SGUpdateRelease
@end

// "0.14.1" against "0.15": the numbers position by position, a missing one counting zero.
static BOOL isNewer(NSString *candidate, NSString *current) {
    NSArray<NSString *> *left = [candidate componentsSeparatedByString:@"."];
    NSArray<NSString *> *right = [current componentsSeparatedByString:@"."];
    for (NSUInteger i = 0; i < MAX(left.count, right.count); i++) {
        NSInteger a = i < left.count ? left[i].integerValue : 0;
        NSInteger b = i < right.count ? right[i].integerValue : 0;
        if (a != b) return a > b;
    }
    return NO;
}

static NSString *stringOr(id value, NSString *fallback) {
    return [value isKindOfClass:NSString.class] ? value : fallback;
}

// The version a release's tag names, taurus-1.0.5-spotify-9.2.2 or v1.0.5; nil for any other tag. Read as
// it stood, the whole tag, taurus-1.0.6-... counted as 0.0.6 and no release was ever newer than this build.
static NSString *versionOfTag(NSString *tag) {
    NSString *version = nil;
    NSRange spotify = [tag rangeOfString:@"-spotify"];
    if ([tag hasPrefix:@"taurus-"] && spotify.location != NSNotFound && spotify.location > 7) {
        version = [tag substringWithRange:NSMakeRange(7, spotify.location - 7)];
    } else if ([tag hasPrefix:@"v"]) {
        version = [tag substringFromIndex:1];
    }
    if (!version.length || ![NSCharacterSet.decimalDigitCharacterSet characterIsMember:[version characterAtIndex:0]]) return nil;
    return version;
}

// The link of a release's Taurus IPA, nil when it has none (the Android builds, the status app).
static NSString *ipaOf(NSDictionary *release) {
    NSArray *assets = [release[@"assets"] isKindOfClass:NSArray.class] ? release[@"assets"] : @[];
    for (id asset in assets) {
        NSString *name = [asset isKindOfClass:NSDictionary.class] ? stringOr(asset[@"name"], nil) : nil;
        if ([name hasPrefix:@"Taurus-"] && [name hasSuffix:@".ipa"]) return stringOr(asset[@"browser_download_url"], nil);
    }
    return nil;
}

#pragma mark - latest release

SGUpdateRelease *SGUpdateNewestRelease(void) {
    NSDictionary *stored = [NSUserDefaults.standardUserDefaults dictionaryForKey:kLatestRelease];
    NSString *version = stringOr(stored[@"version"], nil);
    if (!version.length) return nil;
    SGUpdateRelease *release = [SGUpdateRelease new];
    release.version = version;
    release.url = stringOr(stored[@"url"], nil);
    return release;
}

NSString *SGUpdateVersion(void) {
    NSString *version = SGUpdateNewestRelease().version;
    return version.length && isNewer(version, @(SG_VERSION)) ? version : nil;
}

#pragma mark - the check

// Ignore drafts and pre-releases; compare stable tags rather than trusting API ordering.
static NSDictionary *latestReleaseFrom(NSData *data) {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![json isKindOfClass:NSArray.class]) return nil;
    NSDictionary *latest = nil;
    for (id item in (NSArray *)json) {
        if (![item isKindOfClass:NSDictionary.class]) continue;
        NSDictionary *release = item;
        if ([release[@"draft"] boolValue] || [release[@"prerelease"] boolValue] || !ipaOf(release)) continue;
        NSString *version = versionOfTag(stringOr(release[@"tag_name"], @""));
        if (!version) continue;
        if (!latest || isNewer(version, latest[@"version"])) {
            latest = @{@"version": version, @"url": stringOr(release[@"html_url"], @"")};
        }
    }
    return latest ?: @{};
}

static void ask(NSString *url, void (^done)(NSDictionary *release, NSInteger status, NSError *error)) {
    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 10;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:url]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:10];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    NSURLSessionDataTask *task = [[NSURLSession sessionWithConfiguration:configuration]
        dataTaskWithRequest:request
          completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
                done(status == 200 ? latestReleaseFrom(data) : nil, status, error);
    }];
    [task resume];
}

void SGCheckForUpdate(void) {
    if (sg_running) return;
    NSUserDefaults *store = NSUserDefaults.standardUserDefaults;

    sg_running = YES;
    void (^finish)(NSDictionary *, NSInteger, NSError *) = ^(NSDictionary *release, NSInteger status, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            sg_running = NO;
            if (!release) {
                SGLog(@"update check failed: HTTP %ld, %@", (long)status,
                      error.localizedDescription ?: @"no release in the reply");
            } else {
                [store setObject:release forKey:kLatestRelease];
                SGLog(@"update check: the newest is %@, this build is %s", release[@"version"] ?: @"none", SG_VERSION);
            }
            [NSNotificationCenter.defaultCenter postNotificationName:SGUpdateCheckedNotification object:nil];
        });
    };
    SGLog(@"update check: asking Taurus GitHub Releases");
    ask(kGitHubURL, finish);
}

#pragma mark - search and install

// An app cannot install apps on iOS, so the IPA goes to the sideloader that installed this one. It
// installs it over this app, same bundle id, as an update: Spotify's data and the mod's settings stay.
static NSString *const kInstallerKey = @"spotifyglass.update.installer";

@interface SGUpdateBuild : NSObject
@property (nonatomic, copy) NSString *version, *ipa, *page, *date, *notes;
@property (nonatomic) BOOL prerelease;
@end

@implementation SGUpdateBuild
@end

// Every non-draft release with a Taurus IPA, newest first.
static NSArray<SGUpdateBuild *> *buildsFrom(NSData *data) {
    id json = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    if (![json isKindOfClass:NSArray.class]) return nil;
    NSMutableArray<SGUpdateBuild *> *builds = [NSMutableArray array];
    for (id item in (NSArray *)json) {
        if (![item isKindOfClass:NSDictionary.class] || [item[@"draft"] boolValue]) continue;
        NSString *ipa = ipaOf(item);
        if (!ipa.length) continue;
        NSString *tag = stringOr(item[@"tag_name"], @"");
        // A tag that names no version, such as taurus-spotify-9.2.2-experimental, shows as it is.
        NSString *version = versionOfTag(tag) ?: tag;
        SGUpdateBuild *build = [SGUpdateBuild new];
        build.version = version;
        build.ipa = ipa;
        build.page = stringOr(item[@"html_url"], @"");
        build.date = stringOr(item[@"published_at"], @"");
        build.prerelease = [item[@"prerelease"] boolValue];
        build.notes = stringOr(item[@"body"], @"");
        [builds addObject:build];
    }
    [builds sortUsingComparator:^NSComparisonResult(SGUpdateBuild *a, SGUpdateBuild *b) {
        return [b.date compare:a.date];
    }];
    return builds;
}

static void present(UIAlertController *sheet) {
    sheet.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
    UIViewController *host = SGTopController();
    UIPopoverPresentationController *popover = sheet.popoverPresentationController;
    if (popover) {
        popover.sourceView = host.view;
        popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
    }
    [host presentViewController:sheet animated:YES completion:nil];
}

static void tell(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    present(alert);
}

// The sideloaders' own links for "install this IPA": name, then the link with %@ for the IPA's address.
// FlareStore has no install link: it registers flarestore:// and flare://, but opening either with a path only
// brings it up, so it gets the IPA itself, through the share sheet its Share extension is in (shareIPA), or
// its own list, where the Taurus source has the build. Its entry's link is the app's bare one.
static NSString *const kFlareStore = @"FlareStore";

static NSArray<NSArray<NSString *> *> *installers(void) {
    return @[@[kFlareStore, @"flarestore://"],
             @[@"SideStore", @"sidestore://install?url=%@"],
             @[@"AltStore", @"altstore://install?url=%@"],
             @[@"Feather", @"feather://install/%@"],
             @[@"ESign", @"esign://install?url=%@"]];
}

static NSString *encoded(NSString *url) {
    NSMutableCharacterSet *allowed = [NSCharacterSet.URLQueryAllowedCharacterSet mutableCopy];
    [allowed removeCharactersInString:@"&=?+#"];
    return [url stringByAddingPercentEncodingWithAllowedCharacters:allowed] ?: url;
}

#pragma mark - the IPA through the share sheet

// The download under way, so a second one is not started over it.
static NSURLSessionDownloadTask *sg_download;

static NSString *sizeOf(int64_t bytes) {
    return [NSByteCountFormatter stringFromByteCount:MAX(0, bytes) countStyle:NSByteCountFormatterCountStyleFile];
}

// The IPA downloaded into the app's temporary folder and handed to the share sheet, where FlareStore's Share
// extension, "Open in" any sideloader that takes .ipa files, or Files take it. GitHub's asset link redirects to
// its storage, which the session follows. One download at a time; an earlier IPA left behind goes first.
static void shareIPA(SGUpdateBuild *build) {
    if (sg_download) return;
    NSURL *source = [NSURL URLWithString:build.ipa];
    if (!source) return;
    NSString *name = [NSString stringWithFormat:@"Taurus-%@.ipa", build.version];
    NSURL *folder = [NSURL fileURLWithPath:NSTemporaryDirectory() isDirectory:YES];
    NSFileManager *files = NSFileManager.defaultManager;
    for (NSURL *old in [files contentsOfDirectoryAtURL:folder includingPropertiesForKeys:nil options:0 error:NULL]) {
        if ([old.lastPathComponent hasPrefix:@"Taurus-"] && [old.pathExtension isEqualToString:@"ipa"]) [files removeItemAtURL:old error:NULL];
    }
    NSURL *target = [folder URLByAppendingPathComponent:name];

    UIAlertController *progress = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Downloading Taurus %@", build.version]
                                                                      message:@"Starting…" preferredStyle:UIAlertControllerStyleAlert];
    __block NSTimer *ticker = nil;
    __block BOOL cancelled = NO;
    [progress addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        cancelled = YES;
        [ticker invalidate];
        [sg_download cancel];
    }]];

    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest = 60;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    __weak UIAlertController *weakProgress = progress;
    sg_download = [session downloadTaskWithURL:source completionHandler:^(NSURL *location, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        NSError *moveError = nil;
        BOOL saved = NO;
        if (location && !error && status >= 200 && status < 300) {
            [NSFileManager.defaultManager removeItemAtURL:target error:NULL];
            saved = [NSFileManager.defaultManager moveItemAtURL:location toURL:target error:&moveError];
        }
        [session finishTasksAndInvalidate];
        dispatch_async(dispatch_get_main_queue(), ^{
            [ticker invalidate];
            sg_download = nil;
            if (cancelled) return;
            void (^next)(void) = ^{
                if (!saved) {
                    SGLog(@"update: download of %@ failed (%ld, %@)", build.version, (long)status, error.localizedDescription ?: moveError.localizedDescription);
                    UIPasteboard.generalPasteboard.string = build.ipa;
                    tell(@"Download failed", [NSString stringWithFormat:@"%@ The IPA's link is copied: paste it into your sideloader instead.",
                                              error.localizedDescription ?: @"GitHub did not send the IPA."]);
                    return;
                }
                SGLog(@"update: %@ downloaded, sharing it", name);
                UIActivityViewController *share = [[UIActivityViewController alloc] initWithActivityItems:@[target] applicationActivities:nil];
                share.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
                UIViewController *host = SGTopController();
                UIPopoverPresentationController *popover = share.popoverPresentationController;
                if (popover) {
                    popover.sourceView = host.view;
                    popover.sourceRect = (CGRect){CGPointMake(CGRectGetMidX(host.view.bounds), CGRectGetMidY(host.view.bounds)), CGSizeZero};
                }
                [host presentViewController:share animated:YES completion:nil];
            };
            UIAlertController *shown = weakProgress;
            if (shown.presentingViewController) [shown dismissViewControllerAnimated:YES completion:next];
            else next();
        });
    }];
    NSURLSessionDownloadTask *task = sg_download;
    ticker = [NSTimer scheduledTimerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *timer) {
        int64_t got = task.countOfBytesReceived, total = task.countOfBytesExpectedToReceive;
        weakProgress.message = total > 0
            ? [NSString stringWithFormat:@"%.0f %% · %@ of %@", 100.0 * got / total, sizeOf(got), sizeOf(total)]
            : (got > 0 ? sizeOf(got) : @"Starting…");
    }];
    present(progress);
    [task resume];
    SGLog(@"update: downloading %@ to share it", build.version);
}

static void installWith(NSArray<NSString *> *installer, SGUpdateBuild *build) {
    BOOL inPath = [installer[1] rangeOfString:@"?url="].location == NSNotFound;
    NSString *link = [installer[1] stringByReplacingOccurrencesOfString:@"%@" withString:inPath ? build.ipa : encoded(build.ipa)];
    NSURL *url = [NSURL URLWithString:link];
    SGLog(@"update: installing %@ with %@", build.version, installer[0]);
    void (^failed)(void) = ^{
        UIPasteboard.generalPasteboard.string = build.ipa;
        tell([NSString stringWithFormat:@"%@ did not open", installer[0]],
             @"It may not be on this phone, or not take install links. The IPA's link is copied: paste it into your sideloader.");
    };
    if (!url) { failed(); return; }
    void (^opened)(void) = ^{
        [NSUserDefaults.standardUserDefaults setObject:installer[0] forKey:kInstallerKey];
    };
    if (![installer[0] isEqualToString:kFlareStore]) {
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
            if (success) opened();
            else failed();
        }];
        return;
    }
    // FlareStore: the IPA through the share sheet, or FlareStore opened on its own list.
    NSString *message = @"Download sends the IPA to FlareStore: choose FlareStore in the share sheet (scroll the apps "
                         "row or tap More), and it installs it over this app, keeping your data and settings.\n\n"
                         "Or open FlareStore: with the Taurus source added, the update is in its list. The IPA's link is "
                         "copied as well, for Import from URL.";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Taurus %@ with FlareStore", build.version]
                                                                   message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Download and share" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        opened();
        shareIPA(build);
    }]];
    alert.preferredAction = alert.actions.lastObject;
    [alert addAction:[UIAlertAction actionWithTitle:@"Open FlareStore" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string = build.ipa;
        [UIApplication.sharedApplication openURL:url options:@{} completionHandler:^(BOOL success) {
            if (success) opened();
            else failed();
        }];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    present(alert);
}

static void chooseInstaller(SGUpdateBuild *build) {
    NSString *message = [NSString stringWithFormat:@"Taurus %@ goes to your sideloader, which installs it over this "
                         "app as an update: your data and the mod's settings stay.", build.version];
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"Install with" message:message
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSString *last = [NSUserDefaults.standardUserDefaults stringForKey:kInstallerKey];
    NSMutableArray<NSArray<NSString *> *> *ordered = [installers() mutableCopy];
    for (NSArray<NSString *> *installer in installers()) {
        if ([installer[0] isEqualToString:last]) {
            [ordered removeObject:installer];
            [ordered insertObject:installer atIndex:0];
        }
    }
    for (NSArray<NSString *> *installer in ordered) {
        NSString *title = [installer[0] isEqualToString:last] ? [installer[0] stringByAppendingString:@" (last used)"] : installer[0];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            installWith(installer, build);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Download and share the IPA" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        shareIPA(build);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Copy the IPA's link" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        UIPasteboard.generalPasteboard.string = build.ipa;
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Open the release page" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        SGOpenURL(build.page);
    }]];
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    present(sheet);
}

static NSString *kindOf(SGUpdateBuild *build) {
    return build.prerelease ? @"Pre-release" : @"Release";
}

static NSString *dayOf(SGUpdateBuild *build) {
    return build.date.length >= 10 ? [build.date substringToIndex:10] : @"";
}

// Every build to pick from, to install a newer one, the same again or an older one.
static void chooseBuild(NSArray<SGUpdateBuild *> *builds) {
    NSString *current = @(SG_VERSION);
    UIAlertController *sheet = [UIAlertController alertControllerWithTitle:@"All versions"
                                                                   message:[NSString stringWithFormat:@"You have Taurus %@.", current]
                                                            preferredStyle:UIAlertControllerStyleActionSheet];
    NSUInteger shown = 0;
    for (SGUpdateBuild *build in builds) {
        if (shown++ == 10) break;
        NSString *mark = [build.version isEqualToString:current] ? @" · installed" : (isNewer(build.version, current) ? @" · new" : @"");
        NSString *title = [NSString stringWithFormat:@"%@ · %@ · %@%@", build.version, kindOf(build), dayOf(build), mark];
        [sheet addAction:[UIAlertAction actionWithTitle:title style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chooseInstaller(build);
        }]];
    }
    [sheet addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    present(sheet);
}

// A release's notes as an alert can show them: its changelog section without the heading of the version
// and the closing line about the IPA, lists as bullets, at most a screenful.
static NSString *readableNotes(NSString *notes) {
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    for (NSString *raw in [notes componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!line.length || [line hasPrefix:@"## "] || [line hasPrefix:@"Unsigned IPA"]) continue;
        if ([line hasPrefix:@"### "]) line = [@"\n" stringByAppendingString:[line substringFromIndex:4]];
        else if ([line hasPrefix:@"* "] || [line hasPrefix:@"- "]) line = [@"• " stringByAppendingString:[line substringFromIndex:2]];
        [lines addObject:line];
    }
    NSString *text = [[lines componentsJoinedByString:@"\n"] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length > 900 ? [[text substringToIndex:900] stringByAppendingString:@"…"] : text;
}

// What the search found: the newest build if it is newer than this one, with what it changes and a way to
// install it, or word that this is the newest; every build is a tap further either way.
static void showResult(NSArray<SGUpdateBuild *> *builds) {
    NSString *current = @(SG_VERSION);
    SGUpdateBuild *newest = nil;
    for (SGUpdateBuild *build in builds) {
        // A tag that names no version is offered under All versions, never as the update.
        if (!build.version.length || ![NSCharacterSet.decimalDigitCharacterSet characterIsMember:[build.version characterAtIndex:0]]) continue;
        if (!newest || isNewer(build.version, newest.version)) newest = build;
    }
    UIAlertController *alert;
    if (newest && isNewer(newest.version, current)) {
        SGLog(@"update: found %@ (%@), this build is %@", newest.version, kindOf(newest), current);
        NSString *notes = readableNotes(newest.notes);
        NSString *message = [NSString stringWithFormat:@"%@ from %@. You have Taurus %@.%@%@", kindOf(newest), dayOf(newest), current,
                             notes.length ? @"\n\n" : @"", notes];
        alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Taurus %@ is available", newest.version]
                                                    message:message preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"Install" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chooseInstaller(newest);
        }]];
        alert.preferredAction = alert.actions.lastObject;
        [alert addAction:[UIAlertAction actionWithTitle:@"All versions" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chooseBuild(builds);
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"Later" style:UIAlertActionStyleCancel handler:nil]];
    } else {
        SGLog(@"update: up to date at %@, the newest on GitHub is %@", current, newest.version ?: @"none");
        alert = [UIAlertController alertControllerWithTitle:@"You're up to date"
                                                    message:[NSString stringWithFormat:@"Taurus %@ is the newest build on GitHub, releases and pre-releases alike.", current]
                                             preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:@"All versions" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            chooseBuild(builds);
        }]];
        [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    }
    present(alert);
}

// GitHub can answer before an alert has finished coming up: the search shows at least this long, so it
// reads as a search rather than a flicker.
static const NSTimeInterval kSearchShownAtLeast = 0.8;

void SGSearchForUpdates(void) {
    UIAlertController *searching = [UIAlertController alertControllerWithTitle:@"Searching for updates…"
                                                                       message:@"Asking GitHub for Taurus releases and pre-releases."
                                                                preferredStyle:UIAlertControllerStyleAlert];
    __block BOOL canceled = NO;
    [searching addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:^(UIAlertAction *action) {
        canceled = YES;
    }]];
    present(searching);
    CFTimeInterval began = CACurrentMediaTime();

    NSURLSessionConfiguration *configuration = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    configuration.timeoutIntervalForRequest = 15;
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:kGitHubURL]
                                                           cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                       timeoutInterval:15];
    [request setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"];
    SGLog(@"update: searching GitHub for builds");
    [[[NSURLSession sessionWithConfiguration:configuration] dataTaskWithRequest:request
        completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        NSArray<SGUpdateBuild *> *builds = status == 200 ? buildsFrom(data) : nil;
        NSTimeInterval wait = MAX(0, kSearchShownAtLeast - (CACurrentMediaTime() - began));
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            if (canceled) return;
            void (^answer)(void) = ^{
                if (!builds) {
                    tell(@"Search for updates", [NSString stringWithFormat:@"GitHub could not be reached (%@).",
                         error.localizedDescription ?: [NSString stringWithFormat:@"HTTP %ld", (long)status]]);
                } else if (!builds.count) {
                    tell(@"Search for updates", @"There is no Taurus build on GitHub yet.");
                } else {
                    showResult(builds);
                }
            };
            if (searching.presentingViewController) [searching dismissViewControllerAnimated:YES completion:answer];
            else answer();
        });
    }] resume];
}
