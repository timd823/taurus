#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Settings/SGPageStyle.h"
#import "SGAIAccounts.h"
#import "SGAIModel.h"
#import "SGAIOpenRouter.h"

static UIViewController *accountPage(SGAIProvider provider);

NSString *SGAIAccountsTitle(void) {
    return [NSLocale.preferredLanguages.firstObject hasPrefix:@"de"] ? @"Mit anderer AI anmelden" : @"Sign in with another AI";
}

static void tell(NSString *title, NSString *message) {
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:title message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

// Which model reads what, on Automatic.
static NSString *modelNamed(SGAIProvider provider, BOOL large) {
    return SGAIModelToUse(SGAIModels(provider), nil, large).name;
}

// Another company's, signed in to and picked.
static BOOL otherInUse(SGAIProvider provider) {
    NSInteger picked = SGInt(SGKeyAIBrain, SGAIBrainAutomatic);
    for (NSInteger i = 0; i < SGAIProviderCount; i++) {
        if (i != provider && SGAIBrainOf(i) == picked && SGAISignedIn(i)) return YES;
    }
    return NO;
}

#pragma mark - signing in

static void signIn(SGAIProvider provider, NSString *key) {
    NSString *name = SGAIProviderName(provider);
    UIAlertController *wait = [UIAlertController alertControllerWithTitle:@"Signing in…" message:[NSString stringWithFormat:@"Asking %@ which models you can use.", name]
                                                           preferredStyle:UIAlertControllerStyleAlert];
    [SGTopController() presentViewController:wait animated:YES completion:^{
        SGAISignIn(provider, key, ^(BOOL kept, NSString *problem) {
            // Signed in to be used: it reads the messages from now on. OpenRouter leaves that to one that already does.
            BOOL spare = provider == SGAIProviderOpenRouter && otherInUse(provider);
            if (kept && !spare) SGSetInt(SGKeyAIBrain, SGAIBrainOf(provider));
            if (kept) [NSNotificationCenter.defaultCenter postNotificationName:SGAIAccountsDidChangeNotification object:nil];
            [wait dismissViewControllerAnimated:YES completion:^{
                if (!kept) {
                    tell(@"Not signed in", problem);
                } else if (problem) {
                    tell(@"Key saved", [problem stringByAppendingString:@" The models are fetched as soon as it answers."]);
                } else if (provider == SGAIProviderOpenRouter) {
                    tell(@"Signed in to OpenRouter", spare ? @"It answers whenever the AI you use now fails, with a free model it picks by itself."
                                                           : @"Taurus AI now uses its free models and picks one by itself for each message.");
                } else {
                    tell([@"Signed in to " stringByAppendingString:name],
                         [NSString stringWithFormat:@"%lu models found. Taurus AI takes %@ for simple messages and %@ for harder ones. You can pick another under Model.",
                                                    (unsigned long)SGAIModels(provider).count, modelNamed(provider, NO), modelNamed(provider, YES)]);
                }
            }];
        });
    }];
}

static void askForKey(SGAIProvider provider) {
    NSString *name = SGAIProviderName(provider);
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[name stringByAppendingString:@" API key"]
        message:[NSString stringWithFormat:@"What you type in Taurus AI is then sent to %@ on this key. The key stays in this iPhone's Keychain.", SGAIProviderCompany(provider)]
        preferredStyle:UIAlertControllerStyleAlert];
    __weak UIAlertController *weakAlert = alert;
    UIAlertAction *save = [UIAlertAction actionWithTitle:@"Sign in" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
        signIn(provider, weakAlert.textFields.firstObject.text);
    }];
    save.enabled = NO;
    __weak UIAlertAction *weakSave = save;
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.placeholder = @"API key";
        field.secureTextEntry = YES;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
        __weak UITextField *weakField = field;   // the field keeps its actions, and the alert both
        [field addAction:[UIAction actionWithHandler:^(UIAction *action) {
            weakSave.enabled = SGAICleanKey(weakField.text) != nil;
        }] forControlEvents:UIControlEventEditingChanged];
    }];
    // iOS asks once whether Spotify may read what was copied, and only when this is tapped.
    if (UIPasteboard.generalPasteboard.hasStrings) {
        [alert addAction:[UIAlertAction actionWithTitle:@"Paste and sign in" style:UIAlertActionStyleDefault handler:^(UIAlertAction *action) {
            signIn(provider, UIPasteboard.generalPasteboard.string);
        }]];
    }
    [alert addAction:save];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

static void signInFree(void) {
    SGAIOpenRouterSignIn(^(NSString *key, NSString *problem) {
        if (key) signIn(SGAIProviderOpenRouter, key);
        else if (problem) tell(@"Not signed in", problem);
    });
}

static void askToSignOut(SGAIProvider provider) {
    NSString *name = SGAIProviderName(provider);
    NSString *message = provider == SGAIProviderGemini ? @"The key is removed from this iPhone. Translating lyrics with Gemini stops too." : @"The key is removed from this iPhone.";
    UIAlertController *alert = [UIAlertController alertControllerWithTitle:[NSString stringWithFormat:@"Sign out of %@?", name] message:message preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"Sign out" style:UIAlertActionStyleDestructive handler:^(UIAlertAction *action) {
        SGAISignOut(provider);
        if (SGInt(SGKeyAIBrain, SGAIBrainAutomatic) == SGAIBrainOf(provider)) SGSetInt(SGKeyAIBrain, SGAIBrainAutomatic);
        [NSNotificationCenter.defaultCenter postNotificationName:SGAIAccountsDidChangeNotification object:nil];
    }]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel" style:UIAlertActionStyleCancel handler:nil]];
    [SGTopController() presentViewController:alert animated:YES completion:nil];
}

#pragma mark - the pages

// Follows the accounts while it is open. One with a provider also asks for the key once the listener is back from the
// page they make it on.
@interface SGAIAccountsPageController : SGModPage
@property (nonatomic) NSInteger provider;   // NSNotFound for the list of them
@property (nonatomic) BOOL awaitsKey;
@end

@implementation SGAIAccountsPageController

- (void)viewDidLoad {
    [super viewDidLoad];
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self selector:@selector(refreshVisibility) name:SGAIAccountsDidChangeNotification object:nil];
    [center addObserver:self selector:@selector(cameBack) name:UIApplicationDidBecomeActiveNotification object:nil];
    if (_provider != NSNotFound) SGAIRefreshModels((SGAIProvider)_provider, NO);
}

- (void)cameBack {
    if (!_awaitsKey || !self.viewIfLoaded.window) return;
    _awaitsKey = NO;
    if (!SGAISignedIn((SGAIProvider)_provider) && !self.presentedViewController) askForKey((SGAIProvider)_provider);
}

@end

static SGAIAccountsPageController *page(NSString *title, NSString *intro, NSArray<SGModSection *> *sections, NSInteger provider) {
    SGAIAccountsPageController *made = [[SGAIAccountsPageController alloc] initWithTitle:title intro:intro sections:sections footer:nil];
    made.provider = provider;
    return made;
}

static UIViewController *modelsPage(SGAIProvider provider) {
    SGModRow *(^choice)(NSString *, NSString *, NSString *) = ^SGModRow *(NSString *title, NSString *subtitle, NSString *identifier) {
        return SGStatActionRow(title, subtitle, ^NSString *{
            NSString *picked = SGAIPickedModel(provider);
            return picked == identifier || [picked isEqualToString:identifier] ? @"✓" : @"";
        }, ^{ SGAIPickModel(provider, identifier); });
    };
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    for (SGAIModelInfo *model in SGAIModels(provider)) if (![model.identifier isEqualToString:SGAIFreeModel]) [rows addObject:choice(model.name, [model.name isEqualToString:model.identifier] ? nil : model.identifier, model.identifier)];
    BOOL free = provider == SGAIProviderOpenRouter;
    SGModRow *automatic = choice(@"Automatic", free ? @"OpenRouter picks a free model for each message" : [NSString stringWithFormat:@"%@ for simple messages, %@ for harder ones", modelNamed(provider, NO) ?: @"A small model", modelNamed(provider, YES) ?: @"a large one"], nil);
    return page(@"Model", nil, @[
        SGNotedSection(nil, @[automatic], free ? @"The one to take: a free model can be busy or gone, and then another one answers." : @"A harder message is a question, a long sentence, or one with several wishes at once, like \"German rap from the 2010s without Capital Bra\"."),
        SGNotedSection(free ? @"Free models" : @"Your models", rows, free ? @"When the one you pick does not answer, Automatic takes over." : @"What this key may use, as the company lists it. A large model costs more per message."),
    ], NSNotFound);
}

static UIViewController *accountPage(SGAIProvider provider) {
    NSString *name = SGAIProviderName(provider);
    BOOL (^signedIn)(void) = ^BOOL { return SGAISignedIn(provider); };
    BOOL (^signedOut)(void) = ^BOOL { return !SGAISignedIn(provider); };
    __block __weak SGAIAccountsPageController *weakPage;
    SGModRow *login = SGActionRow(@"Sign in for free", @"Opens OpenRouter. The key comes by itself", ^{ signInFree(); });
    login.visible = ^BOOL { return provider == SGAIProviderOpenRouter && !SGAISignedIn(provider); };

    SGModRow *get = SGActionRow(@"Get a key", [NSString stringWithFormat:@"Opens %@ in Safari. Make a key, copy it and come back", SGAIProviderKeyPage(provider).host], ^{
        weakPage.awaitsKey = YES;
        [UIApplication.sharedApplication openURL:SGAIProviderKeyPage(provider) options:@{} completionHandler:nil];
    });
    get.visible = ^BOOL { return provider != SGAIProviderOpenRouter && !SGAISignedIn(provider); };
    SGModRow *enter = SGActionRow(@"Enter a key", @"If you have one already", ^{ askForKey(provider); });
    enter.visible = signedOut;

    SGModRow *failed = SGWarningRow(@"The last request failed", @"Tap to see why", ^{ tell(name, SGAILastProblem(provider)); });
    failed.visible = ^BOOL { return SGAISignedIn(provider) && SGAILastProblem(provider) != nil; };
    SGModRow *use = SGActionRow(@"Use for Taurus AI", @"Something else reads your messages now", ^{
        SGSetInt(SGKeyAIBrain, SGAIBrainOf(provider));
        [NSNotificationCenter.defaultCenter postNotificationName:SGAIAccountsDidChangeNotification object:nil];
    });
    use.visible = ^BOOL { return SGAISignedIn(provider) && SGInt(SGKeyAIBrain, SGAIBrainAutomatic) != SGAIBrainOf(provider); };
    SGModRow *model = SGPageRow(@"Model", ^UIViewController *{ return modelsPage(provider); });
    model.value = ^NSString *{
        NSString *picked = SGAIPickedModel(provider);
        SGAIModelInfo *found = picked ? SGAIModelToUse(SGAIModels(provider), picked, NO) : nil;
        return [found.identifier isEqualToString:picked] ? found.name : @"Automatic";
    };
    model.visible = signedIn;
    SGModRow *manage = SGLinkRow(@"Manage your keys", SGAIProviderKeyPage(provider).host, SGAIProviderKeyPage(provider).absoluteString);
    manage.visible = signedIn;
    SGModRow *leave = SGActionRow(@"Sign out", nil, ^{ askToSignOut(provider); });
    leave.visible = signedIn;

    SGAIAccountsPageController *made = page(name, nil, @[
        SGNotedSection(nil, @[SGWithSymbol(login, @"person.crop.circle.badge.checkmark"), SGWithSymbol(get, @"safari"), SGWithSymbol(enter, @"key"), failed, SGWithSymbol(use, @"brain"), SGWithSymbol(model, @"cpu"), SGWithSymbol(manage, @"key"), SGWithSymbol(leave, @"rectangle.portrait.and.arrow.right")],
                       SGAIProviderKeyNote(provider)),
    ], provider);
    weakPage = made;
    return made;
}

UIViewController *SGAIAccountsPage(void) {
    NSMutableArray<SGModRow *> *rows = [NSMutableArray array];
    NSArray<NSString *> *symbols = @[@"bubble.left.and.bubble.right", @"asterisk", @"sparkle", @"bolt", @"gift"];
    // The free one first.
    for (NSNumber *each in @[@(SGAIProviderOpenRouter), @(SGAIProviderChatGPT), @(SGAIProviderClaude), @(SGAIProviderGemini), @(SGAIProviderGrok)]) {
        NSInteger i = each.integerValue;
        SGModRow *row = SGPageRow(SGAIProviderName(i), ^UIViewController *{ return accountPage(i); });
        row.value = ^NSString *{ return !SGAISignedIn(i) ? @"Off" : SGInt(SGKeyAIBrain, SGAIBrainAutomatic) == SGAIBrainOf(i) ? @"In use" : @"Signed in"; };
        if (i == SGAIProviderOpenRouter) row.subtitle = @"Free, about 50 messages a day";
        [rows addObject:SGWithSymbol(row, symbols[(NSUInteger)i])];
    }
    return page(SGAIAccountsTitle(), nil, @[SGNotedSection(nil, rows, @"With an account of yours a large language model reads what you type, and can answer questions too. "
                                                                      @"What you type then goes to that company. The songs still come from Spotify, and without an account Taurus AI works as before. Signed in to OpenRouter too, it answers whenever the one you use fails.")], NSNotFound);
}
