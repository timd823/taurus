package com.taurus.mod.lyrics;

import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;

/**
 * What happened to the last songs' lyrics, for Mod → "Save recordings": which request Spotify made, what
 * each source answered, and what was sent back (Spotify's own, a source's, simulated words). Kept in
 * memory, the newest few hundred lines.
 */
public final class LyricsLog {
    private static final int KEPT = 300;
    private static final List<String> lines = new ArrayList<String>();

    private LyricsLog() {}

    public static void add(String line) {
        String stamp;
        try {
            stamp = new SimpleDateFormat("HH:mm:ss", Locale.ROOT).format(new Date());
        } catch (Throwable t) {
            stamp = "";
        }
        synchronized (lines) {
            lines.add(stamp + " " + line);
            while (lines.size() > KEPT) lines.remove(0);
        }
    }

    public static String text() {
        StringBuilder sb = new StringBuilder();
        synchronized (lines) {
            for (String l : lines) sb.append(l).append('\n');
        }
        return sb.toString();
    }
}
