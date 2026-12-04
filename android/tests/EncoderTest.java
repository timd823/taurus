import com.taurus.mod.lyrics.LyricLine;
import com.taurus.mod.lyrics.SpotifyLyricsEncoder;
import java.util.ArrayList;
import java.util.List;

// Independent wire-format reader: decodes the encoder's bytes and checks the field layout.
public final class EncoderTest {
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

    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    public static void main(String[] a) throws Exception {
        List<LyricLine> lines = new ArrayList<LyricLine>();
        lines.add(new LyricLine(1000, "Hello wörld"));
        lines.add(new LyricLine(300000, "Bye"));
        byte[] wrapper = SpotifyLyricsEncoder.encode(lines, 400000);

        buf = wrapper;
        pos = 0;
        long tag = varint();
        check(tag == (1 << 3 | 2), "wrapper field 1 (lyrics) length-delimited");
        int len = (int) varint();
        check(pos + len == wrapper.length, "lyrics length covers rest");
        int end = pos + len;
        int lineCount = 0;
        long syncType = -1;
        String provider = null;
        long[] starts = new long[2], ends = new long[2];
        String[] words = new String[2];
        while (pos < end) {
            tag = varint();
            int field = (int) (tag >> 3), wt = (int) (tag & 7);
            if (field == 1 && wt == 0) {
                syncType = varint();
            } else if (wt == 2) {
                int l = (int) varint();
                int sub = pos;
                pos += l;
                if (field == 2) {
                    int save = pos;
                    pos = sub;
                    while (pos < save) {
                        long t = varint();
                        int f = (int) (t >> 3);
                        if (f == 1) starts[lineCount] = varint();
                        else if (f == 2) ends[lineCount] = varint();
                        else if (f == 3) {
                            int wl = (int) varint();
                            words[lineCount] = new String(buf, pos, wl, "UTF-8");
                            pos += wl;
                        }
                    }
                    lineCount++;
                } else if (field == 4) {
                    provider = new String(buf, sub, l, "UTF-8");
                }
            }
        }
        check(syncType == 1, "syncType LINE_SYNCED = 1");
        check(lineCount == 2, "two lines");
        check(starts[0] == 1000 && ends[0] == 300000 && words[0].equals("Hello wörld"), "line 1 times and UTF-8 words");
        check(starts[1] == 300000 && ends[1] == 400000 && words[1].equals("Bye"), "last line ends at track duration");
        check(provider != null && provider.contains("LRCLIB"), "provider display name present");
        System.out.println(fails == 0 ? "ALL PASSED" : fails + " FAILED");
        System.exit(fails == 0 ? 0 : 1);
    }
}
