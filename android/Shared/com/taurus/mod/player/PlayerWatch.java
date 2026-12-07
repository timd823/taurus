package com.taurus.mod.player;

import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;
import android.util.Log;
import java.util.concurrent.CopyOnWriteArrayList;

/**
 * What Spotify's player is doing, for every feature that wants to know: read once a second from the
 * last PlayerState Spotify built (Captured.playerState), on the main thread.
 *
 * A track "plays" from the first second it is seen playing; it ends when another track (or none) takes
 * its place, with the time it was actually heard, pauses left out.
 */
public final class PlayerWatch implements Runnable {
    public interface Listener {
        /** The first time this track is seen playing (not paused). */
        void onTrackPlaying(Track track);

        /** The track was replaced; listenedMs is how long it was heard. */
        void onTrackEnded(Track track, long listenedMs);
    }

    private static final String TAG = "Taurus";
    private static final long TICK_MS = 1000;
    private static final PlayerWatch INSTANCE = new PlayerWatch();
    private static final CopyOnWriteArrayList<Listener> listeners = new CopyOnWriteArrayList<Listener>();

    private static Handler handler;
    private static Object lastState;
    private static Track current;
    private static boolean playing;
    private static boolean announced;
    private static long listenedMs;
    private static long lastTick;
    private static long positionMs;
    private static long positionAt;
    private static boolean loggedFailure;

    private PlayerWatch() {}

    public static synchronized void install() {
        if (handler != null) return;
        handler = new Handler(Looper.getMainLooper());
        lastTick = SystemClock.elapsedRealtime();
        handler.post(INSTANCE);
    }

    public static void addListener(Listener l) {
        listeners.add(l);
    }

    /** The track in the player now, or null. */
    public static Track current() {
        return current;
    }

    public static boolean isPlaying() {
        return playing;
    }

    /** Where in the current track the player is, estimated from the last state and the clock. */
    public static long positionMs() {
        if (!playing) return positionMs;
        return positionMs + (SystemClock.elapsedRealtime() - positionAt);
    }

    /** Reads Spotify's latest state now rather than at the next second: for a page following the clock. */
    public static void poll() {
        if (handler == null) return;
        try {
            tick();
        } catch (Throwable ignored) {
            // the once-a-second read reports it
        }
    }

    @Override
    public void run() {
        try {
            tick();
        } catch (Throwable t) {
            if (!loggedFailure) {
                loggedFailure = true;
                Log.w(TAG, "player watch failed", t);
            }
        }
        handler.postDelayed(this, TICK_MS);
    }

    private static void tick() {
        long now = SystemClock.elapsedRealtime();
        if (current != null && playing) {
            long d = now - lastTick;
            if (d > 0 && d < 5 * TICK_MS) listenedMs += d;
        }
        lastTick = now;

        Object state = Captured.playerState;
        if (state == null || state == lastState) return;
        lastState = state;

        Track track = Track.fromContextTrack(Track.unwrap(Track.call(state, "track")));
        boolean isPlaying = Boolean.TRUE.equals(Track.call(state, "isPlaying"))
                && !Boolean.TRUE.equals(Track.call(state, "isPaused"));

        Object pos = Track.unwrap(Track.call(state, "positionAsOfTimestamp"));
        Object stamp = Track.call(state, "timestamp");
        if (pos instanceof Long) {
            long p = (Long) pos;
            if (isPlaying && stamp instanceof Long) {
                long behind = System.currentTimeMillis() - (Long) stamp;
                if (behind > 0 && behind < 60000) p += behind;
            }
            positionMs = p;
            positionAt = now;
        }

        String uri = track == null ? null : track.uri;
        String was = current == null ? null : current.uri;
        if (uri == null ? was != null : !uri.equals(was)) {
            Track ended = current;
            long heard = listenedMs;
            current = track;
            listenedMs = 0;
            announced = false;
            if (ended != null) {
                for (Listener l : listeners) {
                    try {
                        l.onTrackEnded(ended, heard);
                    } catch (Throwable t) {
                        Log.w(TAG, "player listener failed", t);
                    }
                }
            }
        } else if (track != null) {
            current = track;   // the same track, its metadata may have filled in
        }
        playing = isPlaying && current != null;
        if (playing && !announced) {
            announced = true;
            for (Listener l : listeners) {
                try {
                    l.onTrackPlaying(current);
                } catch (Throwable t) {
                    Log.w(TAG, "player listener failed", t);
                }
            }
        }
    }
}
