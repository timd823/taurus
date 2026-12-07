package com.taurus.mod.player;

import android.media.AudioTrack;
import android.media.PlaybackParams;
import android.media.audiofx.EnvironmentalReverb;
import android.media.audiofx.PresetReverb;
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
    /** Reverb, 0 to 100, as the iOS player menu's third slider. */
    public static final String KEY_REVERB = "reverb_percent";
    public static final float MIN = 0.5f;
    public static final float MAX = 2.0f;

    private static final String TAG = "Taurus";
    private static volatile float speed = 1f;
    private static volatile float pitch = 1f;
    private static volatile boolean follow = true;
    private static volatile boolean changed;
    private static volatile WeakReference<AudioTrack> track;
    private static volatile int reverb;
    // The room the track sends to (an auxiliary effect on the output mix), or, where the track
    // refuses a send, a preset reverb on its session.
    private static EnvironmentalReverb room;
    private static PresetReverb insert;
    private static int insertSession = -1;

    private SpeedPitch() {}

    /** Called by the patch, on Spotify's audio thread, for each AudioTrack it wraps. */
    // Called from Spotify's AudioTrack adapter as it is made: nothing may escape, or playback stops.
    public static void onTrack(AudioTrack audioTrack) {
        if (audioTrack == null) return;
        try {
            track = new WeakReference<AudioTrack>(audioTrack);
            apply(audioTrack);
            applyReverb(audioTrack);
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

    /** Reverb from 0 (none) to 100; applies at once. */
    public static void configureReverb(int percent) {
        reverb = Math.max(0, Math.min(100, percent));
        WeakReference<AudioTrack> ref = track;
        AudioTrack t = ref == null ? null : ref.get();
        try {
            if (t != null) applyReverb(t);
        } catch (Throwable e) {
            Log.w(TAG, "reverb: could not apply " + percent, e);
        }
    }

    public static int reverb() {
        return reverb;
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

    private static synchronized void applyReverb(AudioTrack t) {
        int r = reverb;
        if (r == 0 && room == null && insert == null) return;
        if (insert != null) {
            // A send worked out once already failed for this phone: keep to the preset on the session.
            applyInsert(t, r);
            return;
        }
        try {
            if (room == null) {
                room = new EnvironmentalReverb(0, 0);
                room.setDecayTime(2400);
                room.setDecayHFRatio((short) 830);
                room.setDiffusion((short) 1000);
                room.setDensity((short) 1000);
                room.setRoomLevel((short) 0);
                room.setReverbLevel((short) 0);
                room.setReflectionsLevel((short) -1000);
            }
            room.setEnabled(r > 0);
            int attached = t.attachAuxEffect(r > 0 ? room.getId() : 0);
            if (attached != AudioTrack.SUCCESS) throw new IllegalStateException("attachAuxEffect " + attached);
            // The send level is linear; a curve keeps the low end of the slider usable.
            float level = r / 100f;
            t.setAuxEffectSendLevel(level * level);
        } catch (Throwable e) {
            Log.w(TAG, "reverb: no auxiliary send, using a preset on the session", e);
            if (room != null) {
                try {
                    room.release();
                } catch (Throwable ignored) {
                    // released with the process anyway
                }
                room = null;
            }
            applyInsert(t, r);
        }
    }

    private static void applyInsert(AudioTrack t, int r) {
        try {
            int session = t.getAudioSessionId();
            if (insert != null && (insertSession != session || r == 0)) {
                insert.release();
                insert = null;
            }
            if (r == 0) return;
            if (insert == null) {
                insert = new PresetReverb(0, session);
                insertSession = session;
            }
            insert.setPreset(r < 34 ? PresetReverb.PRESET_SMALLROOM : r < 67 ? PresetReverb.PRESET_MEDIUMHALL
                    : PresetReverb.PRESET_LARGEHALL);
            insert.setEnabled(true);
        } catch (Throwable e) {
            Log.w(TAG, "reverb: the session refused a preset too", e);
            insert = null;
        }
    }
}
