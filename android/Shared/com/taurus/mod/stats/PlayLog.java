package com.taurus.mod.stats;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStreamReader;
import java.io.OutputStreamWriter;
import java.io.Writer;
import java.util.ArrayList;
import java.util.Collections;
import java.util.HashMap;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;

/**
 * The plays, one per line in a text file on the phone (appended as plays end), and the tops of a
 * period added up from them. Nothing leaves the phone. Plain Java: the JVM tests run it as it is.
 */
public final class PlayLog {
    private final File file;
    private List<Play> plays;

    public PlayLog(File file) {
        this.file = file;
    }

    public synchronized List<Play> plays() {
        if (plays != null) return plays;
        plays = new ArrayList<Play>();
        if (!file.exists()) return plays;
        try {
            BufferedReader r = new BufferedReader(new InputStreamReader(new FileInputStream(file), "UTF-8"));
            String line;
            while ((line = r.readLine()) != null) {
                Play p = Play.fromLine(line);
                if (p != null) plays.add(p);
            }
            r.close();
        } catch (IOException ignored) {
            // what was read stays
        }
        return plays;
    }

    /** A copy of every play, safe to add up while an import is adding to the log. */
    public synchronized List<Play> snapshot() {
        return new ArrayList<Play>(plays());
    }

    public synchronized void record(Play p) {
        plays().add(p);
        append(Collections.singletonList(p));
    }

    /**
     * Adds the plays the log does not have yet and answers how many: one it has is the same track and
     * artist ending within 90 s of it, so a file imported twice, or both shapes of one export, adds nothing.
     */
    public synchronized int merge(List<Play> incoming) {
        Map<String, List<Long>> seen = new HashMap<String, List<Long>>();
        for (Play p : plays()) key(seen, p).add(p.end);
        List<Play> added = new ArrayList<Play>();
        for (Play p : incoming) {
            List<Long> ends = key(seen, p);
            boolean dup = false;
            for (long e : ends) {
                if (Math.abs(e - p.end) <= 90) {
                    dup = true;
                    break;
                }
            }
            if (dup) continue;
            ends.add(p.end);
            added.add(p);
        }
        plays().addAll(added);
        append(added);
        return added.size();
    }

    public synchronized void erase() {
        plays = new ArrayList<Play>();
        file.delete();
    }

    private static List<Long> key(Map<String, List<Long>> seen, Play p) {
        String k = p.title.toLowerCase() + "\u0000" + p.artist.toLowerCase();
        List<Long> l = seen.get(k);
        if (l == null) {
            l = new ArrayList<Long>();
            seen.put(k, l);
        }
        return l;
    }

    private void append(List<Play> list) {
        if (list.isEmpty()) return;
        try {
            File dir = file.getParentFile();
            if (dir != null) dir.mkdirs();
            Writer w = new OutputStreamWriter(new FileOutputStream(file, true), "UTF-8");
            for (Play p : list) w.write(p.line() + "\n");
            w.close();
        } catch (IOException ignored) {
            // a play that cannot be written is lost; the next one tries again
        }
    }

    // --- tops ----------------------------------------------------------------------------------

    public static final class Entry {
        public final String name;
        public final String detail;
        public int plays;
        public long ms;

        Entry(String name, String detail) {
            this.name = name;
            this.detail = detail;
        }
    }

    public static final class Stats {
        public int plays;
        public long ms;
        public List<Entry> tracks = new ArrayList<Entry>();
        public List<Entry> artists = new ArrayList<Entry>();
        public List<Entry> albums = new ArrayList<Entry>();
    }

    /** The plays that ended at or after `since` (Unix seconds; 0 for all), added up, at most `top` of each. */
    public static Stats since(List<Play> plays, long since, int top) {
        Stats s = new Stats();
        Map<String, Entry> tracks = new LinkedHashMap<String, Entry>();
        Map<String, Entry> artists = new LinkedHashMap<String, Entry>();
        Map<String, Entry> albums = new LinkedHashMap<String, Entry>();
        for (Play p : plays) {
            if (p.end < since) continue;
            s.plays++;
            s.ms += p.ms;
            add(tracks, p.title.toLowerCase() + "\u0000" + p.artist.toLowerCase(), p.title, p.artist, p.ms);
            if (!p.artist.isEmpty()) add(artists, p.artist.toLowerCase(), p.artist, "", p.ms);
            if (!p.album.isEmpty()) add(albums, p.album.toLowerCase() + "\u0000" + p.artist.toLowerCase(), p.album, p.artist, p.ms);
        }
        s.tracks = top(tracks, top);
        s.artists = top(artists, top);
        s.albums = top(albums, top);
        return s;
    }

    private static void add(Map<String, Entry> m, String key, String name, String detail, long ms) {
        Entry e = m.get(key);
        if (e == null) {
            e = new Entry(name, detail);
            m.put(key, e);
        }
        e.plays++;
        e.ms += ms;
    }

    // Most played first, then most listened to: the best `top` kept in order as the rest go by, so a
    // log of years costs n * top, not a full sort. By hand: a Comparator's bridge method trips d8.
    private static List<Entry> top(Map<String, Entry> m, int top) {
        List<Entry> l = new ArrayList<Entry>();
        if (top <= 0) return l;
        for (Entry e : m.values()) {
            if (l.size() == top && !before(e, l.get(top - 1))) continue;
            int at = l.size();
            while (at > 0 && before(e, l.get(at - 1))) at--;
            l.add(at, e);
            if (l.size() > top) l.remove(l.size() - 1);
        }
        return l;
    }

    private static boolean before(Entry x, Entry y) {
        return x.plays != y.plays ? x.plays > y.plays : x.ms > y.ms;
    }
}
