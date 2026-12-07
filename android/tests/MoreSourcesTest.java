import com.taurus.mod.json.Json;
import com.taurus.mod.lyrics.Lyrics;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.lyrics.Match;
import com.taurus.mod.lyrics.Ttml;
import java.lang.reflect.Method;
import java.util.List;

/** The sources ported from iOS: TTML, KuGou's KRC text, Spicy Lyrics' JSON, the matching, the order. */
public final class MoreSourcesTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    static Object call(String method, Class<?> type, Object arg) throws Exception {
        Method m = Class.forName("com.taurus.mod.lyrics.MoreSources").getDeclaredMethod(method, type);
        m.setAccessible(true);
        return m.invoke(null, arg);
    }

    public static void main(String[] args) throws Exception {
        // TTML: words with spaces between, syllables flush, backing vocals left out, a line-timed <p>.
        String ttml = "<tt xmlns=\"http://www.w3.org/ns/ttml\" itunes:timing=\"Word\"><head><metadata><iTunesMetadata>"
                + "<translations><translation xml:lang=\"en\"><text for=\"L1\">Never read</text></translation></translations>"
                + "</iTunesMetadata></metadata></head><body><div>"
                + "<p begin=\"0:13.148\" end=\"0:15.705\" itunes:key=\"L1\" ttm:agent=\"v1\">"
                + "<span begin=\"0:13.148\" end=\"0:13.385\">You</span> <span begin=\"0:13.385\" end=\"0:13.900\">cal</span>"
                + "<span begin=\"0:13.900\" end=\"0:14.200\">led</span>"
                + "<span ttm:role=\"x-bg\"><span begin=\"0:15.083\" end=\"0:15.401\">(Aye)</span></span></p>"
                + "<p begin=\"20.5\" end=\"22\">A plain &amp; simple line</p>"
                + "</div></body></tt>";
        List<Lyrics.Line> lines = Ttml.lines(ttml);
        check(lines != null && lines.size() == 2, "ttml: two lines from the body, none from the head");
        Lyrics.Line first = lines.get(0);
        check(first.start == 13148 && first.end == 15705, "ttml: the line keeps the <p>'s begin and end");
        check(first.words.size() == 3, "ttml: backing vocals left out (" + first.words.size() + " words)");
        check("You called".equals(first.text), "ttml: flush spans are one word: " + first.text);
        check(first.words.get(2).joined && !first.words.get(1).joined, "ttml: the flush syllable is joined");
        check("A plain & simple line".equals(lines.get(1).text) && lines.get(1).start == 20500, "ttml: a line-timed <p>");
        check(Ttml.wordTimed(ttml, lines), "ttml: word timed");

        // KRC: pieces timed from the line's start.
        Lyrics krc = (Lyrics) call("krcText", String.class,
                "[id:$00000000]\n[1000,2000]<0,300,0>Hello <300,400,0>wor<700,500,0>ld\n[4000,1000]<0,500,0>你<500,500,0>好\n");
        check(krc != null && krc.lines.size() == 2, "krc: two lines");
        check(krc.lines.get(0).words.get(1).start == 1300 && "Hello world".equals(krc.lines.get(0).text),
                "krc: offsets from the line's start, syllables joined: " + krc.lines.get(0).text);
        check(krc.wordTimed && LyricsSources.KUGOU.equals(krc.source), "krc: word timed, from KuGou");
        check("你好".equals(krc.lines.get(1).text), "krc: CJK syllables run together: " + krc.lines.get(1).text);

        // Spicy Lyrics: syllables, IsPartOfWord, the credit.
        Object spicy = Json.parse("{\"Body\":{\"Type\":\"Syllable\",\"source\":\"spicy_lyrics\","
                + "\"UploadAttribution\":{\"Maker\":{\"username\":\"ana\"},\"Uploader\":{\"username\":\"ben\"}},"
                + "\"Content\":[{\"Lead\":{\"StartTime\":1.0,\"EndTime\":2.5,\"Syllables\":["
                + "{\"Text\":\"Hel\",\"StartTime\":1.0,\"EndTime\":1.2,\"IsPartOfWord\":true},"
                + "{\"Text\":\"lo\",\"StartTime\":1.2,\"EndTime\":1.5,\"IsPartOfWord\":false},"
                + "{\"Text\":\"there\",\"StartTime\":1.6,\"EndTime\":2.5}]}}]}}");
        Lyrics s = (Lyrics) call("spicyResult", Object.class, spicy);
        check(s != null && s.lines.size() == 1 && "Hello there".equals(s.lines.get(0).text), "spicy: syllables into words");
        check(s.wordTimed && s.lines.get(0).start == 1000 && s.lines.get(0).end == 2500, "spicy: timed by the lead");
        check("Spicy Lyrics, synced by ana, uploaded by ben".equals(s.sourceName), "spicy: credit " + s.sourceName);
        Object line = Json.parse("{\"Body\":{\"Type\":\"Line\",\"source\":\"apple_music\",\"Content\":["
                + "{\"Text\":\"One\",\"StartTime\":1,\"EndTime\":2},{\"Text\":\"♪\",\"StartTime\":2,\"EndTime\":3},"
                + "{\"Text\":\"Two\",\"StartTime\":3,\"EndTime\":4}]}}");
        Lyrics l = (Lyrics) call("spicyResult", Object.class, line);
        check(l != null && l.lines.size() == 2 && l.synced && !l.wordTimed, "spicy: line sync, breaks left out");
        check("Apple Music via Spicy Lyrics".equals(l.sourceName), "spicy: catalog credit");

        // Matching.
        check(Match.sameArtist("Taylor Swift", "Taylor Swift feat. Ed Sheeran"), "match: lead artist");
        check(Match.key("Don't Stop (Remix)").equals("dontstopremix"), "match: key");
        check(!Match.sameArtist("Someone Else", "Taylor Swift"), "match: another artist");

        // The order: iOS's default, and an old stored order keeps its sources and gains the new ones.
        List<String[]> order = LyricsSources.parse(null);
        check(order.size() == 8 && LyricsSources.SPICY.equals(order.get(0)[0])
                && LyricsSources.KUGOU.equals(order.get(7)[0]), "order: iOS's default, eight sources");
        List<String[]> old = LyricsSources.parse("musixmatch,-netease,lrclib");
        check("musixmatch".equals(old.get(0)[0]) && "0".equals(old.get(1)[1]) && old.size() == 8,
                "order: a stored order is kept and the new sources join it");

        // The encoder's options: the general delay and simulated word timing, as on iOS.
        java.util.List<Lyrics.Line> plain = new java.util.ArrayList<Lyrics.Line>();
        plain.add(new Lyrics.Line(1000, 3000, "Hello big world", null));
        Lyrics lineSynced = new Lyrics(plain, true, false, "lrclib", "LRCLIB");
        Method prep = Class.forName("com.taurus.mod.lyrics.SpotifyLyricsEncoder")
                .getDeclaredMethod("prepare", Lyrics.class, long.class, boolean.class);
        prep.setAccessible(true);
        Lyrics same = (Lyrics) prep.invoke(null, lineSynced, 0L, false);
        check(same == lineSynced, "encoder: nothing asked, nothing changed");
        Lyrics later = (Lyrics) prep.invoke(null, lineSynced, 250L, false);
        check(later.lines.get(0).start == 1250 && later.lines.get(0).end == 3250 && !later.wordTimed, "encoder: the delay");
        Lyrics swept = (Lyrics) prep.invoke(null, lineSynced, 0L, true);
        Lyrics.Line sw = swept.lines.get(0);
        check(swept.wordTimed && sw.words.size() == 3 && "Hello big world".equals(sw.text), "encoder: simulated words");
        check(sw.words.get(0).start == 1000 && sw.words.get(2).end == 3000
                && sw.words.get(1).start == sw.words.get(0).end, "encoder: the words tile the line");
        check(sw.words.get(0).end - sw.words.get(0).start > sw.words.get(1).end - sw.words.get(1).start,
                "encoder: a longer word gets longer");

        if (fails > 0) {
            System.out.println(fails + " FAILED");
            System.exit(1);
        }
        System.out.println("all passed");
    }
}
