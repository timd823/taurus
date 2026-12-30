#import "SGAIWish.h"

#pragma mark - the wish

@implementation SGAIWish

- (id)copyWithZone:(NSZone *)zone {
    SGAIWish *copy = [SGAIWish new];
    copy.intent = self.intent;
    copy.text = self.text;
    copy.core = self.core;
    copy.name = self.name;
    copy.themes = self.themes;
    copy.searches = self.searches;
    copy.picks = self.picks;
    copy.say = self.say;
    copy.like = self.like;
    copy.seeds = self.seeds;
    copy.likePlaying = self.likePlaying;
    copy.without = self.without;
    copy.language = self.language;
    copy.languageWord = self.languageWord;
    copy.withoutLanguage = self.withoutLanguage;
    copy.fromYear = self.fromYear;
    copy.toYear = self.toYear;
    copy.push = self.push;
    copy.known = self.known;
    copy.clean = self.clean;
    copy.instrumental = self.instrumental;
    copy.count = self.count;
    copy.place = self.place;
    copy.days = self.days;
    copy.playNow = self.playNow;
    copy.german = self.german;
    copy.refines = self.refines;
    return copy;
}

static NSString *capitalised(NSString *text) {
    return text.length ? [[text substringToIndex:1].uppercaseString stringByAppendingString:[text substringFromIndex:1]] : text;
}

- (NSString *)title {
    if (self.name.length) return self.name;
    if (self.intent == SGAIIntentLike || self.intent == SGAIIntentBy) return capitalised(self.like);
    return self.themes.firstObject.name ?: capitalised(self.text.length ? self.text : self.like);
}

- (BOOL)isTheme {
    for (SGAITheme *theme in self.themes) {
        if ([theme.aliases containsObject:self.core ?: @""] || [theme.aliases containsObject:SGAIFold(self.text)]) return YES;
    }
    return NO;
}

- (NSDictionary *)dictionary {
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    out[@"intent"] = @(self.intent);
    out[@"text"] = self.text;
    out[@"core"] = self.core;
    out[@"name"] = self.name;
    out[@"themes"] = [self.themes valueForKey:@"name"];
    out[@"searches"] = self.searches;
    out[@"like"] = self.like;
    out[@"seeds"] = self.seeds;
    out[@"without"] = self.without;
    out[@"language"] = self.language;
    out[@"languageWord"] = self.languageWord;
    out[@"withoutLanguage"] = self.withoutLanguage;
    NSDictionary<NSString *, NSNumber *> *numbers = @{
        @"likePlaying": @(self.likePlaying), @"from": @(self.fromYear), @"to": @(self.toYear), @"push": @(self.push), @"known": @(self.known),
        @"clean": @(self.clean), @"instrumental": @(self.instrumental), @"count": @(self.count), @"days": @(self.days), @"german": @(self.german),
    };
    [numbers enumerateKeysAndObjectsUsingBlock:^(NSString *key, NSNumber *value, BOOL *stop) {
        if (value.integerValue) out[key] = value;
    }];
    return out;
}

static NSString *stringAt(NSDictionary *from, NSString *key) {
    id value = from[key];
    return [value isKindOfClass:NSString.class] && [value length] ? value : nil;
}

static NSInteger numberAt(NSDictionary *from, NSString *key) {
    id value = from[key];
    return [value isKindOfClass:NSNumber.class] || [value isKindOfClass:NSString.class] ? [value integerValue] : 0;
}

static NSArray<NSString *> *stringsAt(NSDictionary *from, NSString *key) {
    id value = from[key];
    if (![value isKindOfClass:NSArray.class]) return nil;
    NSMutableArray<NSString *> *strings = [NSMutableArray array];
    for (id item in value) {
        if ([item isKindOfClass:NSString.class] && [item length]) [strings addObject:item];
    }
    return strings;
}

+ (instancetype)wishWithDictionary:(NSDictionary *)dictionary {
    if (![dictionary isKindOfClass:NSDictionary.class]) return nil;
    SGAIWish *wish = [self new];
    wish.intent = numberAt(dictionary, @"intent");
    wish.text = stringAt(dictionary, @"text");
    wish.core = stringAt(dictionary, @"core");
    wish.name = stringAt(dictionary, @"name");
    NSMutableArray<SGAITheme *> *themes = [NSMutableArray array];
    for (NSString *name in stringsAt(dictionary, @"themes")) {
        SGAITheme *theme = SGAIThemeNamed(name);
        if (theme) [themes addObject:theme];
    }
    wish.themes = themes;
    wish.searches = stringsAt(dictionary, @"searches");
    wish.like = stringAt(dictionary, @"like");
    wish.seeds = stringsAt(dictionary, @"seeds");
    wish.likePlaying = numberAt(dictionary, @"likePlaying") != 0;
    wish.without = stringsAt(dictionary, @"without");
    wish.language = stringAt(dictionary, @"language");
    wish.languageWord = stringAt(dictionary, @"languageWord");
    wish.withoutLanguage = stringAt(dictionary, @"withoutLanguage");
    wish.fromYear = numberAt(dictionary, @"from");
    wish.toYear = numberAt(dictionary, @"to");
    wish.push = numberAt(dictionary, @"push");
    wish.known = numberAt(dictionary, @"known");
    wish.clean = numberAt(dictionary, @"clean") != 0;
    wish.instrumental = numberAt(dictionary, @"instrumental") != 0;
    wish.count = numberAt(dictionary, @"count");
    wish.days = numberAt(dictionary, @"days");
    wish.german = numberAt(dictionary, @"german") != 0;
    return wish;
}

@end

SGAIWish *SGAIWishForTheme(SGAITheme *theme, BOOL german) {
    SGAIWish *wish = [SGAIWish new];
    wish.text = wish.name = theme.name;
    wish.core = SGAIFold(theme.name);
    wish.themes = theme ? @[theme] : @[];
    wish.german = german;
    return wish;
}

#pragma mark - the words it knows

static NSArray<NSString *> *split(NSString *text) {
    return [text componentsSeparatedByString:@","];
}

static NSSet<NSString *> *setOf(NSString *text) {
    return [NSSet setWithArray:split(text)];
}

#define WORDS(name, text) \
    static NSSet<NSString *> *name(void) { \
        static NSSet<NSString *> *set; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ set = setOf(text); }); \
        return set; \
    }

// Said around a message without being part of it.
WORDS(polite, @"bitte,mal,doch,jetzt,please,pls,now,just,einfach,halt,ok,okay,oki,ja,jo,jap,yes,yeah,yep,dann,then,hey,bro,bruder,"
               "digga,diggah,diggi,alter,mann,dude,taurus,ki,ai,eben,kurz,gerne,gern,also,ach,hmm,hm,ahm,ehm,uhm,lol,haha,xd,wohl,denn,eigentlich")

// The things asked for, which say nothing about them.
WORDS(newWords, @"neu,neue,neuen,neuer,neues,neuere,neueren,neueste,neuesten,neuster,neuste,new,newer,newest,latest,recent,aktuell,aktuelle,aktuellen,aktuellere")
WORDS(oldWords, @"alt,alte,alten,altes,alter,altere,alteren,old,older,oldest")
WORDS(nouns, @"song,songs,ones,lied,lieder,liedern,musik,music,track,tracks,titel,stuck,stucke,sachen,sound,sounds,playlist,playlists,liste,list,mix,mucke,mukke,"
              "banger,bangers,tune,tunes,stuff,nummer,nummern")

// With the nouns, every word that says nothing about the music itself.
WORDS(fillers, @"kennst,ich,wir,du,mir,uns,mich,dir,will,wollen,willst,mochte,mochten,hatte,hatten,wurde,wurden,gern,gerne,lieber,kannst,konntest,kann,konnen,"
                "gib,gibs,gebe,geben,zeig,zeige,zeigen,such,suche,suchen,find,finde,finden,spiel,spiele,spielen,spielst,spiels,mach,mache,machst,machen,leg,lege,starte,"
                "start,hor,hore,horen,hort,anhoren,brauch,brauche,brauchen,hab,habe,haben,hast,bock,lust,empfiehl,empfehle,empfehlen,schlag,schlage,vorschlagen,"
                "vorschlag,vorschlage,nenn,nenne,sag,wunsch,wunsche,stell,stelle,zusammen,erstell,erstelle,erstellen,bau,baue,generier,generiere,generieren,lass,"
                "laufen,lauft,bitte,mal,doch,einfach,halt,jetzt,grade,gerade,heute,dann,hey,hallo,hi,ok,okay,ja,und,aber,auch,noch,nur,oder,etwas,was,irgendwas,"
                "irgendetwas,irgendwelche,irgendein,irgendeine,ein,eine,einen,einem,einer,eines,paar,bisschen,bissl,so,sowas,solche,auf,an,ab,vor,nach,zu,es,das,"
                "die,der,den,dem,des,gibt,gibts,geht,gehts,fur,von,mit,aus,im,in,am,beim,zum,zur,bei,um,vom,als,ist,sind,sein,bin,wo,wenn,man,sehr,richtig,richtige,"
                "total,mega,voll,viel,viele,mehr,alle,alles,gut,gute,guter,gutes,guten,geil,geile,geiler,geiles,geilen,cool,coole,cooler,cooles,coolen,nice,"
                "beste,besten,bester,bestes,schon,schone,schoner,schones,schonen,passt,passend,passende,passender,passendes,passenden,andere,anderes,anderen,weiter,"
                "weitere,genre,richtung,style,stil,stimmung,gefuhl,vibe,vibes,feeling,feelings,mood,thema,themen,art,kategorie,mein,meine,meinen,meinem,meiner,"
                "i,im,id,ill,ive,we,you,me,us,my,your,want,wanna,would,like,need,can,could,give,gimme,show,get,play,put,make,create,build,generate,hear,listen,"
                "listening,to,feel,recommend,suggest,suggestion,suggestions,please,now,just,some,something,anything,any,a,the,of,for,with,and,but,also,on,at,by,"
                "from,is,are,be,am,that,this,these,those,it,its,which,what,whats,there,few,couple,bunch,lot,lots,more,really,very,good,great,best,awesome,fire,"
                "other,theme,kind,sort,type,hello,then,up,out,or,yo,moin,servus,jahre,jahren,years,year,jahr,when,while,wahrend,passieren,"
                "nochmal,irgendwie,vielleicht,maybe,kurz,bro,digga,taurus,only,songs,schon,gehen,going,go,uber,about,"
                "nicht,furs,ans,aufs,ins,vorm,ubers,nem,cant,dont,didnt,hat,habt,hatten,gemacht,machst,wieder,again,immer,always,today,tonight,abend,einfach,viel,wenig,bisschen,bit,little,gemischt,mixed,shuffled,his,her,he,she,er,sie,ihr")

// Whole messages, politeness aside.
WORDS(hellos, @"hallo,hi,moin,moin moin,servus,hello,yo,na,na du,guten tag,guten morgen,guten abend,gute nacht,was geht,was geht ab,whats up,sup,wassup,hallochen,"
               "gruss gott,hi there,hello there,good morning,good evening,wie gehts,wie geht es dir,wie gehts dir,how are you,how are you doing,test")
WORDS(thanks, @"danke,danke dir,danke schon,dankeschon,vielen dank,besten dank,danke danke,thanks,thank you,thank you so much,thanks a lot,thx,ty,merci,nice,cool,"
               "geil,super,perfekt,perfect,mega,top,sehr gut,gut,gefallt mir,gefallen mir,das gefallt mir,passt,love it,i love it,i like it,great,awesome,amazing,"
               "stark,krass,richtig gut,gut gemacht,good job,well done,danke passt,danke perfekt,wow,cool danke,cool danke dir,super danke,danke super,perfekt danke,geil danke,danke cool,nice danke,ok danke,danke reicht,"
               "gute auswahl,gute songs,geile songs,gute arbeit,das ist gut,das ist super,das ist perfekt,das ist geil,richtig geil,mega gut,sehr geil,feier ich,feier ich voll,genau das,genau so,genau richtig,"
               "exactly,exactly that,nice one,cool thanks,great thanks,perfect thanks,good songs,good choice,nice songs,these are great,these are good")
WORDS(helps, @"hilfe,help,was kannst du,was kannst du alles,was kannst du machen,was kannst du so,what can you do,wie funktioniert das,wie funktionierst du,how does this work,"
              "how do you work,was kann ich fragen,was kann ich schreiben,was soll ich schreiben,what can i ask,what can i type,was machst du,what do you do,wie geht das")
WORDS(whos, @"wer bist du,who are you,was bist du,what are you,bist du eine ki,bist du ne ki,bist du ein bot,bist du chatgpt,are you an ai,are you chatgpt,are you a bot,"
             "wie heisst du,whats your name,what is your name,wer hat dich gemacht,wer hat dich gebaut,who made you,who built you")
WORDS(mores, @"mehr,noch mehr,noch mehr davon,mehr davon,mehr von denen,mehr von diesen,mehr solche,mehr solche songs,weiter,weitere,weitere songs,andere,andere songs,andere lieder,"
              "gib mir andere,noch welche,noch ein paar,noch paar,noch mal,nochmal,nochmals,noch einmal,neue,neue songs,neue lieder,mehr songs,mehr lieder,mehr musik,gib mir mehr,zeig mir mehr,zeig mehr,"
              "more,more songs,more of this,more of these,more of that,more of those,more like these,more like those,more like that,give me more,show me more,show more,another,another one,"
              "other songs,different songs,others,other ones,keep going,next,again,try again,once more,gefallt mir nicht,gefallen mir nicht,die gefallen mir nicht,das gefallt mir nicht,"
              "nicht gut,schlecht,nein,ne,nee,no,nope,nah,dont like it,i dont like it,i dont like these,i dont like them,not good,bad,ersetze sie,tausch sie aus,"
              "keine davon,none of these,noch was,und noch mehr,mehr bitte,noch andere,hast du noch mehr,hast du noch andere,hast du noch welche,gibt es noch mehr,gibts noch mehr,das ist schlecht,die sind schlecht,"
              "das passt nicht,die passen nicht,passt nicht,mag ich nicht,die mag ich nicht,die kenne ich schon,kenne ich schon,kenn ich schon,kenn ich alle,schon gehort,i know these,i know them already,do you have more,any more,"
              "zeig mir andere,zeig andere,noch zehn,noch 10,neue vorschlage,andere vorschlage,mehr vorschlage,more suggestions,other suggestions,versuch es nochmal,versuchs nochmal,probier nochmal,falsch,wrong,not what i meant,"
              "das meine ich nicht,das meinte ich nicht,so nicht")
WORDS(plays, @"spiel,spiele,spiel ab,spiels,spiels ab,spiel das,spiel das ab,spiel es,spiel es ab,spiel sie,spiel sie ab,spiel die,spiel die ab,spiel alle,spiel alle ab,spiel alles,spiel alles ab,"
              "spiel die songs,spiel die songs ab,spiel die lieder,spiel diese,spiel diese songs,abspielen,alle abspielen,play,play it,play that,play this,play them,play these,play those,play all,play all of them,"
              "play the songs,play these songs,start,starte,los,mach an,mach das an,mach es an,mach sie an,machs an,mach die an,lass laufen,lass horen,go,lets go,hau rein,an")
WORDS(shuffles, @"shuffle,shuffle it,shuffle them,shuffle these,shuffle all,shuffle play,play shuffled,play them shuffled,spiel gemischt,spiel sie gemischt,gemischt,gemischt abspielen,zufallig,"
                 "spiel zufallig,zufallig abspielen,zufallswiedergabe,mische,misch,mischen,misch sie,misch die,misch durch,misch sie durch,shuffeln,shuffel")
WORDS(saves, @"speichern,speicher,speichere,speicher das,speicher es,speicher sie,speicher die,speichere das,speichere sie,speicher alle,speicher die songs,speicher diese songs,speicher die playlist,"
              "merken,merk dir das,merk sie dir,save,save it,save this,save that,save them,save these,save all,save as queue,save as a queue,save the queue,save the songs,save these songs,als queue speichern,"
              "als playlist speichern,mach eine playlist daraus,mach daraus eine playlist,mach ne playlist draus,mach eine playlist draus,make it a playlist,make a playlist,make this a playlist,"
              "pack das in eine playlist,pack die in eine playlist,pack sie in eine playlist,tu das in eine playlist,tu die in eine playlist,mach eine playlist aus den songs,erstelle daraus eine playlist,erstell daraus eine playlist,"
              "add to playlist,add them to a playlist,put them in a playlist,put these in a playlist,zur playlist hinzufugen,in playlist speichern,in eine playlist,"
              "make a playlist out of it,make a playlist from this,save as playlist,save as a playlist,save playlist,playlist speichern,playlist erstellen,behalten,keep it,keep them")
WORDS(queues, @"warteschlange,in die warteschlange,zur warteschlange,zur warteschlange hinzufugen,in die warteschlange damit,in die queue,zur queue,ab in die queue,queue,queue it,queue them,queue these,queue all,"
               "queue them up,add to queue,add them to queue,add it to the queue,add them to the queue,add to the queue,add these to the queue,add all to queue,als nachstes,als nachstes spielen,spiel als nachstes,"
               "spiel sie als nachstes,danach spielen,play next,play them next,play these next,hinzufugen,alle in die warteschlange,alle zur warteschlange,warteschlange hinzufugen")
WORDS(surprises, @"uberrasch mich,uberrasche mich,uberraschung,uberrasch mich was,surprise me,surprise,irgendwas,irgendetwas,irgendwelche,egal,egal was,ganz egal,mir egal,ist mir egal,mir ist egal,"
                  "was du willst,du entscheidest,entscheide du,you decide,you choose,you pick,anything,whatever,random,zufall,zufallig irgendwas,something random,something,play something,play something random,"
                  "spiel was,spiel etwas,spiel irgendwas,spiel mir was,spiel musik,play music,play songs,mach musik an,mach musik,musik,music,songs,lieder,keine ahnung,kein plan,weiss nicht,weiss ich nicht,"
                  "ich weiss nicht,ich weiss es nicht,idk,i dont know,dunno,no idea,langweilig,mir ist langweilig,ich hab langeweile,langeweile,im bored,bored,i am bored,give me something,gib mir was,gib mir irgendwas,"
                  "etwas,was")
WORDS(forMes, @"fur mich,etwas fur mich,was fur mich,songs fur mich,musik fur mich,lieder fur mich,playlist fur mich,neue musik fur mich,neue songs fur mich,was neues fur mich,for me,something for me,songs for me,"
               "music for me,new music for me,new songs for me,my taste,my music taste,mein geschmack,mein musikgeschmack,nach meinem geschmack,songs nach meinem geschmack,passend zu meinem geschmack,"
               "was mir gefallt,was mir gefallen konnte,was konnte mir gefallen,songs die mir gefallen,songs die mir gefallen konnten,something i like,songs i like,songs i might like,something i might like,"
               "empfiehl mir was,empfiehl mir etwas,empfiehl mir songs,empfiehl mir musik,empfiehl mir ein paar songs,empfehlungen,empfehlung,recommend something,recommend me something,recommend songs,"
               "recommend me songs,recommend music,recommendations,schlag mir was vor,schlag was vor,schlag mir songs vor,schlag mir musik vor,schlag mir ein paar songs vor,schlag songs vor,suggest songs,"
               "suggest me songs,suggest something,suggest music,was soll ich horen,was konnte ich horen,was kann ich horen,what should i listen to,what should i hear,what to listen to,based on my taste,"
               "kannst du mir was empfehlen,kannst du was empfehlen,kannst du mir etwas empfehlen,kannst du mir songs empfehlen,kannst du mir musik empfehlen,was empfiehlst du,was empfiehlst du mir,was wurdest du empfehlen,"
               "was schlagst du vor,hast du vorschlage,hast du einen vorschlag,hast du ne idee,hast du eine idee,hast du tipps,tipps,can you recommend something,can you recommend me something,what do you recommend,what would you recommend,"
               "any recommendations,any suggestions,any ideas,ich will was neues horen,ich will musik horen,ich mochte musik horen,ich will musik,i want music,i want to listen to music,i want to hear something,ich brauche musik,ich brauch musik,i need music,"
               "was passt zu mir,was wurde mir gefallen,make me a playlist,mach mir eine playlist,erstelle mir eine playlist,"
               "based on what i listen to,entdecken,neues entdecken,discover,discover new music,neue musik entdecken,was neues,something new,neue musik")
WORDS(playings, @"was ist das fur ein song,was ist das fur ein lied,was ist das fur musik,welcher song ist das,welches lied ist das,was lauft,was lauft gerade,was lauft da,was lauft grade,was lauft da gerade,was hore ich,"
                 "was hore ich gerade,was spielt,was spielt gerade,what song is this,what is this song,whats this song,whats playing,what is playing,whats this,what is this,what genre is this,what genre is this song,"
                 "whats the genre,welches genre ist das,was fur ein genre ist das,was ist das fur ein genre,welches genre ist der song,wie heisst der song,wie heisst das lied,wie heisst dieser song,wie heisst dieses lied,"
                 "who sings this,who is this,wer singt das,wer singt da,wer singt den song,von wem ist der song,von wem ist das,erzahl mir was uber den song,erzahl was uber den song,erzahl mir was uber das lied,"
                 "uber den song,uber diesen song,about this song,tell me about this song,infos zum song,info zum song,song info,wie schnell ist der song,wie viel bpm hat der song,wie viel bpm hat das,how fast is this,"
                 "what bpm is this,bpm,von wem ist das lied,von wem ist dieser song,von wem ist dieses lied,wer hat das gesungen,wer singt dieses lied,wer singt diesen song,wer singt das lied,wer ist der sanger,wer ist das,welcher kunstler ist das,who made this,"
                 "who sings this song,who is the artist,who is singing,what artist is this,aus welchem album ist das,aus welchem album ist der song,aus welchem album ist das lied,welches album ist das,auf welchem album ist das,what album is this,what album is this from,"
                 "which album is this,wie lang ist der song,wie lang ist das lied,wie lange geht der song,wie lange geht das lied,how long is this song,how long is this,wann kam der song raus,wann kam das raus,von wann ist der song,von wann ist das lied,"
                 "aus welchem jahr ist der song,aus welchem jahr ist das,when did this come out,what year is this,what year is this song from,wie alt ist der song,wie alt ist das lied,wie heisst der kunstler,name des songs,songname,what is playing right now,"
                 "was lauft jetzt,was lauft hier,was ist das,was ist das gerade,was hore ich da")
// Any message with one of these in it and nothing said besides.
WORDS(themeWords, @"themen,thema,themes,theme,genres,genre,ideen,idee,ideas,idea,vorschlage,vorschlag,kategorien,kategorie,categories,moods,stimmungen,inspiration,inspirier,inspiriere,auswahl")
WORDS(themesAsked, @"was gibt es,was gibts,was hast du,was hast du so,what do you have,what is there,was anderes,etwas anderes,was ganz anderes,something else,something different,anderes thema,neues thema,"
                    "another theme,new theme,different theme,welche themen gibt es,welche genres gibt es")

// This song, the one playing.
WORDS(playingSong, @"das,dies,dieser,diesem,dieses,diesen,dieser song,diesem song,diesen song,dem song,den song,der song,das lied,dem lied,dieses lied,diesem lied,das hier,den hier,der hier,dem hier,gerade,grade,"
                    "jetzt,this,this one,this song,that,that one,that song,it,the song,the current song,current song,aktueller song,aktuellen song,dem aktuellen song,der aktuelle song,der aktuelle,"
                    "whats playing,what is playing,whats on,the one playing,diesem track,dieser track,this track")

static NSDictionary<NSString *, NSString *> *languages(void) {
    static NSDictionary<NSString *, NSString *> *codes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSDictionary<NSString *, NSString *> *stems = @{
            @"de": @"deutsch,german,deutschsprachig", @"en": @"englisch,english,englischsprachig", @"fr": @"franzosisch,french", @"es": @"spanisch,spanish",
            @"it": @"italienisch,italian", @"tr": @"turkisch,turkish", @"ru": @"russisch,russian", @"pl": @"polnisch,polish", @"ar": @"arabisch,arabic",
            @"ko": @"koreanisch,korean", @"ja": @"japanisch,japanese", @"pt": @"portugiesisch,portuguese,brasilianisch,brazilian", @"nl": @"niederlandisch,hollandisch,dutch",
            @"sv": @"schwedisch,swedish", @"el": @"griechisch,greek", @"ku": @"kurdisch,kurdish", @"sq": @"albanisch,albanian", @"sr": @"serbisch,serbian",
            @"hr": @"kroatisch,croatian", @"fa": @"persisch,persian,farsi,iranisch,iranian", @"he": @"hebraisch,hebrew", @"hi": @"hindi,indisch,indian", @"zh": @"chinesisch,chinese,mandarin",
            @"uk": @"ukrainisch,ukrainian", @"ro": @"rumanisch,romanian", @"da": @"danisch,danish", @"no": @"norwegisch,norwegian", @"fi": @"finnisch,finnish", @"cs": @"tschechisch,czech",
            @"hu": @"ungarisch,hungarian",
        };
        NSMutableDictionary<NSString *, NSString *> *all = [NSMutableDictionary dictionary];
        [stems enumerateKeysAndObjectsUsingBlock:^(NSString *code, NSString *words, BOOL *stop) {
            for (NSString *word in split(words)) {
                all[word] = code;
                if (![word hasSuffix:@"sch"] && ![word hasSuffix:@"ig"]) continue;
                for (NSString *ending in @[@"e", @"er", @"es", @"en", @"em"]) all[[word stringByAppendingString:ending]] = code;
            }
        }];
        codes = all;
    });
    return codes;
}

NSString *SGAILanguageNamed(NSString *word) {
    return languages()[SGAIFold(word)];
}

NSString *SGAILanguageKeyword(NSString *code) {
    static NSDictionary<NSString *, NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @{@"de": @"german", @"en": @"english", @"fr": @"french", @"es": @"spanish", @"it": @"italian", @"tr": @"turkish", @"ru": @"russian", @"pl": @"polish",
                  @"ar": @"arabic", @"ko": @"korean", @"ja": @"japanese", @"pt": @"portuguese", @"nl": @"dutch", @"sv": @"swedish", @"el": @"greek", @"ku": @"kurdish",
                  @"sq": @"albanian", @"sr": @"serbian", @"hr": @"croatian", @"fa": @"persian", @"he": @"hebrew", @"hi": @"hindi", @"zh": @"chinese", @"uk": @"ukrainian",
                  @"ro": @"romanian", @"da": @"danish", @"no": @"norwegian", @"fi": @"finnish", @"cs": @"czech", @"hu": @"hungarian"};
    });
    return code ? words[code] : nil;
}

static NSDictionary<NSString *, NSNumber *> *numberWords(void) {
    static NSDictionary<NSString *, NSNumber *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @{@"zwei": @2, @"drei": @3, @"vier": @4, @"funf": @5, @"sechs": @6, @"sieben": @7, @"acht": @8, @"neun": @9, @"zehn": @10, @"zwolf": @12, @"funfzehn": @15,
                  @"zwanzig": @20, @"dreissig": @30, @"vierzig": @40, @"funfzig": @50, @"hundert": @100, @"two": @2, @"three": @3, @"four": @4, @"five": @5, @"six": @6,
                  @"seven": @7, @"eight": @8, @"nine": @9, @"ten": @10, @"twelve": @12, @"fifteen": @15, @"twenty": @20, @"thirty": @30, @"forty": @40, @"fifty": @50, @"hundred": @100};
    });
    return words;
}

#pragma mark - the message, word by word

@interface SGAIToken : NSObject
@property (nonatomic, copy) NSString *fold, *raw;   // raw is lower case with its accents on, for "härter" beside "harter"
@property (nonatomic) NSRange range;
@property (nonatomic) BOOL comma;                   // a comma or the like stands before it
@property (nonatomic) BOOL used;                    // read already, and no part of what is looked for
@end

@implementation SGAIToken
@end

// Umlauts typed out on a keyboard without them, for the words this file looks for.
static NSString *respelled(NSString *word) {
    static NSDictionary<NSString *, NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = @{@"fuer": @"fur", @"hoeren": @"horen", @"hoere": @"hore", @"moechte": @"mochte", @"haette": @"hatte", @"koenntest": @"konntest", @"aehnlich": @"ahnlich", @"aehnliche": @"ahnliche",
                  @"aehnliches": @"ahnliches", @"laeuft": @"lauft", @"ueber": @"uber", @"ueberrasch": @"uberrasch", @"ueberrasche": @"uberrasche", @"haerter": @"harter", @"schoen": @"schon",
                  @"schoene": @"schone", @"naechstes": @"nachstes", @"zufaellig": @"zufallig", @"gefaellt": @"gefallt", @"waehrend": @"wahrend", @"franzoesisch": @"franzosisch",
                  @"franzoesische": @"franzosische", @"tuerkisch": @"turkisch", @"tuerkische": @"turkische", @"froehlich": @"frohlich", @"froehliche": @"frohliche", @"maedchen": @"madchen",
                  @"vorgluehen": @"vorgluhen", @"glueckich": @"glucklich", @"gluecklich": @"glucklich", @"muede": @"mude", @"grad": @"gerade", @"nem": @"einem", @"ner": @"einer", @"ne": @"eine", @"nen": @"einen",
                  @"n": @"ein", @"furs": @"fur", @"wat": @"was", @"nich": @"nicht", @"nix": @"nichts", @"iwas": @"irgendwas", @"iwie": @"irgendwie", @"ka": @"keine ahnung", @"u": @"you", @"smth": @"something", @"pls": @"please",
                  @"plz": @"please", @"sth": @"something"};
    });
    return words[word] ?: word;
}

static NSArray<SGAIToken *> *tokensIn(NSString *message) {
    NSMutableArray<SGAIToken *> *tokens = [NSMutableArray array];
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet;
    NSCharacterSet *joiners = [NSCharacterSet characterSetWithCharactersInString:@"'’`´"];
    NSCharacterSet *breaks = [NSCharacterSet characterSetWithCharactersInString:@",;.!?:\n()|/"];
    NSUInteger length = message.length, at = 0;
    BOOL comma = NO;
    while (at < length) {
        unichar c = [message characterAtIndex:at];
        if (![letters characterIsMember:c]) {
            if ([breaks characterIsMember:c]) comma = YES;
            at++;
            continue;
        }
        NSUInteger end = at + 1;
        while (end < length) {
            unichar next = [message characterAtIndex:end];
            if ([letters characterIsMember:next]) { end++; continue; }
            if ([joiners characterIsMember:next] && end + 1 < length && [letters characterIsMember:[message characterAtIndex:end + 1]]) { end += 2; continue; }
            break;
        }
        SGAIToken *token = [SGAIToken new];
        token.range = NSMakeRange(at, end - at);
        token.raw = [message substringWithRange:token.range].lowercaseString;
        token.fold = respelled(SGAIFold(token.raw));
        token.comma = comma;
        comma = NO;
        if (token.fold.length) [tokens addObject:token];
        at = end;
    }
    return tokens;
}

static NSArray<SGAIToken *> *unused(NSArray<SGAIToken *> *tokens) {
    NSMutableArray<SGAIToken *> *left = [NSMutableArray array];
    for (SGAIToken *token in tokens) {
        if (!token.used) [left addObject:token];
    }
    return left;
}

static NSString *joined(NSArray<SGAIToken *> *tokens) {
    return [[tokens valueForKey:@"fold"] componentsJoinedByString:@" "];
}

static NSString *foldAt(NSArray<SGAIToken *> *tokens, NSInteger index) {
    return index >= 0 && index < (NSInteger)tokens.count ? tokens[index].fold : nil;
}

// The message as typed from the first of these words to the last; where others were taken out in between, the
// pieces joined.
static NSString *typed(NSString *message, NSArray<SGAIToken *> *all, NSArray<SGAIToken *> *some) {
    NSMutableString *text = [NSMutableString string];
    NSUInteger previous = NSNotFound;
    for (SGAIToken *token in some) {
        NSUInteger index = [all indexOfObjectIdenticalTo:token];
        if (previous != NSNotFound && index == previous + 1) {
            NSUInteger from = NSMaxRange(all[previous].range);
            NSString *between = [message substringWithRange:NSMakeRange(from, token.range.location - from)];
            [text appendString:between];
        } else if (previous != NSNotFound) {
            [text appendString:@" "];
        }
        [text appendString:[message substringWithRange:token.range]];
        previous = index;
    }
    return [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
}

// Whether the words of `phrase` stand at `index`.
static BOOL standsAt(NSArray<SGAIToken *> *tokens, NSUInteger index, NSArray<NSString *> *phrase) {
    if (index + phrase.count > tokens.count) return NO;
    for (NSUInteger i = 0; i < phrase.count; i++) {
        if (![tokens[index + i].fold isEqualToString:phrase[i]]) return NO;
    }
    return YES;
}

// The first place one of these phrases stands, the longest of those that start there.
static NSRange findAny(NSArray<SGAIToken *> *tokens, NSArray<NSString *> *phrases, NSUInteger from) {
    for (NSUInteger start = from; start < tokens.count; start++) {
        NSUInteger longest = 0;
        for (NSString *phrase in phrases) {
            NSArray<NSString *> *words = [phrase componentsSeparatedByString:@" "];
            if (words.count > longest && standsAt(tokens, start, words)) longest = words.count;
        }
        if (longest) return NSMakeRange(start, longest);
    }
    return NSMakeRange(NSNotFound, 0);
}

static void use(NSArray<SGAIToken *> *tokens, NSRange range) {
    for (NSUInteger i = range.location; i < NSMaxRange(range) && i < tokens.count; i++) tokens[i].used = YES;
}

static BOOL useAny(NSArray<SGAIToken *> *tokens, NSArray<NSString *> *phrases) {
    NSRange found = findAny(tokens, phrases, 0);
    if (found.location == NSNotFound) return NO;
    use(tokens, found);
    return YES;
}

static BOOL saysNothing(NSString *word) {
    return [fillers() containsObject:word] || [nouns() containsObject:word];
}

static NSInteger digits(NSString *word) {
    if (!word.length || word.length > 4 || [word rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet].location != NSNotFound) return -1;
    return word.integerValue;
}

static NSInteger thisYear(void) {
    NSCalendar *calendar = [[NSCalendar alloc] initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
    return [calendar components:NSCalendarUnitYear fromDate:NSDate.date].year;
}

#pragma mark - what it says besides the music

static BOOL soundsGerman(NSArray<SGAIToken *> *tokens, NSString *message, BOOL otherwise) {
    NSSet<NSString *> *german = setOf(@"ich,und,mir,mich,was,wie,gib,mach,spiel,spiele,fur,bitte,lieder,lied,musik,zum,zur,ohne,mehr,nur,aber,ein,eine,einen,etwas,der,die,das,den,dem,von,mit,aus,"
                                       "nicht,kein,keine,traurige,traurig,ruhiger,harter,schneller,chilliger,neue,andere,auf,uberrasch,schlag,empfiehl,zeig,such,suche,wer,bist,kannst,hallo,danke,themen,"
                                       "thema,sowas,ahnlich,ahnliche,feiern,lernen,schlafen,deutsche,deutsch,gerade,lauft,moin,servus,madchen,uber,speicher,warteschlange,noch,ist,sind,bin,zu,beim,im,"
                                       "auch,lauter,langsamer,irgendwas,egal,hilfe,nochmal,weiter,abspielen,gemischt,laune,sommer,regen,kochen,putzen,autofahrt,nachts,morgens,liebeskummer,abriss,vorgluhen,"
                                       "mal,mein,meine,meinen,hat,hab,habe,lass,laufen,jeder,kennt,beste,besten,wenn,oder,ja,nein,doch,jetzt,heute,grade,morgen,abend,nacht,tag,woche,gut,gute,geile,neu,"
                                       "schnell,laut,leise,frohlich,glucklich,mude,wutend,weniger,bekannter,bekannte,bekanntere,freund,freundin,jahre,jahren,bis,seit,als,sie,er,es,wir,uns,"
                                       "deutscher,deutschrap,trauriges,horen,zufallig,speichern,ruhige,schone,einschlafen,entspannen,party machen,hochzeit,geburtstag,fahren,arbeiten,autofahren");
    NSSet<NSString *> *english = setOf(@"the,and,me,some,give,play,for,with,without,more,something,please,what,who,are,you,like,similar,by,from,my,want,i,to,of,music,show,find,harder,calmer,faster,"
                                        "slower,only,but,this,that,surprise,suggest,recommend,themes,ideas,hello,thanks,is,playing,sad,happy,girl,study,sleep,no,not,when,feel,feeling,how,"
                                        "can,anything,whatever,another,other,them,it,these,help,bored,latest,new,about,on,known,less,best,his,her,your,our,at,in the,should,listen,hear,yes,thank,"
                                        "someone,rainy,road,driving,working,wedding,birthday,love");
    NSInteger score = 0;
    for (SGAIToken *token in tokens) {
        if ([german containsObject:token.fold]) score++;
        if ([english containsObject:token.fold]) score--;
    }
    if ([message rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"äöüÄÖÜß"]].location != NSNotFound) score += 2;
    // Titles and themes are English in any chat, so one English word is not yet somebody speaking it.
    return otherwise ? score > -2 : score > 0;
}

static void readCount(NSArray<SGAIToken *> *tokens, SGAIWish *wish) {
    for (NSUInteger i = 0; i + 1 < tokens.count; i++) {
        NSString *word = tokens[i].fold, *next = tokens[i + 1].fold;
        NSInteger number = digits(word);
        if (number < 0) number = numberWords()[word] ? numberWords()[word].integerValue : -1;
        BOOL one = [@[@"eine", @"einer", @"one", @"an", @"a"] containsObject:word], half = [@[@"halbe", @"halben", @"half"] containsObject:word];
        BOOL hours = [@[@"stunde", @"stunden", @"hour", @"hours", @"std", @"h"] containsObject:next];
        BOOL minutes = [@[@"minuten", @"minute", @"minutes", @"min", @"mins"] containsObject:next];
        double length = 0;
        if (hours && half) length = 30;
        else if (hours && (one || number > 0)) length = 60 * (number > 0 ? number : 1);
        else if (minutes && number > 0) length = number;
        else if ([word isEqualToString:@"half"] && [next isEqualToString:@"an"] && [foldAt(tokens, i + 2) isEqualToString:@"hour"]) {
            length = 30;
            tokens[i + 2].used = YES;
        }
        if (length > 0) {
            wish.count = MAX(3, MIN(60, (NSInteger)ceil(length / 3.1)));
            tokens[i].used = tokens[i + 1].used = YES;
            return;
        }
        // "20 songs", and "20 traurige songs" with a word or two between.
        if (number < 1 || number > 100) continue;
        for (NSUInteger j = i + 1; j < MIN(i + 4, tokens.count); j++) {
            if (![nouns() containsObject:tokens[j].fold] && ![@[@"hits", @"klassiker", @"classics"] containsObject:tokens[j].fold]) continue;
            wish.count = MAX(1, MIN(60, number));
            tokens[i].used = YES;
            return;
        }
    }
}

// The decade a word names: "90er", "90s", "1990er", "2000ern", "achtziger"; 0 for none.
static NSInteger decadeNamed(NSString *word) {
    static NSDictionary<NSString *, NSNumber *> *named;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        named = @{@"sechziger": @1960, @"siebziger": @1970, @"achtziger": @1980, @"neunziger": @1990, @"nuller": @2000, @"zweitausender": @2000, @"zehner": @2010, @"sixties": @1960,
                  @"seventies": @1970, @"eighties": @1980, @"nineties": @1990, @"noughties": @2000};
    });
    NSNumber *known = named[word] ?: ([word hasSuffix:@"n"] ? named[[word substringToIndex:word.length - 1]] : nil);
    if (known) return known.integerValue;
    for (NSString *ending in @[@"igern", @"iger", @"ern", @"er", @"s"]) {
        if (![word hasSuffix:ending]) continue;
        NSString *front = [word substringToIndex:word.length - ending.length];
        NSInteger number = digits(front);
        if (number < 0 || number % 10) return 0;
        if (front.length == 2) return number >= 50 ? 1900 + number : number <= 20 ? 2000 + number : 0;
        return front.length == 4 && number >= 1950 && number <= 2020 ? number : 0;
    }
    return 0;
}

static void readYears(NSArray<SGAIToken *> *tokens, SGAIWish *wish) {
    NSInteger now = thisYear();
    for (NSUInteger i = 0; i < tokens.count; i++) {
        NSInteger decade = decadeNamed(tokens[i].fold);
        if (decade) {
            wish.fromYear = wish.fromYear && wish.fromYear < decade ? wish.fromYear : decade;
            wish.toYear = MAX(wish.toYear, decade + 9);
            continue;
        }
        NSInteger year = digits(tokens[i].fold);
        if (year < 1950 || year > now + 1) continue;
        NSString *before = foldAt(tokens, (NSInteger)i - 1);
        if ([@[@"seit", @"ab", @"since", @"after", @"nach"] containsObject:before ?: @""]) wish.fromYear = year;
        else if ([@[@"vor", @"before", @"until"] containsObject:before ?: @""]) wish.toYear = year;
        else if (wish.fromYear && [@[@"bis", @"to", @"und", @"and", @"till"] containsObject:before ?: @""]) wish.toYear = year;
        else if ([before isEqualToString:@"bis"]) wish.toYear = year;
        else wish.fromYear = wish.toYear = year;
    }
}

static NSArray<NSString *> *harderWords(void) {
    return split(@"harter,hartere,harteres,noch harter,schneller,schnellere,schnelleres,noch schneller,lauter,wilder,krasser,aggressiver,heftiger,energischer,tanzbarer,harder,faster,louder,heavier,mehr energie,"
                  "mehr power,mehr bass,mehr druck,mehr tempo,mehr gas,more energy,more power,more upbeat,more bass,more energetic,more intense,upbeat,partymassiger,mehr party,energiegeladener");
}

static NSArray<NSString *> *calmerWords(void) {
    return split(@"ruhiger,ruhigere,ruhigeres,noch ruhiger,langsamer,langsamere,langsameres,sanfter,sanftere,leiser,chilliger,chilligere,chilligeres,entspannter,entspanntere,entspannteres,gemutlicher,weicher,calmer,"
                  "slower,softer,quieter,mellower,chiller,more chill,more relaxed,more calm,mehr chill,weniger hart,weniger aggressiv,weniger schnell,weniger laut,less intense,less hard,less aggressive,"
                  "nicht so hart,nicht so schnell,nicht so laut,nicht so aggressiv,nicht so wild,not so hard,not so fast,not so loud,not so aggressive,zu hart,zu schnell,zu laut,zu aggressiv,too hard,too fast,too loud,"
                  "too aggressive,zu wild,too much");
}

static NSArray<NSString *> *fasterAskedFor(void) {
    return split(@"was hartes,etwas hartes,irgendwas hartes,was heftiges,was krasses,was wildes,was schnelles,etwas schnelles,richtig hart,something hard,something heavy,something fast,zu langsam,zu ruhig,zu langweilig,zu lahm,too slow,too calm,too boring,nicht so langsam,nicht so ruhig,not so slow");
}

static NSArray<NSString *> *famousWords(void) {
    return split(@"bekannter,bekanntere,bekanntere songs,beruhmter,mehr mainstream,mainstream,more popular,more famous,more mainstream,known ones,bekannte songs,bekannte,famous,famous ones,popular ones,mehr hits,more hits,die man kennt,"
                  "die jeder kennt,everyone knows,everybody knows");
}

static NSArray<NSString *> *hiddenWords(void) {
    return split(@"unbekannter,unbekanntere,unbekannte,unbekannte songs,weniger bekannt,weniger bekannte,nicht so bekannt,weniger mainstream,underground,geheimtipps,geheimtipp,less known,lesser known,less popular,less mainstream,"
                  "hidden gems,hidden gem,unknown,unknown songs,obscure,nischiger");
}

// "ohne X", "kein X und Y", "but no X": who and what is to stay out.
static void readWithout(NSString *message, NSArray<SGAIToken *> *tokens, SGAIWish *wish, BOOL after) {
    NSSet<NSString *> *marks = setOf(@"ohne,kein,keine,keinen,keinem,keiner,keines,without,except,ausser,nicht,not,no,minus");
    NSSet<NSString *> *stops = setOf(@"aber,nur,sondern,but,only,dafur,stattdessen,instead,fur,for,zum,zur,beim,bitte,please,mehr,dann,then,mag,will,gefallt");
    NSSet<NSString *> *instrumentals = setOf(@"text,gesang,worte,stimme,stimmen,vocals,lyrics,words,singing,rap parts");
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (NSUInteger i = 0; i < tokens.count; i++) {
        SGAIToken *mark = tokens[i];
        if (mark.used || ![marks containsObject:mark.fold]) continue;
        // "No Doubt" is a band until there is something to keep out of.
        if ([mark.fold isEqualToString:@"no"] && i == 0 && !after) continue;
        // "kann nicht schlafen" keeps nothing out, "aber nicht Drake" does.
        if ([@[@"nicht", @"not"] containsObject:mark.fold] && i > 0 && !mark.comma
            && ![@[@"aber", @"und", @"bitte", @"doch", @"nur", @"but", @"and", @"please", @"just"] containsObject:tokens[i - 1].fold]) continue;
        NSUInteger at = i + 1;
        while (at < tokens.count && (saysNothing(tokens[at].fold) || [@[@"so", @"zu", @"too", @"much"] containsObject:tokens[at].fold])
               && (![stops containsObject:tokens[at].fold] || [tokens[at].fold isEqualToString:@"mehr"])) at++;
        NSMutableArray<SGAIToken *> *name = [NSMutableArray array];
        NSUInteger last = i;
        BOOL any = NO;
        void (^finish)(void) = ^{
            while (name.count && [nouns() containsObject:name.lastObject.fold]) [name removeLastObject];
            if (!name.count) return;
            NSString *words = joined(name);
            [name removeAllObjects];
            NSString *language = SGAILanguageNamed(words);
            if ([instrumentals containsObject:words]) wish.instrumental = YES;
            else if (language) wish.withoutLanguage = language;
            else [names addObject:words];
        };
        for (; at < tokens.count; at++) {
            SGAIToken *token = tokens[at];
            if (token.used || [stops containsObject:token.fold] || name.count >= 5) break;
            BOOL joins = [@[@"und", @"and", @"oder", @"or"] containsObject:token.fold];
            if (joins || (token.comma && any)) {
                finish();
                NSString *next = foldAt(tokens, joins ? at + 1 : at);
                if (!next || (saysNothing(next) && ![next isEqualToString:@"the"]) || [stops containsObject:next]) break;
                if (joins) {
                    last = at;
                    if ([marks containsObject:next]) break;
                    continue;
                }
            }
            [name addObject:token];
            any = YES;
            last = at;
        }
        finish();
        if (!any) continue;
        use(tokens, NSMakeRange(i, last - i + 1));
        // The "aber" or "und" that led to it goes with it.
        if (i > 0 && [@[@"aber", @"und", @"but", @"and", @"nur", @"bitte"] containsObject:tokens[i - 1].fold]) tokens[i - 1].used = YES;
    }
    if (names.count) wish.without = names;
}

static void readLanguage(NSString *message, NSArray<SGAIToken *> *tokens, SGAIWish *wish) {
    for (SGAIToken *token in tokens) {
        if (token.used) continue;
        NSString *code = languages()[token.fold];
        if (!code) continue;
        wish.language = code;
        wish.languageWord = [message substringWithRange:token.range];
        return;
    }
}

#pragma mark - reading it

static NSArray<SGAITheme *> *themesIn(NSString *core, NSString *text) {
    NSMutableArray<SGAITheme *> *themes = [NSMutableArray array];
    SGAITheme *whole = SGAIThemeIn(text);
    // The words as typed may be a theme's name whole ("girls night out"); else every theme among the core's.
    if (whole && [whole.aliases containsObject:SGAIFold(text)]) [themes addObject:whole];
    for (SGAITheme *theme in SGAIThemesIn(core)) {
        if (![themes containsObject:theme]) [themes addObject:theme];
    }
    if (whole && ![themes containsObject:whole]) [themes addObject:whole];
    return themes;
}

// Whether these words are themes and nothing else: "white girl music oder hardtekk".
static BOOL onlyThemes(NSString *words) {
    NSArray<SGAITheme *> *themes = SGAIThemesIn(words);
    if (!themes.count) return NO;
    NSMutableSet<NSString *> *known = [NSMutableSet set];
    for (SGAITheme *theme in themes) {
        for (NSString *alias in theme.aliases) [known addObjectsFromArray:[alias componentsSeparatedByString:@" "]];
    }
    for (NSString *word in [words componentsSeparatedByString:@" "]) {
        if (!saysNothing(word) && ![known containsObject:word]) return NO;
    }
    return YES;
}

// The words after a mark such as "songs wie", without what is said around a name.
static NSArray<SGAIToken *> *nameAfter(NSArray<SGAIToken *> *tokens, NSUInteger from) {
    NSMutableArray<SGAIToken *> *name = [NSMutableArray array];
    for (NSUInteger i = from; i < tokens.count; i++) {
        if (!tokens[i].used) [name addObject:tokens[i]];
    }
    NSSet<NSString *> *tail = setOf(@"bitte,please,mal,doch,jetzt,now,an,ab,horen,vor,vorschlagen,spielen,abspielen,halt,einfach,oder,so,und,aber,und so");
    while (name.count > 1 && [tail containsObject:name.lastObject.fold]) [name removeLastObject];
    while (name.count > 1 && [setOf(@"bitte,mal,halt,einfach,dem kunstler,der kunstler,the artist") containsObject:name.firstObject.fold]) [name removeObjectAtIndex:0];
    return name;
}

static BOOL isPlayingSong(NSString *words) {
    if ([playingSong() containsObject:words]) return YES;
    for (NSString *piece in @[@"lauft", @"playing", @"listening to", @"gerade hore", @"grade hore", @"gerade spielt", @"spielt gerade", @"spielt grade"]) {
        if ([[NSString stringWithFormat:@" %@ ", words] containsString:[NSString stringWithFormat:@" %@ ", piece]]) return YES;
    }
    return NO;
}

// "songs wie X", "similar to X", "ich mag X"; the range of the mark, its length 0 for none.
static NSRange likeMark(NSArray<SGAIToken *> *tokens) {
    static NSArray<NSString *> *marks;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        marks = split(@"so ahnlich wie,ahnlich wie,ahnliche wie,ahnliches wie,ahnliche songs wie,ahnliche lieder wie,ahnliche musik wie,ahnlich zu,ahnliche songs zu,ahnlich,im stil von,im style von,in the style of,similar to,songs similar to,"
                       "songs wie,lieder wie,musik wie,tracks wie,song wie,playlist wie,sowas wie,so was wie,so wie,etwas wie,was wie,klingt wie,klingen wie,die klingen wie,die so klingen wie,die wie,vibes wie,vibe wie,kunstler wie,artists like,"
                       "bands wie,bands like,songs like,music like,something like,stuff like,tracks like,sounds like,sound like,that sound like,songs that sound like,more like,mehr wie,mehr so wie,mehr songs wie,more songs like,a la,"
                       "passend zu,songs passend zu,die zu,ahnliche songs,ahnliche lieder,similar songs,similar,like,wie");
    });
    NSRange found = findAny(tokens, marks, 0);
    if (found.location == NSNotFound) return NSMakeRange(NSNotFound, 0);
    NSString *mark = joined([tokens subarrayWithRange:found]);
    // "wie" and "like" on their own say so only at the start ("wie Drake"); "i would like techno" asks for techno.
    if ([@[@"wie", @"like"] containsObject:mark] && found.location > 0) return NSMakeRange(NSNotFound, 0);
    return found;
}

static NSRange fondMark(NSArray<SGAIToken *> *tokens) {
    NSRange found = findAny(tokens, split(@"ich mag,ich liebe,ich feier,ich feiere,ich hore gerne,ich hore gern,ich hore viel,ich hore oft,ich steh auf,ich stehe auf,ich bin fan von,ich bin ein fan von,i like,i love,i really like,"
                                            "i really love,im a fan of,i am a fan of,i listen to,i listen a lot to,fan von,fans von,fans of"), 0);
    return found.location <= 1 ? found : NSMakeRange(NSNotFound, 0);
}

static NSRange byMark(NSArray<SGAIToken *> *tokens) {
    NSMutableArray<NSString *> *marks = [NSMutableArray array];
    for (NSString *noun in split(@"songs,lieder,musik,music,tracks,titel,hits,sachen,klassiker,bangers,banger,song,lied,was,etwas,something,mehr,more,playlist,beste,besten,best,lieblingssongs,alben,album,albums,bekannteste,bekannteste songs,bekanntesten,grosste,grossten,greatest,alles,alle songs,top songs,stuff,diskografie,discography")) {
        for (NSString *of in @[@"von", @"by", @"from", @"of"]) [marks addObject:[NSString stringWithFormat:@"%@ %@", noun, of]];
    }
    return findAny(tokens, marks, 0);
}

// "Mix aus Drake und Travis Scott", "wer ist Drake", "kennst du Nina Chuba": artists as well, when it is a name that follows.
static NSRange nameMark(NSArray<SGAIToken *> *tokens) {
    NSRange mixed = findAny(tokens, split(@"mix aus,mischung aus,eine mischung aus,mix zwischen,mix von,mix of,mixture of,blend of,mix between,playlist aus,playlist mit songs von,playlist mit liedern von,mashup aus,kombination aus"), 0);
    if (mixed.location != NSNotFound) return mixed;
    NSRange asked = findAny(tokens, split(@"wer ist,wer war,who is,who was,kennst du,do you know,magst du,do you like,was haltst du von,was denkst du uber,what do you think of,what do you think about,erzahl mir was uber,erzahl mir von,erzahl was uber,tell me about,"
                                            "wie findest du,was gibt es von,was gibts von,hast du was von,hast du songs von,hast du musik von,hast du etwas von,do you have songs by,do you have anything by"), 0);
    if (asked.location != 0) return NSMakeRange(NSNotFound, 0);
    NSString *next = foldAt(tokens, NSMaxRange(asked));
    // "Wer ist der Kanzler", "kennst du einen Witz": somebody or something, and no artist's name.
    if ([setOf(@"der,die,das,ein,eine,einen,the,a,an,dein,deine,deinen,mein,meine,meinen,your,my,mich,dich,mir,dir,me,you,er,sie,he,she,it,es,da,dort,there,denn,noch,auch,so,gute,guten,gutes,good,heute,today,any,some,songs,musik,music,lieder,was,etwas") containsObject:next ?: @"der"]) return NSMakeRange(NSNotFound, 0);
    return asked;
}

// "von 2010", "von den 90ern", "from the 80s", "von frauen": no artist.
static BOOL namesNoArtist(NSArray<SGAIToken *> *name) {
    NSSet<NSString *> *not = setOf(@"dich,euch,you,him,her,ihn,sie,fruher,damals,heute,today,denen,diesen,davon,these,those,them,frauen,mannern,women,men,hier,here,uberall,mir,uns,me,us,my,meinen,meiner");
    for (SGAIToken *token in name) {
        if ([fillers() containsObject:token.fold] && ![not containsObject:token.fold]) continue;
        return decadeNamed(token.fold) || digits(token.fold) >= 1950 || [not containsObject:token.fold];
    }
    return YES;
}

// "Spiel den dritten", "alles in die Warteschlange", "die ersten 5 speichern": something to do with the last songs, said
// with nothing else in it. Puts the place or the count in `wish`; NO for any other message.
static BOOL deedAsked(NSArray<SGAIToken *> *tokens, SGAIWish *wish) {
    static NSDictionary<NSString *, NSNumber *> *places;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary<NSString *, NSNumber *> *all = [NSMutableDictionary dictionary];
        NSArray<NSString *> *stems = @[@"erst", @"zweit", @"dritt", @"viert", @"funft", @"sechst", @"siebt", @"acht", @"neunt", @"zehnt"];
        NSArray<NSString *> *english = @[@"first", @"second", @"third", @"fourth", @"fifth", @"sixth", @"seventh", @"eighth", @"ninth", @"tenth"];
        for (NSUInteger i = 0; i < stems.count; i++) {
            for (NSString *ending in @[@"e", @"en", @"er", @"es"]) all[[stems[i] stringByAppendingString:ending]] = @(i + 1);
            all[english[i]] = @(i + 1);
        }
        for (NSString *word in @[@"letzte", @"letzten", @"letzter", @"letztes", @"last"]) all[word] = @-1;
        places = all;
    });
    NSSet<NSString *> *around = setOf(@"den,das,die,der,the,song,songs,lied,lieder,track,tracks,titel,nummer,number,nr,no,one,ab,mal,bitte,please,stuck,davon,of,them,these,this,that,it,spiel,spiele,play,jetzt,now,"
                                      "alle,alles,all,everything,in,zur,zu,meine,meiner,my,to,add,pack,packe,tu,leg,lege,setz,setze,stell,stelle,mach,fug,fuge,hinzu,hinzufugen,ein,es,sie,diese,dieses,dieser,diesen,put,up,"
                                      "als,as,a,an,eine,einen,und,kannst,du,konntest,can,you,could,ich,will,mochte,i,want,mir,fur,for,spater,later,liste,list,playlist,noch,auch,also");
    NSSet<NSString *> *nouns = setOf(@"songs,lieder,tracks,titel,stuck");
    SGAIIntent intent = SGAIIntentUnclear;
    NSInteger place = 0, count = 0;
    BOOL named = NO;
    for (NSUInteger i = 0; i < tokens.count; i++) {
        NSString *word = tokens[i].fold;
        if ([word isEqualToString:@"warteschlange"] || [word isEqualToString:@"queue"]) intent = SGAIIntentQueue;
        else if ([word hasPrefix:@"speicher"] || [word hasPrefix:@"abspeicher"] || [@[@"save", @"merk", @"merke", @"merken", @"behalte", @"behalten"] containsObject:word]) {
            if (intent == SGAIIntentUnclear) intent = SGAIIntentSave;
        } else if (places[word]) {
            place = places[word].integerValue;
            named = YES;
        } else if (digits(word) > 0 && digits(word) <= 60) {
            // "Die ersten 5" and "5 Songs" are five of them, "Nummer 5" is one.
            if (place == 1 || (i + 1 < tokens.count && [nouns containsObject:tokens[i + 1].fold])) count = digits(word), place = 0;
            else place = digits(word);
            named = YES;
        } else if (![around containsObject:word]) return NO;
    }
    if (intent == SGAIIntentUnclear && named && !count && tokens.count > 1 && [@[@"spiel", @"spiele", @"play"] containsObject:tokens.firstObject.fold]) intent = SGAIIntentPlay;
    // "Mach den zweiten an".
    if (intent == SGAIIntentUnclear && named && !count && [tokens.firstObject.fold hasPrefix:@"mach"] && [tokens.lastObject.fold isEqualToString:@"an"]) intent = SGAIIntentPlay;
    if (intent == SGAIIntentUnclear) return NO;
    wish.intent = intent;
    wish.place = place;
    wish.count = count;
    return YES;
}

// "Kannst du …", "wie alt …" and "warum …" ask for an answer, with or without a question mark.
static BOOL startsQuestion(NSString *whole) {
    static NSArray<NSString *> *starts;
    if (!starts) starts = split(@"kannst du,konntest du,kann man,can you,could you,can i,kann ich,darf ich,bist du,are you,magst du,do you like,do you know,weisst du,liebst du,do you love,willst du,do you want,"
                                 "wie alt,how old,wie viel,wie viele,how many,how much,wie spat,what time,wie geht,how do,how can,how does,wie kann,wie mache,wie macht,wie lange,how long,wie heisst,wie wird,wie ist,"
                                 "warum,wieso,weshalb,why,wann,wo bist,wo wohnst,where are you,where do,was ist dein,was sind deine,was ist deine,what is your,whats your,what are your,was denkst,was haltst,"
                                 "was meinst,what do you think,was bedeutet,what does,erzahl mir einen,erzahl einen,erzahl mir eine,tell me a,hilf mir,kannst mir,help me,was kostet,wer ist,who is,wer war,who was");
    for (NSString *start in starts) {
        if ([[whole stringByAppendingString:@" "] hasPrefix:[start stringByAppendingString:@" "]]) return YES;
    }
    return NO;
}

static BOOL endsQuestion(NSString *message, NSString *first) {
    NSString *text = [message stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return [text hasSuffix:@"?"] && [setOf(@"wer,wie,was,wo,wann,warum,wieso,welche,welcher,welches,welchen,wem,wen,woher,wohin,who,what,where,when,why,how,which,is,are,do,does,did,can,could,will,would,should,"
                                           "kann,konnen,ist,sind,hat,hast,darf,soll,machst,gibt,gibts,findest,denkst") containsObject:first];
}

// "Kannst du nightcore suchen?" is asked politely, and is no question.
WORDS(getting, @"spielen,abspielen,spiel,play,suchen,raussuchen,heraussuchen,such,find,finden,search,empfehlen,recommend,suggest,vorschlagen,vorschlag,zeigen,show,geben,give,anmachen,auflegen,laufen,horen,put")
WORDS(doing, @"abspielen,spielen,erstellen,machen,speichern,suchen,finden,hinzufugen,mischen,play,create,make,save,find,search,add,shuffle,queue,warteschlange,do,alles,everything,helfen,help,vorschlagen,empfehlen,recommend,suggest")

static SGAIWish *wishFor(SGAIIntent intent, SGAIWish *made) {
    made.intent = intent;
    return made;
}

SGAIWish *SGAIUnderstand(NSString *message, SGAIWish *last, BOOL german) {
    SGAIWish *wish = [SGAIWish new];
    wish.german = german;
    NSArray<SGAIToken *> *tokens = tokensIn(message ?: @"");
    if (!tokens.count) return wishFor(SGAIIntentUnclear, wish);
    // "White girl music" is a name, whatever language is spoken around it.
    BOOL isName = [SGAIThemeIn(joined(tokens)).aliases containsObject:joined(tokens)];
    wish.german = soundsGerman(tokens, message, isName ? NO : german) || (isName && german);

    // The whole message as one of the things people simply say.
    NSMutableArray<SGAIToken *> *bareTokens = [NSMutableArray array];
    for (SGAIToken *token in tokens) {
        if (![polite() containsObject:token.fold]) [bareTokens addObject:token];
    }
    // "Ne, was anderes", "nein, andere": the no goes, what follows it counts.
    if (bareTokens.count > 1 && [setOf(@"nein,ne,nee,eine,no,nope,nah,nicht") containsObject:bareTokens.firstObject.fold] && bareTokens[1].comma) {
        bareTokens.firstObject.used = YES;
        [bareTokens removeObjectAtIndex:0];
    }
    NSString *bare = joined(bareTokens), *whole = joined(tokens);
    BOOL (^says)(NSSet<NSString *> *) = ^BOOL(NSSet<NSString *> *set) {
        return (bare.length && [set containsObject:bare]) || [set containsObject:whole];
    };
    if (!bare.length && ([whole isEqualToString:@"hey"] || [whole hasPrefix:@"hey "] || [whole isEqualToString:@"taurus"])) return wishFor(SGAIIntentHello, wish);
    if (says(whos())) return wishFor(SGAIIntentWho, wish);
    if (says(helps())) return wishFor(SGAIIntentHelp, wish);
    if (says(playings())) return wishFor(SGAIIntentPlaying, wish);
    if (deedAsked(bareTokens, wish) && (last || wish.intent != SGAIIntentPlay)) return wish;
    if (last && says(mores())) return wishFor(SGAIIntentMore, wish);
    if (last && (says(plays()) || (!bare.length && [@[@"ja", @"yes", @"jo", @"jap", @"yep", @"yeah", @"ok", @"okay"] containsObject:tokens.firstObject.fold]))) return wishFor(SGAIIntentPlay, wish);
    if (says(shuffles())) return wishFor(last ? SGAIIntentShuffle : SGAIIntentSurprise, wish);
    if (says(saves())) return wishFor(SGAIIntentSave, wish);
    if (says(queues())) return wishFor(SGAIIntentQueue, wish);
    if (says(hellos())) return wishFor(SGAIIntentHello, wish);
    if (says(thanks())) return wishFor(SGAIIntentThanks, wish);
    if (says(themesAsked())) return wishFor(SGAIIntentThemes, wish);
    if (says(forMes())) return wishFor(SGAIIntentForMe, wish);
    if (says(surprises()) || says(mores()) || says(plays())) {
        wish.playNow = [@[@"spiel", @"spiele", @"play", @"mach"] containsObject:bareTokens.firstObject.fold ?: @""];
        return wishFor(SGAIIntentSurprise, wish);
    }

    // "Meine Top Songs diese Woche".
    NSString *padded = [NSString stringWithFormat:@" %@ ", whole];
    for (NSString *phrase in split(@"am meisten gehort,am meisten hore,meist gehort,meistgehort,meistgehorte,meistgehorten,meine top songs,meine top lieder,meine top,my top songs,my top tracks,my top,most played,most listened,listened to most,"
                                    "listen to most,meine lieblingssongs,meine lieblingslieder,my favorite songs,my favourite songs,my favorites,oft gehort,am haufigsten gehort")) {
        if (![padded containsString:[NSString stringWithFormat:@" %@ ", phrase]]) continue;
        if ([padded containsString:@" heute "] || [padded containsString:@" today "]) wish.days = 1;
        else if ([padded containsString:@" woche "] || [padded containsString:@" week "]) wish.days = 7;
        else if ([padded containsString:@" monat "] || [padded containsString:@" month "]) wish.days = 30;
        else if ([padded containsString:@" jahr "] || [padded containsString:@" year "]) wish.days = 365;
        readCount(tokens, wish);
        return wishFor(SGAIIntentTop, wish);
    }

    NSString *first = bareTokens.firstObject.fold ?: @"", *end = tokens.lastObject.fold;
    wish.playNow = [@[@"spiel", @"spiele", @"play", @"starte", @"start"] containsObject:first]
        || ([@[@"mach", @"mache", @"schalt", @"leg", @"lege"] containsObject:first] && [@[@"an", @"auf", @"ein"] containsObject:bareTokens.lastObject.fold ?: @""])
        || ([first isEqualToString:@"put"] && [foldAt(bareTokens, 1) isEqualToString:@"on"])
        || ([first isEqualToString:@"lass"] && [@[@"laufen", @"horen"] containsObject:end]);

    // What it says besides the music, taken off the words one after the other.
    readCount(tokens, wish);
    if (useAny(tokens, split(@"ohne schimpfworter,keine schimpfworter,ohne explicit,nicht explicit,no explicit,non explicit,not explicit,without explicit,kein explicit,jugendfrei,kinderfreundlich,familienfreundlich,family friendly,"
                              "kid friendly,no swearing,without swearing,no swear words,clean version,clean versions,clean songs,clean only,only clean,nur clean"))) wish.clean = YES;
    if (useAny(tokens, split(@"ohne gesang,ohne text,ohne worte,ohne stimme,ohne vocals,without vocals,without lyrics,without words,no vocals,no lyrics,nur instrumental,only instrumental,instrumentals only"))) wish.instrumental = YES;
    // "Nur 5", "lieber 50": how many of the same.
    if (last && !wish.count && bareTokens.count <= 3 && digits(bareTokens.lastObject.fold) > 0 && digits(bareTokens.lastObject.fold) <= 100) {
        BOOL only = YES;
        for (NSUInteger i = 0; i + 1 < bareTokens.count; i++) only &= [setOf(@"nur,lieber,mach,noch,just,only,rather,make,give,gib,mir,me,it,them,es,sie") containsObject:bareTokens[i].fold];
        if (only) {
            wish.count = digits(bareTokens.lastObject.fold);
            for (SGAIToken *token in bareTokens) token.used = YES;
        }
    }
    NSUInteger pushes = 0;
    if (useAny(unused(tokens), fasterAskedFor())) pushes++, wish.push = 1;
    else if (useAny(unused(tokens), calmerWords())) pushes++, wish.push = -1;
    else {
        NSArray<SGAIToken *> *left = unused(tokens);
        NSRange harder = findAny(left, harderWords(), 0);
        if (harder.location != NSNotFound) {
            // "harter Techno" is hard techno, "härter" and a lone "harter" ask for harder.
            BOOL adjective = [left[harder.location].raw hasPrefix:@"harter"] && NSMaxRange(harder) < left.count && !saysNothing(left[NSMaxRange(harder)].fold);
            if (!adjective) {
                use(left, harder);
                pushes++;
                wish.push = 1;
            }
        }
    }
    if (useAny(unused(tokens), hiddenWords())) wish.known = -1;
    else if (useAny(unused(tokens), famousWords())) wish.known = 1;
    readWithout(message, tokens, wish, last != nil);
    readYears(unused(tokens), wish);
    readLanguage(message, tokens, wish);

    // Songs like a song or an artist, or by one.
    NSArray<SGAIToken *> *left = unused(tokens);
    NSRange like = likeMark(left);
    // "Wie alt bist du?" is like nobody.
    if (like.location == 0 && startsQuestion(whole)) like = NSMakeRange(NSNotFound, 0);
    NSRange fond = fondMark(left), by = byMark(left);
    if (by.location == NSNotFound && like.location == NSNotFound) by = nameMark(left);
    NSRange mark = like.location != NSNotFound ? like : by.location != NSNotFound ? by : fond;
    // A theme's name that holds one of these marks: "ich liebe dich" is no artist called "dich".
    SGAITheme *named = SGAIThemeIn(bare);
    if (mark.location != NSNotFound && [named.aliases containsObject:bare]) {
        SGAIWish *made = SGAIWishForTheme(named, wish.german);
        made.text = typed(message, tokens, bareTokens);
        made.core = bare;
        made.playNow = wish.playNow;
        made.language = wish.language;
        made.languageWord = wish.languageWord;
        made.fromYear = wish.fromYear;
        made.toYear = wish.toYear;
        return made;
    }
    if (mark.location != NSNotFound) {
        BOOL byArtist = like.location == NSNotFound && by.location != NSNotFound;
        NSArray<SGAIToken *> *name = nameAfter(left, NSMaxRange(mark));
        NSString *words = joined(name);
        BOOL isTheme = onlyThemes(words);
        if (!name.count || isPlayingSong(words)) {
            if (!byArtist || name.count) {
                // "mehr wie das" after an answer is more of it; with nothing said yet it is the song playing.
                BOOL answer = last && [@[@"das", @"this", @"that", @"these", @"those", @"die", @"diese"] containsObject:words];
                if (answer) return wishFor(SGAIIntentMore, wish);
                wish.likePlaying = YES;
                return wishFor(SGAIIntentLike, wish);
            }
        } else if (NSEqualRanges(mark, like) && [name.firstObject.fold isEqualToString:@"in"] && name.count > 1) {
            // "Musik wie in Stranger Things" is the music in it.
            use(left, NSMakeRange(mark.location, mark.length + 1));
        } else if (!isTheme && !((byArtist || NSEqualRanges(mark, fond)) && namesNoArtist(name)) && !(mark.location == fond.location && NSEqualRanges(mark, fond) && SGAIThemesIn(words).count)) {
            wish.like = typed(message, tokens, name);
            wish.fromYear = wish.toYear = 0;
            // "das Lied Blinding Lights von The Weeknd": the word for what it is says nothing about it.
            for (NSString *lead in @[@"dem song ", @"den song ", @"der song ", @"das lied ", @"dem lied ", @"the song ", @"den kunstler ", @"dem kunstler ", @"the artist "]) {
                if ([[words stringByAppendingString:@" "] hasPrefix:lead] && name.count > 2) wish.like = typed(message, tokens, [name subarrayWithRange:NSMakeRange(2, name.count - 2)]);
            }
            if ([SGAIFold(wish.like) length]) {
                readYears(unused([tokens subarrayWithRange:NSMakeRange(0, [tokens indexOfObjectIdenticalTo:name.firstObject])]), wish);
                return wishFor(byArtist ? SGAIIntentBy : SGAIIntentLike, wish);
            }
        }
    }

    // "Ich mag Techno" asks for techno, and says no love songs; "Themen wie Hardtekk" asks for hardtekk.
    if (mark.location != NSNotFound && (NSEqualRanges(mark, fond) || NSEqualRanges(mark, like))) use(left, mark);

    // What is left is what to look for: as typed, from the first word that says something to the last.
    left = unused(tokens);
    NSUInteger from = 0, to = left.count;
    while (from < to && [fillers() containsObject:left[from].fold] && ![nouns() containsObject:left[from].fold]) from++;
    while (to > from && [fillers() containsObject:left[to - 1].fold] && ![nouns() containsObject:left[to - 1].fold]) to--;
    NSArray<SGAIToken *> *kept = [left subarrayWithRange:NSMakeRange(from, to - from)];
    NSMutableArray<SGAIToken *> *core = [NSMutableArray array];
    for (SGAIToken *token in kept) {
        if (!saysNothing(token.fold)) [core addObject:token];
    }
    NSString *coreWords = joined(core);
    // "Playlist mit 50 Songs für den Gym": one noun is enough in front of what it is about.
    if (core.count) {
        NSUInteger start = [kept indexOfObjectIdenticalTo:core.firstObject], noun = NSNotFound;
        for (NSUInteger i = 0; i < start; i++) {
            if ([nouns() containsObject:kept[i].fold]) noun = i;
        }
        if (noun != NSNotFound && noun > 0) kept = [kept subarrayWithRange:NSMakeRange(noun, kept.count - noun)];
    }

    BOOL onlyLanguage = wish.language && core.count == 1;
    BOOL asksThemes = NO;
    for (SGAIToken *token in tokens) {
        if ([themeWords() containsObject:token.fold]) asksThemes = YES;
    }
    // "Nur neue", "just the old ones": which years, of what is there already.
    if (last && core.count == 1 && tokens.count > 1 && tokens.count <= 5 && !wish.fromYear && !wish.toYear) {
        if ([newWords() containsObject:core.firstObject.fold]) wish.fromYear = thisYear() - 1;
        else if ([oldWords() containsObject:core.firstObject.fold]) wish.toYear = 2009;
    }
    BOOL options = wish.without.count || wish.withoutLanguage || wish.language || wish.fromYear || wish.toYear || wish.push || wish.known || wish.clean || wish.instrumental || wish.count;
    BOOL onlyYears = (wish.fromYear || wish.toYear) && core.count == 1;

    // Nothing but a change to what was asked for before: "nur deutsche", "ohne Drake", "härter", "aus den 90ern".
    // "Und jetzt was Ruhiges" starts over.
    BOOL connects = !(tokens.count > 1 && [@[@"jetzt", @"dann", @"now", @"then"] containsObject:tokens[1].fold]) && [@[@"aber", @"und", @"nur", @"mit", @"but", @"and", @"only", @"just", @"lieber", @"rather", @"with", @"mehr", @"more", @"plus", @"auf", @"in", @"aus", @"from", @"noch"] containsObject:tokens.firstObject.fold];
    if (last && options && (!core.count || (onlyLanguage && (connects || tokens.count <= 2)) || (onlyYears && (connects || [tokens.lastObject.fold isEqualToString:@"ones"])))) {
        SGAIWish *changed = [last copy];
        changed.picks = nil;
        changed.say = nil;
        changed.german = wish.german;
        changed.refines = YES;
        changed.playNow = wish.playNow;
        if (changed.intent == SGAIIntentMore) changed.intent = SGAIIntentSongs;
        if (wish.without.count) changed.without = [(last.without ?: @[]) arrayByAddingObjectsFromArray:wish.without];
        if (wish.withoutLanguage) changed.withoutLanguage = wish.withoutLanguage;
        if (wish.language) changed.language = wish.language, changed.languageWord = wish.languageWord;
        if (wish.fromYear || wish.toYear) changed.fromYear = wish.fromYear, changed.toYear = wish.toYear;
        if (wish.push) changed.push = MAX(-3, MIN(3, (wish.push > 0) == (last.push > 0) ? last.push + wish.push : wish.push));
        if (wish.known) changed.known = wish.known;
        if (wish.clean) changed.clean = YES;
        if (wish.instrumental) changed.instrumental = YES;
        if (wish.count) changed.count = wish.count;
        return changed;
    }
    if (!core.count) {
        if (asksThemes) return wishFor(SGAIIntentThemes, wish);
        // Words that say nothing one by one can together: "mir gehts nicht gut".
        SGAITheme *said = SGAIThemeIn(joined(unused(tokens)));
        if (said && !options) {
            SGAIWish *made = SGAIWishForTheme(said, wish.german);
            made.playNow = wish.playNow;
            return made;
        }
        if (pushes || wish.known || options) {
            // "Härter" with nothing asked for yet still says something.
            if (wish.push > 0) return SGAIWishForTheme(SGAIThemeNamed(@"Abriss"), wish.german);
            if (wish.push < 0) return SGAIWishForTheme(SGAIThemeNamed(@"Chill"), wish.german);
            if (wish.known > 0) return SGAIWishForTheme(SGAIThemeNamed(@"Karaoke"), wish.german);
            return wishFor(SGAIIntentForMe, wish);
        }
        for (SGAIToken *token in tokens) {
            // "Mach mir eine Playlist", with nothing about what is to be in it.
            if ([nouns() containsObject:token.fold]) return wishFor(SGAIIntentForMe, wish);
        }
        return wishFor(SGAIIntentUnclear, wish);
    }

    if (!wish.playNow && (startsQuestion(whole) || endsQuestion(message, tokens.firstObject.fold))) {
        // "Kannst du Playlists erstellen?" asks what it can do.
        BOOL able = [setOf(@"kannst,konntest,can,could,kann") containsObject:tokens.firstObject.fold], does = able, gets = NO, noun = NO;
        for (SGAIToken *token in core) does &= [doing() containsObject:token.fold];
        for (SGAIToken *token in tokens) {
            gets |= [getting() containsObject:token.fold];
            noun |= [nouns() containsObject:token.fold];
        }
        if (does) return wishFor(SGAIIntentHelp, wish);
        // "Wie wird das Wetter morgen" has the theme Morning in it, and is about the weather.
        BOOL weather = [whole rangeOfString:@"wetter"].location != NSNotFound || [whole rangeOfString:@"weather"].location != NSNotFound;
        if (!noun && !gets && !options && (weather || !SGAIThemeIn(whole))) {
            wish.text = [message stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
            return wishFor(SGAIIntentQuestion, wish);
        }
    }

    wish.text = typed(message, tokens, kept);
    wish.core = coreWords;
    // Its name is the words that say something, when they stand together; "Sad" for a lone "trauriges", and
    // "Traurige deutsche Lieder" with its noun, since the words before it lean on it.
    NSUInteger coreStart = [kept indexOfObjectIdenticalTo:core.firstObject], coreEnd = [kept indexOfObjectIdenticalTo:core.lastObject];
    SGAITheme *called = SGAIThemeIn(coreWords);
    NSString *(^close)(NSString *) = ^NSString *(NSString *words) { return [SGAIFold(words) stringByReplacingOccurrencesOfString:@" " withString:@""]; };
    BOOL leans = core.count > 1 && (SGAILanguageNamed(core.lastObject.fold) || (called && ![called.aliases containsObject:coreWords] && !onlyThemes(coreWords)));
    if (called && ([close(called.name) isEqualToString:close(coreWords)] || [close(called.name) isEqualToString:close(wish.text)]
                   || (core.count == 1 && ![called.aliases containsObject:coreWords]))) {
        wish.name = called.name;
    } else {
        if (leans && coreEnd + 1 < kept.count && [nouns() containsObject:kept[coreEnd + 1].fold]) coreEnd++;
        wish.name = capitalised(typed(message, tokens, [kept subarrayWithRange:NSMakeRange(coreStart, coreEnd - coreStart + 1)]));
    }
    if (asksThemes && !SGAIThemesIn(coreWords).count && core.count == 1 && [themeWords() containsObject:coreWords]) return wishFor(SGAIIntentThemes, wish);
    wish.themes = themesIn(coreWords, wish.text);
    if (!wish.themes.count) {
        // "Mein Freund hat Schluss gemacht": the theme is in the sentence, its words are nothing to look for.
        SGAITheme *said = SGAIThemeIn(joined(unused(tokens)));
        if (said && core.count > 1) {
            wish.themes = @[said];
            wish.text = wish.name = said.name;
            wish.core = SGAIFold(said.name);
        }
    }
    // "Neue Deutschrap Songs", "latest techno": this year's and last year's.
    if (!wish.fromYear && !wish.toYear && core.count > 1 && [newWords() containsObject:core.firstObject.fold]) {
        wish.fromYear = thisYear() - 1;
    }
    // "Aber mit Rap", "und auch Techno": on top of what was asked for before.
    if (last.intent == SGAIIntentSongs && last.text.length && connects && [@[@"aber", @"und", @"mit", @"but", @"and", @"with", @"plus", @"mehr", @"more"] containsObject:tokens.firstObject.fold]) {
        SGAIWish *changed = [last copy];
        changed.picks = nil;
        changed.say = nil;
        changed.german = wish.german;
        changed.refines = YES;
        changed.playNow = wish.playNow;
        changed.text = [NSString stringWithFormat:@"%@ %@", last.text, wish.text];
        changed.core = [NSString stringWithFormat:@"%@ %@", last.core ?: @"", wish.core];
        changed.name = [NSString stringWithFormat:@"%@ + %@", last.title, wish.title];
        NSMutableArray<SGAITheme *> *themes = [NSMutableArray arrayWithArray:wish.themes ?: @[]];
        for (SGAITheme *theme in last.themes) {
            if (![themes containsObject:theme]) [themes addObject:theme];
        }
        changed.themes = themes;
        if (wish.without.count) changed.without = [(last.without ?: @[]) arrayByAddingObjectsFromArray:wish.without];
        if (wish.language) changed.language = wish.language, changed.languageWord = wish.languageWord;
        if (wish.fromYear || wish.toYear) changed.fromYear = wish.fromYear, changed.toYear = wish.toYear;
        if (wish.count) changed.count = wish.count;
        return changed;
    }
    return wish;
}
