package com.taurus.mod.player;

import android.media.AudioTrack;
import android.media.PlaybackParams;
import android.util.Log;
import java.lang.ref.WeakReference;

/**
 * Speed and pitch, as on iOS: done to Spotify's own output. Spotify writes its PCM into an AudioTrack
 * of its own (com.spotify.playbacknative.AudioDriver); the patch hands each one over as Spotify wraps it
 * (AudioTrackAdapterImpl's constructor), and Android's PlaybackParams time-stretch or resample it.
 *
 * With "pitch follows speed" on (the default) the pitch moves with the speed, the song resampled like a
 * record; off, the speed is time-stretched and the pitch is its own slider. Applies at once.
 *
 * Spotify can render through Oboe (native AAudio) instead, decided in its native code; then there is no
 * AudioTrack to change and usingOboe() says so.
 */
public final class SpeedPitch {
    public static final String KEY_SPEED = "speed_percent";
    public static final String KEY_PITCH = "pitch_percent";
    public static final String KEY_FOLLOW = "pitch_follows_speed";
    public static final float MIN = 0.5f;
    public static final float MAX = 2.0f;

    private static final String TAG = "Taurus";
    private static volatile float speed = 1f;
    private static volatile float pitch = 1f;
    private static volatile boolean follow = true;
    private static volatile boolean changed;
    private static volatile WeakReference<AudioTrack> track;

    private SpeedPitch() {}

    /** Called by the patch, on Spotify's audio thread, for each AudioTrack it wraps. */
    // Called from Spotify's AudioTrack adapter as it is made: nothing may escape, or playback stops.
    public static void onTrack(AudioTrack audioTrack) {
        if (audioTrack == null) return;
        try {
            track = new WeakReference<AudioTrack>(audioTrack);
            apply(audioTrack);
        } catch (Throwable e) {
            Log.w(TAG, "speed and pitch: could not take the new track", e);
        }
        try {
            com.taurus.mod.audio.Effects.adopt(audioTrack.getAudioSessionId());
        } catch (Throwable ignored) {
            // the announced session still reaches the effects
        }
    }

    public static void configure(int speedPercent, int pitchPercent, boolean pitchFollowsSpeed) {
        speed = clamp(speedPercent / 100f);
        pitch = clamp(pitchPercent / 100f);
        follow = pitchFollowsSpeed;
        WeakReference<AudioTrack> ref = track;
        AudioTrack t = ref == null ? null : ref.get();
        if (t != null) apply(t);
    }

    public static boolean usingOboe() {
        try {
            Class<?> c = Class.forName("com.spotify.playbacknative.AudioDriver");
            return c.getField("sUsingOboe").getBoolean(null);
        } catch (Throwable t) {
            return false;
        }
    }

    /** Whether Spotify has handed over a track since it started. */
    public static boolean hasTrack() {
        WeakReference<AudioTrack> ref = track;
        return ref != null && ref.get() != null;
    }

    private static float clamp(float v) {
        if (Float.isNaN(v)) return 1f;
        return Math.max(MIN, Math.min(MAX, v));
    }

    private static void apply(AudioTrack t) {
        float s = speed;
        float p = follow ? s : pitch;
        // Leave Spotify's track untouched until the user has moved a slider.
        if (s == 1f && p == 1f && !changed) return;
        changed = true;
        try {
            PlaybackParams params = new PlaybackParams()
                    .setSpeed(s)
                    .setPitch(p)
                    .setAudioFallbackMode(PlaybackParams.AUDIO_FALLBACK_MODE_DEFAULT);
            t.setPlaybackParams(params);
        } catch (Throwable e) {
            Log.w(TAG, "speed and pitch: the track refused " + s + "x / " + p + "x", e);
        }
    }
}
