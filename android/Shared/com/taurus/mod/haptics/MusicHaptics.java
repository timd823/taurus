package com.taurus.mod.haptics;

import android.Manifest;
import android.content.Context;
import android.content.pm.PackageManager;
import android.media.audiofx.Visualizer;
import android.os.Build;
import android.os.SystemClock;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.util.Log;

/**
 * Music Haptics, as on iOS: the phone taps along with the song's kicks and bass. Android's Visualizer
 * listens to Spotify's own audio session (Spotify announces it through AudioEffectsListener, the same
 * hook the audio effects use) and BeatDetector finds the hits. Needs the microphone permission, which
 * is how Android guards the Visualizer; the audio never leaves the phone and is not recorded.
 */
public final class MusicHaptics implements Visualizer.OnDataCaptureListener {
    public static final String KEY = "music_haptics";
    public static final String KEY_STRENGTH = "music_haptics_strength";
    private static final String TAG = "Taurus";

    private static Context appContext;
    private static boolean enabled;
    private static int strength = 70;
    private static int session = -1;
    private static Visualizer visualizer;
    private static final BeatDetector detector = new BeatDetector();

    private MusicHaptics() {}

    public static synchronized void install(Context c, boolean on, int strengthPercent) {
        appContext = c.getApplicationContext();
        configure(on, strengthPercent);
    }

    public static synchronized void configure(boolean on, int strengthPercent) {
        enabled = on;
        strength = Math.max(10, Math.min(100, strengthPercent));
        restart();
    }

    /** Spotify opened or closed an audio session (Effects.onSession passes it on). */
    public static synchronized void onSession(int id, boolean open) {
        if (open) {
            session = id;
        } else if (id == session) {
            session = -1;
        }
        restart();
    }

    public static boolean permitted(Context c) {
        return Build.VERSION.SDK_INT < 23
                || c.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED;
    }

    private static void restart() {
        if (visualizer != null) {
            try {
                visualizer.setEnabled(false);
                visualizer.release();
            } catch (Throwable ignored) {
                // gone already
            }
            visualizer = null;
        }
        if (!enabled || session < 0 || appContext == null || !permitted(appContext)) return;
        try {
            Visualizer v = new Visualizer(session);
            int[] range = Visualizer.getCaptureSizeRange();
            v.setCaptureSize(Math.max(range[0], Math.min(range[1], 1024)));
            v.setDataCaptureListener(new MusicHaptics(), Visualizer.getMaxCaptureRate(), false, true);
            v.setEnabled(true);
            visualizer = v;
        } catch (Throwable t) {
            Log.w(TAG, "music haptics: the visualizer was refused", t);
        }
    }

    @Override
    public void onWaveFormDataCapture(Visualizer v, byte[] waveform, int samplingRate) {}

    @Override
    public void onFftDataCapture(Visualizer v, byte[] fft, int samplingRate) {
        double hit = detector.hit(fft, samplingRate / 1000.0, SystemClock.uptimeMillis());
        if (hit <= 0) return;
        Context c = appContext;
        Vibrator vib = c == null ? null : (Vibrator) c.getSystemService(Context.VIBRATOR_SERVICE);
        if (vib == null) return;
        int ms = 18 + (int) (hit * 22);
        if (Build.VERSION.SDK_INT >= 26) {
            int amplitude = Math.max(1, Math.min(255, (int) (255 * hit * strength / 100.0)));
            vib.vibrate(VibrationEffect.createOneShot(ms, amplitude));
        } else {
            vib.vibrate(ms);
        }
    }
}
