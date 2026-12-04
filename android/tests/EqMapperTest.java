import com.taurus.mod.audio.AudioPreset;
import com.taurus.mod.audio.EqMapper;

public final class EqMapperTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    public static void main(String[] a) {
        double[] kick = AudioPreset.BUILT_IN[7].eq15;
        check(Math.abs(EqMapper.gainAt(kick, 100) - 4) < 1e-9, "gain at a 15-band center equals the table");
        double mid = EqMapper.gainAt(kick, Math.sqrt(100.0 * 160.0));
        check(Math.abs(mid - 3.5) < 1e-6, "log-midpoint interpolates halfway (got " + mid + ")");
        check(EqMapper.gainAt(kick, 5) == kick[0] && EqMapper.gainAt(kick, 30000) == kick[14], "clamps outside the range");
        // typical 5-band Android EQ: 60, 230, 910, 3600, 14000 Hz, range -1500..1500 mB
        int[] centers = {60000, 230000, 910000, 3600000, 14000000};
        short[] lv = EqMapper.bandLevels(kick, 0, centers, -1500, 1500);
        check(lv.length == 5 && lv[0] > 200 && lv[0] < 400, "60 Hz band lifted ~3 dB (got " + lv[0] + " mB)");
        short[] loud = EqMapper.bandLevels(AudioPreset.BUILT_IN[8].eq15, 20, centers, -1500, 1500);
        check(loud[0] == 1500, "clamped to the device maximum (got " + loud[0] + ")");
        short[] quiet = EqMapper.bandLevels(kick, -5, centers, -1500, 1500);
        check(quiet[0] < lv[0] && quiet[0] > -300, "negative post gain lowers every band");
        check(AudioPreset.BUILT_IN.length == 9, "nine presets like iOS");
        System.out.println(fails == 0 ? "ALL PASSED" : fails + " FAILED");
        System.exit(fails == 0 ? 0 : 1);
    }
}
