#import "Core/SGCore.h"
#import "Settings/SGModPage.h"
#import "Shared/LyricsTranslation/LyricsTranslation.h"
#import "SGAIChat.h"
#import "SGAIModel.h"
#import "SGAIThought.h"

static SGAIBrain brain(BOOL german) {
    NSInteger picked = SGInt(SGKeyAIBrain, SGAIBrainAutomatic);
    if (picked == SGAIBrainGemini) return SGGeminiKeySet() ? SGAIBrainGemini : SGAIBrainBuiltIn;
    if (picked == SGAIBrainAutomatic && [SGOnDeviceMusic available:german ? @"de" : @"en"]) return SGAIBrainAutomatic;
    return SGAIBrainBuiltIn;
}

NSString *SGAIBrainName(void) {
    switch (brain([NSLocale.preferredLanguages.firstObject hasPrefix:@"de"])) {
        case SGAIBrainGemini: return @"Gemini";
        case SGAIBrainAutomatic: return @"Apple Intelligence";
        default: return @"Built in";
    }
}

void SGAIThink(NSString *message, SGAIWish *wish, SGAIWish *last, void (^done)(SGAIWish *better)) {
    SGAIBrain reader = brain(wish.german);
    // The small model on the phone helps where the rules know no theme, and is not asked what songs there are.
    BOOL open = !wish.themes.count && (wish.intent == SGAIIntentSongs || wish.intent == SGAIIntentUnclear);   // it finds searches, and answers no question
    if (reader == SGAIBrainGemini) {
        SGGeminiAsk(SGAIThoughtPrompt(message, wish, last), SGAIThoughtSchema(), ^(id json, NSString *problem) {
            if (problem) SGLog(@"taurus ai: %@", problem);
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
    SGModRow *reads = SGChoiceRow(@"Reads your messages", nil, SGKeyAIBrain, @[@"Automatic", @"Built in", @"Gemini"], SGAIBrainAutomatic);
    reads.choiceNotes = @[@"Apple Intelligence if this iPhone has it, else the built-in one. Nothing you type goes to an AI company.",
                          @"Taurus' own rules, on every iPhone",
                          @"Google's model on your own API key. What you type in the chat is sent to Google."];
    reads.choiceFooter = @"The songs always come from Spotify's own playlists and data, whichever reads your message.";
    SGModRow *now = SGStatRow(@"In use now", ^NSString *{ return SGAIBrainName(); });
    SGModRow *key = SGStatActionRow(@"Gemini API key", @"From Google AI Studio; only Gemini needs one", nil, nil);
    SGModRow *shared = SGGeminiKeyRow();
    key.value = shared.value;
    key.action = shared.action;
    SGModRow *clear = SGActionRow(@"Delete chat", @"Removes the chat from this iPhone", ^{
        [SGAISharedChat() clear];
    });
    SGModRow *drawer = SGSwitchRow(@"Show in the side menu", nil, SGKeyAIDrawer);
    return [[SGModPage alloc] initWithTitle:@"Taurus AI" intro:nil sections:@[
        SGNotedSection(@"Understanding", @[SGWithSymbol(reads, @"brain"), SGWithSymbol(now, @"checkmark.seal"), SGWithSymbol(key, @"key")],
                       @"Your searches go to Spotify, as if you typed them there. The chat is kept on this iPhone only."),
        SGNotedSection(@"Side menu", @[SGWithSymbol(drawer, @"sidebar.left")], @"Applies after a restart."),
        SGSection(@"Chat", @[SGWithSymbol(clear, @"trash")]),
    ] footer:nil];
}
