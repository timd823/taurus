package com.taurus.mod.stats;

import android.content.Context;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.io.File;

/** Listening stats: each song that counts is written down as it ends. Applies at once. */
public final class ListeningStats implements PlayerWatch.Listener {
    public static final String KEY = "listening_stats";
    public static volatile boolean enabled = true;
    private static PlayLog log;

    private ListeningStats() {}

    public static synchronized PlayLog log(Context c) {
        if (log == null) log = new PlayLog(new File(new File(c.getFilesDir(), "taurus"), "plays.tsv"));
        return log;
    }

    public static void install(Context context) {
        log(context.getApplicationContext());
        PlayerWatch.addListener(new ListeningStats());
    }

    @Override
    public void onTrackPlaying(Track track) {}

    @Override
    public void onTrackEnded(Track track, long listenedMs) {
        if (!enabled || log == null || !track.isMusic() || !Play.counts(listenedMs, track.durationMs)) return;
        log.record(new Play(System.currentTimeMillis() / 1000, listenedMs, track.uri, track.title, track.artist(), track.album));
    }
}
