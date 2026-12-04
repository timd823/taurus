package com.taurus.mod;

import android.content.Context;
import android.content.SharedPreferences;
import com.taurus.mod.audio.Effects;
import com.taurus.mod.lyrics.LyricsHook;
import com.taurus.mod.tree.TreeRecorder;

public final class Mod {
    public static final String PREFS = "taurus_mod_prefs";
    public static final String KEY_AD_BLOCK = "ad_block";
    public static final String KEY_PRIVACY = "privacy";
    public static final String KEY_LYRICS = "lyrics";
    public static final String KEY_AUDIO = "audio_effects";
    public static final String KEY_AUDIO_PRESET = "audio_preset";
    public static final String KEY_TREES = "record_trees";

    private static Context appContext;
    // Public fields: smali patches read these with sget-boolean, which adds no method reference to
    // Spotify's dex files (their method tables are already full).
    public static boolean adBlock = true;
    public static boolean privacy = true;
    public static boolean lyrics = true;

    private Mod() {}

    public static void init(Context context) {
        appContext = context.getApplicationContext();
        SharedPreferences prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        adBlock = prefs.getBoolean(KEY_AD_BLOCK, true);
        privacy = prefs.getBoolean(KEY_PRIVACY, true);
        lyrics = prefs.getBoolean(KEY_LYRICS, true);
        LyricsHook.enabled = lyrics;
        Effects.configure(prefs.getBoolean(KEY_AUDIO, false), prefs.getInt(KEY_AUDIO_PRESET, 7));
        TreeRecorder.enabled = prefs.getBoolean(KEY_TREES, false);
        if (appContext instanceof android.app.Application) TreeRecorder.install((android.app.Application) appContext);
    }

    public static Context getContext() {
        return appContext;
    }

    public static boolean isAdBlockEnabled() {
        return adBlock;
    }

    public static boolean isLyricsEnabled() {
        return lyrics;
    }

    public static boolean isPrivacyEnabled() {
        return privacy;
    }
}
