import com.taurus.mod.lyrics.LrcLibClient;
import com.taurus.mod.lyrics.LrcParser;
import com.taurus.mod.lyrics.LyricLine;
import java.util.List;

public final class LyricsTest {
    static int failures = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) failures++;
    }

    public static void main(String[] args) {
        List<LyricLine> l = LrcParser.parse("[ar:Someone]\n[00:12.34] Hello\n[01:02.5][00:01.000]Multi\n[bad]x\n\n[00:05]Plain");
        check(l.size() == 4, "parses 4 timed lines, skips tags/garbage (got " + l.size() + ")");
        check(l.get(0).startMs == 1000 && l.get(0).text.equals("Multi"), "sorted, multi-stamp line first");
        check(l.get(1).startMs == 5000, "mm:ss without fraction");
        check(l.get(2).startMs == 12340 && l.get(2).text.equals("Hello"), "mm:ss.xx -> ms");
        check(l.get(3).startMs == 62500, "mm:ss.x -> 500ms");
        check(LrcParser.parse(null).isEmpty(), "null input");

        if (args.length > 0 && args[0].equals("--live")) {
            List<LyricLine> live = LrcLibClient.fetchSynced("Daft Punk", "One More Time", "Discovery", 320);
            check(live.size() > 20, "live LRCLIB returns synced lines (got " + live.size() + ")");
            check(!live.isEmpty() && live.get(0).startMs >= 0, "first live line has a timestamp");
            check(LrcLibClient.fetchSynced("zzzz nobody", "zzzz nothing", null, 0).isEmpty(), "unknown track -> empty");
        }
        System.out.println(failures == 0 ? "ALL PASSED" : failures + " FAILED");
        System.exit(failures == 0 ? 0 : 1);
    }
}
