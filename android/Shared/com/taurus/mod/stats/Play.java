package com.taurus.mod.stats;

/** One play: when it stopped (Unix seconds), how long it was heard, and what it was. */
public final class Play {
    public final long end;
    public final long ms;
    public final String uri;
    public final String title;
    public final String artist;
    public final String album;

    public Play(long end, long ms, String uri, String title, String artist, String album) {
        this.end = end;
        this.ms = ms;
        this.uri = clean(uri);
        this.title = clean(title);
        this.artist = clean(artist);
        this.album = clean(album);
    }

    private static String clean(String s) {
        return s == null ? "" : s.replace('\t', ' ').replace('\n', ' ').replace('\r', ' ');
    }

    /** A play counts once it has run 30 s, or half of a track shorter than a minute (as on iOS). */
    public static boolean counts(long listenedMs, long durationMs) {
        if (listenedMs >= 30000) return true;
        return durationMs > 0 && durationMs < 60000 && listenedMs * 2 >= durationMs;
    }

    /** The log's line: end, ms, uri, title, artist, album, separated by tabs. */
    public String line() {
        return end + "\t" + ms + "\t" + uri + "\t" + title + "\t" + artist + "\t" + album;
    }

    public static Play fromLine(String line) {
        String[] p = line.split("\t", -1);
        if (p.length < 6) return null;
        try {
            return new Play(Long.parseLong(p[0]), Long.parseLong(p[1]), p[2], p[3], p[4], p[5]);
        } catch (NumberFormatException e) {
            return null;
        }
    }
}
