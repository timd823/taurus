package com.taurus.mod.artistblock;

import android.content.Context;
import android.content.SharedPreferences;
import android.util.Log;
import com.taurus.mod.player.PlayerControl;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.ArrayList;
import java.util.List;

/**
 * Blocked artists, as on iOS: a track by any of them is skipped as it starts playing. Kept by artist
 * URI (spotify:artist:...), with the name for the list. Applies at once.
 */
public final class ArtistBlock implements PlayerWatch.Listener {
    public static final String KEY = "blocked_artists";
    private static final String TAG = "Taurus";
    // Every track in a row blocked (a whole playlist by one artist) must not spin the player forever.
    private static final int MOST_SKIPS_IN_A_ROW = 8;

    private static Context appContext;
    private static int skipsInARow;

    public static final class Artist {
        public final String uri;
        public final String name;

        public Artist(String uri, String name) {
            this.uri = uri;
            this.name = name;
        }
    }

    private ArtistBlock() {}

    public static void install(Context context) {
        appContext = context.getApplicationContext();
        PlayerWatch.addListener(new ArtistBlock());
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences("taurus_mod_prefs", Context.MODE_PRIVATE);
    }

    public static List<Artist> list(Context c) {
        List<Artist> out = new ArrayList<Artist>();
        String raw = prefs(c).getString(KEY, "");
        for (String line : raw.split("\n")) {
            int tab = line.indexOf('\t');
            if (tab <= 0) continue;
            out.add(new Artist(line.substring(0, tab), line.substring(tab + 1)));
        }
        return out;
    }

    public static boolean isBlocked(Context c, String uri) {
        if (uri == null || uri.isEmpty()) return false;
        for (Artist a : list(c)) if (a.uri.equals(uri)) return true;
        return false;
    }

    public static void block(Context c, String uri, String name) {
        if (uri == null || !uri.startsWith("spotify:artist:") || isBlocked(c, uri)) return;
        List<Artist> all = list(c);
        all.add(new Artist(uri, name == null ? uri : name.replace('\n', ' ').replace('\t', ' ')));
        save(c, all);
    }

    public static void unblock(Context c, String uri) {
        List<Artist> all = list(c);
        List<Artist> kept = new ArrayList<Artist>();
        for (Artist a : all) if (!a.uri.equals(uri)) kept.add(a);
        save(c, kept);
    }

    private static void save(Context c, List<Artist> all) {
        StringBuilder sb = new StringBuilder();
        for (Artist a : all) {
            if (sb.length() > 0) sb.append('\n');
            sb.append(a.uri).append('\t').append(a.name);
        }
        prefs(c).edit().putString(KEY, sb.toString()).apply();
    }

    @Override
    public void onTrackPlaying(Track track) {
        if (appContext == null || !track.isMusic()) return;
        String hit = null;
        for (int i = 0; i < track.artistUris.size(); i++) {
            if (isBlocked(appContext, track.artistUris.get(i))) {
                hit = track.artistNames.get(i);
                break;
            }
        }
        if (hit == null) {
            skipsInARow = 0;
            return;
        }
        if (skipsInARow >= MOST_SKIPS_IN_A_ROW) {
            Log.i(TAG, "artist block: " + skipsInARow + " skips in a row, letting this one play");
            skipsInARow = 0;
            return;
        }
        skipsInARow++;
        Log.i(TAG, "artist block: skipping " + track.title + " by " + hit);
        PlayerControl.skipToNext(appContext);
    }

    @Override
    public void onTrackEnded(Track track, long listenedMs) {}
}
