import com.taurus.mod.lyrics.Lyrics;
import com.taurus.mod.lyrics.SpotifyLyricsEncoder;
import java.util.ArrayList;
import java.util.Arrays;
import java.util.List;

// Decodes encodeV2's bytes with an independent reader and checks ColorLyricsResponse's layout.
public final class EncoderV2Test {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    /** One field: number, wire type, varint value or bytes. */
    static final class F {
        int n, type;
        long v;
        byte[] b;
    }

    static List<F> fields(byte[] buf) {
        List<F> out = new ArrayList<F>();
        int[] pos = {0};
        while (pos[0] < buf.length) {
            long tag = varint(buf, pos);
            F f = new F();
            f.n = (int) (tag >>> 3);
            f.type = (int) (tag & 7);
            if (f.type == 0) {
                f.v = varint(buf, pos);
            } else if (f.type == 2) {
                int len = (int) varint(buf, pos);
                f.b = Arrays.copyOfRange(buf, pos[0], pos[0] + len);
                pos[0] += len;
            } else {
                throw new IllegalStateException("wire type " + f.type);
            }
            out.add(f);
        }
        return out;
    }

    static long varint(byte[] buf, int[] pos) {
        long v = 0;
        int shift = 0;
        while (true) {
            int b = buf[pos[0]++] & 0xff;
            v |= (long) (b & 0x7f) << shift;
            if ((b & 0x80) == 0) return v;
            shift += 7;
        }
    }

    static List<F> all(List<F> fs, int n) {
        List<F> out = new ArrayList<F>();
        for (F f : fs) if (f.n == n) out.add(f);
        return out;
    }

    static F one(List<F> fs, int n) {
        List<F> a = all(fs, n);
        return a.size() == 1 ? a.get(0) : null;
    }

    static String str(F f) throws Exception {
        return new String(f.b, "UTF-8");
    }

    public static void main(String[] a) throws Exception {
        List<Lyrics.Word> words = new ArrayList<Lyrics.Word>();
        words.add(new Lyrics.Word(1000, 1400, "Hello", false));
        words.add(new Lyrics.Word(1400, 2000, "wörld", false));
        List<Lyrics.Line> lines = new ArrayList<Lyrics.Line>();
        lines.add(new Lyrics.Line(1000, 2000, null, words));
        lines.add(new Lyrics.Line(3000, 4000, "Bye", null));
        Lyrics l = new Lyrics(lines, true, true, "binilyrics", "BiniLyrics");
        byte[] bytes = SpotifyLyricsEncoder.encodeV2(l, Arrays.asList("Hallo Welt", "Tschüss"), "de", null);

        List<F> color = fields(bytes);
        check(one(color, 1) != null && one(color, 1).type == 2, "color.1 lyrics message");
        check(one(color, 2) != null, "color.2 colors message");
        List<F> colors = fields(one(color, 2).b);
        check((int) one(colors, 1).v == 0xFF4E4E4E, "colors.1 background as int32");
        check((int) one(colors, 3).v == 0xFFFFFFFF, "colors.3 highlight white");

        List<F> lyrics = fields(one(color, 1).b);
        check(one(lyrics, 1).v == 2, "lyrics.1 syncType SYLLABLE_SYNCED");
        check(all(lyrics, 2).size() == 2, "lyrics.2 two lines");
        check(str(one(lyrics, 3)).equals("binilyrics"), "lyrics.3 provider");
        check(str(one(lyrics, 5)).equals("BiniLyrics"), "lyrics.5 provider display name");

        List<F> line = fields(all(lyrics, 2).get(0).b);
        check(one(line, 1).v == 1000, "line.1 startTimeMs");
        check(str(one(line, 2)).equals("Hello wörld"), "line.2 words");
        List<F> syl = all(line, 3);
        check(syl.size() == 2, "line.3 one syllable per word");
        List<F> s0 = fields(syl.get(0).b);
        List<F> s1 = fields(syl.get(1).b);
        check(one(s0, 1).v == 1000 && one(s0, 3).v == 1400, "syllable start 1 / end 3");
        check(one(s0, 2).v == 6 && one(s1, 2).v == 5, "syllable numChars tile the text (space with the first)");

        F alt = one(lyrics, 9);
        check(alt != null, "lyrics.9 alternative (translation)");
        List<F> af = fields(alt.b);
        check(str(one(af, 1)).equals("de") && all(af, 2).size() == 2, "alternative language and one line per line");

        List<F> trOnly = fields(fields(SpotifyLyricsEncoder.translationOnlyV2(Arrays.asList("x"), "de")).get(0).b);
        check(one(trOnly, 9) != null && one(trOnly, 2) == null, "translation-only carrier holds just the alternative");

        if (fails > 0) {
            System.out.println(fails + " FAILED");
            System.exit(1);
        }
        System.out.println("all passed");
    }
}
