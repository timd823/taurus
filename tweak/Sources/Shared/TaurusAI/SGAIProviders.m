#import "SGAIProviders.h"

@implementation SGAIModelInfo

- (NSDictionary *)dictionary {
    return @{@"id": _identifier ?: @"", @"name": _name ?: @"", @"tier": @(_tier), @"rank": @(_rank), @"effort": @(_effort)};
}

+ (instancetype)modelWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSString *identifier = dictionary[@"id"], *name = dictionary[@"name"];
    if (![identifier isKindOfClass:NSString.class] || !identifier.length || ![name isKindOfClass:NSString.class]) return nil;
    SGAIModelInfo *model = [self new];
    model.identifier = identifier;
    model.name = name.length ? name : identifier;
    model.tier = [dictionary[@"tier"] integerValue];
    model.rank = [dictionary[@"rank"] doubleValue];
    model.effort = [dictionary[@"effort"] boolValue];
    return model;
}

@end

#pragma mark - the five of them

NSString *SGAIProviderName(SGAIProvider provider) {
    return @[@"ChatGPT", @"Claude", @"Gemini", @"Grok", @"OpenRouter"][(NSUInteger)provider];
}

NSString *SGAIProviderCompany(SGAIProvider provider) {
    return @[@"OpenAI", @"Anthropic", @"Google", @"xAI", @"OpenRouter"][(NSUInteger)provider];
}

NSURL *SGAIProviderKeyPage(SGAIProvider provider) {
    return [NSURL URLWithString:@[@"https://platform.openai.com/api-keys", @"https://platform.claude.com/keys/api-keys", @"https://aistudio.google.com/apikey", @"https://console.x.ai/team/default/api-keys", @"https://openrouter.ai/settings/keys"][(NSUInteger)provider]];
}

NSString *SGAIProviderKeyNote(SGAIProvider provider) {
    return @[@"A key is made on OpenAI's developer page, with your OpenAI account. It is paid for by use there; a ChatGPT Plus or Pro plan does not cover it.",
             @"A key is made in the Claude Console, with an account of its own. It is paid for by use there; a Claude Pro plan does not cover it, some larger plans include credit for it.",
             @"A key is made in Google AI Studio, with your Google account. Google has a free amount for some models. The lyrics' translation uses the same key.",
             @"A key is made in the xAI Console, with your xAI account. It is paid for by use there; a SuperGrok or X Premium plan does not cover it.",
             (@"OpenRouter has free models of many companies. Without paying you get about 50 requests a day, and nothing here ever takes a model that costs money. "
             @"What you type goes to OpenRouter and to whoever runs the free model, who may keep it to train models. "
             @"If you use another AI and it fails, OpenRouter answers in its place.")][(NSUInteger)provider];
}

NSString *SGAICleanKey(NSString *pasted) {
    NSMutableCharacterSet *around = [NSMutableCharacterSet whitespaceAndNewlineCharacterSet];
    [around addCharactersInString:@"\"'“”„‘’`"];
    NSString *key = [pasted stringByTrimmingCharactersInSet:around];
    // One line of what a key is made of: anything else would break the header it goes into.
    for (NSUInteger i = 0; i < key.length; i++) {
        unichar c = [key characterAtIndex:i];
        if (c <= 32 || c >= 127) return nil;
    }
    return key.length ? key : nil;
}

NSInteger SGAIProviderOfKey(NSString *key) {
    if ([key hasPrefix:@"sk-or-"]) return SGAIProviderOpenRouter;
    if ([key hasPrefix:@"sk-ant-"]) return SGAIProviderClaude;
    if ([key hasPrefix:@"sk-"]) return SGAIProviderChatGPT;
    if ([key hasPrefix:@"xai-"]) return SGAIProviderGrok;
    if ([key hasPrefix:@"AIza"]) return SGAIProviderGemini;
    return NSNotFound;
}

static NSString *base(SGAIProvider provider) {
    return @[@"https://api.openai.com/v1", @"https://api.anthropic.com/v1", @"https://generativelanguage.googleapis.com/v1beta", @"https://api.x.ai/v1", @"https://openrouter.ai/api/v1"][(NSUInteger)provider];
}

static NSMutableURLRequest *requestTo(SGAIProvider provider, NSString *key, NSString *path) {
    NSMutableURLRequest *request = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:[base(provider) stringByAppendingString:path]]];
    request.timeoutInterval = 20;
    switch (provider) {
        case SGAIProviderChatGPT:
        case SGAIProviderGrok:
        case SGAIProviderOpenRouter:
            [request setValue:[@"Bearer " stringByAppendingString:key] forHTTPHeaderField:@"Authorization"];
            break;
        case SGAIProviderClaude:
            [request setValue:key forHTTPHeaderField:@"x-api-key"];
            [request setValue:@"2026-10-21" forHTTPHeaderField:@"anthropic-version"];
            break;
        case SGAIProviderGemini:
            [request setValue:key forHTTPHeaderField:@"x-goog-api-key"];
            break;
    }
    return request;
}

#pragma mark - models

NSString *const SGAIFreeModel = @"openrouter/free";

NSMutableURLRequest *SGAIKeyRequest(SGAIProvider provider, NSString *key) {
    return provider == SGAIProviderOpenRouter ? requestTo(provider, key, @"/key") : nil;
}

NSMutableURLRequest *SGAIModelsRequest(SGAIProvider provider, NSString *key) {
    return requestTo(provider, key, @[@"/models", @"/models?limit=1000", @"/models?pageSize=1000", @"/models", @"/models"][(NSUInteger)provider]);
}

static NSString *textOf(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSDictionary *mapOf(id value) {
    return [value isKindOfClass:NSDictionary.class] ? value : nil;
}

static NSArray *listOf(id value) {
    return [value isKindOfClass:NSArray.class] ? value : nil;
}

static BOOL hasAny(NSArray<NSString *> *parts, NSString *words) {
    for (NSString *word in [words componentsSeparatedByString:@","]) {
        if ([parts containsObject:word]) return YES;
    }
    return NO;
}

static BOOL matches(NSString *text, NSString *pattern) {
    return [text rangeOfString:pattern options:NSRegularExpressionSearch].location != NSNotFound;
}

// "gpt-6-luna" is "GPT-6 Luna".
static NSString *spelled(NSArray<NSString *> *parts) {
    NSMutableString *name = [NSMutableString stringWithString:[parts[0] isEqualToString:@"gpt"] ? @"GPT" : parts[0]];
    for (NSUInteger i = 1; i < parts.count; i++) {
        BOOL number = i == 1 && [parts[0] isEqualToString:@"gpt"];
        [name appendFormat:@"%@%@", number ? @"-" : @" ", number ? parts[i] : parts[i].capitalizedString];
    }
    return name;
}

static SGAIModelInfo *openAIModel(NSDictionary *entry) {
    NSString *identifier = textOf(entry[@"id"]);
    // Chat models that can hold to a schema, by their moving names: a dated one is a copy of one of them.
    if (!identifier || !matches(identifier, @"^(gpt-([5-9]|[1-9][0-9])|gpt-4o|gpt-4\\.1|o[3-9])") || matches(identifier, @"-[0-9]{4}-[0-9]{2}-[0-9]{2}$|-[0-9]{4}$")) return nil;
    NSArray<NSString *> *parts = [identifier componentsSeparatedByString:@"-"];
    if (hasAny(parts, @"audio,realtime,image,tts,transcribe,search,live,instruct,embedding,moderation,chat,research,oss,cyber,bio")) return nil;
    SGAIModelInfo *model = [SGAIModelInfo new];
    model.identifier = identifier;
    model.name = spelled(parts);
    model.rank = [entry[@"created"] respondsToSelector:@selector(doubleValue)] ? [entry[@"created"] doubleValue] : 0;
    BOOL old = [identifier hasPrefix:@"gpt-4"];
    model.effort = !old && ![parts containsObject:@"pro"];
    if ([parts containsObject:@"pro"] || [parts containsObject:@"codex"] || [parts containsObject:@"preview"] || [parts[0] hasPrefix:@"o"]) model.tier = SGAITierOther;
    else if (hasAny(parts, @"luna,mini,nano")) model.tier = SGAITierSmall;
    else if ([parts containsObject:@"terra"]) model.tier = SGAITierMiddle;
    else model.tier = SGAITierLarge;
    // The smallest one misses too much of what is asked.
    if ([parts containsObject:@"nano"]) model.tier = SGAITierOther;
    // Known as old by its number, whenever it was made.
    if (old) model.rank = 0;
    return model;
}

static BOOL supported(NSDictionary *capabilities, NSString *name) {
    return [mapOf(capabilities[name])[@"supported"] isEqual:@YES];
}

static SGAIModelInfo *claudeModel(NSDictionary *entry) {
    NSString *identifier = textOf(entry[@"id"]);
    NSDictionary *able = mapOf(entry[@"capabilities"]);
    if (!identifier || (able && !supported(able, @"structured_outputs"))) return nil;
    SGAIModelInfo *model = [SGAIModelInfo new];
    model.identifier = identifier;
    model.name = textOf(entry[@"display_name"]) ?: identifier;
    model.effort = supported(able, @"effort");
    NSArray<NSString *> *parts = [identifier componentsSeparatedByString:@"-"];
    model.tier = [parts containsObject:@"haiku"] ? SGAITierSmall : [parts containsObject:@"sonnet"] ? SGAITierMiddle : [parts containsObject:@"opus"] ? SGAITierLarge : SGAITierOther;
    // "2026-12-10T00:00:00Z": its digits in a row grow with time.
    NSString *made = textOf(entry[@"created_at"]);
    if (made.length >= 10) model.rank = [[[made substringToIndex:10] stringByReplacingOccurrencesOfString:@"-" withString:@""] doubleValue];
    return model;
}

static SGAIModelInfo *geminiModel(NSDictionary *entry) {
    NSString *identifier = textOf(entry[@"name"]);
    if ([identifier hasPrefix:@"models/"]) identifier = [identifier substringFromIndex:7];
    if (![identifier hasPrefix:@"gemini-"] || ![listOf(entry[@"supportedGenerationMethods"]) containsObject:@"generateContent"]) return nil;
    NSArray<NSString *> *parts = [identifier componentsSeparatedByString:@"-"];
    // "-001" and "-09-2025" are copies of a moving name.
    if (matches(identifier, @"-[0-9]{3}$|-[0-9]{2}-[0-9]{2,4}$") || hasAny(parts, @"image,tts,audio,live,embedding,robotics,computer,customtools,vision,exp,dialog,omni")) return nil;
    SGAIModelInfo *model = [SGAIModelInfo new];
    model.identifier = identifier;
    model.name = textOf(entry[@"displayName"]) ?: identifier;
    model.effort = YES;
    model.tier = hasAny(parts, @"lite,nano") ? SGAITierOther : [parts containsObject:@"flash"] ? SGAITierSmall : [parts containsObject:@"pro"] ? SGAITierLarge : SGAITierOther;
    // Google's own "latest" follows each release; the others go by their number.
    model.rank = [parts containsObject:@"latest"] ? 1000 : [parts[1] doubleValue] - ([parts containsObject:@"preview"] ? 0.01 : 0);
    return model;
}

static SGAIModelInfo *grokModel(NSDictionary *entry) {
    NSString *identifier = textOf(entry[@"id"]);
    if (!identifier || !matches(identifier, @"^grok-[3-9]|^grok-[1-9][0-9]")) return nil;
    NSArray<NSString *> *parts = [identifier componentsSeparatedByString:@"-"];
    if (hasAny(parts, @"image,imagine,video,vision,voice,tts,stt,audio,realtime,embedding,search")) return nil;
    SGAIModelInfo *model = [SGAIModelInfo new];
    model.identifier = identifier;
    model.name = [@"Grok" stringByAppendingString:[spelled(parts) substringFromIndex:4]];
    model.rank = [entry[@"created"] respondsToSelector:@selector(doubleValue)] ? [entry[@"created"] doubleValue] : 0;
    // Without being told, the large ones think long. One that takes no effort says so, and is asked again without.
    BOOL quick = hasAny(parts, @"fast,mini");
    model.effort = !quick && ![identifier hasPrefix:@"grok-3"];
    model.tier = hasAny(parts, @"code,multi,build") ? SGAITierOther : quick ? SGAITierSmall : SGAITierLarge;
    return model;
}

// Only what is free by name: a price of nothing can still ask for credit.
static SGAIModelInfo *openRouterModel(NSDictionary *entry) {
    NSString *identifier = textOf(entry[@"id"]);
    if (![identifier hasSuffix:@":free"]) return nil;
    NSArray *takes = listOf(entry[@"supported_parameters"]);
    if (![takes containsObject:@"structured_outputs"] && ![takes containsObject:@"response_format"]) return nil;
    SGAIModelInfo *model = [SGAIModelInfo new];
    model.identifier = identifier;
    model.name = [textOf(entry[@"name"]) stringByReplacingOccurrencesOfString:@" (free)" withString:@""] ?: identifier;
    model.rank = [entry[@"created"] respondsToSelector:@selector(doubleValue)] ? [entry[@"created"] doubleValue] : 0;
    model.tier = SGAITierOther;
    return model;
}

NSArray<SGAIModelInfo *> *SGAIModelsIn(SGAIProvider provider, id reply) {
    NSArray *entries = listOf(mapOf(reply)[provider == SGAIProviderGemini ? @"models" : @"data"]);
    if (!entries) return nil;
    NSMutableArray<SGAIModelInfo *> *models = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    if (provider == SGAIProviderOpenRouter) {
        SGAIModelInfo *any = [SGAIModelInfo modelWithDictionary:@{@"id": SGAIFreeModel, @"name": @"Any free model", @"tier": @(SGAITierSmall), @"rank": @(DBL_MAX)}];
        [seen addObject:any.identifier];
        [models addObject:any];
    }
    for (id each in entries) {
        NSDictionary *entry = mapOf(each);
        if (!entry) continue;
        SGAIModelInfo *model = provider == SGAIProviderChatGPT ? openAIModel(entry) : provider == SGAIProviderClaude ? claudeModel(entry) : provider == SGAIProviderGrok ? grokModel(entry)
            : provider == SGAIProviderOpenRouter ? openRouterModel(entry) : geminiModel(entry);
        if (!model || [seen containsObject:model.identifier]) continue;
        [seen addObject:model.identifier];
        [models addObject:model];
    }
    [models sortUsingComparator:^NSComparisonResult(SGAIModelInfo *a, SGAIModelInfo *b) {
        if (a.rank != b.rank) return a.rank > b.rank ? NSOrderedAscending : NSOrderedDescending;
        if (a.tier != b.tier) return a.tier > b.tier ? NSOrderedAscending : NSOrderedDescending;
        return [a.identifier compare:b.identifier];
    }];
    return models;
}

#pragma mark - which one

BOOL SGAINeedsLargeModel(NSString *message, SGAIWish *wish) {
    if (wish.intent == SGAIIntentQuestion) return YES;
    NSArray<NSString *> *words = [SGAIFold(message) componentsSeparatedByString:@" "];
    if (words.count >= 12) return YES;
    // Each thing the songs have to be at once. "2010s" is a theme and its years, one thing.
    NSInteger wishes = (NSInteger)MIN(2, wish.themes.count) + (NSInteger)MIN(2, wish.without.count) + (wish.like.length > 0) + (wish.language != nil) + (wish.withoutLanguage != nil)
        + (wish.themes.count < 2 && (wish.fromYear || wish.toYear)) + (wish.push != 0) + (wish.known != 0) + wish.instrumental + wish.clean;
    if (wishes >= 3) return YES;
    // Words that weigh one thing against another.
    NSSet<NSString *> *weighing = [NSSet setWithArray:@[@"aber", @"but", @"statt", @"instead", @"zwischen", @"between", @"mischung", @"mix", @"sowohl", @"weder", @"neither", @"erst", @"dann", @"then", @"falls", @"wenn", @"weil", @"because", @"warum", @"why"]];
    NSInteger weighed = 0;
    for (NSString *word in words) weighed += [weighing containsObject:word];
    return words.count >= 6 && weighed > 0;
}

SGAIModelInfo *SGAIModelToUse(NSArray<SGAIModelInfo *> *models, NSString *picked, BOOL large) {
    for (SGAIModelInfo *model in models) {
        if (picked.length && [model.identifier isEqualToString:picked]) return model;
    }
    // Newest first, so the first of a tier is its newest.
    NSArray<NSNumber *> *tiers = large ? @[@(SGAITierLarge), @(SGAITierMiddle), @(SGAITierSmall)] : @[@(SGAITierSmall), @(SGAITierMiddle), @(SGAITierLarge)];
    for (NSNumber *tier in tiers) {
        for (SGAIModelInfo *model in models) {
            if (model.tier == tier.integerValue) return model;
        }
    }
    return models.firstObject;
}

#pragma mark - asking

// Google writes a schema's types in capitals; the other two take JSON Schema, with every object closed.
static id jsonSchema(id value) {
    if ([value isKindOfClass:NSArray.class]) {
        NSMutableArray *all = [NSMutableArray array];
        for (id each in value) [all addObject:jsonSchema(each)];
        return all;
    }
    if (![value isKindOfClass:NSDictionary.class]) return value;
    NSMutableDictionary *schema = [NSMutableDictionary dictionary];
    for (NSString *key in value) {
        id held = value[key];
        schema[key] = [key isEqualToString:@"type"] && [held isKindOfClass:NSString.class] ? [held lowercaseString] : jsonSchema(held);
    }
    if ([schema[@"type"] isEqual:@"object"]) schema[@"additionalProperties"] = @NO;
    return schema;
}

NSMutableURLRequest *SGAIAskRequest(SGAIProvider provider, NSString *key, SGAIModelInfo *model, NSString *prompt, NSDictionary *schema, BOOL large, BOOL plain) {
    NSMutableDictionary *body = [NSMutableDictionary dictionary];
    NSString *path;
    BOOL effort = model.effort && !plain;
    // A listener waits for this: even the large model thinks briefly.
    switch (provider) {
        case SGAIProviderChatGPT:
        case SGAIProviderGrok:   // it speaks OpenAI's protocol
            path = @"/responses";
            body[@"model"] = model.identifier;
            body[@"input"] = prompt;
            body[@"store"] = @NO;
            body[@"max_output_tokens"] = @8000;
            body[@"text"] = @{@"format": @{@"type": @"json_schema", @"name": @"music", @"strict": @YES, @"schema": jsonSchema(schema)}};
            if (effort) body[@"reasoning"] = @{@"effort": @"low"};
            break;
        case SGAIProviderClaude: {
            path = @"/messages";
            body[@"model"] = model.identifier;
            body[@"max_tokens"] = @8000;
            body[@"messages"] = @[@{@"role": @"user", @"content": prompt}];
            NSMutableDictionary *output = [@{@"format": @{@"type": @"json_schema", @"schema": jsonSchema(schema)}} mutableCopy];
            if (effort) output[@"effort"] = @"low";
            body[@"output_config"] = output;
            break;
        }
        case SGAIProviderOpenRouter: {
            path = @"/chat/completions";
            // Not every free model holds to a schema, so it is told as well.
            NSString *told = [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:jsonSchema(schema) options:0 error:nil] encoding:NSUTF8StringEncoding];
            body[@"model"] = model.identifier;
            body[@"max_tokens"] = @8000;
            body[@"messages"] = @[@{@"role": @"user", @"content": [NSString stringWithFormat:@"%@\nAnswer with one JSON object of this schema and nothing else: %@", prompt, told]}];
            if (!plain) body[@"response_format"] = @{@"type": @"json_schema", @"json_schema": @{@"name": @"music", @"strict": @YES, @"schema": jsonSchema(schema)}};
            break;
        }
        case SGAIProviderGemini: {
            path = [NSString stringWithFormat:@"/models/%@:generateContent", model.identifier];
            NSMutableDictionary *config = [@{@"responseMimeType": @"application/json", @"responseSchema": schema} mutableCopy];
            if (effort) config[@"thinkingConfig"] = @{@"thinkingLevel": @"low"};
            body[@"contents"] = @[@{@"parts": @[@{@"text": prompt}]}];
            body[@"generationConfig"] = config;
            break;
        }
    }
    NSMutableURLRequest *request = requestTo(provider, key, path);
    request.HTTPMethod = @"POST";
    request.timeoutInterval = large || provider == SGAIProviderOpenRouter ? 25 : 12;   // what is free can take its time
    [request setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    request.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:nil];
    return request;
}

static NSString *textIn(SGAIProvider provider, NSDictionary *reply) {
    NSMutableString *text = [NSMutableString string];
    void (^take)(NSArray *, NSString *) = ^(NSArray *parts, NSString *type) {
        for (id each in parts) {
            NSDictionary *part = mapOf(each);
            if ((!type || [part[@"type"] isEqual:type]) && ![part[@"thought"] isEqual:@YES] && textOf(part[@"text"])) [text appendString:part[@"text"]];
        }
    };
    if (provider == SGAIProviderChatGPT || provider == SGAIProviderGrok) {
        for (id item in listOf(reply[@"output"])) {
            if ([mapOf(item)[@"type"] isEqual:@"message"]) take(listOf(mapOf(item)[@"content"]), @"output_text");
        }
    } else if (provider == SGAIProviderOpenRouter) {
        NSDictionary *first = mapOf(listOf(reply[@"choices"]).firstObject);
        [text appendString:textOf(mapOf(first[@"message"])[@"content"]) ?: @""];
    } else if (provider == SGAIProviderClaude) {
        // Anything but a finished turn (a refusal, the length, a broken schema) is not to be read.
        if ([reply[@"stop_reason"] isEqual:@"end_turn"]) take(listOf(reply[@"content"]), @"text");
    } else {
        NSDictionary *first = mapOf(listOf(reply[@"candidates"]).firstObject);
        take(listOf(mapOf(first[@"content"])[@"parts"]), nil);
    }
    return text;
}

static id jsonIn(NSString *text) {
    if (!text.length) return nil;
    id json = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
    if (json) return json;
    // A small model likes to wrap it in words or a code block.
    NSUInteger from = [text rangeOfString:@"{"].location, to = [text rangeOfString:@"}" options:NSBackwardsSearch].location;
    if (from == NSNotFound || to == NSNotFound || to < from) return nil;
    return [NSJSONSerialization JSONObjectWithData:[[text substringWithRange:NSMakeRange(from, to - from + 1)] dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
}

id SGAIAnswerIn(SGAIProvider provider, id reply, NSInteger status, NSString **problem) {
    NSString *name = SGAIProviderName(provider), *text = status == 200 ? textIn(provider, mapOf(reply)) : nil;
    id json = jsonIn(text);
    if (json) return json;
    id error = mapOf(reply)[@"error"];   // xAI puts the words right there
    NSString *said = textOf(error) ?: textOf(mapOf(error)[@"message"]);
    NSString *why;
    if (status == 0) why = [name stringByAppendingString:@" could not be reached."];
    else if (status == 401 || status == 403 || (status == 400 && [said rangeOfString:@"API key" options:NSCaseInsensitiveSearch].location != NSNotFound)) why = [name stringByAppendingString:@" turned the key down."];
    else if (status == 402 || (said && [said rangeOfString:@"(credit|billing|insufficient_quota|exceeded your current quota)" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound))
        why = [NSString stringWithFormat:@"There is no credit left on your %@ account, or its limit is reached.", SGAIProviderCompany(provider)];
    else if (status == 429) why = [NSString stringWithFormat:@"%@'s limit for this key is reached for now.", name];
    else if (status >= 500) why = [name stringByAppendingString:@" is busy right now."];
    else why = [NSString stringWithFormat:@"%@ gave no answer (%ld).", name, (long)status];
    if (problem) *problem = why;
    return nil;
}
