package com.taurus.mod.lyrics;

import android.util.Log;
import com.taurus.mod.player.Track;
import java.io.File;
import java.util.ArrayList;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.concurrent.Callable;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.FutureTask;
import java.util.concurrent.TimeUnit;

/**
 * The chain, as on iOS (LyricsSources.m): every source in the order the user put them in, asked one
 * after another, the first with timed lyrics answering for the track; untimed lyrics only when no
 * source has timed ones. The walk starts as soon as Spotify asks whether a track has lyrics (LyricsHook
 * .noteTrack), so the answer is usually there by the time Spotify's own lyrics request is.
 */
public final class LyricsSources {
    public static final String MUSIXMATCH = "musixmatch";
    public static final String NETEASE = "netease";
    public static final String LRCLIB = "lrclib";
    public static final String SPICY = "spicylyrics";
    public static final String BINILYRICS = "binilyrics";
    public static final String UNISON = "unison";
    public static final String QQMUSIC = "qqmusic";
    public static final String KUGOU = "kugou";
    /**
     * Every source, in iOS's default order (LyricsSources.m defaultOrder): word timing ahead of line
     * timing, the two Chinese catalogs last, asked only once the rest have missed. Spicy Lyrics passes
     * straight on without its key.
     */
    public static final List<String> ALL = Collections.unmodifiableList(java.util.Arrays.asList(
            SPICY, BINILYRICS, MUSIXMATCH, UNISON, NETEASE, LRCLIB, QQMUSIC, KUGOU));
    public static final String KEY_SPICY = "spicy_lyrics_key";
    public static final String KEY_ORDER = "lyrics_sources";

    private static final String TAG = "Taurus";
    private static final int KEPT_TRACKS = 30;
    private static volatile List<String> order = ALL;
    private static final ExecutorService POOL = Executors.newFixedThreadPool(2);
    private static final Map<String, FutureTask<Lyrics>> walks = new LinkedHashMap<String, FutureTask<Lyrics>>();

    private LyricsSources() {}

    public static String name(String key) {
        if (MUSIXMATCH.equals(key)) return "Musixmatch";
        if (NETEASE.equals(key)) return "NetEase";
        if (LRCLIB.equals(key)) return "LRCLIB";
        if (SPICY.equals(key)) return "Spicy Lyrics";
        if (BINILYRICS.equals(key)) return "BiniLyrics";
        if (UNISON.equals(key)) return "Unison";
        if (QQMUSIC.equals(key)) return "QQ Music";
        if (KUGOU.equals(key)) return "KuGou";
        return key;
    }

    public static String detail(String key) {
        if (MUSIXMATCH.equals(key)) return "Spotify's licensed catalog";
        if (NETEASE.equals(key)) return "Word timing, censored";
        if (LRCLIB.equals(key)) return "Line timing, open fallback";
        if (SPICY.equals(key)) return "Community word syncs, your own key";
        if (BINILYRICS.equals(key)) return "Apple Music word timing";
        if (UNISON.equals(key)) return "Hand-timed, few tracks";
        if (QQMUSIC.equals(key)) return "Line timing, Chinese catalog";
        if (KUGOU.equals(key)) return "Word timing, Chinese catalog";
        return "";
    }

    /** "musixmatch,-netease,lrclib": the order, a minus for a source switched off. Unknown keys are dropped, missing ones added on. */
    public static List<String[]> parse(String spec) {
        List<String[]> out = new ArrayList<String[]>();
        List<String> seen = new ArrayList<String>();
        if (spec != null) {
            for (String part : spec.split(",")) {
                String p = part.trim();
                boolean on = !p.startsWith("-");
                String key = on ? p : p.substring(1);
                if (!ALL.contains(key) || seen.contains(key)) continue;
                seen.add(key);
                out.add(new String[] {key, on ? "1" : "0"});
            }
        }
        for (String key : ALL) if (!seen.contains(key)) out.add(new String[] {key, "1"});
        return out;
    }

    /** "BiniLyrics +5": the first source on and how many more, or "Off", as on iOS. */
    public static String summary(android.content.SharedPreferences prefs) {
        List<String> on = new ArrayList<String>();
        for (String[] e : parse(prefs.getString(KEY_ORDER, null))) if ("1".equals(e[1])) on.add(e[0]);
        if (on.isEmpty()) return "Off";
        return on.size() == 1 ? name(on.get(0)) : name(on.get(0)) + " +" + (on.size() - 1);
    }

    public static String format(List<String[]> entries) {
        StringBuilder sb = new StringBuilder();
        for (String[] e : entries) {
            if (sb.length() > 0) sb.append(',');
            if (!"1".equals(e[1])) sb.append('-');
            sb.append(e[0]);
        }
        return sb.toString();
    }

    public static void configure(String spec, File stateDir) {
        List<String> on = new ArrayList<String>();
        for (String[] e : parse(spec)) if ("1".equals(e[1])) on.add(e[0]);
        order = Collections.unmodifiableList(on);
        if (stateDir != null) MusixmatchClient.tokenFile = new File(stateDir, "musixmatch-token");
        synchronized (walks) {
            walks.clear();
        }
    }

    /** Starts the walk for a track unless one is running or done. */
    public static void prefetch(Track track) {
        String id = idOf(track == null ? null : track.uri);
        if (id == null || order.isEmpty()) return;
        synchronized (walks) {
            if (walks.containsKey(id)) return;
            FutureTask<Lyrics> walk = new FutureTask<Lyrics>(new Walk(track, order));
            walks.put(id, walk);
            if (walks.size() > KEPT_TRACKS) walks.remove(walks.keySet().iterator().next());
            POOL.execute(walk);
        }
    }

    /** The lyrics of a track, waiting at most waitMs for the walk; null when none came in time. */
    public static Lyrics get(String trackId, Track known, long waitMs) {
        if (trackId == null) return null;
        FutureTask<Lyrics> walk;
        synchronized (walks) {
            walk = walks.get(trackId);
        }
        if (walk == null) {
            Track t = known != null && trackId.equals(idOf(known.uri)) ? known
                    : new Track("spotify:track:" + trackId, null, null, null, 0, false, new ArrayList<String>(), new ArrayList<String>());
            prefetch(t);
            synchronized (walks) {
                walk = walks.get(trackId);
            }
            if (walk == null) return null;
        }
        try {
            return walk.get(waitMs, TimeUnit.MILLISECONDS);
        } catch (Throwable timeoutOrFailure) {
            return null;
        }
    }

    static String idOf(String uri) {
        if (uri == null || !uri.startsWith("spotify:track:")) return null;
        String id = uri.substring("spotify:track:".length());
        return id.isEmpty() ? null : id;
    }

    static Lyrics ask(String key, Track t) {
        long seconds = t.durationMs / 1000;
        if (MUSIXMATCH.equals(key)) return MusixmatchClient.fetch(idOf(t.uri));
        if (NETEASE.equals(key)) return NetEaseClient.fetch(t.title, t.artist(), seconds);
        if (SPICY.equals(key)) return MoreSources.spicyLyrics(idOf(t.uri));
        if (t.title == null || t.title.isEmpty() || t.artist().isEmpty()) return null;
        if (BINILYRICS.equals(key)) return MoreSources.biniLyrics(t.title, t.artist(), t.album, seconds);
        if (UNISON.equals(key)) return MoreSources.unison(t.title, t.artist(), t.album, seconds);
        if (QQMUSIC.equals(key)) return MoreSources.qqMusic(t.title, t.artist(), seconds);
        if (KUGOU.equals(key)) return MoreSources.kuGou(t.title, t.artist(), seconds);
        if (LRCLIB.equals(key)) {
            List<LyricLine> lines = LrcLibClient.fetchSynced(t.artist(), t.title, t.album, seconds);
            return lines.isEmpty() ? null : Lyrics.fromLrc(lines, t.durationMs, LRCLIB, "LRCLIB");
        }
        return null;
    }

    private static final class Walk implements Callable<Lyrics> {
        private final Track track;
        private final List<String> order;

        Walk(Track track, List<String> order) {
            this.track = track;
            this.order = order;
        }

        @Override
        public Lyrics call() {
            Lyrics untimed = null;
            for (String key : order) {
                Lyrics l;
                try {
                    l = ask(key, track);
                } catch (Throwable t) {
                    l = null;
                }
                if (l == null || l.lines.isEmpty()) continue;
                if (l.synced) {
                    Log.i(TAG, "lyrics: " + track.uri + " from " + key + (l.wordTimed ? " (word timed)" : " (line timed)"));
                    return l;
                }
                if (untimed == null) untimed = l;
            }
            if (untimed != null) Log.i(TAG, "lyrics: " + track.uri + " untimed from " + untimed.source);
            return untimed;
        }
    }
}
