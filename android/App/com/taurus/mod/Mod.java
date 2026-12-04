package com.taurus.mod;

import android.content.Context;
import android.content.SharedPreferences;
import com.taurus.mod.adblock.Counters;
import com.taurus.mod.adblock.RetrofitGate;
import com.taurus.mod.artistblock.ArtistBlock;
import com.taurus.mod.audio.Effects;
import com.taurus.mod.flags.Flags;
import com.taurus.mod.fonts.AppFont;
import com.taurus.mod.look.Palette;
import com.taurus.mod.lyrics.LyricsHook;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.SpeedPitch;
import com.taurus.mod.redesign.Redesign;
import com.taurus.mod.stats.ListeningStats;
import com.taurus.mod.tree.TreeRecorder;

public final class Mod {
    public static final String PREFS = "taurus_mod_prefs";
    public static final String KEY_AD_BLOCK = "ad_block";
    public static final String KEY_HIDE_UPSELLS = "hide_upsells";
    public static final String KEY_PRIVACY = "privacy";
    public static final String KEY_LYRICS = "lyrics";
    public static final String KEY_AUDIO = "audio_effects";
    public static final String KEY_AUDIO_PRESET = "audio_preset";
    public static final String KEY_TREES = "record_trees";
    public static final String KEY_REDESIGN = "redesigned_ui";

    private static Context appContext;
    // Public fields: smali patches read these with sget-boolean, which adds no method reference to
    // Spotify's dex files (their method tables are already full).
    public static boolean adBlock = true;
    public static boolean privacy = true;
    public static boolean hideUpsells = true;
    public static boolean lyrics = true;
    // Read once at launch, like the iOS look switch: the redesign needs Android 12 (RenderEffect).
    public static boolean redesigned = false;

    private Mod() {}

    public static void init(Context context) {
        appContext = context.getApplicationContext();
        SharedPreferences prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        adBlock = prefs.getBoolean(KEY_AD_BLOCK, true);
        privacy = prefs.getBoolean(KEY_PRIVACY, true);
        hideUpsells = prefs.getBoolean(KEY_HIDE_UPSELLS, true);
        RetrofitGate.install(hideUpsells);
        Flags.install(prefs, adBlock, hideUpsells);
        lyrics = prefs.getBoolean(KEY_LYRICS, true);
        LyricsHook.enabled = lyrics;
        LyricsHook.wordByWord = prefs.getBoolean(LyricsPage.KEY_WORD_BY_WORD, true);
        LyricsSources.configure(prefs.getString(LyricsSources.KEY_ORDER, null),
                new java.io.File(appContext.getFilesDir(), "taurus"));
        LyricsPage.applyTranslation(appContext);
        Effects.configure(prefs.getBoolean(KEY_AUDIO, false), prefs.getInt(KEY_AUDIO_PRESET, 7));
        com.taurus.mod.haptics.MusicHaptics.install(appContext,
                prefs.getBoolean(com.taurus.mod.haptics.MusicHaptics.KEY, false),
                prefs.getInt(com.taurus.mod.haptics.MusicHaptics.KEY_STRENGTH, 70));
        TreeRecorder.enabled = prefs.getBoolean(KEY_TREES, false);
        redesigned = prefs.getBoolean(KEY_REDESIGN, false) && Redesign.available();
        SpeedPitch.configure(prefs.getInt(SpeedPitch.KEY_SPEED, 100), prefs.getInt(SpeedPitch.KEY_PITCH, 100),
                prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true));
        ListeningStats.enabled = prefs.getBoolean(ListeningStats.KEY, true);
        ArtistBlock.install(appContext);
        ListeningStats.install(appContext);
        PlayerWatch.install();
        com.taurus.mod.edits.TrackEdits.install(appContext, prefs);
        if (appContext instanceof android.app.Application) {
            android.app.Application app = (android.app.Application) appContext;
            TreeRecorder.install(app);
            Counters.install(app);
            AppFont.install(app, prefs.getInt(AppFont.KEY, AppFont.SPOTIFY));
            // The redesign is black throughout with its own accent; the native look has the switch.
            if (redesigned) {
                Palette.install(app, true, prefs.getInt(Palette.KEY_REDESIGN_ACCENT, Palette.SPOTIFY_GREEN));
            } else {
                Palette.install(app, prefs.getBoolean(Palette.KEY_AMOLED, false),
                        prefs.getInt(Palette.KEY_ACCENT, Palette.SPOTIFY_GREEN));
            }
            com.taurus.mod.haptics.ControlHaptics.install(app, prefs.getBoolean(com.taurus.mod.haptics.ControlHaptics.KEY, false));
            Welcome.install(app);
            if (redesigned) Redesign.install(app);
        }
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
