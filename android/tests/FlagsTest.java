import com.taurus.mod.flags.Flags;
import java.util.HashMap;
import java.util.Map;

public final class FlagsTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    /** Behaves like Spotify's parser after patch_flags.py: the hook first, then its own answer. */
    public static final class Parser {
        final Map<String, Boolean> server = new HashMap<String, Boolean>();

        public boolean c(String key, boolean inCodeDefault) {
            Flags.parser = this;
            Map gate = Flags.gate;
            if (gate != null) {
                Object forced = gate.put(key, inCodeDefault ? Boolean.TRUE : Boolean.FALSE);
                if (forced != null) return ((Boolean) forced).booleanValue();
            }
            Boolean v = server.get(key);
            return v != null ? v : inCodeDefault;
        }
    }

    public static void main(String[] a) {
        Map<String, Object> stored = new HashMap<String, Object>();
        stored.put("flag.labs:snake", Boolean.TRUE);
        stored.put("flag.android-libs-marquee:enable_marquee", Boolean.TRUE);
        stored.put("ad_block", Boolean.TRUE);
        Flags.install(stored, true, true);

        Parser p = new Parser();
        p.server.put("android-libs-marquee:enable_marquee", true);
        p.server.put("labs:snake", false);
        p.server.put("other:thing", true);

        check(!p.c("android-libs-marquee:enable_marquee", true), "Ad Block forces the marquee off, over the user's choice");
        check(!p.c("pigeon-upsell:should_show_pigeon_upsell", true), "Hide upsells forces an upsell flag off");
        check(p.c("labs:snake", false), "the user's forced value wins over the server's");
        check(p.c("other:thing", false), "untouched flags keep the server's value");
        check(!p.c("unset:flag", false), "unset flags keep the in-code default");

        check(Flags.seen().contains("unset:flag") && Flags.seen().size() == 5, "every asked flag is listed");
        check(Boolean.FALSE.equals(Flags.inCodeDefault("unset:flag")), "the in-code default is recorded");
        check(Boolean.TRUE.equals(Flags.live("android-libs-marquee:enable_marquee")), "live value ignores the forcing");
        check(Boolean.FALSE.equals(Flags.live("labs:snake")), "live value of a server-set flag");
        check(Flags.live("unset:flag") == null, "a flag the server doesn't set has no live value");
        check(Flags.forcedBySwitches("android-libs-marquee:enable_marquee", true, false) == Boolean.FALSE
                && Flags.forcedBySwitches("android-libs-marquee:enable_marquee", false, true) == null, "locks follow the switches");

        Flags.install(stored, false, false);
        check(p.c("android-libs-marquee:enable_marquee", false), "switches off: the user's choice applies");
        if (fails > 0) throw new AssertionError(fails + " failed");
    }
}
