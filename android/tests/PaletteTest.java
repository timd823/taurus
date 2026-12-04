import com.taurus.mod.look.Palette;

public final class PaletteTest {
    static int fails = 0;

    static void check(boolean ok, String what) {
        System.out.println((ok ? "PASS " : "FAIL ") + what);
        if (!ok) fails++;
    }

    // A Res_value of a colour type (0x1c: #AARRGGBB), little endian, behind some unrelated bytes.
    static byte[] table(int... colours) {
        byte[] t = new byte[4 + colours.length * 16];
        for (int i = 0; i < colours.length; i++) {
            int at = 4 + i * 16 + 8;
            t[at] = 8;
            t[at + 3] = 0x1c;
            for (int b = 0; b < 4; b++) t[at + 4 + b] = (byte) (colours[i] >>> (8 * b));
        }
        return t;
    }

    static int colourAt(byte[] t, int index) {
        int at = 4 + index * 16 + 12;
        return (t[at] & 0xFF) | (t[at + 1] & 0xFF) << 8 | (t[at + 2] & 0xFF) << 16 | (t[at + 3] & 0xFF) << 24;
    }

    public static void main(String[] a) {
        check(Palette.map(0xff121212, true, -1) == 0xff000000, "#121212 turns black");
        check(Palette.map(0x80121212, true, -1) == 0x80000000, "alpha is kept");
        check(Palette.map(0xff191919, true, -1) == 0xff000000, "#191919 is still in the AMOLED range");
        check(Palette.map(0xff1f1f1f, true, -1) == 0xff1f1f1f, "#1F1F1F stays, as on iOS");
        check(Palette.map(0xff020202, true, -1) == 0xff020202, "near black is left alone");
        check(Palette.map(0xff121212, false, -1) == 0xff121212, "AMOLED off: grey stays");
        check(Palette.map(0xff1ed760, false, 0x0a84ff) == 0xff0a84ff, "green turns the accent");
        check(Palette.map(0x661db954, true, 0xffffff) == 0x66ffffff, "the other green too, alpha kept");
        check(Palette.map(0xff1ed760, true, -1) == 0xff1ed760, "no accent: green stays");
        check(Palette.map(0xffff0000, true, 0x0a84ff) == 0xffff0000, "other colours stay");

        byte[] t = table(0xff121212, 0xff1ed760, 0xffff0000, 0x4d121212);
        int changed = Palette.rewrite(t, true, 0xbf5af2);
        check(changed == 3, "three values rewritten (" + changed + ")");
        check(colourAt(t, 0) == 0xff000000 && colourAt(t, 1) == 0xffbf5af2 && colourAt(t, 2) == 0xffff0000
                && colourAt(t, 3) == 0x4d000000, "each to its new colour");
        check(Palette.rewrite(table(0xff121212), false, -1) == 0, "nothing chosen: nothing rewritten");
        if (fails > 0) System.exit(1);
    }
}
