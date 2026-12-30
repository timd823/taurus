#import "SGAIAnswer.h"

@implementation SGAIAnswer
@end

@implementation SGAIChip

+ (instancetype)chip:(NSString *)label says:(NSString *)message symbol:(NSString *)symbol {
    SGAIChip *chip = [self new];
    chip.label = label;
    chip.message = message;
    chip.symbol = symbol;
    return chip;
}

+ (instancetype)chipForTheme:(SGAITheme *)theme {
    SGAIChip *chip = [self chip:theme.name says:theme.name symbol:theme.symbol];
    chip.theme = theme.name;
    return chip;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"label"] = self.label;
    out[@"message"] = self.message;
    out[@"symbol"] = self.symbol;
    out[@"theme"] = self.theme;
    return out;
}

+ (instancetype)chipWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    NSString *(^text)(NSString *) = ^NSString *(NSString *key) {
        id value = dictionary[key];
        return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
    };
    if (!text(@"label") || !text(@"message")) return nil;
    SGAIChip *chip = [self chip:text(@"label") says:text(@"message") symbol:text(@"symbol")];
    chip.theme = text(@"theme");
    return chip;
}

@end

#pragma mark - words

static NSString *pick(NSArray<NSString *> *lines, uint32_t seed) {
    return lines[(seed ^ seed >> 7) % lines.count];
}

NSString *SGAILanguageShown(NSString *code, BOOL german) {
    static NSDictionary<NSString *, NSArray<NSString *> *> *names;
    if (!names) names = @{
        @"de": @[@"Deutsch", @"German"], @"en": @[@"Englisch", @"English"], @"fr": @[@"Französisch", @"French"], @"es": @[@"Spanisch", @"Spanish"],
        @"it": @[@"Italienisch", @"Italian"], @"tr": @[@"Türkisch", @"Turkish"], @"ru": @[@"Russisch", @"Russian"], @"pl": @[@"Polnisch", @"Polish"],
        @"ar": @[@"Arabisch", @"Arabic"], @"ko": @[@"Koreanisch", @"Korean"], @"ja": @[@"Japanisch", @"Japanese"], @"pt": @[@"Portugiesisch", @"Portuguese"],
        @"nl": @[@"Niederländisch", @"Dutch"], @"sv": @[@"Schwedisch", @"Swedish"], @"el": @[@"Griechisch", @"Greek"], @"ku": @[@"Kurdisch", @"Kurdish"],
        @"sq": @[@"Albanisch", @"Albanian"], @"sr": @[@"Serbisch", @"Serbian"], @"hr": @[@"Kroatisch", @"Croatian"], @"fa": @[@"Persisch", @"Persian"],
        @"he": @[@"Hebräisch", @"Hebrew"], @"hi": @[@"Hindi", @"Hindi"], @"zh": @[@"Chinesisch", @"Chinese"], @"uk": @[@"Ukrainisch", @"Ukrainian"],
        @"ro": @[@"Rumänisch", @"Romanian"], @"da": @[@"Dänisch", @"Danish"], @"no": @[@"Norwegisch", @"Norwegian"], @"fi": @[@"Finnisch", @"Finnish"],
        @"cs": @[@"Tschechisch", @"Czech"], @"hu": @[@"Ungarisch", @"Hungarian"],
    };
    return names[code][german ? 0 : 1];
}

static NSString *sentence(NSString *line) {
    return line.length ? [[line substringToIndex:1].uppercaseString stringByAppendingString:[line substringFromIndex:1]] : @"";
}

static NSString *capitalised(NSString *folded) {
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [folded componentsSeparatedByString:@" "]) {
        [words addObject:sentence(word)];
    }
    return [words componentsJoinedByString:@" "];
}

// "90er", "2000er", "90s", "2000s"; nil for years that are no decade.
static NSString *decade(SGAIWish *wish) {
    if (wish.fromYear < 1920 || wish.fromYear % 10 || wish.toYear != wish.fromYear + 9) return nil;
    NSString *number = wish.fromYear < 2000 ? [NSString stringWithFormat:@"%ld", (long)(wish.fromYear % 100)] : [NSString stringWithFormat:@"%ld", (long)wish.fromYear];
    return [number stringByAppendingString:wish.german ? @"er" : @"s"];
}

static NSString *years(SGAIWish *wish) {
    BOOL german = wish.german;
    long from = (long)wish.fromYear, to = (long)wish.toYear;
    if (!from && !to) return nil;
    NSString *ten = decade(wish);
    if (ten) return german ? [NSString stringWithFormat:@"aus den %@n", ten] : [NSString stringWithFormat:@"from the %@", ten];
    if (from == to) return [NSString stringWithFormat:german ? @"von %ld" : @"from %ld", from];
    if (!to) return [NSString stringWithFormat:german ? @"ab %ld" : @"from %ld on", from];
    if (!from) return [NSString stringWithFormat:german ? @"bis %ld" : @"up to %ld", to];
    return [NSString stringWithFormat:german ? @"von %ld bis %ld" : @"from %ld to %ld", from, to];
}

// The theme already says so: nobody needs "Deutschrap auf Deutsch" or "90s Party aus den 90ern".
static BOOL saysLanguage(SGAIWish *wish) {
    NSString *name = SGAIFold(wish.title);
    NSString *shown = SGAIFold(SGAILanguageShown(wish.language, wish.german));
    return [name rangeOfString:shown].location != NSNotFound || (wish.languageWord.length && [name rangeOfString:SGAIFold(wish.languageWord)].location != NSNotFound)
        || (SGAILanguageKeyword(wish.language) && [name rangeOfString:SGAILanguageKeyword(wish.language)].location != NSNotFound);
}

static BOOL saysYears(SGAIWish *wish) {
    NSString *name = SGAIFold(wish.title);
    NSInteger year = wish.fromYear ?: wish.toYear;
    if (!year) return YES;
    return [name rangeOfString:[NSString stringWithFormat:@"%ld", (long)year]].location != NSNotFound
        || (year % 10 == 0 && year < 2000 && [name rangeOfString:[NSString stringWithFormat:@"%ld", (long)(year % 100)]].location != NSNotFound);
}

NSString *SGAIDetails(SGAIWish *wish) {
    BOOL german = wish.german;
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    if (wish.language && SGAILanguageShown(wish.language, german) && !saysLanguage(wish)) {
        [parts addObject:[NSString stringWithFormat:german ? @"auf %@" : @"in %@", SGAILanguageShown(wish.language, german)]];
    }
    if (wish.withoutLanguage && SGAILanguageShown(wish.withoutLanguage, german)) {
        [parts addObject:[NSString stringWithFormat:german ? @"nichts auf %@" : @"nothing in %@", SGAILanguageShown(wish.withoutLanguage, german)]];
    }
    if (!saysYears(wish)) [parts addObject:years(wish)];
    if (wish.instrumental) [parts addObject:german ? @"ohne Gesang" : @"without vocals"];
    if (wish.clean) [parts addObject:german ? @"ohne Schimpfwörter" : @"without swearing"];
    if (wish.push) [parts addObject:wish.push > 0 ? (german ? @"aber härter" : @"but harder") : (german ? @"aber ruhiger" : @"but calmer")];
    if (wish.known) [parts addObject:wish.known > 0 ? (german ? @"nur die Bekannten" : @"the well-known ones") : (german ? @"nur Geheimtipps" : @"the hidden ones")];
    if (wish.without.count) {
        NSMutableArray<NSString *> *names = [NSMutableArray array];
        for (NSString *word in wish.without) [names addObject:capitalised(word)];
        [parts addObject:[(german ? @"ohne " : @"without ") stringByAppendingString:[names componentsJoinedByString:german ? @" und " : @" and "]]];
    }
    return [parts componentsJoinedByString:@", "];
}

NSString *SGAICardTitle(SGAIWish *wish) {
    BOOL german = wish.german;
    NSString *title = wish.intent == SGAIIntentForMe ? (german ? @"Für dich" : @"For you") : wish.intent == SGAIIntentTop ? (german ? @"Meistgehört" : @"Most played") : wish.title;
    NSMutableArray<NSString *> *parts = [NSMutableArray arrayWithObject:title ?: @"Taurus AI"];
    if (wish.language && !saysLanguage(wish) && SGAILanguageShown(wish.language, german)) [parts addObject:SGAILanguageShown(wish.language, german)];
    if (!saysYears(wish)) {
        NSString *ten = decade(wish);
        [parts addObject:ten ?: wish.fromYear == wish.toYear ? [NSString stringWithFormat:@"%ld", (long)wish.fromYear]
                       : [NSString stringWithFormat:@"%@–%@", wish.fromYear ? @(wish.fromYear) : @"", wish.toYear ? @(wish.toYear) : @""]];
    }
    if (wish.push) [parts addObject:wish.push > 0 ? (german ? @"härter" : @"harder") : (german ? @"ruhiger" : @"calmer")];
    return [parts componentsJoinedByString:@" · "];
}

#pragma mark - sentences

NSString *SGAISayFound(SGAIWish *wish, NSUInteger count, BOOL more, uint32_t seed) {
    BOOL german = wish.german;
    NSString *name = wish.title, *details = SGAIDetails(wish), *text = nil;
    SGAITheme *theme = wish.themes.firstObject;
    NSString *line = german ? theme.german : theme.english;
    if ([line hasSuffix:@"."]) line = [line substringToIndex:line.length - 1];   // "Miley und Co."
    NSString *whole = details.length ? [NSString stringWithFormat:@"%@, %@", name, details] : name;
    if (more) {
        text = [NSString stringWithFormat:pick(german ? @[@"Mehr davon: %@.", @"Weiter mit %@.", @"Noch eine Runde %@."] : @[@"More of it: %@.", @"On with %@.", @"Another round of %@."], seed), whole];
    } else if (wish.intent == SGAIIntentLike) {
        NSString *like = wish.like ?: name;
        text = [NSString stringWithFormat:pick(german ? @[@"Das klingt ähnlich wie %@", @"Wenn du %@ magst, dann vielleicht auch das hier", @"Songs im Stil von %@"]
                                                      : @[@"This sounds like %@", @"If you like %@, try these", @"Songs in the style of %@"], seed), like];
        text = [text stringByAppendingString:details.length ? [NSString stringWithFormat:@", %@.", details] : @"."];
    } else if (wish.intent == SGAIIntentBy) {
        text = [NSString stringWithFormat:german ? @"Songs von %@%@%@." : @"Songs by %@%@%@.", wish.like ?: name, details.length ? @", " : @"", details];
    } else if (wish.intent == SGAIIntentForMe) {
        text = pick(german ? @[@"Das könnte dir gefallen. Ich hab mich an dem orientiert, was du zuletzt oft gehört hast.", @"Für dich, passend zu deinen meistgehörten Songs."]
                           : @[@"You might like these. I went by what you played a lot lately.", @"For you, picked to go with the songs you play most."], seed);
    } else if (wish.intent == SGAIIntentTop) {
        NSString *span = wish.days == 1 ? (german ? @"heute" : @"today") : wish.days == 7 ? (german ? @"in den letzten 7 Tagen" : @"in the last 7 days")
                       : wish.days ? [NSString stringWithFormat:german ? @"in den letzten %ld Tagen" : @"in the last %ld days", (long)wish.days] : (german ? @"bisher" : @"so far");
        text = [NSString stringWithFormat:german ? @"Das lief bei dir %@ am meisten." : @"This is what you played most %@.", span];
    } else if (wish.intent == SGAIIntentSurprise) {
        text = [NSString stringWithFormat:german ? @"Ich hab was für dich gezogen: %@. %@." : @"I drew something for you: %@. %@.", name, sentence(line)];
    } else if (theme && [wish isTheme] && line.length && !details.length) {
        text = [NSString stringWithFormat:pick(german ? @[@"Hier kommt %@: %@.", @"%@, gute Wahl: %@.", @"Alles klar, %@: %@."] : @[@"Here comes %@: %@.", @"%@, good pick: %@.", @"Sure, %@: %@."], seed), name, line];
    } else if (wish.refines || theme) {
        text = [NSString stringWithFormat:pick(german ? @[@"Alles klar: %@.", @"Geht klar: %@.", @"Hier kommt %@."] : @[@"Sure: %@.", @"All right: %@.", @"Here comes %@."], seed), whole];
    } else {
        text = [NSString stringWithFormat:pick(german ? @[@"Das hab ich zu „%@“ gefunden", @"Hier ist was für „%@“", @"Das passt zu „%@“"] : @[@"This is what I found for “%@”", @"Here is something for “%@”", @"This goes with “%@”"], seed), name];
        text = [text stringByAppendingString:details.length ? [NSString stringWithFormat:@", %@.", details] : @"."];
    }
    NSUInteger expected = wish.count > 0 ? (NSUInteger)wish.count : 8;
    if (count < MIN(expected, (NSUInteger)8) && wish.intent != SGAIIntentTop) {
        text = [text stringByAppendingString:german ? @" Mehr hab ich dazu nicht gefunden." : @" That is all I found for it."];
    }
    return text;
}

NSString *SGAISayFailure(SGAIFailure failure, BOOL german) {
    switch (failure) {
        case SGAIFailureOffline: return german ? @"Ich erreiche Spotify gerade nicht. Schau, ob du online bist, und versuch es nochmal."
                                               : @"I can't reach Spotify right now. See whether you are online and try again.";
        case SGAIFailureSignedOut: return german ? @"Spotify ist noch nicht so weit. Öffne kurz die Startseite und versuch es dann nochmal."
                                                 : @"Spotify is not ready yet. Open Home for a moment, then try again.";
        default: return german ? @"Dazu hab ich auf Spotify nichts gefunden. Sag es mal mit anderen Worten, oder nimm eins von diesen Themen."
                               : @"I found nothing for that on Spotify. Put it in other words, or pick one of these themes.";
    }
}

NSString *SGAISayThemes(BOOL german, uint32_t seed) {
    return pick(german ? @[@"Worauf hast du Lust?", @"Wie wär's mit einem von diesen?", @"Such dir was aus:"] : @[@"What are you in the mood for?", @"How about one of these?", @"Pick one:"], seed);
}

NSString *SGAISayTalk(SGAIWish *wish, uint32_t seed) {
    BOOL german = wish.german;
    switch (wish.intent) {
        case SGAIIntentHello: return pick(german ? @[@"Hey! Worauf hast du Lust?", @"Hi! Sag mir ein Thema, eine Stimmung oder einen Künstler."] : @[@"Hey! What are you in the mood for?", @"Hi! Give me a theme, a mood or an artist."], seed);
        case SGAIIntentThanks: return pick(german ? @[@"Gerne! Soll ich noch was suchen?", @"Immer wieder gern."] : @[@"You're welcome! Shall I look for more?", @"Any time."], seed);
        case SGAIIntentHelp: return german
            ? @"Sag mir einfach, was du hören willst, und ich suche echte Songs auf Spotify:\n"
              @"• ein Thema: „hardtekk“, „white girl music“, „traurige deutsche Lieder“\n"
              @"• ähnliche Musik: „Songs wie Blinding Lights“\n"
              @"• genauer: „nur deutsche“, „ohne Rap“, „aus den 90ern“, „härter“, „mehr davon“\n"
              @"• abspielen: „spiel den dritten“, „alles in die Warteschlange“, „speichern“\n"
              @"• Player: „Pause“, „nächster Song“, „wiederhole den Song“, „in 30 Minuten ausmachen“\n"
              @"• mehrere Künstler: „Mix aus Drake und Travis Scott“\n"
              @"• Einstellungen: „Werbung aus“, „AutoMix einschalten“, „öffne Lyrics“"
            : @"Tell me what you want to hear and I look for real songs on Spotify:\n"
              @"• a theme: “hardtekk”, “white girl music”, “sad songs”\n"
              @"• something similar: “songs like Blinding Lights”\n"
              @"• more exactly: “only German”, “no rap”, “from the 90s”, “harder”, “more”\n"
              @"• to play: “play the third”, “add them to the queue”, “save”\n"
              @"• the player: “pause”, “next song”, “repeat this song”, “stop in 30 minutes”\n"
              @"• several artists: “mix of Drake and Travis Scott”\n"
              @"• settings: “ads off”, “turn on AutoMix”, “open Lyrics”";
        case SGAIIntentWho: return german
            ? @"Ich bin Taurus AI und kenne mich mit Musik aus. Du sagst mir ein Thema oder eine Stimmung, ich lese dazu Spotifys Playlists und suche die Songs raus, die am besten passen. Dein Chat bleibt auf deinem iPhone."
            : @"I'm Taurus AI and I know my way around music. You give me a theme or a mood, I read Spotify's playlists on it and pick the songs that fit best. Your chat stays on your iPhone.";
        case SGAIIntentQuestion: return pick(german
            ? @[@"Da bin ich überfragt. Ich kenne mich mit Musik aus und kann die Einstellungen von Taurus ändern. Soll ich nach Songs dazu suchen?",
                @"Das kann ich dir nicht beantworten, bei Musik und den Einstellungen von Taurus helfe ich dir aber gern."]
            : @[@"I can't answer that one. I know music, and I can change Taurus' settings. Shall I look for songs about it?",
                @"That one is beyond me, but I'm glad to help with music and with Taurus' settings."], seed);
        default: return german ? @"Das hab ich nicht ganz verstanden. Nenn mir ein Thema, eine Stimmung, einen Künstler oder einen Song." : @"I didn't quite get that. Give me a theme, a mood, an artist or a song.";
    }
}

NSString *SGAISayDeed(SGAIWish *wish, NSString *title, NSUInteger count) {
    BOOL german = wish.german;
    NSString *what = title.length ? [NSString stringWithFormat:german ? @"„%@“" : @"“%@”", title] : (german ? @"Das" : @"It");
    switch (wish.intent) {
        case SGAIIntentPlay: return [NSString stringWithFormat:german ? @"%@ läuft." : @"%@ is playing.", what];
        case SGAIIntentShuffle: return [NSString stringWithFormat:german ? @"%@ läuft, gemischt." : @"%@ is playing, shuffled.", what];
        case SGAIIntentSave: return [NSString stringWithFormat:german ? @"%@ ist gespeichert. Du findest es unter Mod Settings, Saved Queues." : @"%@ is saved. You find it in Mod Settings, Saved Queues.", what];
        case SGAIIntentQueue: return count == 1 ? (german ? @"Steht in der Warteschlange." : @"Added to your queue.")
                                                : [NSString stringWithFormat:german ? @"%lu Songs stehen in der Warteschlange." : @"%lu songs added to your queue.", (unsigned long)count];
        default: return @"";
    }
}

NSString *SGAISayPlaying(SGAISong *song, BOOL german) {
    if (!song.title.length) return german ? @"Gerade läuft nichts. Sag mir, was du hören willst." : @"Nothing is playing. Tell me what you want to hear.";
    NSMutableString *text = [NSMutableString stringWithFormat:german ? @"Gerade läuft „%@“ von %@." : @"“%@” by %@ is playing.", song.title, song.artistLine];
    NSMutableArray<NSString *> *facts = [NSMutableArray array];
    if (song.year) [facts addObject:[NSString stringWithFormat:german ? @"von %ld" : @"from %ld", (long)song.year]];
    if (song.bpm > 0) [facts addObject:[NSString stringWithFormat:@"%.0f BPM", song.bpm]];
    if (song.album.length) [text appendFormat:german ? @" Er ist auf dem Album „%@“." : @" It's on the album “%@”.", song.album];
    if (song.durationMs > 0) [text appendFormat:german ? @" Er geht %ld:%02ld Minuten." : @" It runs %ld:%02ld minutes.", (long)(song.durationMs / 60000), (long)(song.durationMs / 1000 % 60)];
    if (facts.count) [text appendFormat:german ? @" Der Song ist %@." : @" The song is %@.", [facts componentsJoinedByString:german ? @" und hat " : @" and at "]];
    if (song.keywords.count) {
        NSArray<NSString *> *shown = [[song.keywords subarrayWithRange:NSMakeRange(0, MIN(5, song.keywords.count))] valueForKey:@"shown"];
        [text appendFormat:german ? @" Spotify beschreibt ihn so: %@." : @" Spotify describes it as %@.", [shown componentsJoinedByString:@", "]];
    }
    return text;
}

NSString *SGAIStepSearching(SGAIWish *wish) {
    NSString *name = wish.intent == SGAIIntentLike || wish.intent == SGAIIntentBy ? wish.like ?: wish.title : wish.title;
    if (!name.length) return wish.german ? @"Suche Songs …" : @"Looking for songs…";
    return [NSString stringWithFormat:wish.german ? @"Suche nach %@ …" : @"Looking for %@…", name];
}

NSString *SGAIStepReading(NSUInteger playlists, BOOL german) {
    if (playlists == 1) return german ? @"Höre in eine Playlist rein …" : @"Going through a playlist…";
    return [NSString stringWithFormat:german ? @"Höre in %lu Playlists rein …" : @"Going through %lu playlists…", (unsigned long)playlists];
}

NSString *SGAIStepSorting(NSUInteger songs, BOOL german) {
    return [NSString stringWithFormat:german ? @"Suche aus %lu Songs die besten raus …" : @"Picking the best of %lu songs…", (unsigned long)songs];
}

NSString *SGAISayLead(SGAISong *song, NSUInteger others, BOOL german) {
    NSString *text = [NSString stringWithFormat:german ? @"Hier ist „%@“ von %@" : @"Here is “%@” by %@", song.title, song.artistLine];
    return [text stringByAppendingString:others ? (german ? @", und dazu Songs, die passen." : @", with songs that go with it.") : @"."];
}

#pragma mark - what to say next

SGAIChip *SGAIConnectChip(BOOL german) {
    return [SGAIChip chip:german ? @"AI verbinden" : @"Connect an AI" says:german ? @"andere ai" : @"another ai" symbol:@"sparkles"];
}

NSArray<SGAIChip *> *SGAIChipsForThemes(NSArray<SGAITheme *> *themes) {
    NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
    for (SGAITheme *theme in themes) [chips addObject:[SGAIChip chipForTheme:theme]];
    return chips;
}

NSArray<SGAIChip *> *SGAIChipsAfter(SGAIWish *wish, NSArray<SGAISong *> *songs, uint32_t seed) {
    BOOL german = wish.german;
    NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
    if (wish.intent != SGAIIntentTop) [chips addObject:[SGAIChip chip:german ? @"Mehr davon" : @"More" says:german ? @"mehr davon" : @"more" symbol:@"plus"]];
    BOOL looks = wish.intent == SGAIIntentSongs || wish.intent == SGAIIntentSurprise || wish.intent == SGAIIntentLike;
    // Where there is a tempo to go by: harder for what is fast, calmer for what is slow, both in between.
    double sum = 0;
    NSUInteger timed = 0, foreign = 0;
    for (SGAISong *song in songs) {
        if (song.bpm > 0) { sum += song.bpm; timed++; }
        if (song.languages.count && ![song.languages containsObject:@"de"]) foreign++;
    }
    double tempo = timed ? sum / timed : 0;
    if (looks && !wish.push) {
        if (!timed || tempo >= 112) [chips addObject:[SGAIChip chip:german ? @"Härter" : @"Harder" says:german ? @"härter" : @"harder" symbol:@"flame"]];
        if (!timed || tempo < 135) [chips addObject:[SGAIChip chip:german ? @"Ruhiger" : @"Calmer" says:german ? @"ruhiger" : @"calmer" symbol:@"leaf"]];
    }
    if (looks && german && !wish.language && (!songs.count || foreign * 3 >= songs.count || !songs.firstObject.languages)) {
        [chips addObject:[SGAIChip chip:@"Nur deutsche" says:@"nur deutsche" symbol:@"character.bubble"]];
    }
    NSMutableSet<NSString *> *taken = [NSMutableSet setWithArray:[wish.themes valueForKey:@"name"] ?: @[]];
    NSMutableArray<SGAITheme *> *beside = [NSMutableArray array];
    for (SGAITheme *theme in wish.themes) {
        for (NSString *name in theme.related) {
            SGAITheme *other = SGAIThemeNamed(name);
            if (!other || [taken containsObject:other.name] || beside.count >= 4) continue;
            [taken addObject:other.name];
            [beside addObject:other];
        }
    }
    [chips addObjectsFromArray:SGAIChipsForThemes(beside)];
    if (!beside.count) [chips addObject:[SGAIChip chip:german ? @"Themen zeigen" : @"Show themes" says:german ? @"Themen" : @"themes" symbol:@"square.grid.2x2"]];
    return chips;
}
