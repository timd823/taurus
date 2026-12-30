#import "SGAIEngine.h"
#import "SGAIPool.h"

// How long each part may take before the answer goes on with what there is.
static const NSTimeInterval kThinking = 9, kSearching = 8, kReading = 7, kLearning = 7;
static const NSUInteger kSongs = 20, kMostSongs = 60;

@implementation SGAIWorld
@end

// One answer on its way.
@interface SGAIRun : NSObject
@property (nonatomic, strong) SGAIWish *wish;
@property (nonatomic, strong) SGAIPool *pool;
@property (nonatomic, strong) NSMutableArray<SGAIHit *> *playlists, *tracks, *artists;   // what the search found
@property (nonatomic, strong) NSMutableSet<NSString *> *read;                              // the playlists read
@property (nonatomic, strong) NSMutableArray<NSString *> *sure;                             // URIs of the theme's own songs, not gone out from yet
@property (nonatomic, strong) SGAISong *lead;                  // asked for by its name: stands first
@property (nonatomic, copy) NSSet<NSString *> *only;           // the artists asked for, folded
@property (nonatomic) BOOL more, again, over, reached, signedOut;
@property (nonatomic, copy) void (^step)(NSString *step);
@property (nonatomic, copy) void (^done)(SGAIAnswer *answer);
@end

@implementation SGAIRun
- (instancetype)init {
    if ((self = [super init])) {
        _playlists = [NSMutableArray array];
        _tracks = [NSMutableArray array];
        _artists = [NSMutableArray array];
        _read = [NSMutableSet set];
        _sure = [NSMutableArray array];
    }
    return self;
}
@end

typedef void (^SGAIJob)(void (^ready)(void));

@implementation SGAIEngine {
    SGAIWorld *_world;
    SGAIRun *_run;
    SGAIRun *_last;   // the last one that gave songs from a pool: "more" goes on in it
}

- (instancetype)initWithWorld:(SGAIWorld *)world {
    if ((self = [super init])) {
        _world = world;
        _given = [NSMutableSet set];
        _offered = [NSMutableSet set];
        _seed = 1;
    }
    return self;
}

- (BOOL)busy { return _run != nil; }

- (void)stop {
    _run.over = YES;
    _run = nil;
}

- (void)log:(NSString *)format, ... NS_FORMAT_FUNCTION(1, 2) {
    if (!_world.log) return;
    va_list list;
    va_start(list, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:list];
    va_end(list);
    _world.log(line);
}

#pragma mark - asking

// Every job at once; `then` when all are ready, or after `seconds` with what came until then.
- (void)together:(NSArray<SGAIJob> *)jobs within:(NSTimeInterval)seconds then:(void (^)(void))then {
    __block NSUInteger left = jobs.count;
    __block BOOL gone = NO;
    void (^go)(void) = ^{
        if (gone) return;
        gone = YES;
        then();
    };
    if (!left) {
        go();
        return;
    }
    if (_world.after) _world.after(seconds, go);
    for (SGAIJob job in jobs) {
        __block BOOL ready = NO;
        job(^{
            if (ready) return;
            ready = YES;
            if (!--left) go();
        });
    }
}

// `read` makes something of an answer, or nil when it is none; then the other request has its turn, if there is one.
- (void)ask:(NSMutableURLRequest *)request or:(NSMutableURLRequest *)other for:(SGAIRun *)run named:(NSString *)name
       read:(id (^)(NSData *data))read reply:(void (^)(id found))reply {
    if (!request) {
        reply(nil);
        return;
    }
    _world.fetch(request, ^(NSData *data, NSInteger status) {
        id found = status == 200 && data.length ? read(data) : nil;
        if (status > 0) run.reached = YES;
        if (status == SGAIStatusSignedOut) run.signedOut = YES;
        [self log:@"%@ -> %ld, %lu bytes, %@", name, (long)status, (unsigned long)data.length,
            [found respondsToSelector:@selector(count)] ? [NSString stringWithFormat:@"%lu read", (unsigned long)[found count]] : found ? @"read" : @"nothing read"];
        if (found || !other || run.over || status == SGAIStatusSignedOut || status == SGAIStatusUnreached) {
            reply(found);
            return;
        }
        [self ask:other or:nil for:run named:[name stringByAppendingString:@" (second way)"] read:read reply:reply];
    });
}

- (SGAIJob)search:(NSString *)words kinds:(NSArray<NSString *> *)kinds limit:(NSUInteger)limit for:(SGAIRun *)run found:(void (^)(NSArray<SGAIHit *> *hits))found {
    return ^(void (^ready)(void)) {
        [self ask:SGAISearchRequest(words, kinds, limit, self->_world.locale) or:SGAIWebSearchRequest(words, kinds, limit) for:run
            named:[NSString stringWithFormat:@"search %@ \"%@\"", [kinds componentsJoinedByString:@"+"], words]
             read:^id(NSData *data) { return SGAIReadSearch(data); }
            reply:^(NSArray<SGAIHit *> *hits) {
            if (found) found(hits);
            ready();
        }];
    };
}

static void sortInto(SGAIRun *run, NSArray<SGAIHit *> *hits) {
    for (SGAIHit *hit in hits) {
        if (hit.kind == SGAIHitSong && hit.song) [run.tracks addObject:hit];
        else if (hit.kind == SGAIHitArtist && hit.name.length) [run.artists addObject:hit];
        else if (hit.kind == SGAIHitPlaylist) [run.playlists addObject:hit];
    }
}

- (SGAIJob)playlistsFor:(NSString *)words in:(SGAIRun *)run {
    return [self search:words kinds:@[@"playlist"] limit:20 for:run found:^(NSArray<SGAIHit *> *hits) { sortInto(run, hits); }];
}

// What Spotify would add to a playlist of that name, or to one with those songs in it.
- (SGAIJob)extend:(NSString *)title like:(NSArray<NSString *> *)like in:(SGAIRun *)run weight:(double)weight {
    return ^(void (^ready)(void)) {
        [self ask:SGAIExtendRequest(title, like, nil, 50) or:nil for:run named:[NSString stringWithFormat:@"songs for \"%@\" and %lu songs", title ?: @"", (unsigned long)like.count]
             read:^id(NSData *data) { return SGAIReadExtend(data); }
            reply:^(NSArray<SGAISong *> *songs) {
            [run.pool addSongs:songs weight:weight];
            ready();
        }];
    };
}

- (SGAIJob)read:(NSString *)playlist in:(SGAIRun *)run weight:(double)weight {
    [run.read addObject:playlist];
    return ^(void (^ready)(void)) {
        [self ask:SGAIPlaylistRequest(playlist) or:SGAIWebPlaylistRequest(playlist) for:run named:[@"playlist " stringByAppendingString:playlist]
             read:^id(NSData *data) { return SGAIReadPlaylist(data, NULL); }
            reply:^(NSArray<NSString *> *tracks) {
            [run.pool addTracks:tracks weight:weight];
            ready();
        }];
    };
}

// The radio of a song or an artist: a playlist's address first, then what is in it.
- (SGAIJob)radioOf:(NSString *)seed in:(SGAIRun *)run weight:(double)weight {
    return ^(void (^ready)(void)) {
        [self ask:SGAIMixRequest(seed) or:nil for:run named:[@"radio of " stringByAppendingString:seed]
             read:^id(NSData *data) { return SGAIReadMix(data); }
            reply:^(NSString *playlist) {
            if (!playlist || run.over) {
                ready();
                return;
            }
            [self read:playlist in:run weight:weight](ready);
        }];
    };
}

// The data of these tracks, a hundred to a request.
- (void)learn:(NSArray<NSString *> *)uris for:(SGAIRun *)run then:(void (^)(void))then {
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    for (NSUInteger at = 0; at < uris.count; at += SGAIDataLimit) {
        NSArray<NSString *> *part = [uris subarrayWithRange:NSMakeRange(at, MIN(SGAIDataLimit, uris.count - at))];
        [jobs addObject:^(void (^ready)(void)) {
            [self ask:SGAIDataRequest(part) or:nil for:run named:[NSString stringWithFormat:@"data of %lu songs", (unsigned long)part.count]
                 read:^id(NSData *data) { return SGAIReadData(data); }
                reply:^(NSDictionary<NSString *, SGAISong *> *songs) {
                [run.pool learn:songs];
                ready();
            }];
        }];
    }
    [self together:jobs within:kLearning then:then];
}

#pragma mark - answering

- (void)answer:(NSString *)message wish:(SGAIWish *)wish last:(SGAIWish *)last step:(void (^)(NSString *step))step done:(void (^)(SGAIAnswer *answer))done {
    [self stop];
    SGAIRun *run = [SGAIRun new];
    run.wish = wish;
    run.step = step;
    run.done = done;
    _run = run;
    BOOL free = wish.intent == SGAIIntentSongs || wish.intent == SGAIIntentLike || wish.intent == SGAIIntentBy || wish.intent == SGAIIntentUnclear || wish.intent == SGAIIntentQuestion;
    // A theme by its name and a change to the last wish need no reading between the lines.
    if (!_world.think || !free || [wish isTheme] || wish.likePlaying || !message.length || (wish.refines && wish.intent != SGAIIntentUnclear)) {
        [self run:run last:last];
        return;
    }
    if (step) step(wish.german ? @"Überlege …" : @"Thinking…");
    __block SGAIWish *better = nil;
    [self together:@[^(void (^ready)(void)) {
        self->_world.think(message, wish, last, ^(SGAIWish *thought) {
            better = thought;
            ready();
        });
    }] within:_world.patience ? _world.patience(message, wish) : kThinking then:^{
        if (run.over) return;
        [self log:@"thought: %@", better ? better.title : @"nothing, by the rules"];
        if (better) run.wish = better;
        [self run:run last:last];
    }];
}

- (void)finish:(SGAIRun *)run with:(SGAIAnswer *)answer {
    if (run.over) return;
    run.over = YES;
    if (_run == run) _run = nil;
    if (!answer.wish) answer.wish = run.wish;
    for (SGAISong *song in answer.songs) {
        [self.given addObject:song.uri];
        if (song.title.length) [self.given addObject:song.sameness];
    }
    for (SGAIChip *chip in answer.chips) {
        if (chip.theme) [self.offered addObject:chip.theme];
    }
    // The next answer rolls other dice.
    self.seed = self.seed * 1664525u + 1013904223u;
    if (run.done) run.done(answer);
}

- (NSArray<SGAIChip *> *)themes:(NSUInteger)count {
    NSDateComponents *now = _world.now ? _world.now() : nil;
    NSArray<SGAITheme *> *themes = SGAIThemesToOffer(count, now, self.seed, self.offered);
    if (themes.count < count) {
        [self.offered removeAllObjects];
        themes = SGAIThemesToOffer(count, now, self.seed, self.offered);
    }
    return SGAIChipsForThemes(themes);
}

- (void)say:(NSString *)text chips:(NSArray<SGAIChip *> *)chips for:(SGAIRun *)run {
    SGAIAnswer *answer = [SGAIAnswer new];
    answer.text = run.wish.say.length ? run.wish.say : text;
    answer.chips = chips;
    [self finish:run with:answer];
}

- (void)run:(SGAIRun *)run last:(SGAIWish *)last {
    SGAIWish *wish = run.wish;
    // The same once more wants others; a changed wish may have the ones it had, behind the new ones.
    run.again = last && !wish.refines && wish.intent == last.intent && [SGAICardTitle(wish) isEqualToString:SGAICardTitle(last)];
    run.pool = [self poolFor:run];
    [self log:@"wish %ld \"%@\" themes %@ like %@", (long)wish.intent, wish.title ?: @"", [[wish.themes valueForKey:@"name"] componentsJoinedByString:@"+"] ?: @"", wish.like ?: @""];
    switch (wish.intent) {
        case SGAIIntentSongs: [self songs:run]; return;
        case SGAIIntentLike: [self like:run]; return;
        case SGAIIntentBy: [self by:run]; return;
        case SGAIIntentForMe: [self forMe:run]; return;
        case SGAIIntentTop: [self top:run]; return;
        case SGAIIntentPlaying: [self playing:run]; return;
        case SGAIIntentSurprise: {
            SGAITheme *theme = SGAIThemesToOffer(12, nil, self.seed, self.offered).lastObject ?: SGAIThemes().firstObject;
            [self.offered addObject:theme.name];
            SGAIWish *drawn = SGAIWishForTheme(theme, wish.german);
            drawn.intent = SGAIIntentSurprise;
            drawn.playNow = wish.playNow;
            drawn.count = wish.count;
            run.wish = drawn;
            run.pool = [self poolFor:run];
            [self songs:run];
            return;
        }
        case SGAIIntentMore: [self more:run last:last]; return;
        case SGAIIntentThemes: {
            // "Themen für eine Party": the ones beside it.
            NSMutableArray<SGAITheme *> *beside = [NSMutableArray array];
            for (SGAITheme *theme in wish.themes) {
                for (NSString *name in theme.related) {
                    SGAITheme *other = SGAIThemeNamed(name);
                    if (other && ![beside containsObject:other]) [beside addObject:other];
                }
            }
            [self say:SGAISayThemes(wish.german, self.seed) chips:beside.count ? SGAIChipsForThemes(beside) : [self themes:9] for:run];
            return;
        }
        case SGAIIntentPlay: case SGAIIntentShuffle: case SGAIIntentSave: case SGAIIntentQueue: {
            SGAIAnswer *answer = [SGAIAnswer new];
            answer.deed = wish.intent == SGAIIntentPlay ? SGAIDeedPlay : wish.intent == SGAIIntentShuffle ? SGAIDeedShuffle : wish.intent == SGAIIntentSave ? SGAIDeedSave : SGAIDeedQueue;
            // The chat knows the last songs, and which one is the last of them.
            answer.place = wish.place;
            [self finish:run with:answer];
            return;
        }
        case SGAIIntentQuestion: {
            NSString *asked = [wish.text stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" ?!."]];
            NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
            // With "songs" in it, it is looked for.
            if (asked.length && asked.length <= 40) [chips addObject:[SGAIChip chip:wish.german ? @"Songs dazu suchen" : @"Look for songs" says:[(wish.german ? @"Songs zu " : @"songs for ") stringByAppendingString:asked] symbol:@"magnifyingglass"]];
            if (self.simple) [chips addObject:SGAIConnectChip(wish.german)];
            if (_world.settings) [chips addObject:SGAISettingsChip(wish.german)];
            [chips addObjectsFromArray:[self themes:4]];
            [self say:SGAISayTalk(wish, self.seed) chips:chips for:run];
            return;
        }
        case SGAIIntentHelp: {
            NSArray<SGAIChip *> *chips = [self themes:5];
            [self say:SGAISayTalk(wish, self.seed) chips:_world.settings ? [chips arrayByAddingObject:SGAISettingsChip(wish.german)] : chips for:run];
            return;
        }
        case SGAIIntentThanks: [self say:SGAISayTalk(wish, self.seed) chips:nil for:run]; return;
        case SGAIIntentUnclear: {
            NSArray<SGAIChip *> *chips = [self themes:5];
            [self say:SGAISayTalk(wish, self.seed) chips:self.simple ? [chips arrayByAddingObject:SGAIConnectChip(wish.german)] : chips for:run];
            return;
        }
        default: [self say:SGAISayTalk(wish, self.seed) chips:[self themes:6] for:run]; return;
    }
}

// Only the rules read the messages, where a language model could.
- (BOOL)simple {
    return _world.smart && !_world.smart();
}

- (SGAIPool *)poolFor:(SGAIRun *)run {
    SGAIPool *pool = [[SGAIPool alloc] initWithWish:run.wish seed:self.seed];
    if (run.more || run.again) pool.skip = self.given;
    else pool.stale = self.given;
    pool.blocked = _world.blocked;
    return pool;
}

- (NSUInteger)countFor:(SGAIWish *)wish {
    return wish.count > 0 ? MIN((NSUInteger)wish.count, kMostSongs) : kSongs;
}

// Wishes that leave out most of what a theme brings need more to choose from.
static NSUInteger candidates(SGAIWish *wish, NSUInteger count) {
    BOOL strict = wish.language || wish.withoutLanguage || wish.fromYear || wish.toYear || wish.without.count || wish.push || wish.known || wish.clean || wish.instrumental;
    return MAX(strict ? 300 : 100, count * 3);
}

// The songs of the pool, as an answer: their data first, then the best of them.
- (void)choose:(SGAIRun *)run {
    if (run.over) return;
    NSUInteger count = [self countFor:run.wish];
    if (run.step) run.step(SGAIStepSorting(run.pool.count, run.wish.german));
    NSArray<NSString *> *wanting = [run.pool wanting:candidates(run.wish, count)];
    if (run.lead) {
        [run.pool addSongs:@[run.lead] weight:0];
        if (![wanting containsObject:run.lead.uri]) wanting = [@[run.lead.uri] arrayByAddingObjectsFromArray:wanting];
    }
    [self learn:wanting for:run then:^{
        if (run.over) return;
        if (run.lead) run.lead = [run.pool songAt:run.lead.uri] ?: run.lead;
        NSArray<SGAISong *> *songs = [self best:count from:run];
        // All of it was given before: again is better than nothing.
        if (!songs.count && run.pool.skip.count) {
            run.pool.skip = nil;
            songs = [self best:count from:run];
        }
        [self give:songs for:run];
    }];
}

- (NSArray<SGAISong *> *)best:(NSUInteger)count from:(SGAIRun *)run {
    NSMutableArray<SGAISong *> *songs = [NSMutableArray array];
    if (run.lead) [songs addObject:run.lead];
    for (SGAISong *song in [run.pool best:run.only ? 1000 : count + songs.count]) {
        if (songs.count >= count) break;
        if (run.lead && [song.sameness isEqualToString:run.lead.sameness]) continue;
        if (run.only) {
            BOOL theirs = NO;
            for (NSString *artist in song.artists) theirs |= [run.only containsObject:SGAIFold(artist)];
            if (!theirs) continue;
        }
        [songs addObject:song];
    }
    return songs;
}

- (void)give:(NSArray<SGAISong *> *)songs for:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    SGAIAnswer *answer = [SGAIAnswer new];
    [self log:@"%lu songs of %lu", (unsigned long)songs.count, (unsigned long)run.pool.count];
    if (!songs.count) {
        answer.failure = run.reached ? SGAIFailureNothing : run.signedOut ? SGAIFailureSignedOut : SGAIFailureOffline;
        answer.text = SGAISayFailure(answer.failure, wish.german);
        if (answer.failure == SGAIFailureNothing) answer.chips = [self themes:6];
        [self finish:run with:answer];
        return;
    }
    _last = run;
    answer.songs = songs;
    answer.title = SGAICardTitle(wish);
    answer.text = wish.say.length && !run.more ? wish.say : run.lead ? SGAISayLead(run.lead, songs.count - 1, wish.german) : SGAISayFound(wish, songs.count, run.more, self.seed);
    answer.chips = SGAIChipsAfter(wish, songs, self.seed);
    if (wish.playNow) answer.deed = SGAIDeedPlay;
    [self finish:run with:answer];
}

#pragma mark - songs for words

static NSString *with(NSString *words, SGAIWish *wish) {
    NSMutableString *name = [NSMutableString stringWithString:words ?: @""];
    NSString *there = SGAIFold(words);
    if (wish.language) {
        NSString *word = wish.languageWord.length ? wish.languageWord : SGAILanguageKeyword(wish.language);
        // "deutsch" is in "deutschrap" and in "deutsche Lieder".
        NSString *stem = SGAIFold(word).length > 6 ? [SGAIFold(word) substringToIndex:6] : SGAIFold(word);
        if (stem.length && [there rangeOfString:stem].location == NSNotFound) [name appendFormat:@" %@", word];
    }
    NSArray<NSString *> *decade = SGAIDecadeWords(wish.fromYear, wish.toYear);
    NSString *year = decade.count ? (wish.fromYear < 2000 ? decade[wish.german ? 3 : 2] : decade[wish.german ? 1 : 0])
                   : wish.fromYear && wish.fromYear == wish.toYear ? [NSString stringWithFormat:@"%ld", (long)wish.fromYear] : nil;
    if (year) {
        BOOL named = [there rangeOfString:year].location != NSNotFound;
        for (NSString *word in decade) named |= [[NSString stringWithFormat:@" %@ ", there] rangeOfString:[NSString stringWithFormat:@" %@ ", word]].location != NSNotFound;
        if (!named) [name appendFormat:@" %@", year];
    }
    return name;
}

// What to look for, the best words first: as asked, then the ways the theme's playlists are called.
static NSArray<NSString *> *searchesFor(SGAIWish *wish) {
    NSMutableArray<NSString *> *all = [NSMutableArray array];
    NSMutableSet<NSString *> *seen = [NSMutableSet set];
    void (^add)(NSString *) = ^(NSString *words) {
        NSString *key = SGAIFold(words);
        if (!key.length || all.count >= 5 || [seen containsObject:key]) return;
        [seen addObject:key];
        [all addObject:words];
    };
    NSString *main = [wish isTheme] ? wish.themes.firstObject.name : wish.text;
    if (wish.push) add([(wish.push > 0 ? @"hard " : @"chill ") stringByAppendingString:main ?: @""]);
    add(with(main, wish));
    for (NSString *words in wish.searches) add(words);
    NSUInteger each = wish.themes.count > 1 ? 1 : 2;
    for (SGAITheme *theme in wish.themes) {
        NSUInteger added = 0;
        for (NSString *words in theme.searches) {
            if (added >= each) break;
            NSUInteger before = all.count;
            add(with(words, wish));
            added += all.count - before;
        }
    }
    return all;
}

- (void)songs:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    if (run.step) run.step(SGAIStepSearching(wish));
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    NSString *name = with([wish isTheme] ? wish.themes.firstObject.name : wish.text, wish);
    for (NSString *words in searchesFor(wish)) [jobs addObject:[self playlistsFor:words in:run]];
    [jobs addObject:[self extend:name like:nil in:run weight:0.8]];
    // Songs that are the theme beyond doubt, others each time: what Spotify would put next to them is read as well.
    NSArray<NSString *> *known = [wish isTheme] || [wish.themes.firstObject.aliases containsObject:wish.core] ? wish.themes.firstObject.songs : nil;
    if (known.count && !wish.push && !wish.language && !wish.fromYear && !wish.toYear) {
        NSUInteger start = self.seed % known.count;
        for (NSUInteger i = 0; i < MIN((NSUInteger)4, known.count); i++) [jobs addObject:[self pick:known[(start + i * 3) % known.count] in:run into:run.sure weight:0.8]];
    }
    // Songs and artists by these words: a name typed alone is one, and a theme such as Hardtekk is in many a title.
    [jobs addObject:[self search:wish.text.length ? wish.text : name kinds:@[@"track", @"artist"] limit:20 for:run found:^(NSArray<SGAIHit *> *hits) { sortInto(run, hits); }]];
    for (NSString *pick in wish.picks) {
        if (jobs.count > 20) break;
        [jobs addObject:[self pick:pick in:run into:nil weight:1.4]];
    }
    [self together:jobs within:kSearching then:^{ [self sift:run]; }];
}

// A song a language model thought of: only when Spotify has one of that name.
- (SGAIJob)pick:(NSString *)pick in:(SGAIRun *)run into:(NSMutableArray<NSString *> *)found weight:(double)weight {
    return [self search:pick kinds:@[@"track"] limit:3 for:run found:^(NSArray<SGAIHit *> *hits) {
        NSString *wanted = [NSString stringWithFormat:@" %@ ", SGAIFold(pick)];
        for (SGAIHit *hit in hits) {
            NSString *title = [hit.song.sameness componentsSeparatedByString:@"|"].firstObject;
            if (!title.length || [wanted rangeOfString:[NSString stringWithFormat:@" %@ ", title]].location == NSNotFound) continue;
            [run.pool addSongs:@[hit.song] weight:weight];
            [found addObject:hit.song.uri];
            break;
        }
    }];
}

// How many of the playlists found carry these words in their name.
static NSUInteger namedLike(NSArray<SGAIHit *> *playlists, NSString *core) {
    NSMutableSet<NSString *> *uris = [NSMutableSet set];
    for (SGAIHit *hit in playlists) {
        if ([[NSString stringWithFormat:@" %@ ", SGAIFold(hit.name)] rangeOfString:[NSString stringWithFormat:@" %@ ", core]].location != NSNotFound) [uris addObject:hit.uri];
    }
    return uris.count;
}

// `words` taken out of `text`, both folded; nil when they are not in it.
static NSString *without(NSString *text, NSString *words) {
    NSString *padded = [NSString stringWithFormat:@" %@ ", text];
    NSRange found = words.length ? [padded rangeOfString:[NSString stringWithFormat:@" %@ ", words]] : NSMakeRange(NSNotFound, 0);
    if (found.location == NSNotFound) return nil;
    return [[padded stringByReplacingCharactersInRange:found withString:@" "] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
}

// The song these words name: its title, with or without who sings it.
static SGAISong *songNamed(NSArray<SGAIHit *> *tracks, NSString *words) {
    NSString *asked = SGAIFold(words);
    if (!asked.length) return nil;
    for (SGAIHit *hit in [tracks subarrayWithRange:NSMakeRange(0, MIN(5, tracks.count))]) {
        NSString *title = [hit.song.sameness componentsSeparatedByString:@"|"].firstObject;
        NSString *rest = without(asked, title);
        for (NSString *artist in hit.song.artists) rest = without(rest ?: @"-", SGAIFold(artist)) ?: rest;
        for (NSString *word in @[@"von", @"by", @"feat", @"ft", @"und", @"and"]) rest = without(rest ?: @"-", word) ?: rest;
        if (rest && !rest.length) return hit.song;
    }
    return nil;
}

static BOOL sungBy(SGAISong *song, SGAIHit *artist) {
    if (!artist) return NO;
    if (artist.uri && [song.artistURIs containsObject:artist.uri]) return YES;
    for (NSString *name in song.artists) {
        if ([SGAIFold(name) isEqualToString:SGAIFold(artist.name)]) return YES;
    }
    return NO;
}

static SGAIHit *artistNamed(NSArray<SGAIHit *> *artists, NSString *words) {
    NSString *asked = [SGAIFold(words) stringByReplacingOccurrencesOfString:@" " withString:@""];
    for (SGAIHit *hit in artists) {
        if ([[SGAIFold(hit.name) stringByReplacingOccurrencesOfString:@" " withString:@""] isEqualToString:asked]) return hit;
    }
    return nil;
}

// "Kesha und Lady Gaga" are two, unless there is a band of that name.
static NSArray<NSString *> *namesIn(NSString *like) {
    NSString *text = like ?: @"";
    for (NSString *mark in @[@" und ", @" and ", @" & ", @" oder ", @" or ", @", "]) text = [text stringByReplacingOccurrencesOfString:mark withString:@"\n" options:NSCaseInsensitiveSearch range:NSMakeRange(0, text.length)];
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSString *part in [text componentsSeparatedByString:@"\n"]) {
        NSString *name = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (name.length && names.count < 4) [names addObject:name];
    }
    return names;
}

- (void)sift:(SGAIRun *)run {
    if (run.over) return;
    SGAIWish *wish = run.wish;
    BOOL open = !wish.themes.count && !wish.searches.count && !wish.picks.count && wish.intent == SGAIIntentSongs;
    NSUInteger playlists = namedLike(run.playlists, wish.core);
    if (open && wish.core.length) {
        SGAIHit *artist = artistNamed(run.artists, wish.core) ?: artistNamed(run.artists, wish.text);
        // Somebody is called anything: it is an artist who is meant when the songs found are theirs too.
        NSUInteger theirs = 0;
        for (SGAIHit *hit in [run.tracks subarrayWithRange:NSMakeRange(0, MIN(10, run.tracks.count))]) theirs += sungBy(hit.song, artist);
        if (artist && (theirs >= 4 || playlists < 2)) {
            // "Nina Chuba": the songs of hers, and that is what "more" goes on with.
            SGAIWish *by = [wish copy];
            by.intent = SGAIIntentBy;
            by.like = by.name = artist.name;
            by.seeds = @[artist.uri];
            run.wish = by;
            run.pool = [self poolFor:run];
            [self by:run];
            return;
        }
    }
    // "Apache und Luciano": artists, when Spotify has every one of them.
    if (open && playlists < 2 && !songNamed(run.tracks, wish.text)) {
        NSArray<NSString *> *names = namesIn(wish.text);
        if (names.count > 1) {
            [self artists:names in:run then:^(BOOL all) {
                if (run.over) return;
                if (!all) {
                    [self siftOn:run playlists:playlists open:open];
                    return;
                }
                SGAIWish *by = [wish copy];
                by.intent = SGAIIntentBy;
                by.like = by.name = wish.text;
                run.wish = by;
                run.pool = [self poolFor:run];
                [self by:run];
            }];
            return;
        }
    }
    [self siftOn:run playlists:playlists open:open];
}

// Whether there is an artist by each of these names.
- (void)artists:(NSArray<NSString *> *)names in:(SGAIRun *)run then:(void (^)(BOOL all))then {
    NSMutableSet<NSString *> *found = [NSMutableSet set];
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    for (NSString *name in names) {
        [jobs addObject:[self search:name kinds:@[@"artist"] limit:5 for:run found:^(NSArray<SGAIHit *> *hits) {
            NSMutableArray<SGAIHit *> *artists = [NSMutableArray array];
            for (SGAIHit *hit in hits) {
                if (hit.kind == SGAIHitArtist) [artists addObject:hit];
            }
            if (artistNamed(artists, name)) [found addObject:name];
        }]];
    }
    [self together:jobs within:kSearching then:^{ then(found.count == [NSSet setWithArray:names].count); }];
}

- (void)siftOn:(SGAIRun *)run playlists:(NSUInteger)playlists open:(BOOL)open {
    SGAIWish *wish = run.wish;
    if (wish.intent == SGAIIntentSongs && ![wish isTheme] && !wish.refines) {
        SGAISong *named = songNamed(run.tracks, wish.text) ?: open ? songNamed(run.tracks, wish.core) : nil;
        // "Party in the USA" is a song; "summer nights" is one as well, and yet what a lot of playlists are called.
        if (named && (wish.playNow || [wish.text componentsSeparatedByString:@" "].count >= 3 || (open && playlists < 4))) {
            run.lead = named;
            SGAIWish *like = [wish copy];
            like.intent = SGAIIntentLike;
            like.like = like.name = named.title;
            like.seeds = @[named.uri];
            run.wish = like;
            run.pool = [self poolFor:run];
            [self soundingLike:run];
            return;
        }
    }
    // Songs with the words in their title: that is what Hardtekk remixes are called, and says little about a mood.
    NSMutableArray<SGAISong *> *titled = [NSMutableArray array];
    for (SGAIHit *hit in run.tracks) {
        if (hit.song) [titled addObject:hit.song];
    }
    [run.pool addSongs:titled weight:wish.themes.count ? 0.25 : 0.4];
    [self read:run then:^{ [self choose:run]; }];
}

// The best of the playlists found that were not read yet.
- (void)read:(SGAIRun *)run then:(void (^)(void))then {
    NSMutableArray<SGAIHit *> *unread = [NSMutableArray array];
    for (SGAIHit *hit in run.playlists) {
        if (![run.read containsObject:hit.uri]) [unread addObject:hit];
    }
    BOOL strict = candidates(run.wish, 0) > 100;
    NSArray<SGAIHit *> *worth = SGAIPlaylistsWorthReading(unread, run.wish, strict ? 10 : 7);
    if (worth.count && run.step) run.step(SGAIStepReading(worth.count, run.wish.german));
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    NSUInteger place = 0;
    for (SGAIHit *hit in worth) {
        [self log:@"reads \"%@\" (%ld songs, %ld followers)", hit.name ?: @"", (long)hit.count, (long)hit.followers];
        [jobs addObject:[self read:hit.uri in:run weight:MAX(0.15, SGAIPlaylistWeight(hit, place++, run.wish))]];
    }
    if (run.sure.count) {
        [jobs addObject:[self extend:nil like:run.sure.copy in:run weight:1.6]];
        [run.sure removeAllObjects];
    }
    [self together:jobs within:kReading then:^{ if (!run.over) then(); }];
}

#pragma mark - songs by somebody, and songs like others

- (void)by:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    if (run.step) run.step(SGAIStepSearching(wish));
    NSMutableArray<NSString *> *asked = [NSMutableArray arrayWithObject:wish.like ?: @""];
    NSArray<NSString *> *parts = namesIn(wish.like);
    if (parts.count > 1 && !wish.seeds.count) [asked addObjectsFromArray:parts];
    NSMutableDictionary<NSString *, NSArray<SGAIHit *> *> *found = [NSMutableDictionary dictionary];
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    for (NSString *name in asked) {
        [jobs addObject:[self search:name kinds:@[@"track", @"artist"] limit:50 for:run found:^(NSArray<SGAIHit *> *hits) { found[name] = hits; }]];
        [jobs addObject:[self search:[@"This Is " stringByAppendingString:name] kinds:@[@"playlist"] limit:6 for:run found:^(NSArray<SGAIHit *> *hits) { sortInto(run, hits); }]];
    }
    [self together:jobs within:kSearching then:^{
        if (run.over) return;
        NSMutableArray<SGAIHit *> *artists = [NSMutableArray array];
        SGAIHit *(^artistIn)(NSString *, BOOL) = ^SGAIHit *(NSString *name, BOOL exact) {
            NSMutableArray<SGAIHit *> *hits = [NSMutableArray array];
            for (SGAIHit *hit in found[name]) {
                if (hit.kind == SGAIHitArtist && hit.name.length) [hits addObject:hit];
            }
            SGAIHit *same = artistNamed(hits, name), *first = hits.firstObject;
            if (same || exact || !first) return same;
            // The search forgives typing errors, and has somebody for any words: only a name that is nearly it counts.
            NSString *near = SGAIFold(first.name), *said = SGAIFold(name);
            NSUInteger most = MAX((NSUInteger)1, said.length / 4);
            return [near hasPrefix:said] || [said hasPrefix:near] || SGAIDistance(near, said, most) <= most ? first : nil;
        };
        SGAIHit *whole = artistIn(asked.firstObject, asked.count > 1);
        if (whole) [artists addObject:whole];
        else for (NSString *name in parts) {
            SGAIHit *artist = artistIn(name, NO);
            if (artist) [artists addObject:artist];
        }
        // An artist hit can be missing while the songs are there; their first artist says who is meant.
        if (!artists.count) {
            for (SGAIHit *hit in found[asked.firstObject]) {
                NSString *name = hit.song.artists.firstObject;
                if (!name.length || [SGAIFold(name) rangeOfString:SGAIFold(asked.firstObject)].location == NSNotFound) continue;
                SGAIHit *artist = [SGAIHit new];
                artist.kind = SGAIHitArtist;
                artist.name = name;
                artist.uri = hit.song.artistURIs.firstObject;
                [artists addObject:artist];
                break;
            }
        }
        if (!artists.count) {
            // Nobody of that name: then the words are what to look for.
            SGAIWish *words = [wish copy];
            words.intent = SGAIIntentSongs;
            words.text = words.name = wish.like;
            words.core = SGAIFold(wish.like);
            words.themes = SGAIThemesIn(words.core);
            words.like = nil;
            words.searches = @[wish.like ?: @""];
            run.wish = words;
            run.pool = [self poolFor:run];
            [self songs:run];
            return;
        }
        NSMutableArray<NSString *> *names = [NSMutableArray array], *uris = [NSMutableArray array];
        NSMutableSet<NSString *> *only = [NSMutableSet set];
        for (SGAIHit *artist in artists) {
            [names addObject:artist.name];
            [only addObject:SGAIFold(artist.name)];
            if (artist.uri) [uris addObject:artist.uri];
        }
        SGAIWish *by = [wish copy];
        by.like = by.name = [names componentsJoinedByString:wish.german ? @" und " : @" and "];
        by.seeds = uris;
        run.wish = by;
        run.only = only;
        run.pool.perArtist = 1000;
        for (NSString *name in asked) {
            NSMutableArray<SGAISong *> *songs = [NSMutableArray array];
            for (SGAIHit *hit in found[name]) {
                if (hit.song) [songs addObject:hit.song];
            }
            [run.pool addSongs:songs weight:1];
        }
        // "This Is Nina Chuba", Spotify's own.
        NSMutableArray<SGAIJob> *reading = [NSMutableArray array];
        for (SGAIHit *hit in run.playlists) {
            NSString *title = SGAIFold(hit.name);
            BOOL theirs = NO;
            for (NSString *name in only) theirs |= [title isEqualToString:[@"this is " stringByAppendingString:name]] || (hit.bySpotify && [title rangeOfString:name].location != NSNotFound);
            if (theirs && reading.count < 3) [reading addObject:[self read:hit.uri in:run weight:1]];
        }
        [self together:reading within:kReading then:^{ [self choose:run]; }];
    }];
}

- (void)like:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    if (wish.likePlaying) {
        SGAISong *playing = _world.playing ? _world.playing() : nil;
        if (!SGAIIsTrack(playing.uri)) {
            [self say:SGAISayPlaying(nil, wish.german) chips:[self themes:6] for:run];
            return;
        }
        wish = [wish copy];
        wish.like = playing.title.length ? [NSString stringWithFormat:wish.german ? @"„%@“" : @"“%@”", playing.title] : wish.like;
        wish.name = playing.title;
        wish.seeds = @[playing.uri];
        wish.likePlaying = NO;   // "more" goes on with this one, whatever plays by then
        run.wish = wish;
    }
    if (wish.seeds.count) {
        [self soundingLike:run];
        return;
    }
    if (run.step) run.step(SGAIStepSearching(wish));
    [self together:@[[self search:wish.like kinds:@[@"track", @"artist"] limit:20 for:run found:^(NSArray<SGAIHit *> *hits) { sortInto(run, hits); }]] within:kSearching then:^{
        if (run.over) return;
        SGAIHit *artist = artistNamed(run.artists, wish.like);
        SGAISong *song = artist ? nil : songNamed(run.tracks, wish.like);
        if (!artist && !song) {
            // Nothing by exactly that name: what the search holds for the nearest.
            song = run.tracks.firstObject.song;
            if (!song) artist = run.artists.firstObject;
        }
        SGAIWish *like = [wish copy];
        if (artist) {
            like.like = like.name = artist.name;
            like.seeds = @[artist.uri];
        } else if (song) {
            like.name = song.title;
            like.like = [NSString stringWithFormat:wish.german ? @"„%@“ von %@" : @"“%@” by %@", song.title, song.artistLine];
            like.seeds = @[song.uri];
        } else {
            like.intent = SGAIIntentSongs;
            like.text = like.name = wish.like;
            like.core = SGAIFold(wish.like);
            like.themes = SGAIThemesIn(like.core);
            like.searches = @[wish.like ?: @""];
            run.wish = like;
            run.pool = [self poolFor:run];
            [self songs:run];
            return;
        }
        run.wish = like;
        [self soundingLike:run];
    }];
}

// The radio of what it should sound like, and what Spotify would put beside it.
- (void)soundingLike:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    if (run.step) run.step(SGAIStepSearching(wish));
    NSMutableArray<NSString *> *tracks = [NSMutableArray array];
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    for (NSString *seed in wish.seeds) {
        if (SGAIIsTrack(seed)) [tracks addObject:seed];
        [jobs addObject:[self radioOf:seed in:run weight:1]];
    }
    // An artist by a few of their songs.
    for (SGAIHit *hit in run.tracks) {
        if (tracks.count >= 5) break;
        BOOL theirs = NO;
        for (NSString *artist in hit.song.artistURIs) theirs |= [wish.seeds containsObject:artist];
        if (theirs && ![tracks containsObject:hit.uri]) [tracks addObject:hit.uri];
    }
    if (tracks.count) [jobs addObject:[self extend:nil like:tracks in:run weight:1]];
    // What it should sound like is known already; a song asked for by its name stands first by itself.
    run.pool.skip = [NSSet setWithArray:[tracks arrayByAddingObjectsFromArray:run.pool.skip.allObjects ?: @[]]];
    [self together:jobs within:kSearching + kReading then:^{
        if (run.over) return;
        if (run.pool.count >= 15) {
            [self choose:run];
            return;
        }
        // Neither has much to say: the playlists people named after it, and those for what Spotify calls it.
        NSMutableArray<SGAISong *> *known = [NSMutableArray array];
        [self together:@[^(void (^ready)(void)) {
            [self ask:SGAIDataRequest(tracks) or:nil for:run named:@"data of what it should sound like" read:^id(NSData *data) { return SGAIReadData(data); }
                reply:^(NSDictionary<NSString *, SGAISong *> *songs) {
                [known addObjectsFromArray:songs.allValues ?: @[]];
                ready();
            }];
        }] within:kLearning then:^{
            if (run.over) return;
            NSMutableArray<NSString *> *words = [NSMutableArray arrayWithObject:[wish.title stringByAppendingString:@" Radio"]];
            for (SGAISong *song in known) {
                for (SGAIKeyword *keyword in song.keywords) {
                    if (words.count < 4 && (keyword.type == SGAIKeywordGenre || !keyword.type) && ![words containsObject:keyword.shown]) [words addObject:keyword.shown];
                }
            }
            SGAIWish *by = [run.wish copy];
            by.searches = [words subarrayWithRange:NSMakeRange(1, words.count - 1)];
            by.core = by.text = wish.title;
            run.wish = by;
            NSMutableArray<SGAIJob> *searches = [NSMutableArray array];
            for (NSString *name in words) [searches addObject:[self playlistsFor:name in:run]];
            [self together:searches within:kSearching then:^{
                if (!run.over) [self read:run then:^{ [self choose:run]; }];
            }];
        }];
    }];
}

#pragma mark - the listener

- (void)forMe:(SGAIRun *)run {
    NSArray<SGAISong *> *played = _world.played ? _world.played(30) : nil;
    if (played.count < 5 && _world.played) played = _world.played(0);
    if (run.step) run.step(run.wish.german ? @"Schaue, was du gern hörst …" : @"Seeing what you like…");
    NSMutableArray<SGAIJob> *jobs = [NSMutableArray array];
    if (played.count >= 3) {
        // Five of the fifteen heard most, others each time.
        NSMutableArray<NSString *> *top = [NSMutableArray array], *seeds = [NSMutableArray array];
        for (SGAISong *song in played) {
            if (top.count < 15 && SGAIIsTrack(song.uri)) [top addObject:song.uri];
        }
        uint32_t dice = self.seed;
        while (top.count && seeds.count < 5) {
            dice = dice * 1664525u + 1013904223u;
            NSUInteger at = (dice >> 8) % top.count;
            [seeds addObject:top[at]];
            [top removeObjectAtIndex:at];
        }
        // New ones: what was played before is known.
        NSMutableSet<NSString *> *known = [NSMutableSet setWithSet:self.given];
        for (SGAISong *song in played) {
            if (song.uri) [known addObject:song.uri];
            if (song.title.length && song.artists.count) [known addObject:song.sameness];
        }
        run.pool.skip = known;
        [jobs addObject:[self extend:nil like:seeds in:run weight:1]];
        for (NSString *seed in seeds) {
            if (jobs.count < 4) [jobs addObject:[self radioOf:seed in:run weight:0.8]];
        }
        [self together:jobs within:kSearching + kReading then:^{ [self choose:run]; }];
        return;
    }
    // Nothing in the log yet: the playlists Spotify makes for this listener.
    for (NSString *name in @[@"Discover Weekly", @"Daily Mix"]) [jobs addObject:[self playlistsFor:name in:run]];
    [self together:jobs within:kSearching then:^{
        NSMutableArray<SGAIJob> *reading = [NSMutableArray array];
        for (SGAIHit *hit in run.playlists) {
            if (hit.bySpotify && reading.count < 4 && ![run.read containsObject:hit.uri]) [reading addObject:[self read:hit.uri in:run weight:1]];
        }
        [self together:reading within:kReading then:^{ [self choose:run]; }];
    }];
}

- (void)top:(SGAIRun *)run {
    SGAIWish *wish = run.wish;
    NSArray<SGAISong *> *played = _world.played ? _world.played(wish.days) : nil;
    NSMutableArray<SGAISong *> *songs = [NSMutableArray array];
    for (SGAISong *song in played) {
        if (songs.count < [self countFor:wish] && SGAIIsTrack(song.uri) && song.title.length) [songs addObject:song];
    }
    if (!songs.count) {
        [self say:wish.german ? @"Ich hab noch nicht genug von dir gehört. Taurus zählt mit, sobald du Musik abspielst." : @"I have not heard enough from you yet. Taurus keeps count as soon as you play music."
            chips:[self themes:6] for:run];
        return;
    }
    // The covers are missing in the log. The order is the listener's own, so nothing is sorted here.
    [run.pool addSongs:songs weight:1];
    [self learn:[songs valueForKey:@"uri"] for:run then:^{
        if (run.over) return;
        NSMutableArray<SGAISong *> *known = [NSMutableArray array];
        for (SGAISong *song in songs) [known addObject:[run.pool songAt:song.uri] ?: song];
        [self give:known for:run];
    }];
}

- (void)playing:(SGAIRun *)run {
    SGAISong *playing = _world.playing ? _world.playing() : nil;
    BOOL german = run.wish.german;
    if (!playing.title.length) {
        [self say:SGAISayPlaying(nil, german) chips:[self themes:6] for:run];
        return;
    }
    NSArray<SGAIChip *> *chips = @[[SGAIChip chip:german ? @"Ähnliche Songs" : @"Similar songs" says:german ? @"mehr wie dieser Song" : @"more like this song" symbol:@"dot.radiowaves.left.and.right"]];
    if (!SGAIIsTrack(playing.uri)) {
        [self say:SGAISayPlaying(playing, german) chips:nil for:run];
        return;
    }
    __block SGAISong *known = playing;
    [self together:@[^(void (^ready)(void)) {
        [self ask:SGAIDataRequest(@[playing.uri]) or:nil for:run named:@"data of the song playing" read:^id(NSData *data) { return SGAIReadData(data); }
            reply:^(NSDictionary<NSString *, SGAISong *> *songs) {
            SGAISong *data = songs[playing.uri];
            [data learnFrom:playing];
            if (data) known = data;
            ready();
        }];
    }] within:kLearning then:^{
        if (!run.over) [self say:SGAISayPlaying(known, german) chips:chips for:run];
    }];
}

#pragma mark - more of the last

- (void)more:(SGAIRun *)run last:(SGAIWish *)last {
    BOOL german = run.wish.german;
    if (!last) {
        [self say:SGAISayThemes(german, self.seed) chips:[self themes:9] for:run];
        return;
    }
    SGAIWish *wish = [last copy];
    wish.german = german;
    wish.playNow = run.wish.playNow;
    if (run.wish.count) wish.count = run.wish.count;
    wish.say = nil;
    // What was played most does not go on; something in that taste does.
    if (wish.intent == SGAIIntentTop) wish.intent = SGAIIntentForMe;
    run.more = YES;
    SGAIRun *before = _last;
    BOOL same = before && [before.wish.dictionary isEqual:last.dictionary] && before.pool.count && wish.intent != SGAIIntentForMe;
    run.wish = wish;
    if (!same) {
        run.pool = [self poolFor:run];
        if (wish.intent == SGAIIntentLike) [self like:run];
        else if (wish.intent == SGAIIntentBy) [self by:run];
        else if (wish.intent == SGAIIntentForMe) [self forMe:run];
        else [self songs:run];
        return;
    }
    // Its pool has the next ones in it, and there are playlists it has not read.
    run.pool = before.pool;
    run.pool.skip = self.given;
    run.pool.stale = nil;
    run.playlists = before.playlists;
    run.tracks = before.tracks;
    run.read = before.read;
    run.only = before.only;
    NSUInteger count = [self countFor:wish];
    if (run.step) run.step(SGAIStepSorting(run.pool.count, german));
    [self learn:[run.pool wanting:candidates(wish, count)] for:run then:^{
        if (run.over) return;
        NSArray<SGAISong *> *songs = [self best:count from:run];
        if (songs.count >= MIN(count, (NSUInteger)12)) {
            [self give:songs for:run];
            return;
        }
        [self read:run then:^{ [self choose:run]; }];
    }];
}

@end
