#import "SGAIThought.h"

NSString *SGAIThoughtPrompt(NSString *message, SGAIWish *wish, SGAIWish *last) {
    NSData *quoted = [NSJSONSerialization dataWithJSONObject:@[message ?: @""] options:0 error:nil];
    NSMutableString *prompt = [NSMutableString stringWithString:
        @"You are Taurus AI, the music assistant in a listener's music app. Work out which music their message asks for.\n"
        @"name: a title for that music, at most four words.\n"
        @"searches: two or three phrases of one to four words that find playlists of that music on Spotify, worded as such playlists are named.\n"
        @"songs: eight to twelve real, released songs that fit it exactly, each as \"Title - Artist\". Leave out any you are not sure exist.\n"];
    [prompt appendFormat:@"reply: one or two short, friendly sentences in %@, without naming songs or numbers of songs.\n", wish.german ? @"German" : @"English"];
    [prompt appendString:@"When the message does not ask for music, leave searches and songs empty and answer it in reply, briefly.\n"];
    if (last.title.length) [prompt appendFormat:@"The songs before were for: %@\n", last.title];
    [prompt appendFormat:@"The message, as a JSON array of one string: %@", [[NSString alloc] initWithData:quoted encoding:NSUTF8StringEncoding]];
    return prompt;
}

NSDictionary *SGAIThoughtSchema(void) {
    NSDictionary *line = @{@"type": @"STRING"}, *lines = @{@"type": @"ARRAY", @"items": line};
    return @{@"type": @"OBJECT", @"properties": @{@"name": line, @"searches": lines, @"songs": lines, @"reply": line},
             @"required": @[@"name", @"searches", @"songs", @"reply"]};
}

static NSString *clean(id value, NSUInteger most) {
    if (![value isKindOfClass:NSString.class]) return nil;
    NSString *text = [value stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return text.length && text.length <= most ? text : nil;
}

static NSArray<NSString *> *cleanAll(id values, NSUInteger most, NSUInteger count) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    if (![values isKindOfClass:NSArray.class]) return all;
    for (id value in values) {
        NSString *text = clean(value, most);
        if (text && SGAIFold(text).length && all.count < count && ![all containsObject:text]) [all addObject:text];
    }
    return all;
}

SGAIWish *SGAIWishWithThought(SGAIWish *wish, id thought) {
    if (![thought isKindOfClass:NSDictionary.class]) return nil;
    NSArray<NSString *> *searches = cleanAll(thought[@"searches"], 60, 3);
    NSMutableArray<NSString *> *picks = [NSMutableArray array];
    for (NSString *song in cleanAll(thought[@"songs"], 120, 12)) {
        if ([song rangeOfString:@" - "].location != NSNotFound) [picks addObject:song];
    }
    NSString *say = clean(thought[@"reply"], 400), *name = clean(thought[@"name"], 40);
    if (!searches.count && !picks.count && !say) return nil;
    SGAIWish *better = [wish copy];
    better.searches = searches.count ? searches : nil;
    better.picks = picks.count ? picks : nil;
    better.say = say;
    if ((wish.intent == SGAIIntentUnclear || wish.intent == SGAIIntentQuestion) && (searches.count || picks.count)) {
        better.intent = SGAIIntentSongs;
        better.text = searches.firstObject ?: name ?: wish.text;
        better.core = SGAIFold(better.text);
        better.name = name ?: better.text;
    } else if (wish.intent == SGAIIntentSongs && !wish.themes.count && !searches.count && !picks.count) {
        // It says the message is not about music, and answers it.
        better.intent = SGAIIntentQuestion;
    } else if (wish.intent == SGAIIntentSongs && !wish.themes.count && name) {
        better.name = name;
    }
    return better;
}
