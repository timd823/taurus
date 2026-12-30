#import "SGAICommands.h"

@implementation SGAICommand
@end

static NSSet<NSString *> *setOf(NSString *text) {
    return [NSSet setWithArray:[text componentsSeparatedByString:@","]];
}

#define PHRASES(name, text) \
    static NSSet<NSString *> *name(void) { \
        static NSSet<NSString *> *set; \
        static dispatch_once_t once; \
        dispatch_once(&once, ^{ set = setOf(text); }); \
        return set; \
    }

// Said around anything.
PHRASES(polite, @"bitte,mal,doch,jetzt,kurz,einfach,eben,halt,hey,bro,bruder,digga,alter,taurus,please,pls,now,just,then,dann,ok,okay,also,ach,wieder,sofort,schnell")
// And around what the player is told: "kannst du den Song bitte anhalten".
PHRASES(around, @"kannst,konntest,du,can,you,could,ich,i,mochte,will,want,to,den,die,das,der,dem,des,the,song,songs,lied,lieder,track,titel,musik,music,wiedergabe,playback,this,that,it,es,ihn,sie,diesen,dieses,diese,dieser,"
                "spotify,mir,me,my,mach,mache,machen,schalt,schalte,schalten,stell,stelle,stellen,setz,setze,turn,put,einen,ein,eine,auf,laufende,laufenden,aktuelle,aktuellen,current,gerade")

PHRASES(pauses, @"stop,stopp,stoppen,stoppe,stopped,pause,pausiere,pausieren,pausier,anhalten,halt an,halte an,aus,ausmachen,ausschalten,hor auf,aufhoren,off,stop playing,ruhe,stille,sei leise,silence,quiet,mute,shut up,sei still")
PHRASES(resumes, @"weiterspielen,spiel weiter,spiele weiter,weiter abspielen,fortsetzen,fortfahren,lauf weiter,lass weiterlaufen,weiterlaufen lassen,resume,continue,continue playing,keep playing,unpause,weitermachen,weiter horen,weiterhoren,entpausieren")
PHRASES(nexts, @"nachster,nachstes,nachsten,nachste,zum nachsten,spiel nachsten,spiel nachstes,next,next one,play next one,skip,skippen,skippe,skip ahead,uberspring,uberspringe,uberspringen,vor,vorspulen zum nachsten,go to next,naechster,naechstes,naechsten")
PHRASES(previouses, @"zuruck,vorheriger,vorheriges,vorherigen,vorherige,letzter,letztes nochmal,einen zuruck,eins zuruck,eine zuruck,back,go back,previous,previous one,last one again,spiel vorherigen,spiel vorheriges,zum vorherigen,voriger,voriges,vorigen")
PHRASES(restarts, @"von vorne,nochmal von vorne,von anfang an,von anfang,noch mal von vorne,spiel von vorne,spiel nochmal von vorne,from beginning,from start,play from beginning,start over,restart song,neu starten von vorne,spiel nochmal,play again")
PHRASES(repeats, @"wiederhole,wiederholen,wiederholung,wiederholung an,wiederholen an,repeat,repeat an,repeat on,on repeat,loop,loop an,loop on,on loop,dauerschleife,in dauerschleife,dauerschleife an,endlosschleife,in endlosschleife,schleife,in schleife,"
                  "repeat one,repeat endlessly,spiel in dauerschleife,play on repeat")
PHRASES(repeatsAll, @"wiederhole alles,wiederhole alle,alles wiederholen,alle wiederholen,wiederhole playlist,playlist wiederholen,wiederhole liste,liste wiederholen,wiederhole album,album wiederholen,repeat all,repeat everything,repeat playlist,repeat album,repeat list,loop all,loop playlist")
PHRASES(repeatsOff, @"nicht wiederholen,nicht mehr wiederholen,keine wiederholung,wiederholung aus,wiederholen aus,repeat aus,repeat off,off repeat,loop aus,loop off,off loop,stop repeating,stop repeat,stop loop,stop looping,dauerschleife aus,no repeat,dont repeat,wiederholung beenden,repeat deaktivieren,wiederholung ausschalten")
PHRASES(shufflesOn, @"shuffle an,shuffle ein,shuffle on,on shuffle,shuffle anmachen,shuffle einschalten,shuffle aktivieren,aktiviere shuffle,enable shuffle,zufallswiedergabe an,zufallswiedergabe ein,zufallswiedergabe einschalten,zufallswiedergabe anmachen,zufallswiedergabe aktivieren,zufallig an")
PHRASES(shufflesOff, @"shuffle aus,shuffle off,off shuffle,shuffle ausmachen,shuffle ausschalten,shuffle deaktivieren,deaktiviere shuffle,disable shuffle,stop shuffle,stop shuffling,no shuffle,kein shuffle,nicht shuffeln,nicht mischen,nicht gemischt,zufallswiedergabe aus,zufallswiedergabe ausschalten,"
                     "zufallswiedergabe ausmachen,zufallswiedergabe deaktivieren,in reihenfolge,der reihe nach,reihenfolge,in order")
PHRASES(clears, @"losch chat,losche chat,chat loschen,losch unseren chat,neuer chat,neuen chat,neuen chat starten,starte neuen chat,starte neuen chat,chat leeren,leere chat,verlauf loschen,losch verlauf,losche verlauf,chatverlauf loschen,losche chatverlauf,alles loschen,losch alles,losche alles,"
                 "clear chat,delete chat,new chat,start new chat,clear history,delete history,clear,reset chat,chat zurucksetzen,von vorne anfangen,neu anfangen")

#pragma mark - small talk

// phrases | German answers | English answers | whether themes go with it, each list parted by a stroke
static NSArray<NSArray *> *talk(void) {
    static NSArray<NSArray *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        all = @[
            @[@"wie gehts,wie geht es dir,wie gehts dir,wie geht es,na wie gehts,hallo wie gehts,hi wie gehts,hey wie gehts,alles gut,alles klar bei dir,alles fit,bist du gut drauf,how are you,how are you doing,hows it going,hi how are you,hello how are you,hey how are you,you good,was machst du gerade,was machst du so,what are you doing",
              @[@"Gut, bei mir läuft die ganze Zeit Musik. Und bei dir? Sag mir deine Stimmung, dann such ich was Passendes."], @[@"Good, I have music on all day. And you? Tell me your mood and I'll find something for it."], @YES],
            @[@"wie alt bist du,how old are you,wann bist du geboren,wann hast du geburtstag,when were you born",
              @[@"Mich gibt es seit Taurus 2.0. In Musikjahren also so alt wie der neueste Hit."], @[@"I've been around since Taurus 2.0. In music years, about as old as the latest hit."], @NO],
            @[@"bist du ein mensch,bist du echt,bist du real,bist du lebendig,are you human,are you real,are you a human,are you alive,bist du ein roboter,are you a robot",
              @[@"Nein, ich bin Taurus AI, ein Musikhelfer in deinem Spotify. Den Musikgeschmack bringst du mit."], @[@"No, I'm Taurus AI, a music helper inside your Spotify. You bring the taste."], @NO],
            @[@"was ist dein lieblingslied,was ist dein lieblingssong,was ist deine lieblingsmusik,was horst du gerne,was horst du gern,was horst du,was horst du so,was magst du,was magst du fur musik,welche musik magst du,hast du ein lieblingslied,whats your favorite song,what is your favorite song,whats your favourite song,what music do you like,what do you like,what do you listen to,dein lieblingslied,your favorite song,was ist dein lieblingsgenre",
              @[@"Ich mag alles, was gut zum Moment passt. Heute hätte ich Lust auf eins davon:", @"Das wechselt ständig. Gerade fände ich eins davon gut:"], @[@"I like whatever fits the moment. Today I'd go for one of these:", @"That changes all the time. Right now I'd pick one of these:"], @YES],
            @[@"erzahl einen witz,erzahl mir einen witz,erzahle einen witz,erzahl witz,witz,noch ein witz,noch einen witz,sag einen witz,kennst du einen witz,kennst du witze,mach einen witz,tell me a joke,tell a joke,joke,another joke,say something funny,sag was lustiges,erzahl was lustiges",
              @[@"Was macht ein Keyboarder, wenn er sich ausgesperrt hat? Er sucht den passenden Key.", @"Warum hat der Schlagzeuger immer Zeit? Er hat den Takt im Griff.", @"Wie nennt man einen Bumerang, der nicht zurückkommt? Stock."],
              @[@"Why did the pianist get locked out? Wrong key.", @"What makes music on your head? A headband.", @"Why couldn't the string quartet find their composer? He was Haydn."], @NO],
            @[@"ich liebe dich,i love you,ich mag dich,i like you,du bist toll,du bist super,du bist der beste,du bist die beste,du bist cool,du bist gut,you are great,youre great,you are the best,youre the best,youre awesome,you are cool,heirate mich,willst du mich heiraten,marry me",
              @[@"Das freut mich! Dafür gibt es die nächsten Songs von mir."], @[@"That's nice to hear! The next songs are on me."], @YES],
            @[@"du bist dumm,du bist blod,du bist schlecht,du bist scheisse,du nervst,du kannst nichts,du verstehst nichts,du verstehst mich nicht,du checkst nichts,schlechte ki,dumme ki,scheiss ki,you are stupid,youre stupid,you suck,you are bad,youre dumb,you are dumb,stupid,dumm,bad ai,idiot,verstehst du mich,verstehst du mich nicht,you dont understand",
              @[@"Tut mir leid, das war wohl daneben. Am besten verstehe ich ein Genre, eine Stimmung, einen Künstler oder einen Song. Und mit einer verbundenen AI verstehe ich ganze Sätze noch besser."],
              @[@"Sorry, I missed the point there. I do best with a genre, a mood, an artist or a song. With another AI connected I understand whole sentences even better."], @YES],
            @[@"tschuss,tschau,ciao,bye,bye bye,bis dann,bis spater,bis morgen,goodbye,see you,see ya,cu,auf wiedersehen,ich bin weg,ich muss los,ich geh jetzt",
              @[@"Bis dann, viel Spaß beim Hören!"], @[@"See you, enjoy the music!"], @NO],
            @[@"gute nacht,schlaf gut,good night,goodnight,nacht,ich geh schlafen,ich gehe schlafen,ich geh jetzt schlafen,ich gehe jetzt schlafen,ich geh ins bett,ich gehe ins bett,going to bed,im going to sleep,im going to bed",
              @[@"Gute Nacht! Soll ich etwas zum Einschlafen suchen oder die Musik später ausmachen?"], @[@"Good night! Shall I find something to fall asleep to, or stop the music later?"], @NO],
            @[@"sorry,entschuldigung,tut mir leid,war nicht so gemeint,my bad,im sorry", @[@"Alles gut! Worauf hast du Lust?"], @[@"No worries! What are you in the mood for?"], @YES],
            @[@"haha,hahaha,lol,lmao,xd,hihi,witzig,lustig,funny,das war lustig,guter witz,good one", @[@"Freut mich! Und jetzt Musik?"], @[@"Glad you liked it! Music now?"], @YES],
            @[@"bist du da,hallo bist du da,noch da,are you there,you there,horst du mich,can you hear me,test test,funktionierst du,gehst du,does this work,geht das",
              @[@"Ja, ich bin da. Was möchtest du hören?"], @[@"Yes, I'm here. What do you want to hear?"], @YES],
            @[@"like,like song,like den song,like das lied,like diesen song,like das,like it,like this song,like this,liken,song liken,gib dem song ein herz,herz,favorisieren,favorit,zu favoriten,zu lieblingssongs,zu meinen lieblingssongs,add to liked songs,add to favorites,add this to my liked songs,heart this,fug zu lieblingssongs hinzu,zu lieblingssongs hinzufugen",
              @[@"Das Herz kann ich nicht für dich setzen. Tippe im Player auf das Plus neben dem Titel, dann landet der Song in deinen Lieblingssongs."],
              @[@"I can't set the heart for you. Tap the plus next to the title in the player and the song goes to your Liked Songs."], @NO],
            @[@"lyrics,songtext,text,zeig text,zeig mir den text,zeig den text,zeig mir den songtext,zeig mir die lyrics,zeig lyrics,show lyrics,show me the lyrics,mach die lyrics an,lyrics an,lyrics anzeigen,songtext anzeigen,wo ist der text,wo ist der songtext,wie ist der text,mitlesen",
              @[@"Den Songtext siehst du im Player: Öffne den laufenden Song und wisch nach oben oder tippe auf das Lyrics-Feld. Woher die Texte kommen, stellst du unter „öffne Lyrics“ ein."],
              @[@"The lyrics are in the player: open the song playing and scroll up, or tap the lyrics card. Say “open Lyrics” to choose where they come from."], @NO],
            @[@"mach lauter,mache lauter,mach es lauter,mach die musik lauter,mach leiser,mache leiser,mach es leiser,mach die musik leiser,dreh auf,dreh lauter,dreh leiser,dreh die musik auf,volle lautstarke,lautstarke,lautstarke hoch,lautstarke runter,volume,volume up,volume down,turn it up,turn it down,turn up,turn down,turn the volume up,turn the volume down,make it louder,make it quieter",
              @[@"Die Lautstärke darf auf dem iPhone keine App selbst ändern, dafür sind die Tasten an der Seite da. Soll die Musik selbst härter oder ruhiger werden?"],
              @[@"No app may change the volume on an iPhone, that's what the side buttons are for. Shall the music itself get harder or calmer?"], @NO],
            @[@"andere ki,andere ai,bessere ki,bessere ai,mit ki anmelden,mit ai anmelden,ki verbinden,ai verbinden,andere ai verbinden,andere ki verbinden,mit chatgpt anmelden,mit claude anmelden,mit gemini anmelden,mit openrouter anmelden,chatgpt,openrouter,connect an ai,connect another ai,another ai,better ai,sign in with another ai,sign in with chatgpt,use chatgpt,benutz chatgpt,nutze chatgpt",
              @[@"Tippe oben auf ••• und dann auf „Mit anderer AI anmelden“. OpenRouter ist kostenlos: einmal anmelden, der Schlüssel kommt von selbst. Danach verstehe ich auch längere Sätze und Fragen."],
              @[@"Tap ••• at the top, then “Sign in with another AI”. OpenRouter is free: sign in once and the key comes by itself. After that I understand longer sentences and questions too."], @NO],
        ];
    });
    return all;
}

static NSString *without(NSString *text, NSSet<NSString *> *words) {
    NSMutableArray<NSString *> *left = [NSMutableArray array];
    for (NSString *word in [text componentsSeparatedByString:@" "]) {
        if (word.length && ![words containsObject:word]) [left addObject:word];
    }
    return [left componentsJoinedByString:@" "];
}

static SGAICommand *saying(NSString *text) {
    SGAICommand *command = [SGAICommand new];
    command.text = text;
    return command;
}

#pragma mark - the sleep timer

static SGAIChip *timerChip(NSInteger minutes, BOOL german) {
    NSString *shown = [NSString stringWithFormat:german ? @"%ld Minuten" : @"%ld minutes", (long)minutes];
    return [SGAIChip chip:shown says:[NSString stringWithFormat:german ? @"Sleep-Timer %@" : @"sleep timer %@", shown] symbol:@"moon.zzz"];
}

static SGAICommand *timerIn(NSArray<NSString *> *words, BOOL german) {
    NSString *whole = [words componentsJoinedByString:@" "];
    BOOL timer = NO, ends = NO, off = NO;
    double minutes = 0;
    for (NSUInteger i = 0; i < words.count; i++) {
        NSString *word = words[i], *next = i + 1 < words.count ? words[i + 1] : @"", *last = i ? words[i - 1] : @"";
        timer |= [word hasSuffix:@"timer"] || [word hasPrefix:@"schlummer"];
        ends |= [setOf(@"aus,ausmachen,ausschalten,ausgehen,stop,stopp,stoppen,stoppe,aufhoren,pausieren,pause,pausiere,off,anhalten,beenden,stops") containsObject:word];
        off |= [setOf(@"aus,ausschalten,ausmachen,abbrechen,loschen,losche,losch,beenden,stoppen,stop,weg,off,cancel,remove,deaktivieren,kein,stopp") containsObject:word];
        BOOL hours = [next hasPrefix:@"stunde"] || [next isEqualToString:@"std"] || [next isEqualToString:@"h"] || [next hasPrefix:@"hour"];
        BOOL inMinutes = [next hasPrefix:@"min"];
        double number = word.doubleValue;
        if (!number && [setOf(@"einer,eine,ne,an,one,a") containsObject:word]) number = 1;
        if (!number && [word hasPrefix:@"halbe"]) number = 0.5;
        if (!number && [word isEqualToString:@"half"] && [setOf(@"an,a,hour") containsObject:next]) minutes = 30;
        if (number && (hours || inMinutes)) minutes = hours ? number * 60 : number;
        // "1h", "30min"
        if (word.doubleValue > 0 && [word hasSuffix:@"min"]) minutes = word.doubleValue;
        if (word.doubleValue > 0 && [word hasSuffix:@"h"]) minutes = word.doubleValue * 60;
        // "Timer 30"
        if (!minutes && timer && word.doubleValue > 0 && !hours && [last hasSuffix:@"timer"]) minutes = word.doubleValue;
    }
    BOOL atEnd = [whole rangeOfString:@"nach dem song"].location != NSNotFound || [whole rangeOfString:@"nach diesem song"].location != NSNotFound || [whole rangeOfString:@"nach dem lied"].location != NSNotFound
        || [whole rangeOfString:@"nach diesem lied"].location != NSNotFound || [whole rangeOfString:@"after this song"].location != NSNotFound || [whole rangeOfString:@"wenn der song vorbei"].location != NSNotFound
        || [whole rangeOfString:@"wenn das lied vorbei"].location != NSNotFound || [whole rangeOfString:@"end of the song"].location != NSNotFound || [whole rangeOfString:@"ende des songs"].location != NSNotFound;
    if (atEnd && (ends || timer)) {
        SGAICommand *command = saying(german ? @"Gut, nach diesem Song ist Schluss." : @"All right, it stops after this song.");
        command.control = SGAIControlTimerSong;
        return command;
    }
    if (minutes >= 1 && (ends || timer)) {
        minutes = MIN(minutes, 720);
        SGAICommand *command = saying([NSString stringWithFormat:german ? @"Gute Idee, in %.0f Minuten geht die Musik aus. Zum Schluss wird sie leiser. „Timer aus“ bricht das ab." : @"Good idea, the music stops in %.0f minutes and fades out at the end. “Timer off” cancels it.", minutes]);
        command.control = SGAIControlTimer;
        command.minutes = (NSInteger)llround(minutes);
        return command;
    }
    if (!timer || words.count > 8) return nil;
    if (off) {
        SGAICommand *command = saying(german ? @"Der Sleep-Timer ist aus." : @"The sleep timer is off.");
        command.control = SGAIControlTimerOff;
        return command;
    }
    SGAICommand *command = saying(german ? @"Wann soll die Musik ausgehen?" : @"When shall the music stop?");
    command.chips = @[timerChip(15, german), timerChip(30, german), timerChip(60, german),
                      [SGAIChip chip:german ? @"Nach diesem Song" : @"After this song" says:german ? @"Timer nach diesem Song" : @"timer after this song" symbol:@"moon.zzz"]];
    return command;
}

#pragma mark - the clock, and sums

static NSString *clockAnswer(NSString *whole, BOOL german) {
    NSDateFormatter *formatter = [NSDateFormatter new];
    formatter.locale = [NSLocale localeWithLocaleIdentifier:german ? @"de_DE" : @"en_US"];
    if ([setOf(@"wie spat ist es,wie spat,wie viel uhr ist es,wieviel uhr ist es,wie viel uhr,uhrzeit,what time is it,whats the time,wie spat haben wir es") containsObject:whole]) {
        formatter.dateFormat = german ? @"H:mm" : @"h:mm a";
        return [NSString stringWithFormat:german ? @"Es ist %@ Uhr." : @"It's %@.", [formatter stringFromDate:NSDate.date]];
    }
    if ([setOf(@"welcher tag ist heute,was ist heute fur ein tag,welches datum ist heute,welches datum haben wir,datum,what day is it,what day is today,whats the date,what date is it") containsObject:whole]) {
        formatter.dateFormat = german ? @"EEEE, 'der' d. MMMM" : @"EEEE, MMMM d";
        return [NSString stringWithFormat:german ? @"Heute ist %@." : @"Today is %@.", [formatter stringFromDate:NSDate.date]];
    }
    return nil;
}

// "Was ist 5 plus 3", "12*7": two numbers and what is between them, with nothing else said.
static NSString *sumAnswer(NSString *message, BOOL german) {
    NSString *text = [message lowercaseString];
    for (NSString *lead in @[@"was ist", @"was sind", @"wie viel ist", @"wieviel ist", @"wie viel sind", @"rechne", @"what is", @"what's", @"whats", @"how much is", @"calculate"]) {
        if ([text hasPrefix:lead]) { text = [text substringFromIndex:lead.length]; break; }
    }
    for (NSArray<NSString *> *pair in @[@[@"geteilt durch", @"/"], @[@"divided by", @"/"], @[@"durch", @"/"], @[@"plus", @"+"], @[@"minus", @"-"], @[@"mal", @"*"], @[@"times", @"*"], @[@"×", @"*"], @[@"÷", @"/"], @[@":", @"/"], @[@"x", @"*"], @[@",", @"."], @[@"?", @""], @[@"=", @""]]) {
        text = [text stringByReplacingOccurrencesOfString:pair[0] withString:pair[1]];
    }
    NSScanner *scanner = [NSScanner scannerWithString:text];
    double a = 0, b = 0;
    NSString *sign = nil;
    if (![scanner scanDouble:&a] || ![scanner scanCharactersFromSet:[NSCharacterSet characterSetWithCharactersInString:@"+-*/"] intoString:&sign] || sign.length != 1 || ![scanner scanDouble:&b] || !scanner.isAtEnd) return nil;
    if ([sign isEqualToString:@"/"] && b == 0) return german ? @"Durch null teilen kann nicht mal ich." : @"Not even I can divide by zero.";
    double result = [sign isEqualToString:@"+"] ? a + b : [sign isEqualToString:@"-"] ? a - b : [sign isEqualToString:@"*"] ? a * b : a / b;
    NSString *shown = [NSString stringWithFormat:@"%.10g", round(result * 10000) / 10000];
    if (german) shown = [shown stringByReplacingOccurrencesOfString:@"." withString:@","];
    return [NSString stringWithFormat:german ? @"Das macht %@. Und jetzt Musik?" : @"That's %@. Music now?", shown];
}

SGAICommand *SGAICommandIn(NSString *message, BOOL songs, BOOL german, uint32_t seed) {
    NSString *whole = SGAIFold(message);
    if (!whole.length || whole.length > 80) return nil;
    NSString *light = without(whole, polite()), *bare = without(light, around());
    BOOL (^says)(NSSet<NSString *> *) = ^BOOL(NSSet<NSString *> *set) {
        return [set containsObject:whole] || (light.length && [set containsObject:light]) || (bare.length && [set containsObject:bare]);
    };
    SGAICommand *(^tell)(SGAIControl, NSString *, NSString *) = ^SGAICommand *(SGAIControl control, NSString *inGerman, NSString *inEnglish) {
        SGAICommand *command = saying(german ? inGerman : inEnglish);
        command.control = control;
        return command;
    };

    SGAICommand *timer = timerIn([whole componentsSeparatedByString:@" "], german);
    if (timer) return timer;
    if (says(clears())) {
        SGAICommand *command = [SGAICommand new];
        command.clears = YES;
        return command;
    }

    // Said whole, politeness aside: "mach leiser" is the volume, "leiser" asks for calmer songs.
    for (NSArray *row in talk()) {
        NSSet<NSString *> *phrases = setOf(row[0]);
        if (![phrases containsObject:whole] && !(light.length && [phrases containsObject:light])) continue;
        NSArray<NSString *> *answers = row[german ? 1 : 2];
        SGAICommand *command = saying(answers[seed % answers.count]);
        command.offers = [row[3] boolValue];
        if ([phrases containsObject:@"gute nacht"]) {
            command.chips = @[[SGAIChip chip:german ? @"Zum Einschlafen" : @"To fall asleep" says:german ? @"Musik zum Einschlafen" : @"sleep music" symbol:@"bed.double"], timerChip(30, german), timerChip(60, german)];
        } else if ([phrases containsObject:@"mach lauter"]) {
            command.chips = @[[SGAIChip chip:german ? @"Härter" : @"Harder" says:german ? @"härter" : @"harder" symbol:@"flame"], [SGAIChip chip:german ? @"Ruhiger" : @"Calmer" says:german ? @"ruhiger" : @"calmer" symbol:@"leaf"]];
        } else if ([phrases containsObject:@"du bist dumm"]) {
            command.chips = @[[SGAIChip chip:german ? @"AI verbinden" : @"Connect an AI" says:german ? @"andere ai" : @"another ai" symbol:@"sparkles"]];
        }
        return command;
    }

    if (says(repeatsOff())) return tell(SGAIControlRepeatOff, @"Es wird nichts mehr wiederholt.", @"Repeat is off.");
    if (says(repeatsAll())) return tell(SGAIControlRepeatList, @"Alles läuft jetzt in Dauerschleife.", @"All of it repeats now.");
    if (says(repeats())) return tell(SGAIControlRepeatSong, @"Dieser Song läuft jetzt in Dauerschleife. „Wiederholung aus“ beendet das.", @"This song is on repeat now. “Repeat off” ends it.");
    if (says(shufflesOff())) return tell(SGAIControlShuffleOff, @"Shuffle ist aus, es geht der Reihe nach.", @"Shuffle is off, it goes in order.");
    if (says(shufflesOn())) return tell(SGAIControlShuffleOn, @"Shuffle ist an.", @"Shuffle is on.");
    if (says(restarts())) return tell(SGAIControlRestart, @"Der Song läuft von vorne.", @"The song starts over.");
    if (says(pauses())) return tell(SGAIControlPause, @"Pausiert. „Spiel weiter“ macht weiter.", @"Paused. “Resume” goes on.");
    if (says(resumes()) || (!songs && [light isEqualToString:@"weiter"])) return tell(SGAIControlResume, @"Weiter geht's.", @"On it goes.");
    // "Play next" and "als nächstes" are about the songs in the chat.
    if (says(nexts()) && ![light isEqualToString:@"play next"]) return tell(SGAIControlNext, @"Nächster Song.", @"Next song.");
    if (says(previouses())) return tell(SGAIControlPrevious, @"Einen zurück.", @"One back.");

    NSString *clock = clockAnswer(light.length ? light : whole, german) ?: sumAnswer(message, german);
    if (clock) return saying(clock);
    if (!songs && [setOf(@"ja,jo,jap,jup,yes,yeah,yep,ok,okay,oki,klar,gerne,sure,alles klar,ja gerne,ja bitte,yes please,mach das,mach,do it") containsObject:whole]) {
        SGAICommand *command = saying(german ? @"Super! Worauf hast du Lust?" : @"Great! What are you in the mood for?");
        command.offers = YES;
        return command;
    }
    return nil;
}
