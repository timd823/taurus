package com.taurus.mod.audio;

import android.media.audiofx.BassBoost;
import android.media.audiofx.Equalizer;
import android.media.audiofx.PresetReverb;
import android.media.audiofx.Virtualizer;
import java.util.ArrayList;
import java.util.List;

// Attaches Android's system effects to Spotify's audio session(s). open/close are called from a smali
// patch on Spotify's own AudioEffectsListener (the code that announces the session to system
// equalizers), so every session Spotify plays on gets the active preset.
public final class Effects {
    private static final List<Session> sessions = new ArrayList<Session>();
    private static boolean enabled;
    private static int preset = 7;

    private Effects() {}

    private static final class Session {
        final int id;
        Equalizer eq;
        BassBoost bass;
        Virtualizer virt;
        PresetReverb reverb;

        Session(int id) {
            this.id = id;
        }

        void release() {
            if (eq != null) eq.release();
            if (bass != null) bass.release();
            if (virt != null) virt.release();
            if (reverb != null) reverb.release();
            eq = null;
            bass = null;
            virt = null;
            reverb = null;
        }
    }

    public static synchronized void configure(boolean on, int presetIndex) {
        enabled = on;
        preset = presetIndex >= 0 && presetIndex < AudioPreset.BUILT_IN.length ? presetIndex : 7;
        for (Session s : sessions) applyTo(s);
    }

    public static void onSession(int sessionId, boolean open) {
        if (open) open(sessionId);
        else close(sessionId);
    }

    public static synchronized void open(int sessionId) {
        for (Session s : sessions) if (s.id == sessionId) return;
        Session s = new Session(sessionId);
        sessions.add(s);
        applyTo(s);
    }

    public static synchronized void close(int sessionId) {
        for (int i = 0; i < sessions.size(); i++) {
            if (sessions.get(i).id == sessionId) {
                sessions.remove(i).release();
                return;
            }
        }
    }

    private static void applyTo(Session s) {
        s.release();
        if (!enabled) return;
        AudioPreset p = AudioPreset.BUILT_IN[preset];
        try {
            s.eq = new Equalizer(0, s.id);
            short[] range = s.eq.getBandLevelRange();
            int bands = s.eq.getNumberOfBands();
            int[] centers = new int[bands];
            for (int b = 0; b < bands; b++) centers[b] = s.eq.getCenterFreq((short) b);
            short[] levels = EqMapper.bandLevels(p.eq15, p.postGainDb, centers, range[0], range[1]);
            for (int b = 0; b < bands; b++) s.eq.setBandLevel((short) b, levels[b]);
            s.eq.setEnabled(true);
        } catch (Throwable ignored) {
            s.eq = null;
        }
        if (p.bassDb > 0) {
            try {
                s.bass = new BassBoost(0, s.id);
                s.bass.setStrength((short) Math.min(1000, Math.round(p.bassDb / 12.0 * 1000)));
                s.bass.setEnabled(true);
            } catch (Throwable ignored) {
                s.bass = null;
            }
        }
        if (p.widenPercent > 0) {
            try {
                s.virt = new Virtualizer(0, s.id);
                s.virt.setStrength((short) Math.min(1000, p.widenPercent * 10));
                s.virt.setEnabled(true);
            } catch (Throwable ignored) {
                s.virt = null;
            }
        }
        if (p.reverb != AudioPreset.NO_REVERB) {
            try {
                s.reverb = new PresetReverb(0, s.id);
                s.reverb.setPreset((short) p.reverb);
                s.reverb.setEnabled(true);
            } catch (Throwable ignored) {
                s.reverb = null;
            }
        }
    }
}
