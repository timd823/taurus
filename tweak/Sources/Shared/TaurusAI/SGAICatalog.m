#import "SGAICatalog.h"
#import "SGAIThemes.h"
#import "Shared/AdBlock/Protobuf.h"

static NSString *const kService = @"https://spclient.wg.spotify.com/";
static NSString *const kWebAPI = @"https://api.spotify.com/v1/";
static NSString *const kCovers = @"https://i.scdn.co/image/";

const NSUInteger SGAIDataLimit = 100;

// ExtensionKind.
enum { kTrackKeywords = 6, kTrackData = 10, kAudioAttributes = 222 };

@implementation SGAIKeyword
@end

@implementation SGAIHit
@end

#pragma mark - a song

@implementation SGAISong

- (instancetype)init {
    if ((self = [super init])) _popularity = -1;
    return self;
}

- (NSString *)artistLine {
    return [self.artists componentsJoinedByString:@", "] ?: @"";
}

- (NSString *)sameness {
    NSString *title = self.title ?: @"";
    // What a release adds to the name: "(feat. …)", "- Remastered 2011", "- Radio Edit". A remix is its own song.
    for (NSString *pattern in @[@"\\s*[\\(\\[](feat|ft|with|mit)\\b[^\\)\\]]*[\\)\\]]", @"\\s+(feat|ft)\\.? .*$",
                                @"\\s*[-–\\(\\[]\\s*[^-–\\(\\[]*\\b(remaster(ed)?|radio edit|single version|album version|original mix|explicit|clean|deluxe|bonus track|edit)\\b[^\\)\\]]*[\\)\\]]?\\s*$"]) {
        title = [title stringByReplacingOccurrencesOfString:pattern withString:@"" options:NSRegularExpressionSearch | NSCaseInsensitiveSearch
                                                      range:NSMakeRange(0, title.length)];
    }
    return [NSString stringWithFormat:@"%@|%@", SGAIFold(title), SGAIFold(self.artists.firstObject)];
}

- (void)learnFrom:(SGAISong *)other {
    if (!other) return;
    if (!self.title.length) self.title = other.title;
    if (!self.album.length) self.album = other.album;
    if (!self.artwork.length) self.artwork = other.artwork;
    if (!self.artists.count) self.artists = other.artists;
    if (!self.artistURIs.count) self.artistURIs = other.artistURIs;
    if (!self.durationMs) self.durationMs = other.durationMs;
    if (!self.year) self.year = other.year;
    if (self.popularity < 0) self.popularity = other.popularity;
    if (other.explicitly) self.explicitly = YES;
    if (self.bpm <= 0) self.bpm = other.bpm;
    if (!self.languages) self.languages = other.languages;
    if (!self.keywords.count) self.keywords = other.keywords;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"uri"] = self.uri;
    out[@"title"] = self.title;
    out[@"album"] = self.album;
    out[@"artwork"] = self.artwork;
    out[@"artists"] = self.artists;
    out[@"artistURIs"] = self.artistURIs;
    if (self.durationMs) out[@"ms"] = @(self.durationMs);
    if (self.year) out[@"year"] = @(self.year);
    if (self.bpm > 0) out[@"bpm"] = @(self.bpm);
    if (self.explicitly) out[@"explicit"] = @YES;
    if (self.keywords.count) out[@"keywords"] = [self.keywords valueForKey:@"shown"];
    return out;
}

static id valueOf(id from, NSString *key) {
    id value = [from isKindOfClass:NSDictionary.class] ? from[key] : nil;
    return value == NSNull.null ? nil : value;
}

static NSString *textOf(id from, NSString *key) {
    id value = valueOf(from, key);
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static double numberOf(id from, NSString *key) {
    id value = valueOf(from, key);
    return [value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class] ? [value doubleValue] : 0;
}

static NSArray *listOf(id from, NSString *key) {
    id value = valueOf(from, key);
    return [value isKindOfClass:NSArray.class] ? value : nil;
}

static NSArray<NSString *> *textsOf(id from, NSString *key) {
    NSMutableArray<NSString *> *texts = [NSMutableArray array];
    for (id item in listOf(from, key)) {
        if ([item isKindOfClass:NSString.class] && [item length]) [texts addObject:item];
    }
    return texts.count ? texts : nil;
}

+ (instancetype)songWithDictionary:(NSDictionary *)dictionary {
    NSString *uri = textOf(dictionary, @"uri");
    if (!SGAIIsTrack(uri)) return nil;
    SGAISong *song = [self new];
    song.uri = uri;
    song.title = textOf(dictionary, @"title");
    song.album = textOf(dictionary, @"album");
    song.artwork = textOf(dictionary, @"artwork");
    song.artists = textsOf(dictionary, @"artists");
    song.artistURIs = textsOf(dictionary, @"artistURIs");
    song.durationMs = (NSInteger)numberOf(dictionary, @"ms");
    song.year = (NSInteger)numberOf(dictionary, @"year");
    song.bpm = numberOf(dictionary, @"bpm");
    song.explicitly = numberOf(dictionary, @"explicit") != 0;
    NSMutableArray<SGAIKeyword *> *keywords = [NSMutableArray array];
    for (NSString *shown in textsOf(dictionary, @"keywords")) {
        SGAIKeyword *keyword = [SGAIKeyword new];
        keyword.shown = shown;
        keyword.text = SGAIFold(shown);
        [keywords addObject:keyword];
    }
    song.keywords = keywords.count ? keywords : nil;
    return song;
}

@end

#pragma mark - names and pictures

static NSString *const kLetters = @"0123456789abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ";

NSString *SGAIIdentifierOf(NSData *gid) {
    if (gid.length != 16) return nil;
    uint8_t number[16];
    [gid getBytes:number length:16];
    char out[23] = {0};
    for (int place = 21; place >= 0; place--) {
        // The number divided by 62, byte by byte; what is left over is the next letter from the right.
        unsigned rest = 0;
        for (int i = 0; i < 16; i++) {
            unsigned value = rest << 8 | number[i];
            number[i] = value / 62;
            rest = value % 62;
        }
        out[place] = (char)[kLetters characterAtIndex:rest];
    }
    return @(out);
}

static BOOL isIdentifier(NSString *text) {
    return [text isKindOfClass:NSString.class] && text.length == 22
        && [text rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:kLetters].invertedSet].location == NSNotFound;
}

NSString *SGAIIdentifier(NSString *uri) {
    NSString *last = [uri componentsSeparatedByString:@":"].lastObject;
    return isIdentifier(last) ? last : nil;
}

BOOL SGAIIsTrack(NSString *uri) {
    return [uri isKindOfClass:NSString.class] && [uri hasPrefix:@"spotify:track:"] && isIdentifier([uri substringFromIndex:14]);
}

static NSString *hexOf(NSData *data) {
    NSMutableString *hex = [NSMutableString string];
    const uint8_t *bytes = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) [hex appendFormat:@"%02x", bytes[i]];
    return hex;
}

// An https address for what a reply calls a picture: an address, spotify:image:<hex>, or the bare hex.
static NSString *coverOf(NSString *image) {
    if (!image.length) return nil;
    if ([image hasPrefix:@"https://"]) return image;
    if ([image hasPrefix:@"spotify:image:"]) return [kCovers stringByAppendingString:[image substringFromIndex:14]];
    if (image.length == 40) return [kCovers stringByAppendingString:image];
    return nil;
}

static BOOL isJSON(NSData *reply) {
    const uint8_t *bytes = reply.bytes;
    for (NSUInteger i = 0; i < reply.length; i++) {
        if (bytes[i] == ' ' || bytes[i] == '\n' || bytes[i] == '\r' || bytes[i] == '\t') continue;
        return bytes[i] == '{' || bytes[i] == '[';
    }
    return NO;
}

// The first line of a protobuf message can read as "{" too (field 15), so what does not parse as JSON is not JSON.
static id jsonIn(NSData *reply) {
    return isJSON(reply) ? [NSJSONSerialization JSONObjectWithData:reply options:0 error:NULL] : nil;
}

#pragma mark - reading protobuf

static NSArray<SGPBField *> *allOf(NSArray<SGPBField *> *fields, uint32_t number) {
    NSMutableArray<SGPBField *> *found = [NSMutableArray array];
    for (SGPBField *field in fields) {
        if (field.number == number) [found addObject:field];
    }
    return found;
}

static NSArray<SGPBField *> *messageIn(NSArray<SGPBField *> *fields, uint32_t number) {
    SGPBField *field = SGPBFirst(fields, number);
    return field.wire == 2 ? SGPBParse(field.payload) : nil;
}

static NSString *stringIn(NSArray<SGPBField *> *fields, uint32_t number) {
    NSString *text = SGPBText(SGPBFirst(fields, number));
    return text.length ? text : nil;
}

static uint64_t numberIn(NSArray<SGPBField *> *fields, uint32_t number) {
    SGPBField *field = SGPBFirst(fields, number);
    return field.wire == 0 ? field.varint : 0;
}

// sint32: 0, -1, 1, -2 … on the wire as 0, 1, 2, 3.
static NSInteger signedIn(NSArray<SGPBField *> *fields, uint32_t number) {
    uint64_t value = numberIn(fields, number);
    return (NSInteger)(value >> 1) ^ -(NSInteger)(value & 1);
}

static double realOf(SGPBField *field) {
    if (field.wire == 5 && field.payload.length == 4) {
        float value;
        [field.payload getBytes:&value length:4];
        return isfinite(value) ? value : 0;
    }
    if (field.wire == 1 && field.payload.length == 8) {
        double value;
        [field.payload getBytes:&value length:8];
        return isfinite(value) ? value : 0;
    }
    return 0;
}

#pragma mark - asking

static NSURL *address(NSString *base, NSString *path, NSArray<NSArray<NSString *> *> *items) {
    NSMutableString *text = [NSMutableString stringWithFormat:@"%@%@", base, path];
    // Everything but the unreserved letters is written out, so "r&b" and "90's + 00's" arrive as they are.
    NSCharacterSet *plain = [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~"];
    NSString *mark = @"?";
    for (NSArray<NSString *> *item in items) {
        [text appendFormat:@"%@%@=%@", mark, item[0], [item[1] stringByAddingPercentEncodingWithAllowedCharacters:plain] ?: @""];
        mark = @"&";
    }
    return [NSURL URLWithString:text];
}

static NSMutableURLRequest *request(NSURL *url, NSString *accept) {
    NSMutableURLRequest *made = [NSMutableURLRequest requestWithURL:url];
    [made setValue:accept forHTTPHeaderField:@"Accept"];
    return made;
}

NSMutableURLRequest *SGAISearchRequest(NSString *words, NSArray<NSString *> *kinds, NSUInteger limit, NSString *locale) {
    NSMutableArray<NSArray<NSString *> *> *items = [NSMutableArray arrayWithArray:@[
        @[@"query", words ?: @""],
        @[@"entity_types", [kinds componentsJoinedByString:@","]],
        @[@"limit", @(limit).stringValue],
        @[@"on_demand_sets_enabled", @"true"],
        @[@"query_complete", @"true"],
    ]];
    if (locale.length) [items addObject:@[@"locale", locale]];
    return request(address(kService, @"searchview/v3/search", items), @"application/protobuf");
}

NSMutableURLRequest *SGAIWebSearchRequest(NSString *words, NSArray<NSString *> *kinds, NSUInteger limit) {
    return request(address(kWebAPI, @"search", @[@[@"q", words ?: @""], @[@"type", [kinds componentsJoinedByString:@","]], @[@"limit", @(MIN(limit, 50)).stringValue]]),
                   @"application/json");
}

static NSArray<NSString *> *identifiers(NSArray<NSString *> *uris) {
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *uri in uris) {
        NSString *identifier = SGAIIdentifier(uri);
        if (identifier) [out addObject:identifier];
    }
    return out;
}

NSMutableURLRequest *SGAIExtendRequest(NSString *title, NSArray<NSString *> *like, NSArray<NSString *> *without, NSUInteger count) {
    NSMutableURLRequest *made = request(address(kService, @"playlistextender/extendp", nil), @"application/json");
    made.HTTPMethod = @"POST";
    [made setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    NSDictionary *body = @{@"title": title ?: @"", @"trackIDs": identifiers(like), @"trackSkipIDs": identifiers(without), @"numResults": @(count), @"type": @"KPE"};
    made.HTTPBody = [NSJSONSerialization dataWithJSONObject:body options:0 error:NULL];
    return made;
}

NSMutableURLRequest *SGAIPlaylistRequest(NSString *uri) {
    NSString *identifier = SGAIIdentifier(uri);
    if (!identifier) return nil;
    return request(address(kService, [@"playlist/v2/playlist/" stringByAppendingString:identifier], nil), @"application/x-protobuf");
}

NSMutableURLRequest *SGAIWebPlaylistRequest(NSString *uri) {
    NSString *identifier = SGAIIdentifier(uri);
    if (!identifier) return nil;
    return request(address(kWebAPI, [NSString stringWithFormat:@"playlists/%@/tracks", identifier], @[@[@"limit", @"100"], @[@"fields", @"items(track(uri))"]]), @"application/json");
}

NSMutableURLRequest *SGAIMixRequest(NSString *seedURI) {
    if (!SGAIIdentifier(seedURI)) return nil;
    return request(address(kService, [@"inspiredby-mix/v2/seed_to_playlist/" stringByAppendingString:seedURI], @[@[@"response-format", @"json"]]), @"application/json");
}

NSMutableURLRequest *SGAIDataRequest(NSArray<NSString *> *uris) {
    NSMutableArray<SGPBField *> *entities = [NSMutableArray array];
    for (NSString *uri in uris) {
        if (!SGAIIsTrack(uri) || entities.count >= SGAIDataLimit) continue;
        NSMutableArray<SGPBField *> *entity = [NSMutableArray arrayWithObject:SGPBString(1, uri)];
        for (NSNumber *kind in @[@(kTrackData), @(kTrackKeywords), @(kAudioAttributes)]) {
            [entity addObject:SGPBBytes(2, SGPBSerialize(@[SGPBVarint(1, kind.unsignedIntegerValue)]))];
        }
        [entities addObject:SGPBBytes(2, SGPBSerialize(entity))];
    }
    if (!entities.count) return nil;
    NSMutableURLRequest *made = request(address(kService, @"extended-metadata/v0/extended-metadata", nil), @"application/x-protobuf");
    made.HTTPMethod = @"POST";
    [made setValue:@"application/x-protobuf" forHTTPHeaderField:@"Content-Type"];
    made.HTTPBody = SGPBSerialize(entities);
    return made;
}

#pragma mark - reading the search

static SGAIHitKind kindOf(NSString *uri) {
    if (SGAIIsTrack(uri)) return SGAIHitSong;
    if ([uri hasPrefix:@"spotify:playlist:"]) return SGAIHitPlaylist;
    if ([uri hasPrefix:@"spotify:artist:"]) return SGAIHitArtist;
    if ([uri hasPrefix:@"spotify:album:"]) return SGAIHitAlbum;
    return SGAIHitOther;
}

static BOOL isSpotify(NSString *owner) {
    return [@[@"spotify", @"spotify deutschland"] containsObject:SGAIFold(owner)];
}

// An Entity: uri 1, name 2, image_uri 3, and one of artist 4, track 5, album 6, playlist 7 …
static SGAIHit *hitFrom(NSArray<SGPBField *> *entity) {
    NSString *uri = stringIn(entity, 1);
    if (!uri) return nil;
    SGAIHit *hit = [SGAIHit new];
    hit.uri = uri;
    hit.kind = kindOf(uri);
    hit.name = stringIn(entity, 2);
    hit.image = coverOf(stringIn(entity, 3));
    if (hit.kind == SGAIHitSong) {
        // Track: explicit 1, track_album 3, track_artists 4; each of those uri 1, name 2.
        NSArray<SGPBField *> *track = messageIn(entity, 5);
        SGAISong *song = [SGAISong new];
        song.uri = uri;
        song.title = hit.name;
        song.artwork = hit.image;
        song.explicitly = numberIn(track, 1) != 0;
        song.album = stringIn(messageIn(track, 3), 2);
        NSMutableArray<NSString *> *names = [NSMutableArray array], *uris = [NSMutableArray array];
        for (SGPBField *field in allOf(track, 4)) {
            NSArray<SGPBField *> *artist = field.wire == 2 ? SGPBParse(field.payload) : nil;
            if (!stringIn(artist, 2)) continue;
            [names addObject:stringIn(artist, 2)];
            if (stringIn(artist, 1)) [uris addObject:stringIn(artist, 1)];
        }
        song.artists = names.count ? names : nil;
        song.artistURIs = uris.count ? uris : nil;
        hit.song = song;
    } else if (hit.kind == SGAIHitPlaylist) {
        // Playlist: owned_by_spotify 2, number_of_tracks 3, followers_count 4, owner_name 5.
        NSArray<SGPBField *> *playlist = messageIn(entity, 7);
        hit.count = (NSInteger)numberIn(playlist, 3);
        hit.followers = (NSInteger)numberIn(playlist, 4);
        hit.owner = stringIn(playlist, 5);
        hit.bySpotify = numberIn(playlist, 2) != 0 || isSpotify(hit.owner);
    }
    return hit;
}

static NSArray<NSString *> *namesOf(NSArray *people, NSArray<NSString *> **uris) {
    NSMutableArray<NSString *> *names = [NSMutableArray array], *found = [NSMutableArray array];
    for (id person in people) {
        NSString *name = textOf(person, @"name"), *identifier = textOf(person, @"id");
        if (!name) continue;
        [names addObject:name];
        NSString *uri = textOf(person, @"uri") ?: isIdentifier(identifier) ? [@"spotify:artist:" stringByAppendingString:identifier] : nil;
        if (uri) [found addObject:uri];
    }
    if (uris) *uris = found.count ? found : nil;
    return names.count ? names : nil;
}

// A track of the Web API.
static SGAISong *webSong(id track) {
    NSString *uri = textOf(track, @"uri");
    if (!SGAIIsTrack(uri)) return nil;
    SGAISong *song = [SGAISong new];
    song.uri = uri;
    song.title = textOf(track, @"name");
    NSArray<NSString *> *artistURIs = nil;
    song.artists = namesOf(listOf(track, @"artists"), &artistURIs);
    song.artistURIs = artistURIs;
    id album = valueOf(track, @"album");
    song.album = textOf(album, @"name");
    song.artwork = textOf(listOf(album, @"images").firstObject, @"url");
    song.year = [textOf(album, @"release_date") integerValue];
    song.durationMs = (NSInteger)numberOf(track, @"duration_ms");
    song.explicitly = numberOf(track, @"explicit") != 0;
    if (valueOf(track, @"popularity")) song.popularity = (NSInteger)numberOf(track, @"popularity");
    return song;
}

static NSArray<SGAIHit *> *webHits(NSDictionary *json) {
    NSMutableArray<SGAIHit *> *hits = [NSMutableArray array];
    for (NSString *key in @[@"artists", @"playlists", @"tracks"]) {
        for (id item in listOf(valueOf(json, key), @"items")) {
            NSString *uri = textOf(item, @"uri");
            if (!uri) continue;
            SGAIHit *hit = [SGAIHit new];
            hit.uri = uri;
            hit.kind = kindOf(uri);
            hit.name = textOf(item, @"name");
            hit.image = textOf(listOf(item, @"images").firstObject, @"url");
            hit.followers = (NSInteger)numberOf(valueOf(item, @"followers"), @"total");
            hit.count = (NSInteger)numberOf(valueOf(item, @"tracks"), @"total");
            hit.owner = textOf(valueOf(item, @"owner"), @"display_name") ?: textOf(valueOf(item, @"owner"), @"id");
            hit.bySpotify = isSpotify(hit.owner);
            if (hit.kind == SGAIHitSong) hit.song = webSong(item);
            [hits addObject:hit];
        }
    }
    return hits;
}

// The same message in protobuf's own JSON, its names in camel case or as the .proto has them.
static NSArray<SGAIHit *> *jsonHits(NSDictionary *json) {
    NSMutableArray<SGAIHit *> *hits = [NSMutableArray array];
    for (id entity in listOf(json, @"hits")) {
        NSString *uri = textOf(entity, @"uri");
        if (!uri) continue;
        SGAIHit *hit = [SGAIHit new];
        hit.uri = uri;
        hit.kind = kindOf(uri);
        hit.name = textOf(entity, @"name");
        hit.image = coverOf(textOf(entity, @"imageUri") ?: textOf(entity, @"image_uri"));
        id playlist = valueOf(entity, @"playlist"), track = valueOf(entity, @"track");
        hit.count = (NSInteger)(numberOf(playlist, @"numberOfTracks") ?: numberOf(playlist, @"number_of_tracks"));
        hit.followers = (NSInteger)(numberOf(playlist, @"followersCount") ?: numberOf(playlist, @"followers_count"));
        hit.owner = textOf(playlist, @"ownerName") ?: textOf(playlist, @"owner_name");
        hit.bySpotify = numberOf(playlist, @"ownedBySpotify") || numberOf(playlist, @"owned_by_spotify") || isSpotify(hit.owner);
        if (hit.kind == SGAIHitSong) {
            SGAISong *song = [SGAISong new];
            song.uri = uri;
            song.title = hit.name;
            song.artwork = hit.image;
            NSArray<NSString *> *artistURIs = nil;
            song.artists = namesOf(listOf(track, @"trackArtists") ?: listOf(track, @"track_artists"), &artistURIs);
            song.artistURIs = artistURIs;
            song.album = textOf(valueOf(track, @"trackAlbum") ?: valueOf(track, @"track_album"), @"name");
            song.explicitly = numberOf(track, @"explicit") != 0;
            hit.song = song;
        }
        [hits addObject:hit];
    }
    return hits;
}

NSArray<SGAIHit *> *SGAIReadSearch(NSData *reply) {
    if (!reply.length) return nil;
    id json = jsonIn(reply);
    if (json) return listOf(json, @"hits") ? jsonHits(json) : webHits(json);
    NSArray<SGPBField *> *fields = SGPBParse(reply);
    if (!fields) return nil;
    NSMutableArray<SGAIHit *> *hits = [NSMutableArray array];
    for (SGPBField *field in allOf(fields, 1)) {
        SGAIHit *hit = field.wire == 2 ? hitFrom(SGPBParse(field.payload)) : nil;
        if (hit) [hits addObject:hit];
    }
    return hits;
}

#pragma mark - reading songs and playlists

NSArray<SGAISong *> *SGAIReadExtend(NSData *reply) {
    id json = jsonIn(reply);
    NSArray *tracks = listOf(json, @"recommendedTracks") ?: listOf(json, @"recommended_tracks");
    if (!tracks) return nil;
    NSMutableArray<SGAISong *> *songs = [NSMutableArray array];
    for (id track in tracks) {
        NSString *identifier = textOf(track, @"id") ?: textOf(track, @"originalId");
        NSString *uri = textOf(track, @"uri") ?: isIdentifier(identifier) ? [@"spotify:track:" stringByAppendingString:identifier] : identifier;
        if (!SGAIIsTrack(uri)) continue;
        SGAISong *song = [SGAISong new];
        song.uri = uri;
        song.title = textOf(track, @"name");
        NSArray<NSString *> *artistURIs = nil;
        song.artists = namesOf(listOf(track, @"artists"), &artistURIs);
        song.artistURIs = artistURIs;
        id album = valueOf(track, @"album");
        song.album = textOf(album, @"name");
        song.artwork = coverOf(textOf(album, @"largeImageUrl") ?: textOf(album, @"imageUrl"));
        song.explicitly = numberOf(track, @"explicit") != 0;
        song.durationMs = (NSInteger)numberOf(track, @"duration");
        if (valueOf(track, @"popularity")) song.popularity = (NSInteger)numberOf(track, @"popularity");
        [songs addObject:song];
    }
    return songs;
}

NSArray<NSString *> *SGAIReadPlaylist(NSData *reply, NSString **name) {
    if (!reply.length) return nil;
    NSMutableOrderedSet<NSString *> *tracks = [NSMutableOrderedSet orderedSet];
    id json = jsonIn(reply);
    if (json) {
        NSArray *items = listOf(valueOf(json, @"contents"), @"items") ?: listOf(json, @"items") ?: listOf(valueOf(json, @"tracks"), @"items");
        if (!items) return nil;
        if (name) *name = textOf(valueOf(json, @"attributes"), @"name") ?: textOf(json, @"name");
        for (id item in items) {
            NSString *uri = textOf(item, @"uri") ?: textOf(valueOf(item, @"track"), @"uri");
            if (SGAIIsTrack(uri)) [tracks addObject:uri];
        }
        return tracks.array;
    }
    // SelectedListContent: attributes 3 (name 1), contents 5 (items 3: uri 1).
    NSArray<SGPBField *> *list = SGPBParse(reply);
    if (!SGPBFirst(list, 5) && !SGPBFirst(list, 1)) return nil;
    if (name) *name = stringIn(messageIn(list, 3), 1);
    for (SGPBField *field in allOf(messageIn(list, 5), 3)) {
        NSString *uri = field.wire == 2 ? stringIn(SGPBParse(field.payload), 1) : nil;
        if (SGAIIsTrack(uri)) [tracks addObject:uri];
    }
    return tracks.array;
}

NSString *SGAIReadMix(NSData *reply) {
    id json = jsonIn(reply);
    for (id item in listOf(json, @"mediaItems") ?: listOf(json, @"media_items")) {
        NSString *uri = textOf(item, @"uri");
        if ([uri hasPrefix:@"spotify:playlist:"] && SGAIIdentifier(uri)) return uri;
    }
    return nil;
}

#pragma mark - reading a song's data

// spotify.metadata.Track: name 2, album 3, artist 4, duration 7, explicit 9; popularity 8 and the languages sung 22
// are not in the app's own copy of the message, and are taken where the service still sends them.
static void readTrack(NSArray<SGPBField *> *track, SGAISong *song) {
    song.title = stringIn(track, 2);
    song.durationMs = MAX(0, signedIn(track, 7));
    song.explicitly = numberIn(track, 9) != 0;
    if (SGPBFirst(track, 8).wire == 0 && SGPBFirst(track, 8)) song.popularity = MAX(0, MIN(100, signedIn(track, 8)));
    NSMutableArray<NSString *> *names = [NSMutableArray array], *uris = [NSMutableArray array], *sung = [NSMutableArray array];
    for (SGPBField *field in allOf(track, 4)) {
        NSArray<SGPBField *> *artist = field.wire == 2 ? SGPBParse(field.payload) : nil;
        if (!stringIn(artist, 2)) continue;
        [names addObject:stringIn(artist, 2)];
        NSString *identifier = SGAIIdentifierOf(SGPBFirst(artist, 1).payload);
        if (identifier) [uris addObject:[@"spotify:artist:" stringByAppendingString:identifier]];
    }
    song.artists = names.count ? names : nil;
    song.artistURIs = uris.count ? uris : nil;
    for (SGPBField *field in allOf(track, 22)) {
        NSString *code = SGPBText(field).lowercaseString;
        if (code.length >= 2 && code.length <= 8) [sung addObject:[code componentsSeparatedByString:@"-"].firstObject];
    }
    if (sung.count) song.languages = sung;
    // Album: name 2, date 6 (year 1), cover 9 and cover_group 17 (image 1): file_id 1, size 2, width 3.
    NSArray<SGPBField *> *album = messageIn(track, 3);
    song.album = stringIn(album, 2);
    song.year = signedIn(messageIn(album, 6), 1);
    NSInteger best = -1;
    NSArray<SGPBField *> *covers = [allOf(album, 9) arrayByAddingObjectsFromArray:allOf(messageIn(album, 17), 1)];
    for (SGPBField *field in covers) {
        NSArray<SGPBField *> *image = field.wire == 2 ? SGPBParse(field.payload) : nil;
        NSData *file = SGPBFirst(image, 1).payload;
        if (file.length != 20) continue;
        // 300 points wide is plenty for a row, and quicker to come than the largest.
        NSInteger width = signedIn(image, 3), rank = width == 300 ? 3 : width > 300 ? 2 : numberIn(image, 2) == 0 ? 1 : 0;
        if (rank <= best) continue;
        best = rank;
        song.artwork = [kCovers stringByAppendingString:hexOf(file)];
    }
}

// ExtensionDescriptorData: descriptors 1 { text 1, weight 2, types 3, concept_uri 4, localized_term 5 }.
static void readKeywords(NSArray<SGPBField *> *data, SGAISong *song) {
    NSMutableArray<SGAIKeyword *> *keywords = [NSMutableArray array];
    for (SGPBField *field in allOf(data, 1)) {
        NSArray<SGPBField *> *descriptor = field.wire == 2 ? SGPBParse(field.payload) : nil;
        NSString *text = stringIn(descriptor, 1);
        if (!text) continue;
        SGAIKeyword *keyword = [SGAIKeyword new];
        keyword.shown = text;
        keyword.text = SGAIFold(text);
        keyword.weight = realOf(SGPBFirst(descriptor, 2));
        SGPBField *types = SGPBFirst(descriptor, 3);
        if (types.wire == 0) keyword.type = (NSInteger)types.varint;
        else if (types.payload.length) keyword.type = ((const uint8_t *)types.payload.bytes)[0];
        [keywords addObject:keyword];
    }
    [keywords sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SGAIKeyword *a, SGAIKeyword *b) {
        return a.weight == b.weight ? NSOrderedSame : a.weight > b.weight ? NSOrderedAscending : NSOrderedDescending;
    }];
    if (keywords.count) song.keywords = keywords;
}

NSDictionary<NSString *, SGAISong *> *SGAIReadData(NSData *reply) {
    NSArray<SGPBField *> *batch = reply.length ? SGPBParse(reply) : nil;
    if (!batch) return nil;
    NSMutableDictionary<NSString *, SGAISong *> *songs = [NSMutableDictionary dictionary];
    // BatchedExtensionResponse: extended_metadata 2 { extension_kind 2, extension_data 3 { header 1 { status_code 1 },
    // entity_uri 2, extension_data 3 (Any: type_url 1, value 2) } }.
    for (SGPBField *arrayField in allOf(batch, 2)) {
        NSArray<SGPBField *> *array = arrayField.wire == 2 ? SGPBParse(arrayField.payload) : nil;
        uint64_t kind = numberIn(array, 2);
        for (SGPBField *dataField in allOf(array, 3)) {
            NSArray<SGPBField *> *data = dataField.wire == 2 ? SGPBParse(dataField.payload) : nil;
            NSString *uri = stringIn(data, 2);
            uint64_t status = numberIn(messageIn(data, 1), 1);
            if (!SGAIIsTrack(uri) || (status && status != 200)) continue;
            SGPBField *value = SGPBFirst(messageIn(data, 3), 2);
            NSArray<SGPBField *> *message = value.wire == 2 ? SGPBParse(value.payload) : nil;
            if (!message) continue;
            SGAISong *song = songs[uri];
            if (!song) {
                song = [SGAISong new];
                song.uri = uri;
                songs[uri] = song;
            }
            if (kind == kTrackData) readTrack(message, song);
            else if (kind == kTrackKeywords) readKeywords(message, song);
            // AudioAttributes: bpm 1.
            else if (kind == kAudioAttributes) song.bpm = realOf(SGPBFirst(message, 1));
        }
    }
    return songs;
}
