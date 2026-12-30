#import "SGAIThemes.h"

@implementation SGAITheme
@end

// The dots of an abbreviation are none of its letters: "u.s.a." is "usa", while "mr. vain" keeps its two words.
static NSString *undotted(NSString *text) {
    NSCharacterSet *letters = NSCharacterSet.alphanumericCharacterSet;
    BOOL (^lone)(NSInteger) = ^BOOL(NSInteger at) {
        NSInteger count = (NSInteger)text.length;
        if (at < 0 || at >= count || ![NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:[text characterAtIndex:at]]) return NO;
        return (at == 0 || ![letters characterIsMember:[text characterAtIndex:at - 1]]) && (at + 1 == count || ![letters characterIsMember:[text characterAtIndex:at + 1]]);
    };
    NSMutableString *out = [NSMutableString string];
    for (NSInteger i = 0; i < (NSInteger)text.length; i++) {
        unichar c = [text characterAtIndex:i];
        if (c == '.' && lone(i - 1) && lone(i + 1)) continue;
        [out appendFormat:@"%C", c];
    }
    return out;
}

NSString *SGAIFold(NSString *text) {
    if (!text.length) return @"";
    NSString *flat = [[text stringByReplacingOccurrencesOfString:@"ß" withString:@"ss"] lowercaseString];
    flat = [flat stringByFoldingWithOptions:NSDiacriticInsensitiveSearch | NSWidthInsensitiveSearch locale:nil];
    if ([flat rangeOfString:@"."].location != NSNotFound) flat = undotted(flat);
    // An apostrophe joins ("what's" is "whats"), any other mark parts.
    for (NSString *mark in @[@"'", @"’", @"`", @"´"]) flat = [flat stringByReplacingOccurrencesOfString:mark withString:@""];
    NSMutableArray<NSString *> *words = [NSMutableArray array];
    for (NSString *word in [flat componentsSeparatedByCharactersInSet:NSCharacterSet.alphanumericCharacterSet.invertedSet]) {
        if (word.length) [words addObject:word];
    }
    return [words componentsJoinedByString:@" "];
}

// name | symbol | aliases | searches | related | keywords | German | English, the lists parted by commas.
static NSArray<NSArray<NSString *> *> *table(void) {
    return @[
        // Moods and moments that go by a name
        @[@"White Girl Music", @"sparkles", @"white girl music,white girl,white girls,basic white girl,white girl songs,white girl anthems,white girl playlist,white girl throwbacks,girl music,girls music,maedchen musik,madchenmusik,weisse madchen musik,basic girl",
          @"white girl music,basic white girl,white girl anthems,girls night singalong,2000s pop girl throwbacks", @"Girls Night,2000s Throwback,Taylor Swift Vibes,Karaoke",
          @"pop,dance pop,girl power,singalong,throwback,electropop,party", @"Mitsing-Pop, den alle können: Taylor Swift, Kesha, Miley und Co.", @"singalong pop everyone knows: Taylor Swift, Kesha, Miley and friends"],
        @[@"Girls Night", @"heart.circle", @"girls night,girls night out,madelsabend,maedelsabend,madels abend,ladies night,hen party,junggesellinnenabschied,jga",
          @"girls night,mädelsabend,girls night out", @"White Girl Music,2000s Throwback,House Party,Karaoke", @"pop,dance pop,girl power,party,singalong",
          @"Pop zum Fertigmachen und Mitsingen", @"pop to get ready and sing along to"],
        @[@"Taylor Swift Vibes", @"heart.text.square", @"taylor swift vibes,swiftie,swifties,swiftie music",
          @"swiftie,songs for swifties,taylor swift vibes", @"White Girl Music,Heartbreak,Indie Pop", @"pop,singer-songwriter,romantic,heartbreak",
          @"Pop mit Geschichten, wie ihn Swifties mögen", @"storytelling pop for Swifties"],
        @[@"Main Character", @"star.circle", @"main character,main character energy,hauptcharakter,main character vibes",
          @"main character energy,main character,walking like the main character", @"Villain Arc,Night Drive,Indie Pop", @"pop,confident,cinematic,indie pop",
          @"Songs, zu denen du die Hauptrolle spielst", @"songs that make you the lead of the film"],
        @[@"Villain Arc", @"flame", @"villain arc,villain,villain era,bosewicht,villain songs,bad bitch,bad bitch energy",
          @"villain arc,villain era,bad bitch energy", @"Main Character,Phonk,Gym", @"dark,confident,trap,alternative",
          @"Dunkel, selbstbewusst und ein bisschen böse", @"dark, confident and a little evil"],
        @[@"Y2K", @"opticaldisc", @"y2k,y2k pop,2000er pop,2000s pop", @"y2k,y2k pop,2000s pop hits", @"2000s Throwback,White Girl Music,R&B", @"2000s,pop,dance pop,r&b",
          @"Glitzer-Pop und R&B der frühen 2000er", @"glossy pop and R&B of the early 2000s"],
        // Hard and electronic
        @[@"Hardtekk", @"bolt.fill", @"hardtekk,hardtek,hard tekk,hard tek,tekk,tekke,tekkno,harter tekk,hardtekk remix,hardtekk remixe,tekk remix",
          @"hardtekk,tekk,hardtekk remixe,hardtekk playlist", @"Hard Techno,Frenchcore,Hardstyle,Schranz,Hypertechno", @"hardtekk,tekk,hardtek,hard techno,hardcore,rave,hard dance,techno",
          @"schneller, harter Tekk mit viel Bass, viele Remixe aus Deutschland", @"fast, hard tekk with a lot of kick, much of it remixes from Germany"],
        @[@"Hard Techno", @"waveform.path", @"hard techno,hardtechno,harter techno,industrial techno,dark techno,peak time techno",
          @"hard techno,industrial techno,hard techno rave", @"Schranz,Hardtekk,Acid Techno,Techno", @"hard techno,techno,industrial techno,rave,schranz",
          @"treibender, harter Techno für 150 BPM und mehr", @"driving, hard techno at 150 BPM and up"],
        @[@"Schranz", @"waveform.path.ecg", @"schranz,neo schranz", @"schranz,neo schranz,hard schranz", @"Hard Techno,Hardtekk,Acid Techno", @"schranz,hard techno,techno,industrial",
          @"verzerrter, schneller Loop-Techno aus Frankfurt", @"distorted, fast loop techno from Frankfurt"],
        @[@"Techno", @"waveform", @"techno,tekno,berlin techno,berghain,rave,rave musik,rave music,raver", @"techno,berlin techno,rave", @"Hard Techno,Melodic Techno,Acid Techno,Tech House", @"techno,minimal techno,rave,electronic,dub techno",
          @"Techno für lange Nächte", @"techno for long nights"],
        @[@"Melodic Techno", @"moon.stars", @"melodic techno,melodic house,afterlife,melodischer techno,organic house", @"melodic techno,melodic house and techno,afterlife", @"Techno,Deep House,Trance", @"melodic techno,melodic house,progressive house,deep house",
          @"weiter, melodischer Techno mit Gänsehaut", @"wide, melodic techno with goosebumps"],
        @[@"Acid Techno", @"drop", @"acid,acid techno,acid house,303", @"acid techno,acid 303,acid house", @"Techno,Hard Techno,Trance", @"acid techno,acid house,techno,acid",
          @"blubbernde 303-Linien und gerade Bassdrum", @"squelching 303 lines over a straight kick"],
        @[@"Hypertechno", @"hare", @"hypertechno,hyper techno,hypertechno remix,tiktok techno", @"hypertechno,hypertechno 2026,techno remixes of popular songs", @"Hardtekk,Eurodance,Slap House", @"hypertechno,dance,techno,edm,slap house",
          @"bekannte Hits als schnelle Techno-Version", @"well-known hits turned into fast techno"],
        @[@"Hardstyle", @"bolt.circle", @"hardstyle,euphoric hardstyle,hard style,defqon", @"hardstyle,euphoric hardstyle,defqon", @"Rawstyle,Frenchcore,Hardtekk,Jumpstyle", @"hardstyle,euphoric hardstyle,hard dance,rawstyle",
          @"harte Kicks und große Melodien", @"hard kicks and huge melodies"],
        @[@"Rawstyle", @"bolt.trianglebadge.exclamationmark", @"rawstyle,raw hardstyle,raw,xtra raw", @"rawstyle,raw hardstyle,xtra raw", @"Hardstyle,Frenchcore,Gabber", @"rawstyle,hardstyle,hard dance",
          @"die düstere, rohe Seite von Hardstyle", @"the dark, raw side of hardstyle"],
        @[@"Frenchcore", @"speedometer", @"frenchcore,french core,uptempo,uptempo hardcore,hardcore techno", @"frenchcore,uptempo hardcore,frenchcore s'il vous plait", @"Gabber,Rawstyle,Hardtekk", @"frenchcore,hardcore,uptempo hardcore,gabber",
          @"Hardcore bei rund 200 BPM", @"hardcore at around 200 BPM"],
        @[@"Gabber", @"hammer", @"gabber,gabba,early hardcore,90s hardcore,thunderdome", @"gabber,early hardcore,thunderdome", @"Frenchcore,Rawstyle,Hardtekk", @"gabber,hardcore,happy hardcore",
          @"Rotterdam, 90er, Vollgas", @"Rotterdam, the nineties, flat out"],
        @[@"Jumpstyle", @"figure.walk", @"jumpstyle,jump style,tekstyle", @"jumpstyle,jumpstyle classics,tekstyle", @"Hardstyle,Eurodance,90s Party", @"jumpstyle,hardstyle,hard dance",
          @"die Klassiker zum Springen", @"the classics to jump to"],
        @[@"Trance", @"sparkle.magnifyingglass", @"trance,vocal trance,uplifting trance,90er trance", @"trance,uplifting trance,trance classics", @"Psytrance,Melodic Techno,Eurodance", @"trance,uplifting trance,vocal trance,progressive trance",
          @"Euphorie mit großen Flächen", @"euphoria on wide pads"],
        @[@"Psytrance", @"hurricane", @"psytrance,psy trance,goa,goa trance,psy,progressive psy,hitech", @"psytrance,goa,progressive psytrance", @"Trance,Hard Techno,Techno", @"psytrance,goa trance,progressive psytrance,full-on",
          @"rollender Bass und Goa-Sounds", @"rolling bass and Goa sounds"],
        @[@"Eurodance", @"star.leadinghalf.filled", @"eurodance,euro dance,90er dance,italodance,italo dance,hands up,handsup", @"eurodance,90s eurodance,hands up", @"90s Party,Trance,Hypertechno", @"eurodance,dance,italo dance,90s",
          @"90er-Dance mit Rap-Strophe und großem Refrain", @"nineties dance with a rap verse and a giant chorus"],
        @[@"House", @"house", @"house,house music,house musik,funky house,vocal house,french house,disco house", @"house music,funky house,french house", @"Tech House,Deep House,Disco", @"house,french house,funky house,disco house",
          @"warmer, tanzbarer House", @"warm, danceable house"],
        @[@"Tech House", @"slider.horizontal.3", @"tech house,techhouse", @"tech house,tech house bangers", @"House,Techno,Afro House", @"tech house,house,bass house",
          @"trockene Drums und Ohrwurm-Vocals", @"dry drums and hooky vocals"],
        @[@"Deep House", @"water.waves", @"deep house,deephouse,chill house,beach house musik,tropical house", @"deep house,tropical house,chill house", @"House,Chill,Summer", @"deep house,tropical house,house",
          @"entspannter House für Strand und Abend", @"easy house for the beach and the evening"],
        @[@"Afro House", @"sun.max", @"afro house,afrohouse,afro tech", @"afro house,afro tech,keinemusik", @"Deep House,Tech House,Amapiano", @"afro house,afro tech,organic house",
          @"Percussion und warme Grooves", @"percussion and warm grooves"],
        @[@"Slap House", @"car", @"slap house,brazilian bass,car music,automusik,bass musik,bassmusik", @"slap house,car music bass boosted,brazilian bass", @"Phonk,Hypertechno,Night Drive", @"slap house,brazilian bass,edm,dance",
          @"Remixe mit Bass, die im Auto gut klingen", @"bass-heavy remixes that sound right in a car"],
        @[@"EDM", @"party.popper", @"edm,festival edm,electro house", @"edm hits,festival edm,big room", @"House,Hardstyle,Dubstep", @"edm,big room,electro house,progressive house",
          @"große Drops wie auf dem Festival", @"big festival drops"],
        @[@"Drum and Bass", @"gauge", @"drum and bass,drum bass,drum n bass,dnb,d b,liquid dnb,liquid,jungle,jump up,neurofunk", @"drum and bass,liquid drum and bass,jungle", @"Dubstep,UK Garage,EDM", @"drum and bass,liquid funk,jungle,dnb",
          @"174 BPM, von sanft bis brachial", @"174 BPM, from silky to brutal"],
        @[@"Dubstep", @"tornado", @"dubstep,riddim,brostep,bass music,tearout", @"dubstep,riddim,heavy dubstep", @"Drum and Bass,EDM,Hardstyle", @"dubstep,riddim,brostep",
          @"schwere Drops und Wobble-Bässe", @"heavy drops and wobbling bass"],
        @[@"UK Garage", @"building.2", @"uk garage,ukg,garage,2 step,2step,speed garage,bassline", @"uk garage,ukg,speed garage", @"Drum and Bass,House,Jersey Club", @"uk garage,2-step,garage,bassline",
          @"swingende Beats aus London", @"swung beats from London"],
        @[@"Phonk", @"steeringwheel", @"phonk,drift phonk,driftphonk,gym phonk,brazilian phonk,funk phonk,aggressive phonk,phonk music", @"phonk,drift phonk,brazilian phonk", @"Gym,Slap House,Night Drive,Baile Funk", @"phonk,drift phonk,brazilian phonk,memphis rap",
          @"Cowbells, Bass und Drift-Energie", @"cowbells, bass and drift energy"],
        @[@"Hyperpop", @"wand.and.stars", @"hyperpop,hyper pop,digicore,glitchcore,pc music", @"hyperpop,digicore,glitchcore", @"Rage,Indie Pop,Y2K", @"hyperpop,digicore,glitchcore,electropop",
          @"überdrehter Pop mit verzerrten Stimmen", @"overdriven pop with bent voices"],
        @[@"Jersey Club", @"figure.dance", @"jersey club,jersey,jersey drill,baltimore club", @"jersey club,jersey club remix", @"UK Garage,Drill,Afrobeats", @"jersey club,club",
          @"der hüpfende Kick aus New Jersey", @"New Jersey's bouncing kick"],
        // Hip-hop
        @[@"Deutschrap", @"mic", @"deutschrap,deutsch rap,german rap,deutscher rap,deutscher hip hop,deutscher hiphop,rap deutsch,strassenrap,gangsta rap deutsch,deutsch trap", @"deutschrap,deutschrap brandneu,straßenrap", @"Deutschrap Classics,Drill,Cloud Rap,Trap", @"german hip hop,german,deutschrap,rap,hip hop,trap",
          @"was im Deutschrap gerade läuft", @"what is on in German rap right now"],
        @[@"Deutschrap Classics", @"clock.arrow.circlepath", @"deutschrap classics,deutschrap klassiker,alter deutschrap,2000er deutschrap,aggro berlin,old school deutschrap,deutschrap 2000er,deutschrap 2010er", @"deutschrap klassiker,deutschrap classics,aggro berlin", @"Deutschrap,Boom Bap,2000s Throwback", @"german hip hop,german,rap,hip hop,2000s",
          @"die Songs, mit denen Deutschrap groß wurde", @"the songs German rap grew up on"],
        @[@"Rap", @"mic.circle", @"rap,hip hop,hiphop,hip hop music,us rap,american rap,ami rap", @"rap hits,hip hop hits,rap caviar", @"Trap,Drill,Boom Bap,Deutschrap", @"hip hop,rap,trap",
          @"Hip-Hop quer durch die Hits", @"hip-hop across the hits"],
        @[@"Trap", @"triangle", @"trap,trap music,atlanta trap", @"trap,trap bangers", @"Rap,Drill,Rage,Cloud Rap", @"trap,hip hop,southern hip hop",
          @"808s und schnelle Hi-Hats", @"808s and fast hi-hats"],
        @[@"Drill", @"scope", @"drill,uk drill,ny drill,new york drill,deutscher drill,bronx drill", @"drill,uk drill,ny drill", @"Trap,Rage,Jersey Club", @"drill,uk drill,hip hop,rap",
          @"gleitende Bässe und kalte Beats", @"sliding bass and cold beats"],
        @[@"Rage", @"exclamationmark.triangle", @"rage,rage rap,opium,plugg,pluggnb,rage beats", @"rage rap,opium,plugg", @"Trap,Hyperpop,Cloud Rap", @"rage,rage rap,trap,plugg",
          @"verzerrte Synths für den Moshpit", @"distorted synths for the moshpit"],
        @[@"Cloud Rap", @"cloud", @"cloud rap,cloudrap,sad rap,melodic rap", @"cloud rap,emo rap,melodic rap", @"Deutschrap,Trap,Sad", @"cloud rap,emo rap,melodic rap,trap",
          @"verträumte Beats mit viel Autotune", @"dreamy beats with plenty of autotune"],
        @[@"Boom Bap", @"recordingtape", @"boom bap,boombap,90er rap,90s rap,90s hip hop,old school hip hop,oldschool rap,old school rap,golden age hip hop,conscious rap", @"boom bap,90s hip hop,golden age hip hop", @"Rap,Deutschrap Classics,Jazz", @"boom bap,east coast hip hop,hip hop,90s,conscious hip hop",
          @"Samples, Drums und klassischer Rap", @"samples, drums and classic rap"],
        // Parties
        @[@"House Party", @"person.3", @"party,house party,hausparty,wg party,home party,party hits,party music,partymusik,party musik,feiern,dance party,abfeiern,club hits,clubmusik", @"party hits,house party,wg party", @"Pregame,90s Party,2000s Throwback,Charts", @"party,dance,dance pop,pop,singalong",
          @"Songs, bei denen auf jeder Party alle dabei sind", @"songs that get every party going"],
        @[@"Pregame", @"takeoutbag.and.cup.and.straw", @"pregame,pre game,vorgluhen,vorglühen,vortrinken,pre drinks,predrinks", @"pregame,vorglühen,pre drinks", @"House Party,Abriss,Hypertechno", @"party,dance,rap,pop",
          @"zum Warmwerden, bevor es losgeht", @"to warm up before you head out"],
        @[@"Abriss", @"flame.fill", @"abriss,abrissparty,abgehen,eskalation,eskalieren,moshpit,vollgas", @"abriss,eskalation,abriss party", @"Hardtekk,Pregame,Ballermann", @"party,rave,hard dance,rap",
          @"maximale Energie, keine Pause", @"full energy, no break"],
        @[@"Ballermann", @"sun.haze", @"ballermann,malle,mallorca,malle hits,mallorca hits,partyschlager,saufen,sauflieder,bierkonig,megapark", @"ballermann hits,malle hits,partyschlager", @"Schlager,Après-Ski,House Party", @"partyschlager,schlager,german,party",
          @"Malle-Hits zum Mitgrölen", @"Mallorca party hits to shout along to"],
        @[@"Après-Ski", @"snowflake", @"apres ski,apresski,skihutte,ski party,huttengaudi,ischgl", @"apres ski,après ski hits,hüttengaudi", @"Ballermann,Schlager,Winter", @"partyschlager,schlager,german,party",
          @"Hüttenhits für nach der Piste", @"mountain hut hits for after the slopes"],
        @[@"Schlager", @"music.mic", @"schlager,deutscher schlager,schlager hits,discofox,disco fox", @"schlager hits,discofox,schlager", @"Ballermann,Oktoberfest,Karaoke", @"schlager,discofox,german",
          @"Schlager von Klassiker bis aktuell", @"German schlager, classics and new"],
        @[@"Oktoberfest", @"mug", @"oktoberfest,wiesn,wiesnhits,volksfest,festzelt,bierzelt", @"wiesn hits,oktoberfest,festzelt hits", @"Schlager,Ballermann,Après-Ski", @"schlager,volksmusik,german,party",
          @"Bierzelt-Hits für die Bank", @"beer tent hits to stand on benches to"],
        @[@"Karneval", @"theatermasks", @"karneval,fasching,fastnacht,kolle alaaf,karnevalslieder", @"karneval,kölsche lieder,karneval hits", @"Schlager,Ballermann", @"karneval,kölsch,schlager,german",
          @"Kölsche Töne und Faschingshits", @"carnival songs from Cologne and beyond"],
        @[@"Karaoke", @"music.mic.circle", @"karaoke,karaoke songs,mitsingen,mitsing songs,singalong,sing along,zum mitsingen", @"karaoke classics,sing along,mitsing hits", @"White Girl Music,90s Party,80s", @"singalong,pop,rock,throwback",
          @"Refrains, die jeder kennt", @"choruses everyone knows"],
        // Decades
        @[@"2000s Throwback", @"ipod", @"2000er,2000s,00er,00s,nuller,2000er hits,2000s hits,2000s throwback,throwback,throwbacks,2000er party,early 2000s,2000s party", @"2000er hits,2000s throwback,2000s party", @"2010s Hits,90s Party,Y2K,White Girl Music", @"2000s,pop,dance pop,throwback",
          @"die Hits der 2000er", @"the hits of the 2000s"],
        @[@"2010s Hits", @"iphone", @"2010er,2010s,10er,2010er hits,2010s hits,2010s party", @"2010er hits,2010s hits,2010s party", @"2000s Throwback,Charts,EDM", @"2010s,pop,dance pop,edm",
          @"die Hits der 2010er", @"the hits of the 2010s"],
        @[@"90s Party", @"recordingtape.circle", @"90er,90s,90er party,90s party,90er hits,90s hits,neunziger", @"90er party,90s hits,90er hits", @"Eurodance,2000s Throwback,80s", @"90s,eurodance,pop,dance",
          @"90er-Hits von Eurodance bis Boyband", @"nineties hits from Eurodance to boy bands"],
        @[@"80s", @"sunglasses", @"80er,80s,80er hits,80s hits,achtziger,eighties,80er party,80s party", @"80er hits,80s hits,80er party", @"90s Party,NDW,Synthwave,Rock Classics", @"80s,new wave,synthpop,pop",
          @"Synthies, Schulterpolster und große Refrains", @"synths, shoulder pads and huge choruses"],
        @[@"70s", @"sun.dust", @"70er,70s,siebziger,70er hits,70s hits,seventies", @"70er hits,70s hits", @"Disco,Rock Classics,Soul", @"70s,classic rock,disco,soul",
          @"von Disco bis Classic Rock", @"from disco to classic rock"],
        @[@"NDW", @"antenna.radiowaves.left.and.right", @"ndw,neue deutsche welle", @"neue deutsche welle,ndw hits", @"80s,Schlager,Synthwave", @"neue deutsche welle,german,80s,new wave",
          @"Neue Deutsche Welle von Nena bis Trio", @"German new wave from Nena to Trio"],
        @[@"Disco", @"circle.hexagongrid", @"disco,disco music,disco musik,nu disco", @"disco classics,nu disco,funk", @"House,70s,Soul", @"disco,funk,nu disco,soul",
          @"Glitzerkugel und Slap-Bass", @"mirror ball and slap bass"],
        // Moods
        @[@"Sad", @"cloud.rain", @"sad,sad songs,traurig,scheiss tag,schlechter tag,bad day,rough day,schlecht drauf,gestorben,verloren,trauer,schlecht,nicht gut,nicht gut drauf,down,traurige songs,traurige lieder,traurige musik,crying,cry,weinen,zum weinen,heulen,zum heulen,depri,deprimiert,sad music,melancholisch,melancholic,melancholie", @"sad songs,traurige lieder,crying myself to sleep", @"Heartbreak,Piano,Rainy Day,Cloud Rap", @"sad,melancholy,melancholic,emotional,heartbreak",
          @"für die Momente, in denen es raus muss", @"for when it has to come out"],
        @[@"Heartbreak", @"heart.slash", @"heartbreak,liebeskummer,breakup,break up,trennung,herzschmerz,break up songs,ex,heartbroken,schluss gemacht,schluss machen,verlassen,betrogen,fremdgegangen,cheated,dumped,broke up,single", @"heartbreak,liebeskummer,breakup songs", @"Sad,Villain Arc,Love Songs", @"heartbreak,breakup,sad,emotional,romantic",
          @"gegen und für Liebeskummer", @"against heartbreak, or for it"],
        @[@"Love Songs", @"heart", @"love songs,love,liebeslieder,ich liebe dich,i love you,liebe,romantik,dinner date,verliebt,valentinstag,valentines", @"love songs,liebeslieder,date night", @"R&B,Slow Jams,Heartbreak", @"romantic,love,soul,r&b,ballad",
          @"Liebeslieder für zwei", @"love songs for two"],
        @[@"Slow Jams", @"moon", @"slow jams,sexy,sexy songs,bedroom,sex,sex playlist,late night,late night rnb,sensual", @"slow jams,late night r&b,bedroom r&b", @"R&B,Love Songs,Soul", @"r&b,sensual,romantic,slow jam",
          @"langsamer R&B für spät abends", @"slow R&B for late at night"],
        @[@"Happy", @"face.smiling", @"happy,gute laune,good mood,glucklich,feel good,feelgood,gute laune musik,laune,bestanden,geschafft,gewonnen,heute frei,frei,wochenende,gut drauf,happy songs,glucklich sein,positiv,positive,positive vibes,lachen,freude,joy,frohlich,good vibes,motiviert,uplifting", @"gute laune,feel good,happy hits", @"Summer,Pop,Disco", @"happy,uplifting,feel-good,pop",
          @"gute Laune auf Knopfdruck", @"a good mood at the push of a button"],
        @[@"Angry", @"exclamationmark.bubble", @"angry,wutend,wut,aggressiv,aggressive,sauer,rage music,hass,frust,aggression", @"angry music,aggressive songs,wut", @"Metal,Phonk,Hard Techno,Rage", @"angry,aggressive,metal,hardcore",
          @"zum Dampf ablassen", @"to let off steam"],
        @[@"Nostalgia", @"photo.on.rectangle", @"nostalgie,nostalgia,nostalgic,nostalgisch,oldies,alte songs,alte lieder,alte hits,altes,old songs,old hits,kindheit,childhood,jugend,fruher,erinnerungen,teenager", @"nostalgia,nostalgie hits,childhood songs", @"2000s Throwback,2010s Hits,90s Party", @"nostalgic,throwback,2000s,pop",
          @"Songs, die nach früher klingen", @"songs that sound like back then"],
        // Doing things
        @[@"Gym", @"dumbbell", @"gym,workout,fitness,training,trainieren,sport,krafttraining,pump,fitnessstudio,gym music,gym musik,workout music,zum trainieren,beast mode", @"gym,workout motivation,beast mode", @"Phonk,Running,Hardstyle,Rap", @"workout,energetic,motivational,trap,hardstyle,phonk",
          @"Druck für den nächsten Satz", @"push for the next set"],
        @[@"Running", @"figure.run", @"running,laufen,joggen,jogging,run,cardio,laufmusik,marathon", @"running,laufen,cardio", @"Gym,EDM,Drum and Bass", @"energetic,running,workout,dance",
          @"Tempo, das die Beine mitnimmt", @"a pace that carries your legs"],
        @[@"Focus", @"brain.head.profile", @"focus,study,studying,lernen,schule,school,uni,mathe,lesen,reading,konzentration,arbeiten,work,arbeit,hausaufgaben,homework,concentration,deep focus,coding,programmieren,zum lernen,buro,office", @"deep focus,zum lernen,study beats", @"Lo-Fi,Piano,Ambient", @"focus,instrumental,calm,ambient,lo-fi",
          @"ruhig und ohne viel Text, damit der Kopf frei bleibt", @"calm and mostly without words, to keep your head clear"],
        @[@"Lo-Fi", @"headphones", @"lofi,lo fi,lofi beats,lo fi beats,lofi hip hop,chillhop", @"lofi beats,lofi hip hop,chillhop", @"Focus,Chill,Jazz", @"lo-fi,lo-fi beats,chillhop,instrumental",
          @"staubige Beats zum Lernen und Runterkommen", @"dusty beats to study and unwind to"],
        @[@"Chill", @"leaf", @"chill,chillen,chillig,chillout,chill out,entspannt,entspannen,entspannung,relax,relaxing,relaxen,ruhig,ruhige musik,calm,chill vibes,gemutlich,cozy,abends", @"chill vibes,chill hits,entspannt", @"Lo-Fi,Deep House,Rainy Day,Reggae", @"chill,mellow,calm,relaxed,laid-back",
          @"zum Zurücklehnen", @"to lean back to"],
        @[@"Sleep", @"bed.double", @"sleep,schlafen,einschlafen,zum einschlafen,schlaf,schlafmusik,sleeping,sleep music,mude,tired,cant sleep,schlaflos,insomnia", @"sleep,einschlafen,sleep piano", @"Ambient,Piano,Chill", @"sleep,calm,ambient,peaceful,soft",
          @"leise und langsam, bis dir die Augen zufallen", @"quiet and slow until your eyes close"],
        @[@"Ambient", @"wind", @"ambient,ambient music", @"ambient,meditation,yoga", @"Sleep,Focus,Piano", @"ambient,meditative,peaceful,calm,drone",
          @"Flächen für Ruhe, Yoga und Meditation", @"textures for quiet, yoga and meditation"],
        @[@"Night Drive", @"road.lanes", @"night drive,nachtfahrt,late night drive,late night drives,nachts fahren,nacht,night,nachts,at night,cruisen,cruising,midnight drive,night driving,nachts auto fahren,autofahrt nachts,nachts auto,auto nachts,autofahrt bei nacht,nachts autofahren,nachtliche autofahrt", @"late night drive,night drive synthwave,night drive phonk", @"Synthwave,The Weeknd Vibes,Phonk,Road Trip", @"night,driving,synthwave,retrowave,dark,atmospheric,moody,dark r&b,phonk,darkwave,synthpop",
          @"für leere Straßen bei Nacht", @"for empty roads at night"],
        @[@"Road Trip", @"car", @"road trip,roadtrip,road trips,autofahrt,auto fahren,autofahren,driving,drive,car,auto,autobahn,car songs,auto songs,lange fahrt", @"road trip songs,autofahrt,car singalong", @"Night Drive,2010s Hits,Slap House,Summer", @"road trip,driving,singalong,feel-good,pop,pop rock",
          @"Fenster runter und laut mitsingen", @"windows down and singing along"],
        @[@"The Weeknd Vibes", @"moon.circle", @"the weeknd vibes,dark r b,alt r b,alternative r b", @"dark r&b,alternative r&b,the weeknd vibes", @"Night Drive,R&B,Synthwave", @"alternative r&b,dark r&b,r&b,synthpop",
          @"dunkler R&B zwischen Synthies und Falsett", @"dark R&B between synths and falsetto"],
        @[@"Cooking", @"fork.knife", @"kochen,cooking,koche,ich koche,koch musik,backen,baking,kuche,kitchen,dinner,abendessen,essen,brunch,fruhstuck,breakfast,cafe,kaffee,coffee", @"kochen,cooking,dinner music", @"Jazz,Soul,Disco", @"jazz,soul,laid-back,bossa nova",
          @"leicht und gut gelaunt für Küche und Tisch", @"light and good-humoured for kitchen and table"],
        @[@"Cleaning", @"bubbles.and.sparkles", @"putzen,aufraumen,cleaning,haushalt,hausputz,clean,cleaning music", @"putzen,cleaning the house,hausputz", @"Happy,Disco,2000s Throwback", @"pop,dance,feel-good,throwback",
          @"damit sich der Staubsauger wie ein Mikro anfühlt", @"so the vacuum feels like a microphone"],
        @[@"Shower", @"shower", @"dusche,duschen,shower,shower songs,unter der dusche,bad", @"songs to sing in the shower,duschen,shower songs", @"Karaoke,Happy,Pop", @"singalong,pop,feel-good",
          @"Lieder mit Hall-Garantie", @"songs made for tiled echo"],
        @[@"Morning", @"sunrise", @"morning,morgen,morgens,aufstehen,wake up,aufwachen,wach werden,aufzuwachen,guten morgen musik,morgenroutine,morning routine,fruh", @"morning motivation,aufstehen,wake up happy", @"Happy,Chill,Cooking", @"uplifting,happy,pop,acoustic",
          @"sanft in den Tag, dann schneller", @"into the day gently, then faster"],
        @[@"Gaming", @"gamecontroller", @"gaming,zocken,gamer,game,gaming music,fortnite,cod,valorant,league of legends,minecraft,minecraft musik,c418,roblox,gta,zock musik,videospiele,video game music,zelda", @"gaming music,zocken,gaming edm", @"Phonk,Dubstep,EDM,Synthwave", @"edm,electronic,phonk,dubstep,video game",
          @"Energie für die nächste Runde", @"energy for the next round"],
        // Seasons and weather
        @[@"Summer", @"sun.max.fill", @"summer,sommer,sommerlich,sunny,sommerhits,summer hits,sonne", @"summer hits,sommerhits,beach vibes", @"Deep House,Reggaeton,Happy,Reggae", @"summer,tropical,dance pop,happy",
          @"Sonne zum Hören", @"sunshine to listen to"],
        @[@"Winter", @"thermometer.snowflake", @"winter,winter songs,schnee,snow,kalt", @"winter,cozy winter,winter vibes", @"Christmas,Rainy Day,Indie Folk", @"winter,cozy,acoustic,folk",
          @"warm klingen, wenn es draußen kalt ist", @"warm sounds for cold days"],
        @[@"Christmas", @"gift", @"christmas,weihnachten,weihnachtslieder,weihnachtsmusik,xmas,christmas songs,advent,weihnachts", @"weihnachten,christmas hits,christmas classics", @"Winter,Jazz,Love Songs", @"christmas,holiday",
          @"Weihnachten von Klassiker bis Wham!", @"Christmas from the classics to Wham!"],
        @[@"New Year's Eve", @"fireworks", @"silvester,new years eve,new year,neujahr,nye,silvesterparty", @"silvester party,new years eve party,silvester", @"House Party,Charts,2000s Throwback", @"party,dance,pop",
          @"rein ins neue Jahr", @"into the new year"],
        @[@"Halloween", @"moon.haze", @"halloween,gruselig,spooky,horror,creepy,grusel", @"halloween party,spooky,halloween", @"Villain Arc,Angry,Phonk", @"halloween,spooky,dark",
          @"schaurig-schön", @"spooky in a good way"],
        @[@"Rainy Day", @"cloud.drizzle", @"rainy day,regen,regentag,rain,herbst,autumn,fall,regenwetter,wenn es regnet", @"rainy day,regentag,autumn acoustic", @"Sad,Indie Folk,Lo-Fi,Jazz", @"melancholy,acoustic,mellow,cozy",
          @"für Regen am Fenster", @"for rain on the window"],
        // Guitars
        @[@"Rock", @"guitars", @"rock,rockmusik,rock music,alternative rock,rock hits,modern rock", @"rock hits,alternative rock,modern rock", @"Rock Classics,Metal,Pop Punk,Grunge", @"rock,alternative rock,modern rock",
          @"Gitarren nach vorn", @"guitars up front"],
        @[@"Rock Classics", @"guitars.fill", @"rock classics,classic rock,rock klassiker,altrock,old rock,hard rock", @"rock classics,classic rock,hard rock", @"Rock,70s,80s,Metal", @"classic rock,hard rock,rock,70s,80s",
          @"von Queen bis AC/DC", @"from Queen to AC/DC"],
        @[@"Metal", @"bolt.horizontal", @"metal,heavy metal,thrash,thrash metal,death metal,black metal,power metal", @"metal,heavy metal,metal essentials", @"Metalcore,Nu Metal,Rock Classics,Angry", @"metal,heavy metal,thrash metal,death metal",
          @"schwere Riffs in allen Härtegraden", @"heavy riffs in every grade"],
        @[@"Metalcore", @"waveform.badge.exclamationmark", @"metalcore,deathcore,post hardcore,posthardcore,modern metal", @"metalcore,modern metalcore,post-hardcore", @"Metal,Nu Metal,Pop Punk", @"metalcore,post-hardcore,deathcore",
          @"Breakdowns und klare Refrains", @"breakdowns and clean choruses"],
        @[@"Nu Metal", @"cube", @"nu metal,numetal,new metal,rap metal,linkin park vibes", @"nu metal,rap metal,nu metal classics", @"Metalcore,Rock,2000s Throwback", @"nu metal,rap metal,alternative metal",
          @"Linkin Park, Limp Bizkit und Kinder", @"Linkin Park, Limp Bizkit and children"],
        @[@"Pop Punk", @"scissors", @"pop punk", @"pop punk,emo classics,punk rock", @"Rock,Nu Metal,2000s Throwback", @"pop punk,emo,punk,skate punk",
          @"schnell, laut und mit Herz", @"fast, loud and with heart"],
        @[@"Grunge", @"eyeglasses", @"grunge,seattle,90s rock,90er rock", @"grunge,90s rock,grunge classics", @"Rock,90s Party,Shoegaze", @"grunge,alternative rock,90s",
          @"Seattle in Karohemd", @"Seattle in a flannel shirt"],
        @[@"Shoegaze", @"cloud.fog", @"shoegaze", @"shoegaze,dream pop,nu gaze", @"Indie Pop,Grunge,Ambient", @"shoegaze,dream pop,noise pop",
          @"Gitarren wie Nebel", @"guitars like fog"],
        @[@"Indie Pop", @"camera.macro", @"indie,indie pop,indiepop,bedroom pop,indie rock,alternative,alt pop,indie music", @"indie pop,bedroom pop,indie rock", @"Shoegaze,Indie Folk,Main Character", @"indie pop,bedroom pop,indie rock,alternative",
          @"kleine Bands, große Melodien", @"small bands, big melodies"],
        @[@"Indie Folk", @"tree", @"folk,indie folk", @"indie folk,acoustic,campfire", @"Rainy Day,Indie Pop,Love Songs", @"folk,indie folk,acoustic,singer-songwriter,country",
          @"Holz, Saiten und Lagerfeuer", @"wood, strings and campfire"],
        // Around the world
        @[@"Charts", @"chart.line.uptrend.xyaxis", @"charts,hits,top hits,aktuelle hits,top 50,neue hits,trending,tiktok,tiktok songs,tiktok hits,viral,aktuelle charts,radio hits,new music,neue musik,neue songs,was grade laeuft,angesagt,angesagte songs,was ist angesagt,was ist gerade angesagt,im trend,trends,trend,trendy,beliebt,beliebte songs,popular,popular songs,whats trending,whats hot,tiktok trends,aktuelle musik,aktuelle songs,neuerscheinungen,new releases,top 100,top 40,hitparade,radio", @"top hits,viral hits,tiktok hits", @"House Party,Deutschrap,2010s Hits", @"pop,dance pop,viral,hits",
          @"was gerade überall läuft", @"what is on everywhere right now"],
        @[@"Pop", @"music.note.tv", @"pop,pop music,popmusik,pop hits,pop songs,popsongs,dance pop,electropop", @"pop hits,pop rising,dance pop", @"Charts,White Girl Music,Indie Pop", @"pop,dance pop,electropop",
          @"eingängig, groß produziert, für jeden etwas", @"catchy, big and for everyone"],
        @[@"R&B", @"music.quarternote.3", @"r b,rnb,r n b,rhythm and blues,90s rnb,neo soul,90er rnb", @"r&b hits,neo soul,90s r&b", @"Soul,Slow Jams,The Weeknd Vibes", @"r&b,neo soul,contemporary r&b,soul",
          @"samtige Stimmen und tiefe Grooves", @"velvet voices and deep grooves"],
        @[@"Soul", @"music.note.house", @"soul,soul music,motown,soul musik", @"soul classics,motown,modern soul", @"R&B,Disco,Jazz", @"soul,motown,blues,gospel",
          @"Stimme, Bläser, Gefühl", @"voice, horns, feeling"],
        @[@"Jazz", @"music.note", @"jazz,jazz music,smooth jazz,jazz musik,bossa nova,swing,big band", @"jazz classics,smooth jazz,bossa nova", @"Soul,Lo-Fi,Cooking", @"jazz,smooth jazz,bossa nova,swing",
          @"von Bar bis Bebop", @"from bar to bebop"],
        @[@"Piano", @"pianokeys", @"piano,klavier,klaviermusik,piano music,instrumental,ohne gesang,ohne text,neoklassik,neo classical", @"peaceful piano,klavier,neo classical", @"Classical,Sleep,Focus", @"piano,instrumental,neo-classical,calm",
          @"nur Tasten", @"nothing but keys"],
        @[@"Classical", @"music.note.list", @"klassik,classical,klassische musik,classical music,orchester,orchestra,oper", @"classical essentials,klassik zum entspannen,orchester", @"Piano,Film Music,Focus", @"classical,orchestral,baroque,romantic era",
          @"die großen Werke", @"the great works"],
        @[@"Film Music", @"film", @"filmmusik,film music,soundtrack,soundtracks,score,epic music,epic,epische musik", @"film scores,epic soundtracks,soundtracks", @"Classical,Gaming,Main Character", @"soundtrack,score,orchestral,cinematic",
          @"Kino für die Ohren", @"cinema for your ears"],
        @[@"Latin", @"flame.circle", @"latin,latin music,latino,spanische musik,spanish music,salsa,bachata,latin pop,merengue,cumbia", @"latin hits,bachata,salsa", @"Reggaeton,Baile Funk,Summer", @"latin,latin pop,bachata,salsa,spanish",
          @"von Bachata bis Latin-Pop", @"from bachata to Latin pop"],
        @[@"Reggaeton", @"hand.thumbsup", @"reggaeton,perreo,urbano latino,dembow,bad bunny vibes", @"reggaeton,perreo,reggaeton old school", @"Latin,Baile Funk,Dancehall", @"reggaeton,urbano latino,latin,spanish",
          @"Dembow, der die Hüfte bewegt", @"dembow that moves your hips"],
        @[@"Baile Funk", @"speaker.wave.3", @"baile funk,brazilian funk,funk brasileiro,funk carioca,brasil,brazil,mandelao", @"baile funk,funk mandelão,brazilian funk", @"Phonk,Reggaeton,Jersey Club", @"baile funk,funk carioca,brazilian funk,portuguese",
          @"Funk aus den Favelas", @"funk from the favelas"],
        @[@"Afrobeats", @"globe.europe.africa", @"afrobeats,afrobeat,afro,afro beats,naija,afro pop,afropop", @"afrobeats,afrobeats hits,naija", @"Amapiano,Dancehall,Afro House", @"afrobeats,afropop,nigerian pop",
          @"Grooves aus Lagos und Accra", @"grooves from Lagos and Accra"],
        @[@"Amapiano", @"pianokeys.inverse", @"amapiano,ama piano,piano south africa", @"amapiano,amapiano grooves", @"Afrobeats,Afro House,Deep House", @"amapiano,south african house",
          @"Log Drums aus Südafrika", @"log drums from South Africa"],
        @[@"Dancehall", @"speaker.wave.2", @"dancehall,shatta,bashment,soca", @"dancehall,shatta,dancehall classics", @"Reggae,Afrobeats,Reggaeton", @"dancehall,soca,reggae",
          @"Riddims aus Jamaika", @"riddims from Jamaica"],
        @[@"Reggae", @"leaf.circle", @"reggae,bob marley vibes,roots reggae,ska,dub", @"reggae classics,roots reggae,reggae", @"Dancehall,Chill,Summer", @"reggae,roots reggae,ska,dub",
          @"Offbeat und Sonne", @"offbeat and sunshine"],
        @[@"K-Pop", @"person.3.sequence", @"kpop,k pop,korean pop,koreanische musik,bts vibes,blackpink vibes", @"k-pop hits,kpop,k-pop girl groups", @"J-Pop,Hyperpop,Charts", @"k-pop,korean,k-pop girl group,k-pop boy group",
          @"Pop aus Korea", @"pop from Korea"],
        @[@"J-Pop", @"sun.min", @"jpop,j pop,japanese,japanisch,japanische musik,city pop,citypop,vocaloid,jrock,j rock", @"j-pop hits,city pop,j-rock", @"Anime,K-Pop,Synthwave", @"j-pop,japanese,city pop,j-rock",
          @"City Pop, J-Rock und Hits aus Japan", @"city pop, J-rock and hits from Japan"],
        @[@"Anime", @"star.bubble", @"anime,anime openings,anime opening,anime songs,anime lieder,anime ost,openings,opening,weeb,otaku", @"anime openings,anime hits,anime ost", @"J-Pop,Gaming,Film Music", @"anime,j-pop,japanese,j-rock,otacore",
          @"Openings und Endings zum Mitsingen", @"openings and endings to sing along to"],
        @[@"Turkish", @"moon.stars.circle", @"turkisch,turkische musik,turkish,turkish music,turkce,turkce pop,arabesk,turkish rap,turkischer rap", @"türkçe pop,turkish hits,arabesk", @"Arabic,Deutschrap,Latin", @"turkish,turkish pop,arabesk,turkish hip hop",
          @"von Türkçe Pop bis Arabesk", @"from Türkçe pop to Arabesk"],
        @[@"Arabic", @"sparkle", @"arabisch,arabische musik,arabic,arabic music,arab,habibi,dabke,rai", @"arabic hits,habibi,arabic pop", @"Turkish,Reggaeton,Afrobeats", @"arabic,arab pop,rai,khaleeji",
          @"Hits aus der arabischen Welt", @"hits from the Arab world"],
        @[@"French Rap", @"quote.bubble", @"french rap,franzosischer rap,rap francais,franzosische musik,french,french music,chanson,franzosisch", @"rap français,french hits,chanson", @"Drill,Deutschrap,Dancehall", @"french hip hop,french,chanson,french pop",
          @"Rap und Pop aus Frankreich", @"rap and pop from France"],
        @[@"Italo", @"cup.and.saucer", @"italo,italo disco,italienische musik,italienisch,italian music,italian,italo hits,aperol", @"italo disco,italian hits,italienische hits", @"Disco,80s,Eurodance", @"italo disco,italian,italian pop",
          @"Aperol zum Hören", @"an Aperol to listen to"],
        @[@"Balkan", @"horn.blast", @"balkan,balkan musik,turbo folk,turbofolk,serbische musik,albanische musik,kosovo,jugo,balkan beats", @"balkan hits,turbo folk,balkan party", @"Turkish,House Party,Schlager", @"turbo folk,balkan,serbian,albanian pop",
          @"Bläser, Turbofolk und Hochzeitsenergie", @"brass, turbo folk and wedding energy"],
        @[@"Russian", @"snowflake.circle", @"russisch,russische musik,russian,russian music,hardbass,hard bass,slavic,russian post punk,doomer", @"russian hits,hardbass,russian post-punk", @"Balkan,Hardstyle,Synthwave", @"russian,hardbass,russian pop,post-punk",
          @"von Hardbass bis Post-Punk", @"from hardbass to post-punk"],
        @[@"Synthwave", @"sunset", @"synthwave,synth wave,retrowave,outrun,synthpop,synth pop,cyberpunk,vaporwave,new wave", @"synthwave,retrowave,darkwave", @"80s,Night Drive,Gaming", @"synthwave,retrowave,darkwave,synthpop",
          @"Neon, Synthies und Sonnenuntergang", @"neon, synths and a sunset"],
        @[@"Kids", @"teddybear", @"kinder,kinderlieder,kids,kindermusik,kids songs,baby,kindergeburtstag", @"kinderlieder,kids party,disney hits", @"Happy,Film Music,Christmas", @"children's music,kids",
          @"für die Kleinen", @"for the little ones"],
        // More moments, moods and places
        @[@"BBQ", @"frying.pan", @"grillen,grillabend,grillparty,grill musik,bbq,barbecue,wir grillen", @"bbq,grillparty,summer bbq", @"Summer,Happy,Cooking", @"feel-good,summer,pop,soul",
          @"entspannt und sonnig, während die Würstchen brutzeln", @"easy and sunny while the grill is on"],
        @[@"Birthday", @"birthday.cake", @"geburtstag,birthday,geburtstagsparty,birthday party,geburtstagsfeier,b day,bday", @"geburtstagsparty,birthday party,birthday songs", @"House Party,Karaoke,Happy", @"party,pop,dance pop,feel-good",
          @"Partyhits für den großen Tag", @"party hits for the big day"],
        @[@"Wedding", @"heart.circle.fill", @"hochzeit,wedding,hochzeitsfeier,hochzeitstanz,wedding songs,first dance,trauung", @"hochzeit party,wedding songs,first dance", @"Love Songs,Disco,House Party", @"romantic,pop,soul,dance",
          @"vom ersten Tanz bis zur vollen Tanzfläche", @"from the first dance to a full floor"],
        @[@"Date Night", @"wineglass", @"date,date night,candle light dinner,candlelight dinner,romantischer abend,romantisch,romantic,romantic dinner,wein,wine night", @"date night,romantic dinner,wine night", @"Slow Jams,Love Songs,Jazz", @"romantic,r&b,soul,smooth",
          @"warm und leise für zwei", @"warm and quiet for two"],
        @[@"Beach", @"beach.umbrella", @"strand,beach,am strand,meer,sea,ocean,pool,poolparty,pool party,urlaub,vacation,holiday,ferien,mallorca urlaub,ibiza,beach club", @"beach vibes,pool party,urlaub", @"Summer,Deep House,Reggae", @"summer,tropical house,chill,feel-good",
          @"Sonne, Meer und Sand in den Ohren", @"sun, sea and sand in your ears"],
        @[@"Travel", @"airplane", @"reisen,reise,travel,travelling,flugzeug,flug,flight,airport,zug,zugfahrt,bahn,train,bus,busfahrt,unterwegs,on the way,auf dem weg,schulweg,arbeitsweg,commute,commuting", @"travel,unterwegs,commute", @"Road Trip,Indie Folk,Chill", @"indie pop,indie folk,feel-good,travelling",
          @"für Bus, Bahn und Flieger", @"for bus, train and plane"],
        @[@"Walking", @"figure.walk", @"spazieren,spaziergang,spazieren gehen,walk,walking,gassi,gassi gehen,wandern,hiking,hike,draussen", @"walking,spaziergang,hiking", @"Indie Folk,Chill,Happy", @"indie folk,acoustic,feel-good,indie pop",
          @"im Schritttempo durch den Tag", @"through the day at a walking pace"],
        @[@"Yoga", @"figure.yoga", @"yoga,meditation,meditieren,meditate,stretching,dehnen,pilates,spa,wellness,massage,achtsamkeit,mindfulness,entspannungsmusik", @"yoga,meditation,spa music", @"Ambient,Sleep,Piano", @"ambient,meditation,calm,instrumental",
          @"ruhig atmen, langsam strecken", @"breathe calmly, stretch slowly"],
        @[@"Dance", @"figure.dance", @"tanzen,dance,dancing,zum tanzen,tanzmusik,dance music,tanzbar,tanzbares,tanzflache,dancefloor,club,clubbing,disko", @"dance hits,dancefloor,club hits", @"House Party,EDM,Disco", @"dance pop,edm,house,party",
          @"da bleibt keiner sitzen", @"nobody stays seated"],
        @[@"Festival", @"music.note.house", @"festival,festivals,festival hits,edm festival,tomorrowland,big room,mainstage,parookaville", @"festival hits,tomorrowland,big room", @"EDM,Hardstyle,House", @"edm,big room,electro house,festival",
          @"Mainstage, Drops und Hände hoch", @"main stage, drops and hands up"],
        @[@"Football", @"soccerball", @"fussball,football,soccer,em,wm,world cup,stadion,stadium,fan songs,fangesange,bundesliga,fifa,fifa songs,fifa soundtrack", @"fußball songs,fifa soundtrack,stadium anthems", @"Gym,Rock Classics,Ballermann", @"stadium,rock,anthem,pop",
          @"Stadionhymnen und Fankurve", @"stadium anthems and the stands"],
        @[@"Motivation", @"bolt.heart", @"motivierend,motivierende,selbstbewusst,confidence,confident,confidence boost,boss,hype,hype me up,hype songs,pump up,self love,selbstliebe,power", @"motivation,confidence boost,hype songs", @"Gym,Main Character,Happy", @"motivational,confident,energetic,pop rap",
          @"macht dich drei Zentimeter größer", @"makes you an inch taller"],
        @[@"Lonely", @"person.crop.circle", @"einsam,allein,alleine,lonely,alone,einsamkeit,loneliness,vermissen,ich vermisse,ich vermisse dich,i miss you,missing you,heimweh", @"lonely,songs when you miss someone,einsam", @"Sad,Heartbreak,Rainy Day", @"sad,melancholic,indie pop,ballad",
          @"für Nächte, in denen das Handy still bleibt", @"for nights when the phone stays quiet"],
        @[@"Stress Relief", @"wind", @"stress,gestresst,stressed,stressig,anstrengend,anxiety,angst,nervos,nervous,panik,uberfordert,overwhelmed,beruhigen,beruhigend,beruhigende,calm down,runterkommen,abschalten,feierabend,after work,erschopft,exhausted,kaputt", @"stress relief,calm down,feierabend", @"Chill,Ambient,Piano", @"calm,chill,acoustic,relaxing",
          @"Schultern runter, tief durchatmen", @"shoulders down, deep breath"],
        @[@"Dreamy", @"cloud", @"vertraumt,dreamy,dream pop,dreampop,traumerisch,atmospharisch,atmospheric,ethereal,spacey,space,weltraum,psychedelic,psychedelisch,tame impala", @"dreamy,dream pop,psychedelic", @"Shoegaze,Ambient,Night Drive", @"dream pop,psychedelic,indie,ethereal",
          @"zum Schweben und Aus-dem-Fenster-Schauen", @"for floating and staring out of windows"],
        @[@"Dark", @"moon.fill", @"dark,dunkel,dunkle,dunkle musik,duster,dustere,gothic,goth,dark wave,darkwave,witch house,mystisch", @"dark music,darkwave,goth", @"Phonk,Villain Arc,Metal", @"dark,darkwave,gothic,industrial",
          @"ohne Licht am schönsten", @"best with the lights off"],
        @[@"Bass Boosted", @"speaker.wave.3", @"bass,bass boosted,viel bass,fetter bass,basslastig,subwoofer,bass test,car bass", @"bass boosted,car bass,bass test", @"Slap House,Phonk,Dubstep", @"bass,slap house,trap,bass house",
          @"damit die Spiegel wackeln", @"until the mirrors shake"],
        @[@"Sped Up", @"hare", @"sped up,spedup,speed up,nightcore,sped up songs,sped up tiktok,schnelle versionen", @"sped up songs,nightcore", @"Hyperpop,Charts,Jersey Club", @"sped up,nightcore,pop,viral",
          @"bekannte Songs auf doppeltem Tempo", @"songs you know, much faster"],
        @[@"Slowed", @"tortoise", @"slowed,slowed reverb,slowed and reverb,slow reverb,slowed down,slowed songs", @"slowed + reverb,slowed songs", @"Phonk,Night Drive,Chill", @"slowed,reverb,dark,chill",
          @"verlangsamt und mit viel Hall", @"slowed down with plenty of reverb"],
        @[@"Remixes", @"arrow.triangle.2.circlepath", @"remix,remixe,remixes,mashup,mashups,edit,edits,techno remix,remix bekannter songs", @"remixes of popular songs,techno remix,mashups", @"EDM,Hypertechno,House Party", @"remix,dance,edm,house",
          @"Bekanntes neu gemischt", @"songs you know, mixed anew"],
        @[@"Acoustic", @"guitars", @"acoustic,akustik,akustisch,unplugged,acoustic covers,cover,covers,coverversionen,gitarre,guitar,lagerfeuer,campfire,singer songwriter", @"acoustic covers,akustik,campfire", @"Indie Folk,Chill,Rainy Day", @"acoustic,singer-songwriter,folk",
          @"nur Stimme und Gitarre", @"just a voice and a guitar"],
        @[@"Country", @"star.square", @"country,country music,country musik,country songs,western,cowboy,americana,line dance,country pop,morgan wallen", @"country hits,modern country,country party", @"Indie Folk,Road Trip,Rock Classics", @"country,country pop,americana",
          @"Pickup, Stiefel und Gitarre", @"trucks, boots and guitars"],
        @[@"Blues", @"music.quarternote.3", @"blues,blues rock,blues musik,delta blues", @"blues classics,blues rock", @"Soul,Jazz,Rock Classics", @"blues,blues rock,soul",
          @"zwölf Takte Gefühl", @"twelve bars of feeling"],
        @[@"Funk", @"figure.socialdance", @"funk,funky,funk music,groove,groovy,70s funk", @"funk classics,funky,funk & soul", @"Disco,Soul,70s", @"funk,soul,disco,groove",
          @"der Bass macht die Ansage", @"the bass is in charge"],
        @[@"Gospel", @"hands.sparkles", @"gospel,worship,lobpreis,christlich,christliche musik,christian,christian music,kirche,church", @"worship,gospel,lobpreis", @"Soul,Piano,Indie Folk", @"worship,gospel,christian",
          @"von Lobpreis bis Gospelchor", @"from worship to gospel choirs"],
        @[@"Musicals", @"theatermasks", @"musical songs,broadway,hamilton,wicked,musicalhits,theater,theatre,musical", @"broadway,musical hits,wicked", @"Film Music,Karaoke,Main Character", @"musical,broadway,soundtrack",
          @"Vorhang auf und mitsingen", @"curtain up and sing along"],
        @[@"Disney", @"wand.and.stars", @"disney songs,disney musik,disney music,disney hits,disney lieder,disney filme,vaiana,konig der lowen,frozen,eiskonigin", @"disney hits,disney singalong,disney lieder", @"Kids,Film Music,Musicals", @"disney,soundtrack,children's music",
          @"für alle, die nie erwachsen werden wollen", @"for everyone who won't grow up"],
        @[@"Series", @"tv", @"serien,series,serie,netflix,tv show,tv shows,stranger things,serien soundtrack,netflix soundtrack,aus serien,peaky blinders,euphoria", @"netflix soundtrack,songs from tv shows,serien", @"Film Music,Synthwave,Anime", @"soundtrack,indie,synthwave,alternative",
          @"Songs, die du aus Serien kennst", @"songs you know from the screen"],
        @[@"Punk", @"bolt.horizontal", @"punk,punk rock,punkrock,deutschpunk,skate punk,skatepunk,hardcore punk,die arzte,die toten hosen", @"punk rock,deutschpunk,skate punk", @"Pop Punk,Rock,Grunge", @"punk,punk rock,rock",
          @"drei Akkorde und viel Wut", @"three chords and a lot of anger"],
        @[@"Emo", @"heart.slash", @"emo,emo rock,emo musik,emo music,emo rap,my chemical romance,scene", @"emo hits,emo rap,emo nostalgia", @"Pop Punk,Metalcore,Sad", @"emo,pop punk,alternative rock,emo rap",
          @"schwarzer Kajal in Songform", @"black eyeliner in song form"],
        @[@"Corridos", @"music.mic", @"corridos,corridos tumbados,mexikanisch,mexikanische musik,mexican,mexican music,regional mexicano,banda,peso pluma,mariachi", @"corridos tumbados,regional mexicano", @"Latin,Reggaeton,Trap", @"corridos tumbados,regional mexican,latin",
          @"Bläser, Gitarren und große Geschichten", @"brass, guitars and tall tales"],
        @[@"Bollywood", @"sparkles.tv", @"bollywood,indisch,indische musik,indian,indian music,hindi,punjabi,punjabi songs,desi", @"bollywood hits,punjabi hits,desi party", @"Arabic,Dance,Love Songs", @"bollywood,punjabi,hindi,indian",
          @"Tanzfilm für die Ohren", @"a dance film for your ears"],
        @[@"Kurdish", @"sun.max", @"kurdisch,kurdische musik,kurdish,kurdish music,halay,kurdische lieder", @"kurdish hits,halay,kurdische musik", @"Turkish,Arabic,Balkan", @"kurdish,halay,folk",
          @"Halay bis die Beine brennen", @"halay until your legs burn"],
        @[@"Persian", @"moon.stars", @"persisch,persische musik,persian,persian music,iranisch,iranian,farsi", @"persian hits,persian party,persian pop", @"Arabic,Turkish,Kurdish", @"persian,persian pop,iranian",
          @"Pop aus und um Teheran", @"pop from and around Tehran"],
        @[@"Greek", @"building.columns", @"griechisch,griechische musik,greek,greek music,sirtaki,griechische lieder", @"greek hits,griechische musik,laika", @"Balkan,Turkish,Italo", @"greek,laika,greek pop",
          @"ein Abend in der Taverne", @"an evening at the taverna"],
        @[@"Polish", @"flag", @"polnisch,polnische musik,polish,polish music,polnischer rap,disco polo", @"polish hits,polski rap,disco polo", @"Russian,Balkan,House Party", @"polish,polish hip hop,disco polo",
          @"von Polski Rap bis Disco Polo", @"from Polish rap to disco polo"],
        @[@"Nature Sounds", @"leaf", @"naturgerausche,nature sounds,regen gerausche,regengerausche,rain sounds,white noise,weisses rauschen,meeresrauschen,ocean sounds,brown noise", @"rain sounds,white noise,nature sounds", @"Sleep,Ambient,Yoga", @"nature sounds,white noise,ambient",
          @"Regen, Wellen und Rauschen", @"rain, waves and noise"],
    ];
}

static NSArray<NSString *> *listed(NSString *text) {
    NSMutableArray<NSString *> *items = [NSMutableArray array];
    for (NSString *item in [text componentsSeparatedByString:@","]) {
        NSString *bare = [item stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (bare.length) [items addObject:bare];
    }
    return items;
}

static NSArray<NSString *> *folded(NSArray<NSString *> *items) {
    NSMutableArray<NSString *> *out = [NSMutableArray arrayWithCapacity:items.count];
    for (NSString *item in items) [out addObject:SGAIFold(item)];
    return out;
}

// For themes that are a feeling rather than a genre. People put their favourite hits into playlists of any name, so
// these say what the feeling sounds like, and what is certainly something else.
static NSDictionary<NSString *, NSArray<NSString *> *> *feelings(void) {
    NSString *loud = @"party,dance pop,edm,big room,electro house,progressive house,eurodance,house,club,schlager,reggaeton,latin pop,hardstyle,hard techno,festival,happy,feel good,upbeat,energetic,summer,workout";
    return @{
        @"Night Drive": @[(@"Nightcall - Kavinsky,Midnight City - M83,Blinding Lights - The Weeknd,After Dark - Mr.Kitty,Resonance - HOME,Sunset - The Midnight,Tick of the Clock - Chromatics,Starboy - The Weeknd,"
                          "The Perfect Girl - Mareux,Under Your Spell - Desire,Days of Thunder - The Midnight,Turbo Killer - Carpenter Brut,Tech Noir - GUNSHIP"),
                          @"party,dance pop,edm,dance,big room,electro house,progressive house,eurodance,house,club,schlager,reggaeton,latin,latin pop,pop rap,teen pop,happy,feel good,upbeat,uplifting,summer,workout,singalong"],
        @"Villain Arc": @[(@"you should see me in a crown - Billie Eilish,Gangsta - Kehlani,Paint The Town Red - Doja Cat,Seven Nation Army - The White Stripes,Heathens - Twenty One Pilots,Vigilante Shit - Taylor Swift,"
                          "Middle of the Night - Elley Duhé,Bury a Friend - Billie Eilish"), @"happy,feel good,schlager,eurodance,summer,romantic,children s music"],
        @"Rainy Day": @[@"Let Her Go - Passenger,Skinny Love - Bon Iver,Sparks - Coldplay,The Night We Met - Lord Huron,Someone Like You - Adele,Cherry Wine - Hozier,Fourth of July - Sufjan Stevens", loud],
        @"The Weeknd Vibes": @[@"The Hills - The Weeknd,Often - The Weeknd,Come and See Me - PARTYNEXTDOOR,Exchange - Bryson Tiller,Call Out My Name - The Weeknd,Pink + White - Frank Ocean,Streets - Doja Cat,Earned It - The Weeknd", loud],
        @"Sad": @[@"", loud], @"Heartbreak": @[@"", loud], @"Slow Jams": @[@"", loud], @"Chill": @[@"", @"party,big room,electro house,eurodance,schlager,hardstyle,hard techno,festival,workout"],
        @"Sleep": @[@"", loud], @"Focus": @[@"", loud], @"Lo-Fi": @[@"", loud],
    };
}

NSArray<SGAITheme *> *SGAIThemes(void) {
    static NSArray<SGAITheme *> *themes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableArray<SGAITheme *> *made = [NSMutableArray array];
        NSDictionary<NSString *, NSArray<NSString *> *> *felt = feelings();
        for (NSArray<NSString *> *row in table()) {
            SGAITheme *theme = [SGAITheme new];
            theme.name = row[0];
            NSArray<NSString *> *feeling = felt[row[0]];
            NSArray<NSString *> *songs = listed(feeling.firstObject ?: @"");
            theme.songs = songs.count ? songs : nil;
            theme.against = feeling ? folded(listed(feeling[1])) : nil;
            theme.symbol = row[1];
            NSMutableArray<NSString *> *aliases = [folded(listed(row[2])) mutableCopy];
            if (![aliases containsObject:SGAIFold(row[0])]) [aliases insertObject:SGAIFold(row[0]) atIndex:0];
            theme.aliases = aliases;
            theme.searches = listed(row[3]);
            theme.related = listed(row[4]);
            theme.words = folded(listed(row[5]));
            theme.german = row[6];
            theme.english = row[7];
            [made addObject:theme];
        }
        themes = made;
    });
    return themes;
}

SGAITheme *SGAIThemeNamed(NSString *name) {
    NSString *wanted = SGAIFold(name);
    for (SGAITheme *theme in SGAIThemes()) {
        if ([SGAIFold(theme.name) isEqualToString:wanted]) return theme;
    }
    return nil;
}

// By alias, the first theme to claim one keeping it.
static NSDictionary<NSString *, SGAITheme *> *byAlias(void) {
    static NSDictionary<NSString *, SGAITheme *> *all;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableDictionary<NSString *, SGAITheme *> *made = [NSMutableDictionary dictionary];
        // A theme's own name is its before it is anybody's alias.
        for (SGAITheme *theme in SGAIThemes()) made[SGAIFold(theme.name)] = theme;
        for (SGAITheme *theme in SGAIThemes()) {
            for (NSString *alias in theme.aliases) {
                if (!made[alias]) made[alias] = theme;
            }
        }
        all = made;
    });
    return all;
}

// The letters to change, add or take away to make one word the other, up to `most`.
NSUInteger SGAIDistance(NSString *a, NSString *b, NSUInteger most) {
    NSUInteger n = a.length, m = b.length;
    if ((n > m ? n - m : m - n) > most) return most + 1;
    if (n > 30 || m > 30) return most + 1;
    NSUInteger before[31], row[31], older[31];
    for (NSUInteger j = 0; j <= m; j++) before[j] = j;
    for (NSUInteger i = 1; i <= n; i++) {
        row[0] = i;
        NSUInteger least = i;
        for (NSUInteger j = 1; j <= m; j++) {
            unichar x = [a characterAtIndex:i - 1], y = [b characterAtIndex:j - 1];
            NSUInteger cost = MIN(MIN(before[j] + 1, row[j - 1] + 1), before[j - 1] + (x == y ? 0 : 1));
            // Two letters swapped are one slip.
            if (i > 1 && j > 1 && x == [b characterAtIndex:j - 2] && y == [a characterAtIndex:i - 2]) cost = MIN(cost, older[j - 2] + 1);
            row[j] = cost;
            least = MIN(least, cost);
        }
        if (least > most) return most + 1;
        memcpy(older, before, sizeof(older));
        memcpy(before, row, sizeof(before));
    }
    return before[m];
}

// One word or a few as a theme's name: as they stand, with a German ending off ("traurige", "sommerliche"), or, for
// a longer one, with a typing error in it.
static SGAITheme *themeCalled(NSString *run, BOOL loosely) {
    NSDictionary<NSString *, SGAITheme *> *all = byAlias();
    SGAITheme *theme = all[run];
    if (theme) return theme;
    if (run.length >= 6) {
        for (NSString *ending in @[@"es", @"er", @"en", @"em", @"e", @"s", @"n"]) {
            if (![run hasSuffix:ending]) continue;
            theme = all[[run substringToIndex:run.length - ending.length]];
            if (theme) return theme;
        }
    }
    if (!loosely || run.length < 6) return nil;
    NSUInteger most = run.length >= 10 ? 2 : 1, best = most + 1;
    for (NSString *alias in all) {
        if (alias.length < 6 || [alias characterAtIndex:0] != [run characterAtIndex:0]) continue;
        NSUInteger off = SGAIDistance(run, alias, most);
        // Of two as close the one first in the alphabet, so the answer does not depend on the dictionary's order.
        if (off < best || (off == best && off <= most && [alias compare:theme.aliases.firstObject] == NSOrderedAscending)) {
            best = off;
            theme = all[alias];
        }
    }
    return best <= most ? theme : nil;
}

NSArray<SGAITheme *> *SGAIThemesIn(NSString *words) {
    NSString *text = SGAIFold(words);
    if (!text.length) return @[];
    SGAITheme *whole = themeCalled(text, NO);
    if (whole) return @[whole];
    NSArray<NSString *> *tokens = [text componentsSeparatedByString:@" "];
    NSMutableArray<SGAITheme *> *found = [NSMutableArray array];
    NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
    // The longest runs of words first, and of two as long the later one, since the word that says what a thing is
    // comes last in both languages ("gym phonk", "sommer party"). A short word inside a longer text says too little.
    for (int loosely = 0; loosely < 2; loosely++) {
        for (NSUInteger length = MIN(tokens.count, (NSUInteger)4); length >= 1; length--) {
            for (NSUInteger start = tokens.count - length + 1; start-- > 0;) {
                NSRange range = NSMakeRange(start, length);
                if ([taken intersectsIndexesInRange:range]) continue;
                NSString *run = [[tokens subarrayWithRange:range] componentsJoinedByString:@" "];
                if (length == 1 && run.length < 3) continue;
                SGAITheme *theme = themeCalled(run, loosely);
                if (!theme) continue;
                [taken addIndexesInRange:range];
                if (![found containsObject:theme]) [found addObject:theme];
            }
        }
        if (found.count) break;
    }
    return found;
}

SGAITheme *SGAIThemeIn(NSString *words) {
    return SGAIThemesIn(words).firstObject;
}

#pragma mark - offering

// What suits the moment: by the hour first, then by the season.
static NSArray<NSString *> *namesFor(NSDateComponents *when) {
    NSMutableArray<NSString *> *names = [NSMutableArray array], *season = [NSMutableArray array];
    NSInteger hour = when.hour, weekday = when.weekday, month = when.month, day = when.day;
    // The night belongs to the day before it: one o'clock on Saturday is still Friday night.
    BOOL evening = hour >= 18 || hour < 4;
    NSInteger night = hour < 4 ? (weekday + 5) % 7 + 1 : weekday;
    BOOL out = evening && (night == 6 || night == 7);
    if (month == 12 && day <= 26) [season addObjectsFromArray:@[@"Christmas", @"Winter"]];
    if ((month == 12 && day > 26) || (month == 1 && day == 1)) [season addObjectsFromArray:@[@"New Year's Eve", @"Winter"]];
    if ((month == 1 && day > 1) || month == 2) [season addObjectsFromArray:@[@"Après-Ski", @"Winter"]];
    if (month >= 6 && month <= 8) [season addObjectsFromArray:@[@"Summer", @"Reggaeton"]];
    if (month == 9 && day >= 14) [season addObject:@"Oktoberfest"];
    if (month == 10) [season addObjectsFromArray:day >= 15 ? @[@"Halloween", @"Rainy Day"] : @[@"Rainy Day"]];
    if (month == 11) [season addObject:@"Rainy Day"];
    if (hour >= 4 && hour < 10) [names addObjectsFromArray:@[@"Morning", @"Happy"]];
    else if (hour >= 10 && hour < 18) [names addObjectsFromArray:@[@"Focus", @"Gym"]];
    else if (out) [names addObjectsFromArray:@[@"House Party", @"Pregame", @"Techno"]];
    else if (hour >= 21 || hour < 4) [names addObjectsFromArray:@[@"Night Drive", @"Slow Jams"]];
    else [names addObjectsFromArray:@[@"Chill", @"Cooking"]];
    // One of the hour, one of the season, and so on.
    NSMutableArray<NSString *> *mixed = [NSMutableArray array];
    for (NSUInteger i = 0; i < MAX(names.count, season.count); i++) {
        if (i < names.count) [mixed addObject:names[i]];
        if (i < season.count) [mixed addObject:season[i]];
    }
    return mixed;
}

// Nobody is offered Christmas in July, or children's songs out of the blue; asked for, they are there all year.
static BOOL inSeason(NSString *name, NSInteger month) {
    NSArray<NSNumber *> *months = @{@"Christmas": @[@12], @"New Year's Eve": @[@12], @"Halloween": @[@10], @"Oktoberfest": @[@9, @10], @"Après-Ski": @[@12, @1, @2, @3],
                                    @"Winter": @[@11, @12, @1, @2], @"Summer": @[@5, @6, @7, @8, @9], @"Karneval": @[@1, @2, @3, @11], @"Kids": @[]}[name];
    return !months || [months containsObject:@(month)];
}

NSArray<SGAITheme *> *SGAIThemesToOffer(NSUInteger count, NSDateComponents *when, uint32_t seed, NSSet<NSString *> *without) {
    NSMutableArray<SGAITheme *> *offered = [NSMutableArray array];
    NSMutableSet<NSString *> *taken = [NSMutableSet set];
    for (NSString *name in without) [taken addObject:SGAIFold(name)];
    void (^offer)(SGAITheme *) = ^(SGAITheme *theme) {
        NSString *key = SGAIFold(theme.name);
        if (!theme || offered.count >= count || [taken containsObject:key]) return;
        [taken addObject:key];
        [offered addObject:theme];
    };
    offer(SGAIThemeNamed(@"White Girl Music"));
    offer(SGAIThemeNamed(@"Hardtekk"));
    // At most a third by the clock, so the same evening does not always offer the same handful.
    NSUInteger before = offered.count;
    for (NSString *name in namesFor(when)) {
        if (offered.count - before >= MAX((NSUInteger)1, count / 3)) break;
        offer(SGAIThemeNamed(name));
    }
    NSMutableArray<SGAITheme *> *rest = [SGAIThemes() mutableCopy];
    uint32_t state = seed ?: 1;
    for (NSUInteger i = rest.count; i > 1; i--) {
        // xorshift, so a seed gives the same order wherever it runs.
        state ^= state << 13;
        state ^= state >> 17;
        state ^= state << 5;
        [rest exchangeObjectAtIndex:i - 1 withObjectAtIndex:state % i];
    }
    for (SGAITheme *theme in rest) {
        if (inSeason(theme.name, when.month)) offer(theme);
    }
    return offered;
}
