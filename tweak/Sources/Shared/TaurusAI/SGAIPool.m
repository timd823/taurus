#import "SGAIPool.h"

#pragma mark - words

// Whether the words stand in the text as whole words, both folded.
static BOOL holds(NSString *text, NSString *words) {
    if (!text.length || !words.length) return NO;
    return [[NSString stringWithFormat:@" %@ ", text] rangeOfString:[NSString stringWithFormat:@" %@ ", words]].location != NSNotFound;
}

static BOOL holdsAny(NSString *text, NSArray<NSString *> *words) {
    for (NSString *word in words) {
        if (holds(text, word)) return YES;
    }
    return NO;
}

NSArray<NSString *> *SGAIDecadeWords(NSInteger fromYear, NSInteger toYear) {
    if (fromYear < 1920 || fromYear % 10 || (toYear && toYear != fromYear + 9)) return @[];
    NSInteger two = fromYear % 100;
    NSMutableArray<NSString *> *words = [NSMutableArray arrayWithArray:@[
        [NSString stringWithFormat:@"%lds", (long)fromYear], [NSString stringWithFormat:@"%lder", (long)fromYear],
        [NSString stringWithFormat:@"%02lds", (long)two], [NSString stringWithFormat:@"%02lder", (long)two],
    ]];
    NSDictionary<NSNumber *, NSArray<NSString *> *> *spoken = @{
        @1960: @[@"sixties", @"sechziger"], @1970: @[@"seventies", @"siebziger"], @1980: @[@"eighties", @"achtziger"],
        @1990: @[@"nineties", @"neunziger"], @2000: @[@"noughties", @"nullerjahre"],
    };
    [words addObjectsFromArray:spoken[@(fromYear)] ?: @[]];
    return words;
}

// The ways a language is written in a playlist's name.
static NSArray<NSString *> *languageWords(SGAIWish *wish) {
    if (!wish.language) return @[];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    if (SGAILanguageKeyword(wish.language)) [words addObject:SGAILanguageKeyword(wish.language)];
    if (wish.languageWord.length) [words addObject:SGAIFold(wish.languageWord)];
    if ([wish.language isEqualToString:@"de"]) [words addObjectsFromArray:@[@"deutsch", @"deutsche", @"deutscher", @"deutsches", @"deutschen", @"germany", @"deutschland"]];
    if ([wish.language isEqualToString:@"en"]) [words addObjectsFromArray:@[@"english", @"englisch", @"englische"]];
    return words;
}

// Keywords that say a song misses the feeling asked for, less those another of the themes is about: "sad techno".
static NSArray<NSString *> *againstWords(SGAIWish *wish) {
    NSMutableArray<NSString *> *against = [NSMutableArray array];
    for (SGAITheme *theme in wish.themes) {
        for (NSString *word in theme.against) {
            BOOL asked = holds(wish.core, word) || (wish.push > 0 && [@[@"energetic", @"workout", @"club", @"party"] containsObject:word]);
            for (SGAITheme *other in wish.themes) asked |= other != theme && !other.against.count && (holdsAny(word, other.words) || holds(SGAIFold(other.name), word) || [other.words containsObject:word]);
            if (!asked && ![against containsObject:word]) [against addObject:word];
        }
    }
    return against;
}

#pragma mark - playlists

double SGAIPlaylistWeight(SGAIHit *hit, NSUInteger place, SGAIWish *wish) {
    NSString *name = SGAIFold(hit.name);
    double match = 0.15;
    NSArray<NSString *> *asked = [wish.core componentsSeparatedByString:@" "];
    if (wish.core.length) {
        if ([name isEqualToString:wish.core] || [name isEqualToString:SGAIFold(wish.text)]) match = 1;
        else if (holds(name, wish.core)) match = 0.95;
        else {
            NSUInteger found = 0;
            for (NSString *word in asked) found += holds(name, word);
            if (asked.count > 1 && found) match = found == asked.count ? 0.85 : 0.25 + 0.35 * found / asked.count;
        }
    }
    // Any of a theme's names is as good as the words it was asked with: "tekk" for "Hardtekk".
    if (wish.themes.count) {
        NSUInteger found = 0;
        for (SGAITheme *theme in wish.themes) {
            if (holdsAny(name, theme.aliases)) found++;
        }
        if (found) match = MAX(match, 0.5 + 0.4 * found / wish.themes.count);
    }
    for (NSString *search in wish.searches) {
        if (holds(name, SGAIFold(search))) match = MAX(match, 0.85);
    }
    // Only on top of the rest: a German party is not what German hardtekk was.
    BOOL about = match >= 0.5;
    if (wish.language) match = holdsAny(name, languageWords(wish)) ? match + (about ? 0.15 : 0.02) : match * 0.7;
    NSArray<NSString *> *decade = SGAIDecadeWords(wish.fromYear, wish.toYear);
    if (decade.count) {
        if (holdsAny(name, decade)) match += about ? 0.15 : 0.02;
        else {
            // "Best of the 80s" for songs of the nineties.
            for (NSInteger other = 1950; other <= 2020; other += 10) {
                if (other == wish.fromYear || !holdsAny(name, SGAIDecadeWords(other, other + 9))) continue;
                match *= 0.3;
                break;
            }
        }
    }
    for (NSString *word in wish.without) {
        if (holds(name, word)) match *= 0.15;
    }
    // "Night Drive Party Hits" is somebody's party.
    if (holdsAny(name, againstWords(wish))) match *= 0.4;
    // A million followers is as good as it gets; most playlists of a theme have a few hundred, some say nothing.
    double followed = hit.followers > 0 ? 0.65 + 0.35 * MIN(1, log10(1 + (double)hit.followers) / 6) : 0.75;
    // A playlist of three songs says little, one of a thousand is somebody's everything.
    double size = !hit.count ? 0.9 : hit.count < 8 ? 0.4 : hit.count > 600 ? 0.6 : hit.count > 300 ? 0.8 : 1;
    return match * followed * size * (hit.bySpotify ? 1.15 : 1) / (1 + 0.04 * place);
}

NSArray<SGAIHit *> *SGAIPlaylistsWorthReading(NSArray<SGAIHit *> *hits, SGAIWish *wish, NSUInteger most) {
    NSMutableArray<NSArray *> *weighed = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    NSUInteger place = 0;
    for (SGAIHit *hit in hits) {
        if (hit.kind != SGAIHitPlaylist || !SGAIIdentifier(hit.uri) || [seen containsObject:hit.uri]) continue;
        [seen addObject:hit.uri];
        [weighed addObject:@[@(SGAIPlaylistWeight(hit, place++, wish)), hit]];
    }
    [weighed sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray *a, NSArray *b) { return [b[0] compare:a[0]]; }];
    NSMutableArray<SGAIHit *> *worth = [NSMutableArray array];
    double best = [weighed.firstObject.firstObject doubleValue];
    for (NSArray *pair in weighed) {
        // One that is far less about it than the best only adds noise, unless there is little else.
        if (worth.count >= most || (worth.count >= 3 && [pair[0] doubleValue] < best * 0.4)) break;
        [worth addObject:pair[1]];
    }
    return worth;
}

#pragma mark - the pool

@interface SGAIEntry : NSObject
@property (nonatomic, strong) SGAISong *song;
@property (nonatomic) double heard;        // the sources' weights added up
@property (nonatomic) NSUInteger sources;  // how many hold it
@property (nonatomic) NSUInteger order;    // when it came in
@property (nonatomic) double score;
@property (nonatomic) BOOL known;          // its data came (learn:)
@property (nonatomic) BOOL late;           // came out after the years asked for
@end

@implementation SGAIEntry
@end

@implementation SGAIPool {
    SGAIWish *_wish;
    uint32_t _seed;
    NSMutableDictionary<NSString *, SGAIEntry *> *_entries;
    NSMutableArray<SGAIEntry *> *_order;
}

- (instancetype)initWithWish:(SGAIWish *)wish seed:(uint32_t)seed {
    if ((self = [super init])) {
        _wish = wish;
        _seed = seed;
        _entries = [NSMutableDictionary dictionary];
        _order = [NSMutableArray array];
    }
    return self;
}

- (NSUInteger)count { return _order.count; }

- (SGAIEntry *)entry:(NSString *)uri {
    SGAIEntry *entry = _entries[uri];
    if (entry) return entry;
    entry = [SGAIEntry new];
    entry.order = _order.count;
    _entries[uri] = entry;
    [_order addObject:entry];
    return entry;
}

// Its first thirty count whole, what stands further down counts less and less, never under half.
static double standing(NSUInteger place) {
    return place < 30 ? 1 : MAX(0.5, 1 - (place - 30) / 140.0);
}

- (void)addSongs:(NSArray<SGAISong *> *)songs weight:(double)weight {
    NSUInteger place = 0;
    for (SGAISong *song in songs) {
        if (!SGAIIsTrack(song.uri)) continue;
        SGAIEntry *entry = [self entry:song.uri];
        if (entry.song) [entry.song learnFrom:song];
        else entry.song = song;
        entry.heard += weight * standing(place++);
        entry.sources++;
    }
}

- (void)addTracks:(NSArray<NSString *> *)uris weight:(double)weight {
    NSUInteger place = 0;
    for (NSString *uri in uris) {
        if (!SGAIIsTrack(uri)) continue;
        SGAIEntry *entry = [self entry:uri];
        if (!entry.song) {
            entry.song = [SGAISong new];
            entry.song.uri = uri;
        }
        entry.heard += weight * standing(place++);
        entry.sources++;
    }
}

- (void)learn:(NSDictionary<NSString *, SGAISong *> *)data {
    [data enumerateKeysAndObjectsUsingBlock:^(NSString *uri, SGAISong *known, BOOL *stop) {
        SGAIEntry *entry = self->_entries[uri];
        if (!entry) return;
        // The data is the better source of the two for all it says.
        [known learnFrom:entry.song];
        entry.song = known;
        entry.known = YES;
    }];
}

- (SGAISong *)songAt:(NSString *)uri { return uri ? _entries[uri].song : nil; }

// The same number for the same song and seed, 0 to 1.
- (double)chance:(NSString *)uri {
    uint32_t hash = 2166136261u ^ _seed;
    for (NSUInteger i = 0; i < uri.length; i++) hash = (hash ^ (uint32_t)[uri characterAtIndex:i]) * 16777619u;
    hash ^= hash >> 15;
    hash *= 2246822519u;
    hash ^= hash >> 13;
    return (hash & 0xffffff) / (double)0x1000000;
}

static double byScore(NSMutableArray<SGAIEntry *> *entries) {
    [entries sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SGAIEntry *a, SGAIEntry *b) {
        return a.score == b.score ? NSOrderedSame : a.score > b.score ? NSOrderedAscending : NSOrderedDescending;
    }];
    return entries.firstObject.score;
}

// What the sources alone say: each more that holds the song counts, and one held by many is what it is about.
- (double)support:(SGAIEntry *)entry {
    return entry.heard * (1 + 0.35 * (MIN(entry.sources, 6) - 1));
}

static BOOL isIn(NSSet<NSString *> *set, SGAISong *song) {
    return set.count && ([set containsObject:song.uri] || (song.title.length && [set containsObject:song.sameness]));
}

- (BOOL)given:(SGAISong *)song { return isIn(self.skip, song); }

- (NSArray<NSString *> *)wanting:(NSUInteger)most {
    NSMutableArray<SGAIEntry *> *entries = [NSMutableArray array];
    for (SGAIEntry *entry in _order) {
        if (entry.known || [self given:entry.song]) continue;
        // Mostly the ones the sources agree on, with enough chance that asking again brings others.
        entry.score = [self support:entry] * (0.8 + 0.4 * [self chance:entry.song.uri]);
        [entries addObject:entry];
    }
    byScore(entries);
    NSMutableArray<NSString *> *uris = [NSMutableArray array];
    for (SGAIEntry *entry in entries) {
        if (uris.count >= most) break;
        [uris addObject:entry.song.uri];
    }
    return uris;
}

#pragma mark - how well a song fits

static NSString *keywordLine(SGAISong *song) {
    return [[song.keywords valueForKey:@"text"] componentsJoinedByString:@" | "] ?: @"";
}

// What the wish keeps out: an artist, a genre, a word such as "remix".
- (BOOL)unwanted:(SGAISong *)song {
    if (_wish.clean && song.explicitly) return YES;
    NSString *title = SGAIFold(song.title);
    for (NSString *word in _wish.without) {
        for (NSString *artist in song.artists) {
            if (holds(SGAIFold(artist), word)) return YES;
        }
        if (holds(title, word)) return YES;
        // A genre, by the word itself and by what Spotify calls it: no "rap" is no "german hip hop" either.
        SGAITheme *theme = SGAIThemeIn(word);
        NSArray<NSString *> *names = theme.words.count ? [theme.words subarrayWithRange:NSMakeRange(0, MIN(2, theme.words.count))] : @[];
        NSUInteger place = 0;
        for (SGAIKeyword *keyword in song.keywords) {
            if (place++ >= 6) break;
            if (holds(keyword.text, word) || holdsAny(keyword.text, names)) return YES;
        }
    }
    return NO;
}

static NSSet<NSString *> *languageKeywords(void) {
    static NSSet<NSString *> *known;
    if (!known) {
        NSMutableSet<NSString *> *found = [NSMutableSet set];
        for (NSString *code in @[@"de", @"en", @"es", @"fr", @"it", @"tr", @"pl", @"ru", @"pt", @"ja", @"ko", @"ar", @"nl", @"sv", @"el", @"uk", @"ro", @"sr", @"hr", @"sq", @"hi"]) {
            NSString *keyword = SGAILanguageKeyword(code);
            if (keyword) [found addObject:keyword];
        }
        known = found;
    }
    return known;
}

// 1 when nothing is asked for, more for a song in the language wanted, 0 for one in another or with no words at all.
- (double)languageFit:(SGAISong *)song {
    NSString *wanted = _wish.language, *kept = _wish.withoutLanguage;
    if (!wanted && !kept) return 1;
    NSString *wantedWord = SGAILanguageKeyword(wanted), *keptWord = SGAILanguageKeyword(kept);
    BOOL inWanted = NO, inKept = NO, inOther = NO;
    for (NSString *code in song.languages) {
        if ([code isEqualToString:wanted]) inWanted = YES;
        else if ([code isEqualToString:kept]) inKept = YES;
        else inOther = YES;
    }
    if (!song.languages) {
        for (SGAIKeyword *keyword in song.keywords) {
            // "german", "german hip hop"; "deutschrap" says it as well.
            NSString *first = [keyword.text componentsSeparatedByString:@" "].firstObject;
            BOOL german = [keyword.text hasPrefix:@"deutsch"] || [keyword.text isEqualToString:@"schlager"] || [keyword.text isEqualToString:@"ndw"];
            NSString *word = german ? @"german" : first;
            if (wantedWord && [word isEqualToString:wantedWord]) inWanted = YES;
            else if (keptWord && [word isEqualToString:keptWord]) inKept = YES;
            else if (keyword.type == SGAIKeywordLanguage && [languageKeywords() containsObject:word]) inOther = YES;
        }
    }
    if (inKept) return 0;
    if (!wanted) return 1;
    return inWanted ? 1.4 : inOther ? 0 : 0.5;
}

static const double kLate = 0.1;

- (double)yearFit:(SGAISong *)song {
    if (!_wish.fromYear && !_wish.toYear) return 1;
    // The keyword knows the song, the year only the release: a hit of 1994 is on albums of 2015 too, so one that came
    // out later is a last resort, while one that came out before is of another time for sure.
    NSString *line = keywordLine(song);
    for (NSString *word in SGAIDecadeWords(_wish.fromYear, _wish.toYear)) {
        if ([line rangeOfString:word].location != NSNotFound) return 1.4;
    }
    if (!song.year) return 0.6;
    if (_wish.fromYear && song.year < _wish.fromYear) return 0;
    if (_wish.toYear && song.year > _wish.toYear) return kLate;
    return 1.4;
}

static NSArray<NSString *> *hardWords(void) {
    return @[@"hard", @"harder", @"heavy", @"aggressive", @"intense", @"energetic", @"high energy", @"hardcore", @"fast", @"rave", @"powerful", @"loud", @"angry"];
}

static NSArray<NSString *> *calmWords(void) {
    return @[@"calm", @"chill", @"chillout", @"relaxing", @"relaxed", @"mellow", @"soft", @"acoustic", @"soothing", @"gentle", @"peaceful", @"laid back", @"slow", @"ambient", @"sleep", @"downtempo"];
}

static NSUInteger hitsIn(SGAISong *song, NSArray<NSString *> *words) {
    NSUInteger hits = 0;
    for (SGAIKeyword *keyword in song.keywords) hits += holdsAny(keyword.text, words);
    return hits;
}

- (double)pushFit:(SGAISong *)song middle:(double)middle {
    if (!_wish.push) return 1;
    double way = _wish.push > 0 ? 1 : -1, fit = 1;
    if (song.bpm > 0 && middle > 0) fit *= 1 + way * MAX(-0.6, MIN(0.6, 2.2 * (song.bpm - middle) / middle));
    NSUInteger hard = MIN(2, hitsIn(song, hardWords())), calm = MIN(2, hitsIn(song, calmWords()));
    fit *= way > 0 ? (1 + 0.25 * hard) * (calm ? 0.5 : 1) : (1 + 0.3 * calm) * (hard ? 0.45 : 1);
    return fit;
}

- (double)fameFit:(SGAIEntry *)entry {
    NSInteger fame = entry.song.popularity;
    if (_wish.known > 0) return fame >= 0 ? 0.3 + 1.2 * fame / 100 : 1 + 0.2 * MIN(entry.sources, 5);
    if (_wish.known < 0) return fame >= 0 ? (fame > 65 ? 0.08 : 1.4 - fame / 60.0) : 1.0 / entry.sources;
    return fame >= 0 ? 0.85 + 0.3 * fame / 100 : 1;
}

- (double)instrumentalFit:(SGAISong *)song {
    if (!_wish.instrumental) return 1;
    if ([song.languages containsObject:@"zxx"] || [keywordLine(song) rangeOfString:@"instrumental"].location != NSNotFound) return 1.5;
    return song.languages.count ? 0.1 : 0.5;
}

#pragma mark - choosing

- (double)middleTempo:(NSArray<SGAIEntry *> *)entries {
    NSMutableArray<NSNumber *> *tempos = [NSMutableArray array];
    for (SGAIEntry *entry in entries) {
        if (entry.song.bpm > 0) [tempos addObject:@(entry.song.bpm)];
    }
    if (!tempos.count) return 0;
    [tempos sortUsingSelector:@selector(compare:)];
    return tempos[tempos.count / 2].doubleValue;
}

- (NSArray<SGAISong *> *)best:(NSUInteger)count {
    NSMutableArray<SGAIEntry *> *entries = [NSMutableArray array];
    double strongest = 0;
    for (SGAIEntry *entry in _order) {
        SGAISong *song = entry.song;
        // Without a name there is nothing to show: its data never came.
        if (!song.title.length || !song.artists.count || [self given:song] || [self unwanted:song]) continue;
        if (self.blocked && self.blocked(song)) continue;
        entry.score = [self support:entry];
        strongest = MAX(strongest, entry.score);
        [entries addObject:entry];
    }
    if (!entries.count) return @[];

    // What Spotify's keywords say about this lot as a whole: "hard techno" is on most of the songs of a Hardtekk
    // playlist, and the ballad that somebody added has none of it.
    NSMutableDictionary<NSString *, NSNumber *> *common = [NSMutableDictionary dictionary];
    double all = 0;
    for (SGAIEntry *entry in entries) {
        if (!entry.song.keywords.count) continue;
        all += entry.score;
        for (NSString *text in [NSSet setWithArray:[entry.song.keywords valueForKey:@"text"]]) common[text] = @([common[text] doubleValue] + entry.score);
    }
    NSMutableSet<NSString *> *asked = [NSMutableSet set];
    for (SGAITheme *theme in _wish.themes) [asked addObjectsFromArray:theme.words];
    if (_wish.core.length) [asked addObject:_wish.core];
    double *typical = calloc(entries.count, sizeof(double)), *named = calloc(entries.count, sizeof(double)), mostTypical = 0, mostNamed = 0;
    [entries enumerateObjectsUsingBlock:^(SGAIEntry *entry, NSUInteger i, BOOL *stop) {
        for (SGAIKeyword *keyword in entry.song.keywords) {
            typical[i] += all > 0 ? common[keyword.text].doubleValue / all : 0;
            for (NSString *word in asked) {
                if ([keyword.text isEqualToString:word]) named[i] += 1;
                else if (holds(keyword.text, word) || holds(word, keyword.text)) named[i] += 0.4;
            }
        }
        if (entry.song.keywords.count) typical[i] /= sqrt(entry.song.keywords.count);
    }];
    for (NSUInteger i = 0; i < entries.count; i++) {
        mostTypical = MAX(mostTypical, typical[i]);
        mostNamed = MAX(mostNamed, named[i]);
    }

    NSArray<NSString *> *against = againstWords(_wish);
    double middle = [self middleTempo:entries];
    [entries enumerateObjectsUsingBlock:^(SGAIEntry *entry, NSUInteger i, BOOL *stop) {
        SGAISong *song = entry.song;
        // Held by twice as many is not twice as good: the root keeps a few hits from drowning all else.
        double score = sqrt(entry.score / strongest);
        if (song.keywords.count) {
            if (mostTypical > 0) score *= 0.65 + 0.5 * typical[i] / mostTypical;
            if (mostNamed > 0) score *= 0.75 + 0.45 * MIN(1, named[i] / mostNamed);
            // A hit is in playlists of any name, so for a feeling its own keywords count for more than how many hold it.
            if (against.count) {
                NSUInteger misses = MIN(3, hitsIn(song, against));
                if (named[i] < 0.4) score *= misses ? 0.15 : 0.6;
                else if (misses) score *= named[i] >= misses ? 0.8 : 0.45;
            }
        }
        double year = [self yearFit:song];
        entry.late = year == kLate;
        score *= year * [self languageFit:song] * [self pushFit:song middle:middle] * [self fameFit:entry] * [self instrumentalFit:song];
        // A song in two versions is taken for the one that was sung first; sped up and slowed ones only when asked for.
        NSString *title = SGAIFold(song.title);
        for (NSString *version in @[@"karaoke", @"sped up", @"slowed", @"instrumental", @"tribute", @"cover", @"live", @"8d"]) {
            if (holds(title, version) && !holds(self->_wish.core, version) && !(self->_wish.instrumental && [version isEqualToString:@"instrumental"])) score *= 0.35;
        }
        if (isIn(self.stale, song)) score *= 0.6;
        entry.score = score * (0.84 + 0.32 * [self chance:song.uri]);
    }];
    free(typical);
    free(named);
    byScore(entries);

    NSUInteger most = self.perArtist ?: 2;
    NSMutableArray<SGAISong *> *chosen = [NSMutableArray array];
    NSMutableArray<SGAIEntry *> *over = [NSMutableArray array];
    NSCountedSet<NSString *> *artists = [NSCountedSet set];
    NSMutableSet<NSString *> *taken = [NSMutableSet set];
    double least = entries.firstObject.score * 0.03;
    for (SGAIEntry *entry in entries) {
        if (chosen.count >= count || entry.score <= least) break;
        // Only to fill up a short answer.
        if (entry.late && chosen.count >= 8) continue;
        NSString *artist = SGAIFold(entry.song.artists.firstObject), *same = entry.song.sameness;
        if ([taken containsObject:same]) continue;
        [taken addObject:same];
        if ([artists countForObject:artist] >= most) {
            [over addObject:entry];
            continue;
        }
        [artists addObject:artist];
        [chosen addObject:entry.song];
    }
    for (SGAIEntry *entry in over) {
        if (chosen.count >= MIN(count, (NSUInteger)10)) break;
        [chosen addObject:entry.song];
    }
    return [self spread:chosen];
}

// No artist twice in a row where it can be helped: the next song of another one moves up.
- (NSArray<SGAISong *> *)spread:(NSMutableArray<SGAISong *> *)songs {
    for (NSUInteger i = 1; i < songs.count; i++) {
        NSString *before = songs[i - 1].artists.firstObject;
        if (![songs[i].artists.firstObject isEqualToString:before]) continue;
        for (NSUInteger j = i + 1; j < songs.count; j++) {
            if ([songs[j].artists.firstObject isEqualToString:before]) continue;
            SGAISong *moved = songs[j];
            [songs removeObjectAtIndex:j];
            [songs insertObject:moved atIndex:i];
            break;
        }
    }
    return songs;
}

@end
