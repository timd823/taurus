#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "SGAIAccounts.h"
#import "SGAIChat.h"
#import "SGAIModel.h"
#import "SGAIThought.h"

SGAIBrain SGAIBrainOf(SGAIProvider provider) {
    return provider == SGAIProviderChatGPT ? SGAIBrainChatGPT : provider == SGAIProviderClaude ? SGAIBrainClaude : provider == SGAIProviderGrok ? SGAIBrainGrok
        : provider == SGAIProviderOpenRouter ? SGAIBrainOpenRouter : SGAIBrainGemini;
}

// NSNotFound for a brain that is no company's.
static NSInteger providerOf(SGAIBrain brain) {
    for (NSInteger i = 0; i < SGAIProviderCount; i++) {
        if (SGAIBrainOf(i) == brain) return i;
    }
    return NSNotFound;
}

static SGAIBrain brain(BOOL german) {
    NSInteger picked = SGInt(SGKeyAIBrain, SGAIBrainAutomatic);
    NSInteger provider = providerOf(picked);
    if (provider != NSNotFound) return SGAISignedIn(provider) ? picked : SGAISignedIn(SGAIProviderOpenRouter) ? SGAIBrainOpenRouter : SGAIBrainBuiltIn;
    if (picked == SGAIBrainAutomatic && [SGOnDeviceMusic available:german ? @"de" : @"en"]) return SGAIBrainAutomatic;
    return SGAIBrainBuiltIn;
}

BOOL SGAIHasModel(void) {
    return providerOf(brain(YES)) != NSNotFound;
}

NSString *SGAIBrainName(void) {
    SGAIBrain reader = brain([NSLocale.preferredLanguages.firstObject hasPrefix:@"de"]);
    NSInteger provider = providerOf(reader);
    if (provider != NSNotFound) return SGAIProviderName(provider);
    return reader == SGAIBrainAutomatic ? @"Apple Intelligence" : @"Built in";
}

// A company's model may be asked a second time, by a smaller one (SGAIAsk).
NSTimeInterval SGAIPatience(NSString *message, SGAIWish *wish) {
    NSInteger provider = providerOf(brain(wish.german));
    if (provider == NSNotFound) return 9;
    if (provider == SGAIProviderOpenRouter) return 30;
    // OpenRouter steps in for one that fails.
    return (SGAINeedsLargeModel(message, wish) ? 28 : 14) + (SGAISignedIn(SGAIProviderOpenRouter) ? 16 : 0);
}

void SGAIThink(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *better)) {
    SGAIBrain reader = brain(wish.german);
    // The small model on the phone helps where the rules know no theme, and is not asked what songs there are.
    BOOL open = !wish.themes.count && (wish.intent == SGAIIntentSongs || wish.intent == SGAIIntentUnclear);   // it finds searches, and answers no question
    NSInteger provider = providerOf(reader);
    if (provider != NSNotFound) {
        SGAIAsk(provider, SGAIThoughtPrompt(message, wish, last), SGAIThoughtSchema(), SGAINeedsLargeModel(message, wish), ^(id json, NSString *problem) {
            done(SGAIWishWithThought(wish, json));
        });
    } else if (reader == SGAIBrainAutomatic && open) {
        [SGOnDeviceMusic searchesFor:message done:^(NSArray<NSString *> *searches) {
            done(searches.count ? SGAIWishWithThought(wish, @{@"searches": searches}) : nil);
        }];
    } else {
        done(nil);
    }
}

#pragma mark - the page

UIViewController *SGAISettingsPage(void) {
    SGModRow *reads = SGChoiceRow(@"Reads your messages", nil, SGKeyAIBrain, @[@"Automatic", @"Built in", @"Gemini", @"ChatGPT", @"Claude", @"Grok", @"OpenRouter"], SGAIBrainAutomatic);
    reads.choiceNotes = @[@"Apple Intelligence if this iPhone has it, else the built-in one. Nothing you type goes to an AI company.",
                          @"Taurus' own rules, on every iPhone",
                          @"Once you are signed in. What you type in the chat is sent to Google.",
                          @"Once you are signed in. What you type in the chat is sent to OpenAI.",
                          @"Once you are signed in. What you type in the chat is sent to Anthropic.",
                          @"Once you are signed in. What you type in the chat is sent to xAI.",
                          @"Free models, once you are signed in. What you type in the chat is sent to OpenRouter and whoever runs the model."];
    reads.choiceFooter = @"The songs always come from Spotify's own playlists and data, whichever reads your message.";
    SGModRow *now = SGStatRow(@"In use now", ^NSString *{ return SGAIBrainName(); });
    SGModRow *accounts = SGPageRow(SGAIAccountsTitle(), ^UIViewController *{ return SGAIAccountsPage(); });
    SGModRow *clear = SGActionRow(@"Delete chat", @"Removes the chat from this iPhone", ^{
        [SGAISharedChat() clear];
    });
    SGModRow *drawer = SGSwitchRow(@"Show in the side menu", nil, SGKeyAIDrawer);
    return [[SGModPage alloc] initWithTitle:@"Taurus AI" intro:nil sections:@[
        SGNotedSection(@"Understanding", @[SGWithSymbol(reads, @"brain"), SGWithSymbol(now, @"checkmark.seal"), SGWithSymbol(accounts, @"person.crop.circle.badge.plus")],
                       @"Your searches go to Spotify, as if you typed them there. The chat is kept on this iPhone only."),
        SGNotedSection(@"Side menu", @[SGWithSymbol(drawer, @"sidebar.left")], @"Applies after a restart."),
        SGSection(@"Chat", @[SGWithSymbol(clear, @"trash")]),
    ] footer:nil];
}
