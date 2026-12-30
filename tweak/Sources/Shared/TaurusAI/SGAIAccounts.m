#import <Security/Security.h>
#import "Core/SGCore.h"
#import "Shared/LyricsTranslation/LyricsTranslation.h"
#import "SGAIAccounts.h"

NSNotificationName const SGAIAccountsDidChangeNotification = @"spotifyglass.ai.accountsDidChange";

static NSString *sg_problems[SGAIProviderCount];
static BOOL sg_fetching[SGAIProviderCount];

static void changed(void) {
    [NSNotificationCenter.defaultCenter postNotificationName:SGAIAccountsDidChangeNotification object:nil];
}

static NSString *setting(NSString *what, SGAIProvider provider) {
    return [NSString stringWithFormat:@"spotifyglass.ai.%@.%@", what, SGAIProviderName(provider).lowercaseString];
}

static void store(id value, NSString *key) {
    if (value) [NSUserDefaults.standardUserDefaults setObject:value forKey:key];
    else [NSUserDefaults.standardUserDefaults removeObjectForKey:key];
}

#pragma mark - keys

static NSDictionary *keyQuery(SGAIProvider provider) {
    return @{(__bridge id)kSecClass: (__bridge id)kSecClassGenericPassword,
             (__bridge id)kSecAttrService: [@"Taurus." stringByAppendingString:SGAIProviderName(provider)], (__bridge id)kSecAttrAccount: @"api-key"};
}

// Gemini's is the one the lyrics are translated with.
static NSString *storedKey(SGAIProvider provider) {
    if (provider == SGAIProviderGemini) return SGGeminiKey();
    NSMutableDictionary *query = [keyQuery(provider) mutableCopy];
    query[(__bridge id)kSecReturnData] = @YES;
    query[(__bridge id)kSecMatchLimit] = (__bridge id)kSecMatchLimitOne;
    CFTypeRef data = NULL;
    if (SecItemCopyMatching((__bridge CFDictionaryRef)query, &data) != errSecSuccess || !data) return nil;
    NSString *key = [[NSString alloc] initWithData:(__bridge_transfer NSData *)data encoding:NSUTF8StringEncoding];
    return key.length ? key : nil;
}

static BOOL storeKey(SGAIProvider provider, NSString *key) {
    if (provider == SGAIProviderGemini) return SGGeminiSetKey(key);
    SecItemDelete((__bridge CFDictionaryRef)keyQuery(provider));
    if (!key.length) return YES;
    NSMutableDictionary *item = [keyQuery(provider) mutableCopy];
    item[(__bridge id)kSecValueData] = [key dataUsingEncoding:NSUTF8StringEncoding];
    item[(__bridge id)kSecAttrAccessible] = (__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly;
    OSStatus status = SecItemAdd((__bridge CFDictionaryRef)item, NULL);
    if (status != errSecSuccess) SGLog(@"taurus ai: the %@ key could not be kept (%d)", SGAIProviderName(provider), (int)status);
    return status == errSecSuccess;
}

BOOL SGAISignedIn(SGAIProvider provider) {
    return storedKey(provider) != nil;
}

#pragma mark - sending

// Keeps nothing on disk. `reply` comes on the main queue, with status 0 for no answer.
static void send(NSURLRequest *request, void (^reply)(id json, NSInteger status)) {
    static NSURLSession *session;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.ephemeralSessionConfiguration];
    });
    [[session dataTaskWithRequest:request completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = !error && [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 0;
        id json = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{ reply(json, status); });
    }] resume];
}

static void keepModels(SGAIProvider provider, NSArray<SGAIModelInfo *> *models) {
    store([models valueForKey:@"dictionary"], setting(@"models", provider));
    store(models ? NSDate.date : nil, setting(@"modelsAt", provider));
}

// `done` gets the status as well: only a key turned down is a reason not to keep it.
static void fetchList(SGAIProvider provider, NSString *key, void (^done)(NSArray<SGAIModelInfo *> *models, NSInteger status, NSString *problem)) {
    send(SGAIModelsRequest(provider, key), ^(id json, NSInteger status) {
        NSArray<SGAIModelInfo *> *models = status == 200 ? SGAIModelsIn(provider, json) : nil;
        NSString *problem = nil;
        if (!models) SGAIAnswerIn(provider, json, status, &problem);
        else if (!models.count) problem = [NSString stringWithFormat:@"This key may use none of the %@ models Taurus AI can work with.", SGAIProviderName(provider)];
        SGLog(@"taurus ai: %@ models: %ld, %lu", SGAIProviderName(provider), (long)status, (unsigned long)models.count);
        done(models, status, problem);
    });
}

static void fetchModels(SGAIProvider provider, NSString *key, void (^done)(NSArray<SGAIModelInfo *> *models, NSInteger status, NSString *problem)) {
    NSURLRequest *first = SGAIKeyRequest(provider, key);
    if (!first) {
        fetchList(provider, key, done);
        return;
    }
    send(first, ^(id json, NSInteger status) {
        if (status == 200) {
            fetchList(provider, key, done);
            return;
        }
        NSString *problem = nil;
        SGAIAnswerIn(provider, json, status, &problem);
        done(nil, status, problem);
    });
}

void SGAISignIn(SGAIProvider provider, NSString *pasted, void (^done)(BOOL kept, NSString *problem)) {
    NSString *key = SGAICleanKey(pasted);
    if (!key) {
        done(NO, @"That is no key. Copy the whole key and paste it again.");
        return;
    }
    NSInteger other = SGAIProviderOfKey(key);
    if (other != NSNotFound && other != provider) {
        done(NO, [NSString stringWithFormat:@"This looks like a key for %@, not for %@.", SGAIProviderName(other), SGAIProviderName(provider)]);
        return;
    }
    fetchModels(provider, key, ^(NSArray<SGAIModelInfo *> *models, NSInteger status, NSString *problem) {
        // Unreached, it may well be right: it is kept and the models follow later.
        if (!models.count && status != 0 && status != 429 && status < 500) {
            done(NO, problem);
            return;
        }
        if (!storeKey(provider, key)) {
            done(NO, @"iOS could not keep the key in the Keychain.");
            return;
        }
        sg_problems[provider] = nil;
        store(nil, setting(@"model", provider));
        keepModels(provider, models);
        changed();
        done(YES, models ? nil : problem);
    });
}

void SGAISignOut(SGAIProvider provider) {
    storeKey(provider, nil);
    sg_problems[provider] = nil;
    store(nil, setting(@"model", provider));
    keepModels(provider, nil);
    changed();
}

#pragma mark - models

NSArray<SGAIModelInfo *> *SGAIModels(SGAIProvider provider) {
    NSMutableArray<SGAIModelInfo *> *models = [NSMutableArray array];
    for (id entry in [NSUserDefaults.standardUserDefaults arrayForKey:setting(@"models", provider)]) {
        SGAIModelInfo *model = [SGAIModelInfo modelWithDictionary:entry];
        if (model) [models addObject:model];
    }
    return models;
}

void SGAIRefreshModels(SGAIProvider provider, BOOL now) {
    NSString *key = storedKey(provider);
    NSDate *at = [NSUserDefaults.standardUserDefaults objectForKey:setting(@"modelsAt", provider)];
    BOOL fresh = [at isKindOfClass:NSDate.class] && fabs(at.timeIntervalSinceNow) < 24 * 60 * 60;
    if (!key || sg_fetching[provider] || (fresh && !now)) return;
    sg_fetching[provider] = YES;
    fetchModels(provider, key, ^(NSArray<SGAIModelInfo *> *models, NSInteger status, NSString *problem) {
        sg_fetching[provider] = NO;
        if (![storedKey(provider) isEqualToString:key]) return;
        if (models.count) keepModels(provider, models);
        if (status != 0) sg_problems[provider] = problem;
        changed();
    });
}

NSString *SGAIPickedModel(SGAIProvider provider) {
    return [NSUserDefaults.standardUserDefaults stringForKey:setting(@"model", provider)];
}

void SGAIPickModel(SGAIProvider provider, NSString *identifier) {
    store(identifier, setting(@"model", provider));
    changed();
}

NSString *SGAILastProblem(SGAIProvider provider) {
    return sg_problems[provider];
}

#pragma mark - asking

static void askOne(SGAIProvider provider, NSString *prompt, NSDictionary *schema, BOOL large, void (^done)(id json, NSString *problem)) {
    NSString *key = storedKey(provider), *picked = SGAIPickedModel(provider);
    NSArray<SGAIModelInfo *> *models = SGAIModels(provider);
    SGAIRefreshModels(provider, NO);
    if (!models.count && provider == SGAIProviderGemini) {
        // A key from before there was a list: the name that follows each Flash release.
        models = @[[SGAIModelInfo modelWithDictionary:@{@"id": @"gemini-flash-latest", @"name": @"Gemini Flash", @"tier": @(SGAITierSmall), @"effort": @YES}]];
    }
    if (!models.count && provider == SGAIProviderOpenRouter) models = SGAIModelsIn(provider, @{@"data": @[]});
    SGAIModelInfo *model = SGAIModelToUse(models, picked, large);
    if (!key || !model) {
        done(nil, key ? @"The models are not known yet." : @"No key is set.");
        return;
    }
    // A large model the key has no quota for, or one that is gone, leaves the message to the small one. A picked one is
    // the listener's choice and stands alone, but for a free one, which comes and goes: any other of them will do.
    BOOL free = provider == SGAIProviderOpenRouter;
    SGAIModelInfo *spare = !free && [model.identifier isEqualToString:picked] ? nil : SGAIModelToUse(models, nil, NO);
    if (spare == model) spare = nil;

    __block void (^asking)(SGAIModelInfo *, BOOL);
    asking = ^(SGAIModelInfo *asked, BOOL plain) {
        send(SGAIAskRequest(provider, key, asked, prompt, schema, large, plain), ^(id reply, NSInteger status) {
            NSString *problem = nil;
            id json = SGAIAnswerIn(provider, reply, status, &problem);
            SGLog(@"taurus ai: %@%@: %ld%@", asked.identifier, plain ? @", plain" : @"", (long)status, json ? @"" : [@", " stringByAppendingString:problem ?: @"no answer"]);
            if (!json && status == 400 && asked.effort && !plain) {
                asking(asked, YES);
                return;
            }
            BOOL again = !json && status != 0 && status != 401;
            if (again && spare && asked != spare) {
                asking(spare, NO);
                return;
            }
            // Asked once more it is another free model that answers.
            if (again && free && !plain) {
                asking(asked, YES);
                return;
            }
            asking = nil;
            sg_problems[provider] = json ? nil : problem;
            changed();
            done(json, problem);
        });
    };
    asking(model, NO);
}

void SGAIAsk(SGAIProvider provider, NSString *prompt, NSDictionary *schema, BOOL large, void (^done)(id json, NSString *problem)) {
    askOne(provider, prompt, schema, large, ^(id json, NSString *problem) {
        if (json || provider == SGAIProviderOpenRouter || !SGAISignedIn(SGAIProviderOpenRouter)) {
            done(json, problem);
            return;
        }
        SGLog(@"taurus ai: OpenRouter steps in for %@", SGAIProviderName(provider));
        askOne(SGAIProviderOpenRouter, prompt, schema, large, done);
    });
}
