import com.taurus.mod.json.Json;
import com.taurus.mod.lyrics.Lyrics;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.lyrics.SpotifyLyricsEncoder;
import java.lang.reflect.Method;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

public final class LyricsSourcesTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    static Object call(String cls, String method, Class<?> type, Object arg) throws Exception {
        Method m = Class.forName(cls).getDeclaredMethod(method, type);
        m.setAccessible(true);
        return m.invoke(null, arg);
    }

    // --- a tiny protobuf reader for the encoder's output ----------------------------------------
    static byte[] buf;
    static int pos;

    static long varint() {
        long v = 0;
        int shift = 0;
        while (true) {
            int b = buf[pos++] & 0xff;
            v |= (long) (b & 0x7f) << shift;
            if ((b & 0x80) == 0) return v;
            shift += 7;
        }
    }

    /** field -> list of values (Long or byte[]) */
    static java.util.Map<Integer, List<Object>> fields(byte[] data) {
        byte[] saved = buf;
        int savedPos = pos;
        buf = data;
        pos = 0;
        java.util.Map<Integer, List<Object>> m = new java.util.HashMap<Integer, List<Object>>();
        while (pos < buf.length) {
            long tag = varint();
            int field = (int) (tag >>> 3);
            Object v;
            if ((tag & 7) == 0) {
                v = varint();
            } else {
                int len = (int) varint();
                v = Arrays.copyOfRange(buf, pos, pos + len);
                pos += len;
            }
            if (!m.containsKey(field)) m.put(field, new ArrayList<Object>());
            m.get(field).add(v);
        }
        buf = saved;
        pos = savedPos;
        return m;
    }

    public static void main(String[] a) throws Exception {
        // Musixmatch richsync: words joined across entries until a space entry, a long gap gets a ♪ line
        String richsync = "[{\"ts\":1.0,\"te\":3.0,\"x\":\"Hello world\",\"l\":[{\"c\":\"Hel\",\"o\":0},{\"c\":\"lo\",\"o\":0.2},"
                + "{\"c\":\" \",\"o\":0.5},{\"c\":\"world\",\"o\":0.6},{\"c\":\",\",\"o\":1.1}]},"
                + "{\"ts\":10.0,\"te\":11.0,\"x\":\"我爱\",\"l\":[{\"c\":\"我\",\"o\":0},{\"c\":\"爱\",\"o\":0.4}]}]";
        Lyrics r = (Lyrics) call("com.taurus.mod.lyrics.MusixmatchClient", "fromRichsync", Object.class, Json.parse(richsync));
        check(r != null && r.wordTimed && r.synced, "richsync is word timed");
        check(r.lines.size() == 3 && r.lines.get(1).text.equals("♪"), "a 7 s gap gets a break line");
        Lyrics.Line first = r.lines.get(0);
        check(first.words.size() == 2 && first.words.get(0).text.equals("Hello") && first.words.get(1).text.equals("world,"),
                "pieces between spaces are one word (" + first.text + ")");
        check(first.words.get(0).start == 1000 && first.words.get(0).end == 1600 && first.words.get(1).start == 1600, "a word lasts until the next starts, as on iOS");
        Lyrics.Line cjk = r.lines.get(2);
        check(cjk.words.size() == 2 && cjk.words.get(1).joined && cjk.text.equals("我爱"), "CJK syllables stand alone, unspaced");

        // Musixmatch subtitles: the last entry only marks the end
        String subs = "[{\"text\":\"One\",\"time\":{\"total\":1.5}},{\"text\":\"\",\"time\":{\"total\":4}},"
                + "{\"text\":\"Two\",\"time\":{\"total\":6}},{\"text\":\"\",\"time\":{\"total\":9}}]";
        Lyrics s = (Lyrics) call("com.taurus.mod.lyrics.MusixmatchClient", "fromSubtitles", Object.class, Json.parse(subs));
        check(s != null && s.synced && !s.wordTimed && s.lines.size() == 3, "subtitles are line timed");
        check(s.lines.get(1).text.equals("♪") && s.lines.get(2).end == 9000, "empty subtitle is a break, last marks the end");

        // NetEase yrc
        String yrc = "{\"t\":0,\"c\":[{\"tx\":\"credits\"}]}\n[43060,3600](43060,120,0)To (43180,330,0)sei(43510,200,0)ze (43710,420,0)all\n";
        Lyrics y = (Lyrics) call("com.taurus.mod.lyrics.NetEaseClient", "fromYrc", String.class, yrc);
        check(y != null && y.lines.size() == 1, "yrc line read, JSON credit line skipped");
        check(y.lines.get(0).text.equals("To seize all") && y.lines.get(0).words.size() == 3, "yrc pieces run on until a space (" + y.lines.get(0).text + ")");
        check(y.lines.get(0).words.get(1).start == 43180 && y.lines.get(0).words.get(1).end == 43710, "yrc word spans its pieces");

        // Encoder: syllables tile the text
        byte[] bytes = SpotifyLyricsEncoder.encode(r, Arrays.asList("Hallo Welt", "♪", "Ich liebe"), "de");
        java.util.Map<Integer, List<Object>> wrapper = fields(bytes);
        java.util.Map<Integer, List<Object>> lyrics = fields((byte[]) wrapper.get(1).get(0));
        check(((Long) lyrics.get(1).get(0)) == 2, "syncType SYLLABLE_SYNCED");
        java.util.Map<Integer, List<Object>> line = fields((byte[]) lyrics.get(2).get(0));
        String text = new String((byte[]) line.get(3).get(0), "UTF-8");
        long chars = 0;
        for (Object o : line.get(4)) chars += (Long) fields((byte[]) o).get(3).get(0);
        check(text.equals("Hello world,") && chars == text.length(), "syllables add up to the line (" + chars + "/" + text.length() + ")");
        java.util.Map<Integer, List<Object>> tr = fields((byte[]) lyrics.get(5).get(0));
        check(tr.get(2).size() == 3 && new String((byte[]) tr.get(2).get(0), "UTF-8").equals("Hallo Welt"), "translation lines");
        java.util.Map<Integer, List<Object>> provider = fields((byte[]) lyrics.get(4).get(0));
        check(new String((byte[]) provider.get(3).get(0), "UTF-8").equals("Musixmatch"), "provider display name");

        // Line-timed encoding keeps syncType 1 and no syllables
        java.util.Map<Integer, List<Object>> plain = fields((byte[]) fields(SpotifyLyricsEncoder.encode(s, null, null)).get(1).get(0));
        check(((Long) plain.get(1).get(0)) == 1 && !fields((byte[]) plain.get(2).get(0)).containsKey(4), "line timed: no sync data");

        // Order spec
        List<String[]> order = LyricsSources.parse("lrclib,-musixmatch,bogus");
        // Missing sources join in the default order (LyricsSources.ALL), after the stored ones.
        check(order.size() == LyricsSources.ALL.size() && order.get(0)[0].equals("lrclib") && order.get(1)[1].equals("0")
                && order.get(2)[0].equals(LyricsSources.SPICY), "order: kept, switched off, unknown dropped, missing added");
        check(LyricsSources.format(order).startsWith("lrclib,-musixmatch,spicylyrics,binilyrics,unison,netease"), "order round trip");

        // Gemini: request body is JSON, the reply's array is read only when its length fits
        Method body = Class.forName("com.taurus.mod.lyrics.Translator").getDeclaredMethod("body", List.class, String.class, boolean.class);
        body.setAccessible(true);
        String req = (String) body.invoke(null, Arrays.asList("Hello \"world\"", ""), "de", true);
        Object parsedReq = Json.parse(req);
        String prompt = Json.str(parsedReq, "contents", "0", "parts", "0", "text");
        check(prompt != null && prompt.contains("into German") && prompt.contains("exactly 2 strings"), "gemini prompt names the language and count");
        check("low".equals(Json.str(parsedReq, "generationConfig", "thinkingConfig", "thinkingLevel")), "gemini thinking low");
        Method read = Class.forName("com.taurus.mod.lyrics.Translator").getDeclaredMethod("read", String.class, int.class);
        read.setAccessible(true);
        String reply = "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"[\\\"Hallo\\\",\\\"\\\"]\"}]},\"finishReason\":\"STOP\"}]}";
        Object two = read.invoke(null, reply, 2);
        check(two instanceof List && ((List<?>) two).get(0).equals("Hallo"), "gemini reply read");
        check(read.invoke(null, reply, 3) == null, "gemini reply with the wrong count refused");

        // translation carrier
        java.util.Map<Integer, List<Object>> carrier = fields((byte[]) fields(SpotifyLyricsEncoder.translationOnly(Arrays.asList("a", "b"), "de")).get(1).get(0));
        check(carrier.size() == 1 && carrier.containsKey(5), "translation carrier holds only field 5");

        if (fails > 0) {
            System.out.println(fails + " FAILED");
            System.exit(1);
        }
        System.out.println("all passed");
    }
}
