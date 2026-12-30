#import "SGAIChat.h"

// A chat goes on for as long as it is liked; what is kept of it does not.
static const NSUInteger kKept = 80;

@implementation SGAIMessage

- (NSDictionary *)dictionary {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"mine"] = @(self.mine);
    out[@"text"] = self.text;
    out[@"title"] = self.title;
    if (self.failed) out[@"failed"] = @YES;
    if (self.songs.count) out[@"songs"] = [self.songs valueForKey:@"dictionary"];
    if (self.chips.count) out[@"chips"] = [self.chips valueForKey:@"dictionary"];
    return out;
}

+ (instancetype)messageWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSString *(^text)(NSString *) = ^NSString *(NSString *key) {
        id value = dictionary[key];
        return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
    };
    BOOL (^truth)(NSString *) = ^BOOL(NSString *key) { return [dictionary[key] isKindOfClass:NSNumber.class] && [dictionary[key] boolValue]; };
    SGAIMessage *message = [self new];
    message.mine = truth(@"mine");
    message.failed = truth(@"failed");
    message.text = text(@"text");
    message.title = text(@"title");
    NSMutableArray *songs = [NSMutableArray array], *chips = [NSMutableArray array];
    for (id item in [dictionary[@"songs"] isKindOfClass:NSArray.class] ? dictionary[@"songs"] : @[]) {
        SGAISong *song = [item isKindOfClass:NSDictionary.class] ? [SGAISong songWithDictionary:item] : nil;
        if (song) [songs addObject:song];
    }
    for (id item in [dictionary[@"chips"] isKindOfClass:NSArray.class] ? dictionary[@"chips"] : @[]) {
        SGAIChip *chip = [SGAIChip chipWithDictionary:item];
        if (chip) [chips addObject:chip];
    }
    message.songs = songs.count ? songs : nil;
    message.chips = chips.count ? chips : nil;
    return message.text || message.songs ? message : nil;
}

@end

@implementation SGAIChat {
    SGAIWorld *_world;
    SGAIEngine *_engine;
    NSString *_path;
    NSMutableArray<SGAIMessage *> *_messages;
    SGAIWish *_last;            // the wish the last songs came of
    SGAIWish *_asking;          // the one being looked for
    SGAIChip *_asked;           // the chip the last message was, nil when it was typed
    BOOL _setting;              // the last answer was about the settings
    NSString *_settingAt;       // and about this one, by its identifier
    NSArray<SGAIChip *> *_openers;
    NSUInteger _turn;
}

- (instancetype)initWithWorld:(SGAIWorld *)world path:(NSString *)path {
    if (!(self = [super init])) return nil;
    _world = world;
    _path = [path copy];
    _messages = [NSMutableArray array];
    _german = [world.locale hasPrefix:@"de"];
    [self start];
    [self read];
    return self;
}

- (void)start {
    [_engine stop];
    _engine = [[SGAIEngine alloc] initWithWorld:_world];
    _engine.seed = arc4random();
}

- (NSArray<SGAIMessage *> *)messages {
    return _messages;
}

- (BOOL)busy {
    return _step != nil;
}

- (void)tell {
    if (self.changed) self.changed();
}

#pragma mark - kept on the phone

- (void)read {
    NSData *data = _path ? [NSData dataWithContentsOfFile:_path] : nil;
    id root = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
    if (![root isKindOfClass:NSDictionary.class]) return;
    for (id item in [root[@"messages"] isKindOfClass:NSArray.class] ? root[@"messages"] : @[]) {
        SGAIMessage *message = [SGAIMessage messageWithDictionary:item];
        if (!message) continue;
        [_messages addObject:message];
        for (SGAISong *song in message.songs) {
            [_engine.given addObject:song.uri];
            if (song.title.length) [_engine.given addObject:song.sameness];
        }
    }
    if ([root[@"wish"] isKindOfClass:NSDictionary.class] && _messages.count) _last = [SGAIWish wishWithDictionary:root[@"wish"]];
    if ([root[@"german"] isKindOfClass:NSNumber.class] && _messages.count) _german = [root[@"german"] boolValue];
}

- (void)keep {
    if (!_path) return;
    while (_messages.count > kKept) [_messages removeObjectAtIndex:0];
    if (!_messages.count) {
        [NSFileManager.defaultManager removeItemAtPath:_path error:nil];
        return;
    }
    NSMutableDictionary *root = [NSMutableDictionary dictionary];
    root[@"messages"] = [_messages valueForKey:@"dictionary"];
    root[@"wish"] = _last.dictionary;
    root[@"german"] = @(_german);
    NSData *data = [NSJSONSerialization isValidJSONObject:root] ? [NSJSONSerialization dataWithJSONObject:root options:0 error:nil] : nil;
    if (data) [data writeToFile:_path atomically:YES];
    else if (_world.log) _world.log(@"the chat could not be written down");
}

#pragma mark - talking

- (NSArray<SGAIChip *> *)openers {
    if (!_openers) {
        NSArray<SGAITheme *> *themes = SGAIThemesToOffer(8, _world.now ? _world.now() : nil, _engine.seed, [NSSet set]);
        _openers = SGAIChipsForThemes(themes);
    }
    return _openers;
}

- (void)say:(NSString *)message {
    NSString *text = [message stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) return;
    if (text.length > 500) text = [text substringToIndex:[text rangeOfComposedCharacterSequenceAtIndex:500].location];
    [self ask:text chip:nil added:NO];
}

- (void)tap:(SGAIChip *)chip {
    [self ask:chip.message chip:chip added:NO];
}

- (void)retry {
    NSUInteger at = [_messages indexOfObjectWithOptions:NSEnumerationReverse passingTest:^BOOL(SGAIMessage *message, NSUInteger index, BOOL *stop) { return message.mine; }];
    if (at == NSNotFound || self.busy) return;
    // The answer that was none goes.
    if (at + 1 < _messages.count && _messages.lastObject.failed) [_messages removeObjectsInRange:NSMakeRange(at + 1, _messages.count - at - 1)];
    [self ask:_messages[at].text chip:[_asked.label isEqualToString:_messages[at].text] ? _asked : nil added:YES];
}

- (void)ask:(NSString *)text chip:(SGAIChip *)chip added:(BOOL)added {
    if (!text.length) return;
    // "Nur deutsche", written before the songs are there, is about those.
    BOOL looking = _engine.busy && (_asking.intent == SGAIIntentSongs || _asking.intent == SGAIIntentBy || _asking.intent == SGAIIntentLike);
    SGAIWish *last = looking ? _asking : _last;
    _asking = nil;
    [_engine stop];
    NSUInteger turn = ++_turn;
    _asked = chip;
    if (!added) {
        SGAIMessage *mine = [SGAIMessage new];
        mine.mine = YES;
        mine.text = chip ? chip.label : text;
        [_messages addObject:mine];
    }
    SGAITheme *theme = chip.theme ? SGAIThemeNamed(chip.theme) : nil;
    SGAIWish *wish = theme ? SGAIWishForTheme(theme, _german) : SGAIUnderstand(text, last, _german);
    if (!theme) _german = wish.german;
    // "Wieder aus" is about the setting just talked of, and else about the music.
    if (!theme && _setting && [self settle:text german:wish.german]) return;
    if (!theme && [self command:text german:wish.german turn:turn]) return;
    if (!theme && !_setting && [self settle:text german:wish.german]) return;
    _setting = NO;
    _settingAt = nil;
    _step = wish.german ? @"Einen Moment …" : @"One moment…";
    [self keep];
    [self tell];
    __weak SGAIChat *weakSelf = self;
    _asking = wish;
    [_engine answer:text wish:wish last:last step:^(NSString *step) {
        SGAIChat *chat = weakSelf;
        if (!chat || turn != chat->_turn) return;
        chat->_step = [step copy];
        [chat tell];
    } done:^(SGAIAnswer *answer) {
        SGAIChat *chat = weakSelf;
        if (chat && turn == chat->_turn) [chat take:answer turn:turn];
    }];
}

// A message about the settings is answered here and now. NO for any other.
- (BOOL)settle:(NSString *)text german:(BOOL)german {
    if (!_world.settings || !SGAIMayBeSetting(text, _setting)) return NO;
    SGAITalk *talk = SGAITalkAbout(text, _world.settings(), _settingAt, _setting, german, _world.restart);
    if (!talk) return NO;
    if (_world.log) _world.log([NSString stringWithFormat:@"setting %@%@", talk.setting ?: @"-", talk.act ? @", done" : @""]);
    _setting = YES;
    if (talk.setting) _settingAt = talk.setting;
    // Kept and shown first: a restart ends the app.
    [self add:talk.text chips:talk.chips];
    if (talk.act) talk.act();
    return YES;
}

// "Pause", "lösch den Chat", "wie geht's?": done and answered here. NO for any other.
- (BOOL)command:(NSString *)text german:(BOOL)german turn:(NSUInteger)turn {
    BOOL songs = NO;
    for (SGAIMessage *message in _messages) songs |= message.songs.count > 0;
    SGAICommand *command = SGAICommandIn(text, songs, german, _engine.seed);
    if (!command) return NO;
    if (_world.log) _world.log([NSString stringWithFormat:@"command %ld", (long)command.control]);
    _setting = NO;
    _settingAt = nil;
    if (command.clears) {
        [self clear];
        return YES;
    }
    _engine.seed = _engine.seed * 1664525u + 1013904223u;
    NSArray<SGAIChip *> *chips = command.offers ? [(command.chips ?: @[]) arrayByAddingObjectsFromArray:SGAIChipsForThemes(SGAIThemesToOffer(5, _world.now ? _world.now() : nil, _engine.seed, [NSSet set]))] : command.chips;
    if (command.control == SGAIControlNone) {
        [self add:command.text chips:chips];
        return YES;
    }
    if (!_world.control) {
        [self add:[self refusal:german ? @"Hier gibt es keinen Player." : @"There is no player here." german:german] chips:nil];
        return YES;
    }
    __weak SGAIChat *weakSelf = self;
    _world.control(command.control, command.minutes, ^(NSString *problem) {
        SGAIChat *chat = weakSelf;
        if (chat && turn == chat->_turn) [chat add:problem ? [chat refusal:problem german:german] : command.text chips:problem ? nil : chips];
    });
    return YES;
}

- (void)add:(NSString *)text chips:(NSArray<SGAIChip *> *)chips {
    SGAIMessage *message = [SGAIMessage new];
    message.text = text;
    message.chips = chips;
    _step = nil;
    [_messages addObject:message];
    [self keep];
    [self tell];
}

- (void)take:(SGAIAnswer *)answer turn:(NSUInteger)turn {
    BOOL german = answer.wish.german;
    if (answer.deed != SGAIDeedNone && !answer.songs.count) {
        [self doDeed:answer turn:turn];
        return;
    }
    SGAIMessage *message = [SGAIMessage new];
    message.text = answer.text;
    message.title = answer.title;
    message.songs = answer.songs.count ? answer.songs : nil;
    message.chips = answer.chips.count ? answer.chips : nil;
    message.failed = answer.failure == SGAIFailureOffline || answer.failure == SGAIFailureSignedOut;
    if (answer.songs.count) _last = answer.wish;
    _step = nil;
    [_messages addObject:message];
    [self keep];
    [self tell];
    if (answer.deed == SGAIDeedNone || !self.perform) return;
    __weak SGAIChat *weakSelf = self;
    self.perform(answer.deed, answer.songs, 0, answer.title, ^(NSString *problem) {
        if (problem && turn == weakSelf.turn) [weakSelf add:[weakSelf refusal:problem german:german] chips:nil];
    });
}

- (NSUInteger)turn {
    return _turn;
}

- (NSString *)refusal:(NSString *)problem german:(BOOL)german {
    return german ? [NSString stringWithFormat:@"Das hat nicht geklappt. Spiel in Spotify kurz irgendeinen Song an und versuch es dann nochmal. (%@)", problem]
                  : [NSString stringWithFormat:@"That did not work. %@", problem];
}

// "spiel den dritten", "speichern": something to be done with the songs that came last.
- (void)doDeed:(SGAIAnswer *)answer turn:(NSUInteger)turn {
    BOOL german = answer.wish.german;
    SGAIMessage *with = nil;
    for (SGAIMessage *message in _messages.reverseObjectEnumerator) {
        if (!message.songs.count) continue;
        with = message;
        break;
    }
    if (!with) {
        [self add:german ? @"Hier sind noch keine Songs. Sag mir erst, was du hören willst." : @"There are no songs here yet. Tell me first what you want to hear." chips:self.openers];
        return;
    }
    NSArray<SGAISong *> *songs = with.songs;
    NSInteger place = answer.place < 0 ? (NSInteger)songs.count : answer.place;
    if (place > (NSInteger)songs.count) {
        [self add:[NSString stringWithFormat:german ? @"So viele sind es nicht, die Liste hat %lu Songs." : @"There are not that many, the list has %lu songs.", (unsigned long)songs.count] chips:nil];
        return;
    }
    SGAISong *one = place ? songs[(NSUInteger)place - 1] : nil;
    NSUInteger count = answer.wish.count > 0 ? (NSUInteger)answer.wish.count : songs.count;
    if (one && (answer.deed == SGAIDeedQueue || answer.deed == SGAIDeedSave)) songs = @[one];
    else if (count < songs.count) songs = [songs subarrayWithRange:NSMakeRange(0, count)];   // "die ersten 5"
    NSString *title = one ? one.title : with.title, *said = SGAISayDeed(answer.wish, title, songs.count);
    if (!self.perform) {
        [self add:said chips:nil];
        return;
    }
    __weak SGAIChat *weakSelf = self;
    self.perform(answer.deed, songs, one && answer.deed == SGAIDeedPlay ? (NSUInteger)place - 1 : 0, title, ^(NSString *problem) {
        SGAIChat *chat = weakSelf;
        if (chat && turn == chat->_turn) [chat add:problem ? [chat refusal:problem german:german] : said chips:nil];
    });
}

- (void)stop {
    if (!self.busy) return;
    _turn++;
    [_engine stop];
    [self add:_german ? @"Gestoppt." : @"Stopped." chips:nil];
}

- (void)clear {
    _turn++;
    [self start];
    [_messages removeAllObjects];
    _last = nil;
    _asked = nil;
    _setting = NO;
    _settingAt = nil;
    _step = nil;
    _openers = nil;
    _german = [_world.locale hasPrefix:@"de"];
    [self keep];
    [self tell];
}

@end
