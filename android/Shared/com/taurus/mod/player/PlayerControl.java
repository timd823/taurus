package com.taurus.mod.player;

import android.content.Context;
import android.media.AudioManager;
import android.media.session.MediaSession;
import android.os.SystemClock;
import android.view.KeyEvent;

/** Telling Spotify's player what to do, through its own MediaSession. */
public final class PlayerControl {
    private PlayerControl() {}

    /** Moves the playing track to a point, through Spotify's MediaSession. False when there is none. */
    public static boolean seekTo(long ms) {
        MediaSession session = Captured.session;
        if (session == null) return false;
        try {
            session.getController().getTransportControls().seekTo(Math.max(0, ms));
            return true;
        } catch (Throwable t) {
            return false;
        }
    }

    public static void skipToNext(Context context) {
        MediaSession session = Captured.session;
        if (session != null) {
            try {
                session.getController().getTransportControls().skipToNext();
                return;
            } catch (Throwable ignored) {
                // fall through to the media key
            }
        }
        AudioManager am = (AudioManager) context.getSystemService(Context.AUDIO_SERVICE);
        if (am == null) return;
        long t = SystemClock.uptimeMillis();
        am.dispatchMediaKeyEvent(new KeyEvent(t, t, KeyEvent.ACTION_DOWN, KeyEvent.KEYCODE_MEDIA_NEXT, 0));
        am.dispatchMediaKeyEvent(new KeyEvent(t, t, KeyEvent.ACTION_UP, KeyEvent.KEYCODE_MEDIA_NEXT, 0));
    }
}
