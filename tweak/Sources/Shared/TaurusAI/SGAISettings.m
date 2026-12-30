#import "SGAISettings.h"
#import "SGAIThemes.h"

@implementation SGAISetting
@end

@implementation SGAITalk
@end

#pragma mark - words

static NSArray<NSString *> *split(NSString *text) {
    return [text componentsSeparatedByString:@","];
}

static NSSet<NSString *> *setOf(NSString *text) {
    return [NSSet setWithArray:split(text)];
}

#define WORDS(name, text) static NSSet<NSString *> *name(void) { static NSSet<NSString *> *set; if (!set) set = setOf(text); return set; }

WORDS(settingWords, @"einstellung,einstellungen,einstellen,setting,settings,schalter,optionen,options,konfigurieren,konfiguration,configure,configuration,preferences,modsettings")
WORDS(onWords, @"an,on,ein,rein,einschalten,anschalten,anmachen,aktivieren,aktiviere,aktivier,aktiviert,enable,enabled,activate,einblenden,zeig,zeige,zeigen,anzeigen,show,angeschaltet,eingeschaltet,angemacht")
WORDS(offWords, @"aus,ab,off,ausschalten,abschalten,ausmachen,abstellen,deaktivieren,deaktiviere,deaktivier,deaktiviert,disable,disabled,deactivate,weg,wegmachen,entferne,entfernen,entfern,remove,loswerden,ausgeschaltet,keine,kein,keinen,stoppe,stop")
// Said of what is to go; a switch that hides it goes on.
WORDS(hideWords, @"ausblenden,verstecken,verstecke,versteck,verbergen,hide,hidden,blocke,blocken,blockieren,blockiere,blockier,block,blocked,blockiert")
WORDS(strongWords, @"schalte,schalt,schalten,einschalten,anschalten,anmachen,ausschalten,abschalten,ausmachen,abstellen,umschalten,aktivieren,aktiviere,aktivier,deaktivieren,deaktiviere,deaktivier,enable,disable,activate,deactivate,"
                    "turn,switch,toggle,ausblenden,einblenden,blende,blend,verstecken,verstecke,versteck,verbergen,hide")
// Said of a choice as much as of songs: "stell den Stil auf Crossfade", "stell mir eine Playlist zusammen".
WORDS(setWords, @"stell,stelle,stellen,setz,setze,set")
WORDS(changeWords, @"andern,umstellen,change")
WORDS(openWords, @"offne,offnen,open,wo,where,gehe,geh,go,navigiere")
// A message that starts like this wants music, unless it says "settings".
WORDS(musicStarts, @"spiel,spiele,play,gib,give,such,suche,find,finde,empfiehl,recommend,hor,hore,songs,lieder,musik,music,playlist")
WORDS(fillerWords, @"kannst,konntest,du,mir,mal,bitte,die,der,das,den,dem,des,ein,eine,einen,einem,im,in,am,auf,zu,zum,zur,fur,von,vom,mit,bei,und,oder,the,a,to,for,from,with,my,your,me,i,you,it,its,is,are,and,or,of,at,"
                    "can,could,would,please,want,like,ich,will,mochte,hatte,gern,gerne,meine,mein,meinen,meiner,dein,deine,taurus,spotify,app,funktion,feature,modus,mode,seite,page,menu,option,button,knopf,"
                    "stell,stelle,stellen,setz,setze,set,mach,mache,machen,make,immer,jetzt,wieder,again,still,noch,auch,so,doch,etwas,es,ist,sind,sie,schalte,schalt,schalten,umschalten,turn,switch,toggle,"
                    "andern,andere,anderst,umstellen,change,blende,blend,offne,offnen,open,wo,where,wie,how,gehe,geh,go,navigiere,finde,find,man,kann,do,does,was,what,welche,welchen,which,werden,wird,"
                    "alle,all,mehr,more,nicht,not,no,nur,only,einmal,kurz,hey,hi,ja,yes,ok,okay,danke,thanks,song,songs,lied,lieder,musik,music,track,tracks,up,that,this,diese,diesen,dieses,sein,be,bitteschon,"
                    "aktuell,gerade,hier,here,dort,there,ob,wenn,if,when,soll,sollen,should,uns,dir,einfach,just,komplett,ganz,ki,ai,bro,digga,nochmal,when,by,as")

// The German ways and the many English ones, as Mod Settings words it. Longer phrases first; both sides go through it.
static NSArray<NSArray<NSString *> *> *phrases(void) {
    static NSArray<NSArray<NSString *> *> *table;
    if (table) return table;
    NSArray<NSArray<NSString *> *> *rows = @[
        @[@"autolock", @"auto lock,automatische sperre,automatisch sperren,bildschirm anlassen,bildschirmsperre"],
        @[@"autohide", @"auto hide,automatisch ausblenden"],
        @[@"automix", @"auto mix"],
        @[@"carplay", @"car play,im auto,furs auto,fur das auto,in the car,for the car"],
        @[@"karaoke", @"mitsingen,sing along"],
        @[@"skip silence", @"stille uberspringen,pausen uberspringen,stille stellen,stille,stillen"],
        @[@"live activity", @"live aktivitat,live aktivitaten,live activities"],
        @[@"navbar", @"tab leiste,tableiste,tab bar,tabbar,navigationsleiste,navigation bar,untere leiste,nav bar"],
        @[@"playing bar", @"mini player,miniplayer"],
        @[@"volume slider", @"lautstarkeregler,lautstarke regler,volume bar"],
        @[@"listening stats", @"horstatistik,horstatistiken,statistik,statistiken,statistics,stats"],
        @[@"airpods gestures", @"kopfgesten,kopf gesten,head gestures,airpod gesten,airpods gesten"],
        @[@"profile photo", @"profilbild,profilfoto,profile picture"],
        @[@"app icon", @"app symbol,app logo,appsymbol,appicon"],
        @[@"text sizes", @"textgrosse,textgrossen,schriftgrosse,font size,text size"],
        @[@"side menu", @"seitenmenu,seitenleiste,sidebar"],
        @[@"progress bar", @"fortschrittsbalken,fortschrittsleiste"],
        @[@"spatial voice", @"raumklang"],
        @[@"audio effects", @"equalizer,equaliser,eq,klangeffekte,audioeffekte,audio effekte,soundeffekte,sound effekte,klang,hall,reverb"],
        @[@"redesigned ui", @"neues design,neuen look,neuer look,neue design,redesign,redesigned,new design,new look"],
        @[@"word timing", @"wort fur wort,word by word,pro wort"],
        @[@"accent color", @"akzentfarbe,accent colour"],
        @[@"lock screen", @"sperrbildschirm,lockscreen,sperrschirm"],
        @[@"moving background", @"bewegter hintergrund,bewegten hintergrund,bewegender hintergrund"],
        @[@"ads", @"werbung,werbungen,reklame,werbeanzeigen,ad,advertising,advertisements"],
        @[@"lyrics", @"songtexte,songtext,liedtexte,liedtext,lyric,texte"],
        @[@"font", @"schriftart,schrift,schriften,fonts"],
        @[@"background", @"hintergrund,hintergrunde"],
        @[@"animated", @"animiertes,animierte,animierter,animierten,animiert"],
        @[@"vibrations", @"vibration,vibrationen,vibrieren,haptik,haptics"],
        @[@"appearance", @"aussehen,erscheinungsbild,optik,design,look"],
        @[@"queue", @"warteschlange"],
        @[@"gestures", @"gesten,geste,gesture"],
        @[@"telemetry", @"telemetrie,tracking"],
        @[@"privacy", @"datenschutz,privatsphare"],
        @[@"performance", @"leistung,akku,battery"],
        @[@"amoled", @"schwarz,schwarzer,schwarzen,schwarzes,black"],
        @[@"download", @"herunterladen,runterladen,downloads"],
        @[@"lossless", @"verlustfrei,verlustfreie,flac"],
        @[@"landscape", @"querformat"],
        @[@"portrait", @"hochformat"],
        @[@"concert", @"konzerte,konzert,konzerten,concerts"],
        @[@"translation", @"ubersetzung,ubersetzungen,ubersetzen,ubersetze,ubersetzt,translate,translations"],
        @[@"meanings", @"bedeutung,bedeutungen,genius"],
        @[@"source", @"quelle,quellen,sources"],
        @[@"translation language", @"ubersetzungssprache,sprache der ubersetzung"],
        @[@"style", @"stil,stils"],
        @[@"alignment", @"ausrichtung"],
        @[@"left", @"links,linksbundig"],
        @[@"right", @"rechts,rechtsbundig"],
        @[@"center", @"mitte,mittig,zentriert,centre"],
        @[@"large", @"gross,grosser,big"],
        @[@"small", @"klein,kleiner"],
        @[@"medium", @"mittel,mittelgross"],
        @[@"automatic", @"automatisch"],
        @[@"german", @"deutsch"],
        @[@"english", @"englisch"],
        @[@"blur", @"unscharfe,unscharf,verschwommen"],
        @[@"gradient", @"verlauf,farbverlauf"],
        @[@"color", @"farbe,farben,colour,colors"],
        @[@"language", @"sprache"],
        @[@"artist", @"kunstler,kunstlern,artists"],
        @[@"playlist", @"wiedergabelisten,wiedergabeliste,playlists"],
        @[@"home", @"startseite"],
        @[@"library", @"bibliothek"],
        @[@"cover", @"albumcover,artwork,hulle,albumbild"],
        @[@"romanized", @"umschrift,aussprache,romanisiert"],
        @[@"crossfade", @"uberblenden,uberblendung,cross fade"],
        @[@"save", @"speichern,speicher,saved,gespeicherte,gespeicherten"],
    ];
    NSMutableArray<NSArray<NSString *> *> *pairs = [NSMutableArray array];
    for (NSArray<NSString *> *row in rows) {
        for (NSString *said in split(row[1])) [pairs addObject:@[said, row[0]]];
    }
    [pairs sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSArray<NSString *> *a, NSArray<NSString *> *b) {
        return [@(b[0].length) compare:@(a[0].length)];
    }];
    return table = pairs;
}

// Folded and in the words of Mod Settings: "Die Songtexte im Auto!" is "die lyrics carplay".
static NSString *settled(NSString *text) {
    NSString *line = [NSString stringWithFormat:@" %@ ", SGAIFold(text)];
    for (NSArray<NSString *> *pair in phrases()) {
        NSString *said = [NSString stringWithFormat:@" %@ ", pair[0]];
        if ([line rangeOfString:said].location == NSNotFound) continue;
        // Marked, so that what was put in is not read as said: "redesign" gives "redesigned ui" once.
        NSString *put = [pair[1] stringByReplacingOccurrencesOfString:@" " withString:@"_"];
        line = [line stringByReplacingOccurrencesOfString:said withString:[NSString stringWithFormat:@" _%@ ", put]];
    }
    line = [line stringByReplacingOccurrencesOfString:@"_" withString:@" "];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [line componentsSeparatedByString:@" "]) {
        if (word.length) [words addObject:word];
    }
    return [words componentsJoinedByString:@" "];
}

// One and many are the same: "sources" and "source".
static NSString *stem(NSString *word) {
    return word.length > 3 && [word hasSuffix:@"s"] && ![word hasSuffix:@"ss"] ? [word substringToIndex:word.length - 1] : word;
}

static NSSet<NSString *> *stems(NSString *words, BOOL verbs) {
    NSMutableSet<NSString *> *all = [NSMutableSet set];
    for (NSString *word in [words componentsSeparatedByString:@" "]) {
        if (!word.length || [fillerWords() containsObject:word] || [settingWords() containsObject:word]) continue;
        if (!verbs && ([onWords() containsObject:word] || [offWords() containsObject:word] || [hideWords() containsObject:word])) continue;
        [all addObject:stem(word)];
    }
    return all;
}

static NSUInteger shared(NSSet<NSString *> *a, NSSet<NSString *> *b) {
    NSUInteger count = 0;
    for (NSString *word in a) count += [b containsObject:word];
    return count;
}

static BOOL any(NSArray<NSString *> *words, NSSet<NSString *> *set) {
    for (NSString *word in words) {
        if ([set containsObject:word]) return YES;
    }
    return NO;
}

#pragma mark - what a message says

@interface SGAIAsk : NSObject
@property (nonatomic, copy) NSArray<NSString *> *words;    // folded, as typed
@property (nonatomic, copy) NSString *settled;
@property (nonatomic, copy) NSSet<NSString *> *about;      // stems of what it names
@property (nonatomic) BOOL settings;                       // says "settings"
@property (nonatomic) BOOL on, off, hide;
@property (nonatomic) BOOL strong;                         // a word only switches are spoken to with
@property (nonatomic) BOOL sets, changes;
@property (nonatomic) BOOL opens, asks;                    // "wo finde ich", "ist … an?"
@end

@implementation SGAIAsk
@end

static SGAIAsk *askIn(NSString *message) {
    NSString *folded = SGAIFold(message);
    SGAIAsk *ask = [SGAIAsk new];
    NSArray<NSString *> *words = [folded componentsSeparatedByString:@" "];
    ask.words = words;
    ask.settled = settled(message);
    ask.about = stems(ask.settled, NO);
    ask.settings = any(words, settingWords());
    ask.strong = any(words, strongWords());
    ask.sets = any(words, setWords());
    ask.changes = any(words, changeWords());
    ask.opens = any(words, openWords());
    ask.hide = any(words, hideWords());
    // "Blende die Werbung aus" hides, "blende sie ein" shows.
    BOOL blends = any(words, setOf(@"blende,blend"));
    for (NSString *word in words) {
        // "Ein" is an article until it ends the sentence.
        if ([word isEqualToString:@"ein"] && words.lastObject != word) continue;
        if ([onWords() containsObject:word]) ask.on = YES;
        else if ([offWords() containsObject:word]) {
            if (blends) ask.hide = YES;
            else ask.off = YES;
        }
    }
    NSString *first = words.firstObject;
    // "Wie schalte ich das aus?" wants to know, so it is shown with the switch beside it.
    ask.asks = [setOf(@"ist,is,sind,are,wie,how") containsObject:first];
    return ask;
}

BOOL SGAIMayBeSetting(NSString *message, BOOL open) {
    if (open || [message hasPrefix:@"taurus:"]) return YES;
    SGAIAsk *ask = askIn(message);
    return ask.settings || ask.strong || ask.sets || ask.changes || ask.on || ask.off || ask.hide || ask.opens || any(ask.words, setOf(@"neustart,neustarten,neu,restart,relaunch"));
}

#pragma mark - which setting

@interface SGAIMatch : NSObject
@property (nonatomic, strong) SGAISetting *setting;
@property (nonatomic) double score, covers;
@property (nonatomic) NSInteger choice;       // the one it names, -1 for none
@end

@implementation SGAIMatch
@end

// "Hide ads" and "Block telemetry" say it themselves, "Shuffle" on a page of things to hide does not.
static BOOL saysHide(SGAISetting *setting) {
    NSString *first = [SGAIFold(setting.title) componentsSeparatedByString:@" "].firstObject;
    return [first isEqualToString:@"hide"] || [first isEqualToString:@"block"];
}

static BOOL takesAway(SGAISetting *setting) {
    return setting.hides || saysHide(setting);
}

static SGAIMatch *match(SGAIAsk *ask, SGAISetting *setting) {
    NSSet<NSString *> *title = stems(settled(setting.title), NO), *page = stems(settled(setting.page), NO);
    // "Show" on the page Karaoke is the page's own switch.
    if (!title.count) title = page;
    NSMutableSet<NSString *> *about = [ask.about mutableCopy];
    SGAIMatch *found = [SGAIMatch new];
    found.setting = setting;
    found.choice = -1;
    if (setting.kind == SGAISettingChoice) {
        NSUInteger longest = 0, index = 0;
        NSString *line = [NSString stringWithFormat:@" %@ ", ask.settled], *typed = [NSString stringWithFormat:@" %@ ", [ask.words componentsJoinedByString:@" "]];
        for (NSString *choice in setting.choices) {
            NSString *name = SGAIFold(choice), *same = settled(choice);
            if (name.length > longest && ([typed rangeOfString:[NSString stringWithFormat:@" %@ ", name]].location != NSNotFound
                                          || [line rangeOfString:[NSString stringWithFormat:@" %@ ", same]].location != NSNotFound)) {
                longest = name.length;
                found.choice = (NSInteger)index;
            }
            index++;
        }
        if (found.choice >= 0) {
            NSMutableSet<NSString *> *rest = [about mutableCopy];
            [rest minusSet:stems(settled(setting.choices[(NSUInteger)found.choice]), YES)];
            // The choice may be all it names, and then says nothing about which setting is meant.
            if (rest.count) about = rest;
            else found.choice = -1;
        }
    }
    if (!about.count || !title.count) return nil;
    NSUInteger inTitle = shared(about, title);
    if (!inTitle) return nil;
    NSMutableSet<NSString *> *others = [about mutableCopy];
    [others minusSet:title];
    NSUInteger inPage = shared(others, page);
    [others minusSet:page];
    double inDetail = shared(others, stems(settled(setting.detail), NO));
    found.covers = (inTitle + 0.9 * inPage + 0.4 * inDetail) / about.count;
    found.score = 0.65 * found.covers + 0.35 * inTitle / title.count + (found.choice >= 0 ? 0.1 : 0);
    return found;
}

static SGAISetting *settingAt(NSArray<SGAISetting *> *settings, NSString *identifier) {
    for (SGAISetting *setting in settings) {
        if (identifier.length && [setting.identifier isEqualToString:identifier]) return setting;
    }
    return nil;
}

#pragma mark - saying it

// What a chip says for the listener: never read as words.
static NSString *order(SGAISetting *setting, NSString *what) {
    return [NSString stringWithFormat:@"taurus:%@:%@", what, setting.identifier];
}

static NSString *quoted(NSString *text, BOOL german) {
    return [NSString stringWithFormat:german ? @"„%@“" : @"“%@”", text];
}

static NSString *nameOf(SGAISetting *setting, BOOL german) {
    // What only names a thing to hide is told with the page it is on.
    BOOL bare = setting.hides && !saysHide(setting);
    NSString *title = bare ? [NSString stringWithFormat:@"%@: Hide %@", setting.page, setting.title] : setting.title;
    return quoted(title, german);
}

static SGAIChip *openChip(SGAISetting *setting, BOOL german) {
    return [SGAIChip chip:german ? @"Seite öffnen" : @"Open the page" says:order(setting, @"open") symbol:@"arrow.up.right"];
}

static SGAIChip *turnChip(SGAISetting *setting, BOOL on, BOOL german) {
    return [SGAIChip chip:on ? (german ? @"Einschalten" : @"Turn on") : (german ? @"Ausschalten" : @"Turn off") says:order(setting, on ? @"on" : @"off") symbol:@"switch.2"];
}

static SGAIChip *restartChip(BOOL german) {
    return [SGAIChip chip:german ? @"Spotify neu starten" : @"Restart Spotify" says:@"taurus:restart:" symbol:@"arrow.clockwise"];
}

static SGAIChip *askChip(SGAISetting *setting, BOOL paged) {
    NSString *label = paged ? [NSString stringWithFormat:@"%@: %@", setting.page, setting.title] : setting.title;
    return [SGAIChip chip:label says:order(setting, @"ask") symbol:setting.kind == SGAISettingPage ? @"folder" : @"gearshape"];
}

SGAIChip *SGAISettingsChip(BOOL german) {
    return [SGAIChip chip:german ? @"Einstellungen ändern" : @"Change settings" says:german ? @"Einstellungen ändern" : @"change settings" symbol:@"gearshape"];
}

static SGAITalk *talk(NSString *text, NSArray<SGAIChip *> *chips, SGAISetting *setting) {
    SGAITalk *said = [SGAITalk new];
    said.text = text;
    said.chips = chips.count ? chips : nil;
    said.setting = setting.identifier;
    return said;
}

static NSString *restartLine(SGAISetting *setting, BOOL german) {
    switch (setting.restart) {
        case SGAIRestartNeeded: return german ? @" Das greift, sobald Spotify neu gestartet ist." : @" It takes effect once Spotify has restarted.";
        case SGAIRestartMaybe: return german ? @" Falls du noch nichts siehst, starte Spotify neu." : @" If you see no change yet, restart Spotify.";
        default: return @"";
    }
}

static SGAITalk *turned(SGAISetting *setting, BOOL on, BOOL sure, NSArray<SGAISetting *> *settings, BOOL german) {
    NSString *name = nameOf(setting, german);
    if (setting.isOn && setting.isOn() == on) {
        return talk([NSString stringWithFormat:german ? (on ? @"%@ ist schon an." : @"%@ ist schon aus.") : (on ? @"%@ is on already." : @"%@ is off already."), name],
                    @[turnChip(setting, !on, german), openChip(setting, german)], setting);
    }
    if (on && setting.warning.length && !sure) {
        SGAIChip *anyway = [SGAIChip chip:german ? @"Trotzdem einschalten" : @"Turn on anyway" says:order(setting, @"sure") symbol:@"exclamationmark.triangle"];
        return talk([NSString stringWithFormat:german ? @"%@ ist noch nicht ausgereift: %@" : @"%@ is not finished yet: %@", name, setting.warning], @[anyway, openChip(setting, german)], setting);
    }
    NSMutableString *text = [NSMutableString stringWithFormat:german ? (on ? @"Erledigt, %@ ist jetzt an." : @"Erledigt, %@ ist jetzt aus.") : (on ? @"Done, %@ is on now." : @"Done, %@ is off now."), name];
    NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
    SGAISetting *needed = on ? settingAt(settings, setting.needs) : nil;
    if (needed.isOn && !needed.isOn()) {
        [text appendFormat:german ? @" Es wirkt erst, wenn auch %@ an ist." : @" It only works with %@ on as well.", nameOf(needed, german)];
        [chips addObject:[SGAIChip chip:[NSString stringWithFormat:german ? @"%@ einschalten" : @"Turn on %@", needed.title] says:order(needed, @"on") symbol:@"switch.2"]];
    }
    [text appendString:restartLine(setting, german)];
    if (setting.restart != SGAIRestartNone) [chips addObject:restartChip(german)];
    [chips addObject:[SGAIChip chip:german ? @"Rückgängig" : @"Undo" says:order(setting, on ? @"off" : @"on") symbol:@"arrow.uturn.backward"]];
    SGAITalk *said = talk(text, chips, setting);
    said.act = ^{ if (setting.turn) setting.turn(on); };
    return said;
}

static SGAITalk *chosen(SGAISetting *setting, NSInteger index, BOOL german) {
    NSString *choice = setting.choices[(NSUInteger)index], *name = nameOf(setting, german);
    if (setting.value && [setting.value() isEqualToString:choice]) {
        return talk([NSString stringWithFormat:german ? @"%@ steht schon auf %@." : @"%@ is at %@ already.", name, quoted(choice, german)], @[openChip(setting, german)], setting);
    }
    NSString *text = [NSString stringWithFormat:german ? @"Erledigt, %@ steht jetzt auf %@.%@" : @"Done, %@ is at %@ now.%@", name, quoted(choice, german), restartLine(setting, german)];
    SGAITalk *said = talk(text, setting.restart == SGAIRestartNone ? @[openChip(setting, german)] : @[restartChip(german), openChip(setting, german)], setting);
    said.act = ^{ if (setting.choose) setting.choose(index); };
    return said;
}

static SGAITalk *opened(SGAISetting *setting, BOOL german) {
    SGAITalk *said = talk([NSString stringWithFormat:german ? @"%@ ist offen. Du findest die Seite auch unter Mod Settings." : @"%@ is open. You find the page in Mod Settings, too.", quoted(setting.page, german)], nil, setting);
    said.act = ^{ if (setting.open) setting.open(); };
    return said;
}

static BOOL isTwice(SGAISetting *setting, NSArray<SGAISetting *> *settings) {
    for (SGAISetting *other in settings) {
        if (other != setting && [other.title isEqualToString:setting.title]) return YES;
    }
    return NO;
}

// How it stands, and what can be done about it.
static SGAITalk *told(SGAISetting *setting, NSArray<SGAISetting *> *settings, BOOL german) {
    NSString *name = nameOf(setting, german), *detail = setting.detail.length ? [NSString stringWithFormat:@" (%@)", setting.detail] : @"";
    if (setting.kind == SGAISettingSwitch) {
        BOOL on = setting.isOn && setting.isOn();
        return talk([NSString stringWithFormat:german ? (on ? @"%@%@ ist gerade an." : @"%@%@ ist gerade aus.") : (on ? @"%@%@ is on right now." : @"%@%@ is off right now."), name, detail],
                    @[turnChip(setting, !on, german), openChip(setting, german)], setting);
    }
    if (setting.kind == SGAISettingPage) {
        NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
        for (SGAISetting *other in settings) {
            if (chips.count < 8 && other != setting && other.kind != SGAISettingPage && [other.page isEqualToString:setting.page]) [chips addObject:askChip(other, NO)];
        }
        if (!chips.count) return talk([NSString stringWithFormat:german ? @"Das stellst du auf der Seite %@ ein." : @"You set that on the page %@.", quoted(setting.page, german)], @[openChip(setting, german)], setting);
        [chips addObject:openChip(setting, german)];
        return talk([NSString stringWithFormat:german ? @"Das kann ich bei %@ für dich ändern:" : @"This is what I can change for you in %@:", quoted(setting.page, german)], chips, setting);
    }
    NSString *value = setting.value ? setting.value() : nil;
    NSString *text = value.length ? [NSString stringWithFormat:german ? @"%@ steht gerade auf %@." : @"%@ is at %@ right now.", name, quoted(value, german)] : name;
    NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
    if (setting.kind == SGAISettingChoice) {
        text = [text stringByAppendingString:german ? @" Worauf soll ich es stellen?" : @" What shall I set it to?"];
        [setting.choices enumerateObjectsUsingBlock:^(NSString *choice, NSUInteger index, BOOL *stop) {
            if (chips.count >= 10) *stop = YES;
            else if (![choice isEqualToString:value]) [chips addObject:[SGAIChip chip:choice says:order(setting, [NSString stringWithFormat:@"pick%lu", (unsigned long)index]) symbol:nil]];
        }];
    } else text = [text stringByAppendingString:german ? @" Den Regler stellst du auf der Seite ein." : @" You move its slider on the page."];
    [chips addObject:openChip(setting, german)];
    return talk(text, chips, setting);
}

// The pages people ask for most, as far as this look and phone have them.
static NSArray<SGAIChip *> *pageChips(NSArray<SGAISetting *> *settings) {
    NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
    for (NSString *page in @[@"Appearance", @"Lyrics", @"Player", @"Premium, ads & privacy", @"AutoMix", @"Skip Silence", @"Audio effects", @"Vibrations", @"CarPlay", @"Lock Screen"]) {
        for (SGAISetting *setting in settings) {
            if (setting.kind != SGAISettingPage || ![setting.page isEqualToString:page]) continue;
            [chips addObject:askChip(setting, NO)];
            break;
        }
    }
    return chips;
}

static SGAITalk *restarted(BOOL german, void (^restart)(void)) {
    SGAITalk *said = talk(german ? @"Spotify schließt sich jetzt. Öffne es danach einfach wieder." : @"Spotify closes now. Just open it again afterwards.", nil, nil);
    said.act = restart;
    return said;
}

static SGAITalk *byOrder(NSString *message, NSArray<SGAISetting *> *settings, BOOL german, void (^restart)(void)) {
    NSString *rest = [message substringFromIndex:@"taurus:".length];
    NSRange colon = [rest rangeOfString:@":"];
    NSString *what = colon.location == NSNotFound ? rest : [rest substringToIndex:colon.location];
    if ([what isEqualToString:@"restart"]) return restarted(german, restart);
    SGAISetting *setting = colon.location == NSNotFound ? nil : settingAt(settings, [rest substringFromIndex:NSMaxRange(colon)]);
    if (!setting) return talk(german ? @"Diese Einstellung gibt es hier gerade nicht." : @"That setting is not here right now.", pageChips(settings), nil);
    if ([what isEqualToString:@"open"]) return opened(setting, german);
    if ([what hasPrefix:@"pick"] && setting.kind == SGAISettingChoice) {
        NSInteger index = [what substringFromIndex:4].integerValue;
        if (index >= 0 && index < (NSInteger)setting.choices.count) return chosen(setting, index, german);
    }
    if (setting.kind == SGAISettingSwitch && [@[@"on", @"off", @"sure"] containsObject:what]) return turned(setting, ![what isEqualToString:@"off"], [what isEqualToString:@"sure"], settings, german);
    return told(setting, settings, german);
}

#pragma mark - reading it

static BOOL restartAsked(SGAIAsk *ask) {
    NSString *line = [NSString stringWithFormat:@" %@ ", [ask.words componentsJoinedByString:@" "]];
    BOOL again = NO;
    for (NSString *way in @[@" neustart ", @" neustarten ", @" restart ", @" relaunch ", @" neu starten ", @" neu start "]) again |= [line rangeOfString:way].location != NSNotFound;
    again |= [line rangeOfString:@" starte "].location != NSNotFound && [line rangeOfString:@" neu "].location != NSNotFound;
    if (!again) return NO;
    NSSet<NSString *> *around = setOf(@"neustart,neustarten,restart,relaunch,neu,starten,start,starte,spotify,app,taurus,bitte,please,die,das,the,jetzt,now,mal,kannst,du,can,you,es,it,einmal,mach,mache,einen,ein,do,a");
    for (NSString *word in ask.words) {
        if (![around containsObject:word]) return NO;
    }
    return any(ask.words, setOf(@"spotify,app,taurus,es,it,neustart,neustarten,relaunch")) || ask.words.count == 1;
}

// What a switch is to be for what was said: 1 on, 0 off, -1 for neither said.
static NSInteger wanted(SGAIAsk *ask, SGAISetting *setting) {
    if (takesAway(setting)) {
        // "Hide ads on" is about the switch, "ads off" about the ads.
        if (ask.hide) return ask.off ? 0 : 1;
        return ask.off ? 1 : ask.on ? 0 : -1;
    }
    if (ask.hide) return 0;
    return ask.off ? 0 : ask.on ? 1 : -1;
}

SGAITalk *SGAITalkAbout(NSString *message, NSArray<SGAISetting *> *settings, NSString *before, BOOL open, BOOL german, void (^restart)(void)) {
    if (!settings.count) return nil;
    if ([message hasPrefix:@"taurus:"]) return byOrder(message, settings, german, restart);
    SGAIAsk *ask = askIn(message);
    if (restartAsked(ask)) return restarted(german, restart);
    BOOL turns = ask.on || ask.off || ask.hide;
    if (!ask.settings && !ask.strong && !ask.sets && !ask.changes && !turns && !ask.opens && !open) return nil;
    if (!ask.settings && [musicStarts() containsObject:ask.words.firstObject]) return nil;

    if (!ask.about.count) {
        // "Wieder aus", said of the last one.
        SGAISetting *last = open ? settingAt(settings, before) : nil;
        if (last && turns && last.kind == SGAISettingSwitch && !ask.settings) return turned(last, ask.on && !ask.off && !ask.hide, NO, settings, german);
        if (last && ask.opens && !ask.settings) return opened(last, german);
        if (!ask.settings) return nil;
        return talk(german ? @"Ja, das kann ich! Welche Einstellung soll ich ändern? Sag zum Beispiel „Werbung aus“, „AutoMix einschalten“ oder „öffne Lyrics“."
                           : @"Yes, I can! Which setting shall I change? Say “ads off”, “turn on AutoMix” or “open Lyrics”, for example.", pageChips(settings), nil);
    }
    // "Mach Techno an" is music, whatever a page is called; "schalte Karaoke aus" is not.
    NSString *plain = [[ask.about allObjects] componentsJoinedByString:@" "];
    BOOL isTheme = ask.about.count == 1 ? SGAIThemeIn(plain) != nil : NO;
    if (isTheme && !ask.settings && !ask.strong && !ask.off && !ask.hide && !ask.opens) return nil;

    BOOL sure = ask.settings || ask.strong;
    NSMutableArray<SGAIMatch *> *found = [NSMutableArray array];
    for (SGAISetting *setting in settings) {
        SGAIMatch *one = match(ask, setting);
        if (!one || one.covers < (sure ? 0.5 : 0.8)) continue;
        // "Shuffle off" is no wish to hide the shuffle button.
        if (setting.hides && !saysHide(setting) && !ask.hide && !ask.settings) continue;
        if (setting.kind == SGAISettingPage) one.score += ask.opens ? 0.15 : turns || one.setting.page.length == 0 ? -0.12 : 0;
        else if (ask.opens) one.score -= 0.05;
        if (setting.kind == SGAISettingNumber && turns) one.score -= 0.15;
        if (one.score >= 0.55) [found addObject:one];
    }
    [found sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(SGAIMatch *a, SGAIMatch *b) { return [@(b.score) compare:@(a.score)]; }];
    SGAIMatch *best = found.firstObject;
    if (!best) {
        if (!ask.settings) return nil;
        return talk(german ? @"Diese Einstellung hab ich nicht gefunden. Schau mal, ob sie auf einer von diesen Seiten ist:" : @"I did not find that setting. See whether it is on one of these pages:", pageChips(settings), nil);
    }
    if (!sure && !turns && !ask.opens && !ask.changes && !open && best.choice < 0) return nil;
    // Only a page by that name, with nobody having said "settings": likelier it is about music.
    if (best.setting.kind == SGAISettingPage && !sure && !ask.opens && !ask.changes && !open) return nil;

    NSMutableArray<SGAIMatch *> *close = [NSMutableArray array];
    for (SGAIMatch *one in found) {
        if (one.score >= best.score - 0.06) [close addObject:one];
    }
    if (ask.opens && !turns) return opened(best.setting, german);
    // The page beside its own switch says nothing new.
    if (best.setting.kind == SGAISettingPage) return told(best.setting, settings, german);
    for (SGAIMatch *one in close.copy) {
        if (one.setting.kind == SGAISettingPage) [close removeObject:one];
    }
    if (close.count > 1) {
        NSMutableArray<SGAIChip *> *chips = [NSMutableArray array];
        for (SGAIMatch *one in close) {
            if (chips.count < 8) [chips addObject:askChip(one.setting, isTwice(one.setting, settings))];
        }
        return talk(german ? @"Welche davon meinst du?" : @"Which of these do you mean?", chips, nil);
    }
    SGAISetting *setting = best.setting;
    if (setting.kind == SGAISettingSwitch) {
        NSInteger want = ask.asks ? -1 : wanted(ask, setting);
        if (want >= 0) return turned(setting, want == 1, NO, settings, german);
    }
    if (setting.kind == SGAISettingChoice && !ask.asks) {
        if (best.choice >= 0) return chosen(setting, best.choice, german);
        if (ask.off || ask.hide) {
            NSUInteger index = [setting.choices indexOfObject:@"Off"];
            if (index != NSNotFound) return chosen(setting, (NSInteger)index, german);
        }
    }
    return told(setting, settings, german);
}
