package com.taurus.mod.look;

import android.app.Activity;
import android.app.Application;
import android.content.res.loader.ResourcesLoader;
import android.content.res.loader.ResourcesProvider;
import android.os.Build;
import android.os.Bundle;
import android.os.ParcelFileDescriptor;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileOutputStream;
import java.io.InputStream;

/**
 * AMOLED black and the accent colour, as the iOS switches: Spotify's dark greys (#030303 to #191919, the
 * iOS AMOLED range) turn black, keeping their alpha, and its greens #1ED760 and #1DB954 turn the colour
 * chosen. Read at launch, so a change needs a restart.
 *
 * Spotify's colours live in two places and both are reached:
 * - Its resource table, read by its views. build_apk.sh ships the colours concerned, with their original
 *   values, as assets/taurus_palette.arsc (make_palette.py); here the values are rewritten in a copy and
 *   the copy is laid over Spotify's table with a ResourcesLoader (Android 11 and later).
 * - Constants in its code, read by Compose (the player among others). patch_palette.py turns each one
 *   into a read of the matching field below, so the fields carry the colours Compose gets.
 */
public final class Palette {
    public static final String KEY_AMOLED = "amoled";
    /** 0xRRGGBB, or -1 for Spotify's green. */
    public static final String KEY_ACCENT = "accent";
    /** The redesign's own accent, as on iOS: the looks never share a key. */
    public static final String KEY_REDESIGN_ACCENT = "redesign_accent";
    public static final int SPOTIFY_GREEN = -1;

    public static final String[] ACCENT_NAMES = {"Spotify green", "Blue", "Purple", "Pink", "Red", "Orange",
            "Yellow", "Teal", "White", "Your own (hex)"};
    public static final int[] ACCENTS = {SPOTIFY_GREEN, 0x0A84FF, 0xBF5AF2, 0xFF375F, 0xFF453A, 0xFF9F0A,
            0xFFD60A, 0x64D2FF, 0xFFFFFF};

    static final String ASSET = "taurus_palette.arsc";

    // Read by patched Spotify code in place of its constants (sget-wide / sget). They start at Spotify's
    // own colours; the names are the colour, and patch_palette.py takes its list from here.
    public static long w040404 = 0xff040404L;
    public static long w0b0b0b = 0xff0b0b0bL;
    public static long w101010 = 0xff101010L;
    public static long w121212 = 0xff121212L;
    public static long w141414 = 0xff141414L;
    public static long w171717 = 0xff171717L;
    public static long w181818 = 0xff181818L;
    public static long w191919 = 0xff191919L;
    public static long w1ed760 = 0xff1ed760L;
    public static long w1db954 = 0xff1db954L;
    public static int i121212 = 0xff121212;
    public static int i1db954 = 0xff1db954;

    private static boolean amoled;
    private static int accent = SPOTIFY_GREEN;
    private static Object loader;  // a ResourcesLoader, Android 11 and later

    private Palette() {}

    /** What a colour becomes: grey to black, green to the accent; alpha kept. */
    public static int map(int argb, boolean black, int accentRgb) {
        int alpha = argb & 0xFF000000;
        int rgb = argb & 0xFFFFFF;
        if (accentRgb >= 0 && (rgb == 0x1ED760 || rgb == 0x1DB954)) return alpha | (accentRgb & 0xFFFFFF);
        if (black && isDarkGrey(rgb)) return alpha;
        return argb;
    }

    static boolean isDarkGrey(int rgb) {
        int r = (rgb >> 16) & 0xFF, g = (rgb >> 8) & 0xFF, b = rgb & 0xFF;
        return r >= 3 && r <= 0x19 && Math.abs(r - g) <= 5 && Math.abs(g - b) <= 5 && Math.abs(r - b) <= 5;
    }

    public static boolean changes(boolean black, int accentRgb) {
        return black || accentRgb >= 0;
    }

    public static void install(Application app, boolean black, int accentRgb) {
        amoled = black;
        accent = accentRgb >= 0 && accentRgb <= 0xFFFFFF ? accentRgb : SPOTIFY_GREEN;
        if (!changes(amoled, accent)) return;
        w040404 = wide(0xff040404);
        w0b0b0b = wide(0xff0b0b0b);
        w101010 = wide(0xff101010);
        w121212 = wide(0xff121212);
        w141414 = wide(0xff141414);
        w171717 = wide(0xff171717);
        w181818 = wide(0xff181818);
        w191919 = wide(0xff191919);
        w1ed760 = wide(0xff1ed760);
        w1db954 = wide(0xff1db954);
        i121212 = map(0xff121212, amoled, accent);
        i1db954 = map(0xff1db954, amoled, accent);
        if (Build.VERSION.SDK_INT >= 30) {
            try {
                overlay(app);
            } catch (Throwable ignored) {
                // Spotify's own colours stay; the Compose ones still change.
            }
        }
    }

    private static long wide(int argb) {
        return map(argb, amoled, accent) & 0xFFFFFFFFL;
    }

    /**
     * Rewrites the colour values of a compiled resource table: every Res_value of a colour type whose
     * colour {@link #map} changes. Only Palette's own table goes through here, so every colour in it is one
     * of Spotify's to change. Returns how many values changed.
     */
    public static int rewrite(byte[] table, boolean black, int accentRgb) {
        int changed = 0;
        for (int i = 0; i + 8 <= table.length; i++) {
            // Res_value: u16 size (8), u8 res0 (0), u8 dataType (0x1c..0x1f: the colour types), u32 data.
            if (table[i] != 8 || table[i + 1] != 0 || table[i + 2] != 0) continue;
            int type = table[i + 3] & 0xFF;
            if (type < 0x1c || type > 0x1f) continue;
            int data = (table[i + 4] & 0xFF) | (table[i + 5] & 0xFF) << 8 | (table[i + 6] & 0xFF) << 16
                    | (table[i + 7] & 0xFF) << 24;
            int mapped = map(data, black, accentRgb);
            if (mapped == data) continue;
            table[i + 4] = (byte) mapped;
            table[i + 5] = (byte) (mapped >>> 8);
            table[i + 6] = (byte) (mapped >>> 16);
            table[i + 7] = (byte) (mapped >>> 24);
            changed++;
            i += 7;
        }
        return changed;
    }

    private static void overlay(Application app) throws Exception {
        byte[] table;
        InputStream in = app.getAssets().open(ASSET);
        try {
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[16384];
            for (int n; (n = in.read(buf)) > 0; ) out.write(buf, 0, n);
            table = out.toByteArray();
        } finally {
            in.close();
        }
        if (rewrite(table, amoled, accent) == 0) return;
        File dir = new File(app.getFilesDir(), "taurus");
        dir.mkdirs();
        File file = new File(dir, "palette.arsc");
        FileOutputStream out = new FileOutputStream(file);
        try {
            out.write(table);
        } finally {
            out.close();
        }
        loader = Api30.load(file);
        Api30.add(app.getResources(), loader);
        app.registerActivityLifecycleCallbacks(new Activities());
    }

    /** The Android 11 calls, in a class of their own so older systems never load it. */
    static final class Api30 {
        static Object load(File file) throws Exception {
            ParcelFileDescriptor fd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY);
            try {
                // The provider keeps a duplicate of the descriptor.
                ResourcesLoader made = new ResourcesLoader();
                made.addProvider(ResourcesProvider.loadFromTable(fd, null));
                return made;
            } finally {
                fd.close();
            }
        }

        static void add(android.content.res.Resources res, Object made) {
            res.addLoaders((ResourcesLoader) made);
        }
    }

    /** Each activity's resources get the table too, before the activity builds its views. */
    static final class Activities implements Application.ActivityLifecycleCallbacks {
        @Override
        public void onActivityPreCreated(Activity activity, Bundle state) {
            try {
                if (loader != null) Api30.add(activity.getResources(), loader);
            } catch (Throwable ignored) {
                // The application's table still reaches most of it.
            }
        }

        @Override public void onActivityCreated(Activity activity, Bundle state) {}
        @Override public void onActivityStarted(Activity activity) {}
        @Override public void onActivityResumed(Activity activity) {}
        @Override public void onActivityPaused(Activity activity) {}
        @Override public void onActivityStopped(Activity activity) {}
        @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
        @Override public void onActivityDestroyed(Activity activity) {}
    }
}
