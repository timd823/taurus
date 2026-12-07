// The copies Offline Lyrics keeps (OfflineLyrics.h says when they are used): one JSON file a song in
// Application Support/Taurus/OfflineLyrics, out of the iPhone's backups since they can be looked up again, and
// index.json naming them, the one file read at launch. A song's file holds what a walk ended with: the lines
// Spotify's own page takes, the timed lines the lyrics view draws, and the credit its source asks for.
#import <CommonCrypto/CommonDigest.h>
#import <Network/Network.h>
#import <os/lock.h>
#import <stdatomic.h>
#import "Core/SGCore.h"
#import "Headers/SPTPlayer.h"
#import "Shared/Lyrics/Lyrics.h"
#import "Shared/LyricsSources/LyricsSources.h"
#import "Shared/LocalFiles/LocalFiles.h"
#import "OfflineLyrics.h"

static const NSInteger kFormat = 1;

NSNotificationName const SGOfflineLyricsDidChangeNotification = @"spotifyglass.offlineLyrics.didChange";

static void post(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:SGOfflineLyricsDidChangeNotification object:nil];
    });
}

static NSString *textIn(id value) {
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSInteger numberIn(id value) {
    return [value respondsToSelector:@selector(doubleValue)] ? (NSInteger)[value doubleValue] : 0;
}

static BOOL flagIn(id value) {
    return [value isKindOfClass:NSNumber.class] && [(NSNumber *)value boolValue];
}

BOOL SGOfflineLyricsOn(void) {
    return SGFlag(SGKeyOfflineLyrics, YES);
}

#pragma mark - the connection

static atomic_bool sg_online = true, sg_lowData = false;
static nw_path_monitor_t sg_monitor;

// The system says at once what the path is, then again whenever it changes.
static void watchNetwork(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_monitor = nw_path_monitor_create();
        nw_path_monitor_set_queue(sg_monitor, dispatch_queue_create("taurus.offlineLyrics.network", DISPATCH_QUEUE_SERIAL));
        nw_path_monitor_set_update_handler(sg_monitor, ^(nw_path_t path) {
            BOOL online = nw_path_get_status(path) == nw_path_status_satisfied;
            atomic_store(&sg_lowData, nw_path_is_constrained(path));
            if (atomic_exchange(&sg_online, online) == online) return;
            SGLog(@"offline lyrics: %@", online ? @"online again" : @"no connection, saved lyrics answer");
            post();
        });
        nw_path_monitor_start(sg_monitor);
    });
}

BOOL SGOfflineLyricsOnline(void) {
    watchNetwork();
    return atomic_load(&sg_online);
}

BOOL SGOfflineLyricsLowData(void) {
    watchNetwork();
    return atomic_load(&sg_lowData);
}

#pragma mark - lyrics as JSON

static NSDictionary *wordDictionary(SGKaraokeWord *word) {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionaryWithCapacity:4];
    dictionary[@"t"] = word.text ?: @"";
    dictionary[@"s"] = @(word.start);
    dictionary[@"e"] = @(word.end);
    if (word.joined) dictionary[@"j"] = @YES;
    return dictionary;
}

// A translation made on the phone is left out: those are kept apart, by their language.
static NSDictionary *lineDictionary(SGKaraokeLine *line) {
    if (![line isKindOfClass:SGKaraokeLine.class]) return nil;
    NSMutableArray *words = [NSMutableArray arrayWithCapacity:line.words.count];
    for (SGKaraokeWord *word in line.words) {
        if ([word isKindOfClass:SGKaraokeWord.class]) [words addObject:wordDictionary(word)];
    }
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[@"w"] = words;
    dictionary[@"s"] = @(line.start);
    dictionary[@"e"] = @(line.end);
    dictionary[@"m"] = @(line.timing);
    if (line.align != SGKaraokeAlignLeading) dictionary[@"a"] = @(line.align);
    if (line.voice.length) dictionary[@"v"] = line.voice;
    NSDictionary *backing = lineDictionary(line.backing);
    if (backing) dictionary[@"b"] = backing;
    NSDictionary *pronunciation = lineDictionary(line.pronunciation);
    if (pronunciation) dictionary[@"p"] = pronunciation;
    if (line.translation.length && !line.translationMade) dictionary[@"x"] = line.translation;
    return dictionary;
}

static SGKaraokeLine *lineFrom(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *dictionary = value;
    NSMutableArray<SGKaraokeWord *> *words = [NSMutableArray array];
    id list = dictionary[@"w"];
    if ([list isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)list) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSDictionary *saved = item;
            SGKaraokeWord *word = [SGKaraokeWord new];
            word.text = textIn(saved[@"t"]) ?: @"";
            word.start = numberIn(saved[@"s"]);
            word.end = numberIn(saved[@"e"]);
            word.joined = flagIn(saved[@"j"]);
            [words addObject:word];
        }
    }
    SGKaraokeLine *line = [SGKaraokeLine new];
    line.words = words;
    line.start = numberIn(dictionary[@"s"]);
    line.end = numberIn(dictionary[@"e"]);
    NSInteger timing = numberIn(dictionary[@"m"]);
    line.timing = timing >= 0 && timing <= 2 ? (SGKaraokeTiming)timing : SGKaraokeTimingNone;
    line.align = numberIn(dictionary[@"a"]) == 1 ? SGKaraokeAlignTrailing : SGKaraokeAlignLeading;
    line.voice = textIn(dictionary[@"v"]);
    line.backing = lineFrom(dictionary[@"b"]);
    line.pronunciation = lineFrom(dictionary[@"p"]);
    line.translation = textIn(dictionary[@"x"]);
    return line;
}

// nil when the answer holds no line at all.
static NSDictionary *resultDictionary(SGLyricsResult *lyrics) {
    if (![lyrics isKindOfClass:SGLyricsResult.class] || (!lyrics.karaokeLines.count && !lyrics.texts.count)) return nil;
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    if (lyrics.provider.length) dictionary[@"provider"] = lyrics.provider;
    if (lyrics.pageProvider.length) dictionary[@"pageProvider"] = lyrics.pageProvider;
    NSMutableArray *links = [NSMutableArray array];
    for (SGLyricsLink *link in lyrics.creditLinks) {
        NSString *address = link.url.absoluteString;
        if (link.title.length && address.length) [links addObject:@{@"title": link.title, @"url": address}];
    }
    if (links.count) dictionary[@"links"] = links;
    if (lyrics.creditRequired) dictionary[@"creditRequired"] = @YES;
    dictionary[@"synced"] = @(lyrics.synced);
    dictionary[@"wordTimed"] = @(lyrics.wordTimed);
    // Spotify's page takes a start for every text: the two only go in together.
    if (lyrics.texts.count && lyrics.starts.count == lyrics.texts.count) {
        NSMutableArray *starts = [NSMutableArray arrayWithCapacity:lyrics.starts.count];
        NSMutableArray *texts = [NSMutableArray arrayWithCapacity:lyrics.texts.count];
        for (NSUInteger i = 0; i < lyrics.texts.count; i++) {
            [starts addObject:@(numberIn(lyrics.starts[i]))];
            [texts addObject:textIn(lyrics.texts[i]) ?: @""];
        }
        dictionary[@"starts"] = starts;
        dictionary[@"texts"] = texts;
    }
    NSMutableArray *lines = [NSMutableArray arrayWithCapacity:lyrics.karaokeLines.count];
    for (SGKaraokeLine *line in lyrics.karaokeLines) {
        NSDictionary *saved = lineDictionary(line);
        if (saved) [lines addObject:saved];
    }
    if (lines.count) dictionary[@"lines"] = lines;
    return dictionary;
}

static SGLyricsResult *resultFrom(id value) {
    if (![value isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *dictionary = value;
    SGLyricsResult *lyrics = [SGLyricsResult new];
    lyrics.provider = textIn(dictionary[@"provider"]);
    lyrics.pageProvider = textIn(dictionary[@"pageProvider"]);
    NSMutableArray<SGLyricsLink *> *links = [NSMutableArray array];
    id savedLinks = dictionary[@"links"];
    if ([savedLinks isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)savedLinks) {
            if (![item isKindOfClass:NSDictionary.class]) continue;
            NSString *title = textIn(((NSDictionary *)item)[@"title"]), *address = textIn(((NSDictionary *)item)[@"url"]);
            NSURL *url = address ? [NSURL URLWithString:address] : nil;
            if (!title || !url) continue;
            SGLyricsLink *link = [SGLyricsLink new];
            link.title = title;
            link.url = url;
            [links addObject:link];
        }
    }
    lyrics.creditLinks = links.count ? links : nil;
    lyrics.creditRequired = flagIn(dictionary[@"creditRequired"]);
    lyrics.synced = flagIn(dictionary[@"synced"]);
    lyrics.wordTimed = flagIn(dictionary[@"wordTimed"]);
    id starts = dictionary[@"starts"], texts = dictionary[@"texts"];
    if ([starts isKindOfClass:NSArray.class] && [texts isKindOfClass:NSArray.class] && [(NSArray *)starts count] == [(NSArray *)texts count]) {
        NSMutableArray<NSNumber *> *at = [NSMutableArray array];
        NSMutableArray<NSString *> *said = [NSMutableArray array];
        for (NSUInteger i = 0; i < [(NSArray *)texts count]; i++) {
            [at addObject:@(numberIn(((NSArray *)starts)[i]))];
            id text = ((NSArray *)texts)[i];
            [said addObject:[text isKindOfClass:NSString.class] ? text : @""];
        }
        if (said.count) {
            lyrics.starts = at;
            lyrics.texts = said;
        }
    }
    NSMutableArray<SGKaraokeLine *> *lines = [NSMutableArray array];
    id savedLines = dictionary[@"lines"];
    if ([savedLines isKindOfClass:NSArray.class]) {
        for (id item in (NSArray *)savedLines) {
            SGKaraokeLine *line = lineFrom(item);
            if (line) [lines addObject:line];
        }
    }
    if (lines.count) lyrics.karaokeLines = lines;
    // A source that timed words without text for Spotify's page: the page is made from the lines, so the native
    // look's page has something to show offline.
    if (!lyrics.texts.count && lyrics.karaokeLines.count) {
        NSArray<NSNumber *> *pageStarts = nil;
        NSArray<NSString *> *pageTexts = nil;
        SGLyricsPageLines(lyrics.karaokeLines, &pageStarts, &pageTexts);
        lyrics.starts = pageStarts;
        lyrics.texts = pageTexts;
        lyrics.synced = SGKaraokeLinesTiming(lyrics.karaokeLines) != SGKaraokeTimingNone;
    }
    return lyrics.karaokeLines.count || lyrics.texts.count ? lyrics : nil;
}

#pragma mark - the index

@interface SGOfflineLyricsEntry ()
@property (nonatomic, copy, readwrite) NSString *trackID, *title, *artist, *album, *provider, *artwork;
@property (nonatomic, strong, readwrite) NSDate *saved;
@property (nonatomic, readwrite) NSUInteger bytes;
@property (nonatomic, readwrite) NSInteger timing;
@property (nonatomic, copy) NSString *file;
@end

@implementation SGOfflineLyricsEntry

- (NSDictionary *)dictionary {
    NSMutableDictionary *dictionary = [NSMutableDictionary dictionary];
    dictionary[@"f"] = self.file ?: @"";
    if (self.title) dictionary[@"t"] = self.title;
    if (self.artist) dictionary[@"a"] = self.artist;
    if (self.album) dictionary[@"l"] = self.album;
    if (self.provider) dictionary[@"p"] = self.provider;
    if (self.artwork) dictionary[@"i"] = self.artwork;
    dictionary[@"d"] = @((long long)self.saved.timeIntervalSince1970);
    dictionary[@"b"] = @(self.bytes);
    dictionary[@"m"] = @(self.timing);
    return dictionary;
}

+ (instancetype)entryForTrack:(id)trackID dictionary:(id)value {
    if (!textIn(trackID) || ![value isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *dictionary = value;
    NSString *file = textIn(dictionary[@"f"]);
    if (!file) return nil;
    SGOfflineLyricsEntry *entry = [SGOfflineLyricsEntry new];
    entry.trackID = trackID;
    entry.file = file;
    entry.title = textIn(dictionary[@"t"]);
    entry.artist = textIn(dictionary[@"a"]);
    entry.album = textIn(dictionary[@"l"]);
    entry.provider = textIn(dictionary[@"p"]);
    entry.artwork = textIn(dictionary[@"i"]);
    entry.saved = [NSDate dateWithTimeIntervalSince1970:numberIn(dictionary[@"d"])];
    entry.bytes = (NSUInteger)MAX(0, numberIn(dictionary[@"b"]));
    entry.timing = MIN(MAX(numberIn(dictionary[@"m"]), (NSInteger)0), (NSInteger)2);
    return entry;
}

@end

static NSMutableDictionary<NSString *, SGOfflineLyricsEntry *> *sg_index;
static os_unfair_lock sg_lock = OS_UNFAIR_LOCK_INIT;
static dispatch_queue_t sg_files;
static atomic_bool sg_indexPending;

static NSURL *folder(void) {
    static NSURL *url;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSURL *support = [NSFileManager.defaultManager URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
        url = [[support URLByAppendingPathComponent:@"Taurus" isDirectory:YES] URLByAppendingPathComponent:@"OfflineLyrics" isDirectory:YES];
        [NSFileManager.defaultManager createDirectoryAtURL:url withIntermediateDirectories:YES attributes:nil error:nil];
        [url setResourceValue:@YES forKey:NSURLIsExcludedFromBackupKey error:nil];
    });
    return url;
}

static NSURL *indexURL(void) {
    return [folder() URLByAppendingPathComponent:@"index.json"];
}

// A Spotify track's base62 id names its file; a local file's key, which may hold anything, goes by its hash.
static NSString *fileNameFor(NSString *trackID) {
    static NSCharacterSet *unsafe;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        unsafe = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"].invertedSet;
    });
    if (trackID.length <= 64 && [trackID rangeOfCharacterFromSet:unsafe].location == NSNotFound) return [trackID stringByAppendingString:@".json"];
    NSData *bytes = [trackID dataUsingEncoding:NSUTF8StringEncoding] ?: [NSData data];
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(bytes.bytes, (CC_LONG)bytes.length, digest);
    NSMutableString *name = [NSMutableString stringWithString:@"local-"];
    for (int i = 0; i < 16; i++) [name appendFormat:@"%02x", digest[i]];
    return [name stringByAppendingString:@".json"];
}

static void setUp(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        sg_files = dispatch_queue_create("taurus.offlineLyrics.files", DISPATCH_QUEUE_SERIAL);
        NSMutableDictionary<NSString *, SGOfflineLyricsEntry *> *index = [NSMutableDictionary dictionary];
        NSData *data = [NSData dataWithContentsOfURL:indexURL()];
        id root = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        id songs = [root isKindOfClass:NSDictionary.class] ? ((NSDictionary *)root)[@"songs"] : nil;
        if ([songs isKindOfClass:NSDictionary.class]) {
            [(NSDictionary *)songs enumerateKeysAndObjectsUsingBlock:^(id trackID, id value, BOOL *stop) {
                SGOfflineLyricsEntry *entry = [SGOfflineLyricsEntry entryForTrack:trackID dictionary:value];
                if (entry) index[entry.trackID] = entry;
            }];
        }
        sg_index = index;
        watchNetwork();
    });
}

// Many saves in a row, Save Now's, write it once; it is written behind the files it names.
static void writeIndexSoon(void) {
    if (atomic_exchange(&sg_indexPending, true)) return;
    dispatch_async(sg_files, ^{
        atomic_store(&sg_indexPending, false);
        NSMutableDictionary *songs = [NSMutableDictionary dictionary];
        os_unfair_lock_lock(&sg_lock);
        [sg_index enumerateKeysAndObjectsUsingBlock:^(NSString *trackID, SGOfflineLyricsEntry *entry, BOOL *stop) {
            songs[trackID] = [entry dictionary];
        }];
        os_unfair_lock_unlock(&sg_lock);
        NSDictionary *root = @{@"v": @(kFormat), @"songs": songs};
        if (![NSJSONSerialization isValidJSONObject:root]) return;
        [[NSJSONSerialization dataWithJSONObject:root options:0 error:nil] writeToURL:indexURL() options:NSDataWritingAtomic error:nil];
    });
}

static SGOfflineLyricsEntry *entryFor(NSString *trackID) {
    if (!trackID.length) return nil;
    setUp();
    os_unfair_lock_lock(&sg_lock);
    SGOfflineLyricsEntry *entry = sg_index[trackID];
    os_unfair_lock_unlock(&sg_lock);
    return entry;
}

// Under the lock: past the most kept, the ones saved longest ago go; their files, to remove.
static NSArray<NSString *> *trimmed(void) {
    if (sg_index.count <= SGOfflineLyricsMostKept) return nil;
    NSArray<SGOfflineLyricsEntry *> *oldest = [sg_index.allValues sortedArrayUsingComparator:^NSComparisonResult(SGOfflineLyricsEntry *a, SGOfflineLyricsEntry *b) {
        return [a.saved compare:b.saved];
    }];
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    for (NSUInteger i = 0; i < oldest.count - SGOfflineLyricsMostKept; i++) {
        [files addObject:oldest[i].file];
        [sg_index removeObjectForKey:oldest[i].trackID];
    }
    return files;
}

#pragma mark - saving and reading

// The cover the metadata names, largest first: a local file's cover on the phone, or Spotify's on i.scdn.co.
static NSString *artworkIn(NSDictionary *metadata) {
    for (NSString *field in @[@"image_large_url", @"image_url", @"image_xlarge_url"]) {
        NSString *value = textIn(metadata[field]);
        if (!value) continue;
        NSString *local = SGLocalFileCoverInURL(value);
        if (local) return [NSURL fileURLWithPath:local].absoluteString;
        if ([value hasPrefix:@"https://"]) return value;
        if ([value hasPrefix:@"spotify:image:"]) return [@"https://i.scdn.co/image/" stringByAppendingString:[value substringFromIndex:14]];
    }
    return nil;
}

static NSString *firstText(NSArray *candidates) {
    for (id candidate in candidates) {
        NSString *text = textIn(candidate);
        if (text) return text;
    }
    return nil;
}

void SGOfflineLyricsSave(NSString *trackID, SGLyricsResult *lyrics, SGLyricsQuery *query) {
    if (!trackID.length || !SGOfflineLyricsOn()) return;
    NSDictionary *payload = resultDictionary(lyrics);
    if (!payload) return;
    setUp();
    // The names come from whoever knew them: the query, the source, or the player that played the track.
    SPTPlayerTrack *track = SGKaraokeTrackFor(trackID);
    NSDictionary *metadata = [track.metadata isKindOfClass:NSDictionary.class] ? track.metadata : nil;
    SGOfflineLyricsEntry *entry = [SGOfflineLyricsEntry new];
    entry.trackID = trackID;
    entry.file = fileNameFor(trackID);
    entry.title = firstText(@[query.title ?: @"", lyrics.title ?: @"", track.trackTitle ?: @""]);
    entry.artist = firstText(@[query.artist ?: @"", lyrics.artist ?: @"", track.artistName ?: @""]);
    entry.album = firstText(@[query.album ?: @"", lyrics.album ?: @"", metadata[@"album_title"] ?: @""]);
    entry.provider = lyrics.provider.length ? lyrics.provider : lyrics.pageProvider;
    entry.artwork = query.artwork.length ? query.artwork : artworkIn(metadata);
    entry.saved = [NSDate date];
    entry.timing = (NSInteger)(lyrics.karaokeLines.count ? SGKaraokeLinesTiming(lyrics.karaokeLines)
                               : lyrics.synced ? SGKaraokeTimingLine : SGKaraokeTimingNone);
    NSInteger seconds = query.seconds > 0 ? query.seconds : lyrics.seconds;
    NSMutableDictionary *root = [NSMutableDictionary dictionary];
    root[@"v"] = @(kFormat);
    root[@"track"] = trackID;
    if (entry.title) root[@"title"] = entry.title;
    if (entry.artist) root[@"artist"] = entry.artist;
    if (entry.album) root[@"album"] = entry.album;
    if (seconds > 0) root[@"seconds"] = @(seconds);
    root[@"saved"] = @((long long)entry.saved.timeIntervalSince1970);
    root[@"lyrics"] = payload;
    dispatch_async(sg_files, ^{
        if (![NSJSONSerialization isValidJSONObject:root]) return;
        NSData *data = [NSJSONSerialization dataWithJSONObject:root options:0 error:nil];
        if (!data.length || ![data writeToURL:[folder() URLByAppendingPathComponent:entry.file] options:NSDataWritingAtomic error:nil]) {
            SGLog(@"offline lyrics: could not write the copy of %@", trackID);
            return;
        }
        entry.bytes = data.length;
        os_unfair_lock_lock(&sg_lock);
        BOOL fresh = !sg_index[trackID];
        sg_index[trackID] = entry;
        NSArray<NSString *> *dropped = trimmed();
        os_unfair_lock_unlock(&sg_lock);
        for (NSString *file in dropped) [NSFileManager.defaultManager removeItemAtURL:[folder() URLByAppendingPathComponent:file] error:nil];
        writeIndexSoon();
        if (fresh) SGLog(@"offline lyrics: saved %@ (\"%@\" by \"%@\", %@), %lu bytes", trackID, entry.title, entry.artist,
                         entry.provider, (unsigned long)data.length);
        post();
    });
}

BOOL SGOfflineLyricsHas(NSString *trackID) {
    return SGOfflineLyricsOn() && entryFor(trackID) != nil;
}

static void forget(NSString *trackID) {
    os_unfair_lock_lock(&sg_lock);
    [sg_index removeObjectForKey:trackID];
    os_unfair_lock_unlock(&sg_lock);
    writeIndexSoon();
    post();
}

void SGOfflineLyricsLoad(NSString *trackID, void (^done)(SGLyricsResult *lyrics)) {
    SGOfflineLyricsEntry *entry = entryFor(trackID);
    if (!entry) {
        dispatch_async(dispatch_get_main_queue(), ^{ done(nil); });
        return;
    }
    dispatch_async(sg_files, ^{
        NSData *data = [NSData dataWithContentsOfURL:[folder() URLByAppendingPathComponent:entry.file]];
        id root = data.length ? [NSJSONSerialization JSONObjectWithData:data options:0 error:nil] : nil;
        SGLyricsResult *lyrics = nil;
        if ([root isKindOfClass:NSDictionary.class]) {
            NSDictionary *file = root;
            lyrics = resultFrom(file[@"lyrics"]);
            lyrics.title = textIn(file[@"title"]);
            lyrics.artist = textIn(file[@"artist"]);
            lyrics.album = textIn(file[@"album"]);
            lyrics.seconds = MAX(0, numberIn(file[@"seconds"]));
        }
        if (!lyrics) {
            // A file gone or broken is forgotten, so the song is looked up again the next time it plays online.
            SGLog(@"offline lyrics: the copy of %@ could not be read, forgotten", trackID);
            forget(trackID);
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(lyrics); });
    });
}

#pragma mark - the list

NSArray<SGOfflineLyricsEntry *> *SGOfflineLyricsEntries(void) {
    setUp();
    os_unfair_lock_lock(&sg_lock);
    NSArray<SGOfflineLyricsEntry *> *all = sg_index.allValues;
    os_unfair_lock_unlock(&sg_lock);
    return [all sortedArrayUsingComparator:^NSComparisonResult(SGOfflineLyricsEntry *a, SGOfflineLyricsEntry *b) {
        return [b.saved compare:a.saved];
    }];
}

NSUInteger SGOfflineLyricsCount(void) {
    setUp();
    os_unfair_lock_lock(&sg_lock);
    NSUInteger count = sg_index.count;
    os_unfair_lock_unlock(&sg_lock);
    return count;
}

unsigned long long SGOfflineLyricsBytes(void) {
    setUp();
    unsigned long long bytes = 0;
    os_unfair_lock_lock(&sg_lock);
    for (SGOfflineLyricsEntry *entry in sg_index.allValues) bytes += entry.bytes;
    os_unfair_lock_unlock(&sg_lock);
    return bytes;
}

void SGOfflineLyricsDelete(NSArray<NSString *> *trackIDs) {
    setUp();
    NSMutableArray<NSString *> *files = [NSMutableArray array];
    os_unfair_lock_lock(&sg_lock);
    for (NSString *trackID in trackIDs) {
        SGOfflineLyricsEntry *entry = sg_index[trackID];
        if (!entry) continue;
        [files addObject:entry.file];
        [sg_index removeObjectForKey:trackID];
    }
    os_unfair_lock_unlock(&sg_lock);
    if (!files.count) return;
    dispatch_async(sg_files, ^{
        for (NSString *file in files) [NSFileManager.defaultManager removeItemAtURL:[folder() URLByAppendingPathComponent:file] error:nil];
    });
    writeIndexSoon();
    post();
}

void SGOfflineLyricsDeleteAll(void) {
    setUp();
    os_unfair_lock_lock(&sg_lock);
    [sg_index removeAllObjects];
    os_unfair_lock_unlock(&sg_lock);
    dispatch_async(sg_files, ^{
        NSArray<NSURL *> *files = [NSFileManager.defaultManager contentsOfDirectoryAtURL:folder() includingPropertiesForKeys:nil options:0 error:nil];
        for (NSURL *file in files) [NSFileManager.defaultManager removeItemAtURL:file error:nil];
    });
    writeIndexSoon();
    SGLog(@"offline lyrics: every copy deleted");
    post();
}
