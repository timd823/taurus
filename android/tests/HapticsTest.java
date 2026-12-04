import com.taurus.mod.haptics.BeatDetector;
import com.taurus.mod.haptics.ControlHaptics;

public final class HapticsTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    // An FFT frame of 1024 bytes at 44.1 kHz with `bass` in the 40-150 Hz bins and `high` above.
    static byte[] frame(int bass, int high) {
        byte[] f = new byte[1024];
        double binHz = 44100.0 / 1024;
        for (int k = 1; k < 512; k++) {
            double hz = k * binHz;
            int v = hz >= 40 && hz <= 150 ? bass : high;
            f[2 * k] = (byte) v;
            f[2 * k + 1] = (byte) (v / 2);
        }
        return f;
    }

    public static void main(String[] a) {
        // Vibration on controls: a player command right after a lifted finger ticks once.
        check(ControlHaptics.commandTicks(10_100, 10_000, -5_000), "command 100 ms after a tap ticks");
        check(!ControlHaptics.commandTicks(10_900, 10_000, -5_000), "command 900 ms after a tap is not the tap's");
        check(!ControlHaptics.commandTicks(10_100, 10_000, 10_020), "the tap already ticked: no second tick");
        check(!ControlHaptics.commandTicks(10_000, 12_000, -5_000), "command before any tap (Bluetooth): silent");
        check(ControlHaptics.commandTicks(20_050, 20_000, 10_020), "the next tap ticks again");
        BeatDetector d = new BeatDetector();
        long t = 0;
        int hits = 0;
        for (int i = 0; i < 20; i++, t += 50) if (d.hit(frame(8, 8), 44100, t) > 0) hits++;
        check(hits == 0, "steady bass: no hits");
        double kick = d.hit(frame(60, 8), 44100, t);
        check(kick > 0 && kick <= 1, "a kick is a hit (" + kick + ")");
        t += 50;
        check(d.hit(frame(60, 8), 44100, t) == 0, "no second hit inside the gap");
        BeatDetector e = new BeatDetector();
        t = 0;
        for (int i = 0; i < 20; i++, t += 50) e.hit(frame(8, 8), 44100, t);
        check(e.hit(frame(8, 90), 44100, t) == 0, "a loud hi-hat is not a kick");
        BeatDetector q = new BeatDetector();
        check(q.hit(new byte[1024], 44100, 0) == 0 && q.hit(new byte[1024], 44100, 500) == 0, "silence: no hits");
        if (fails > 0) {
            System.out.println(fails + " FAILED");
            System.exit(1);
        }
        System.out.println("all passed");
    }
}
