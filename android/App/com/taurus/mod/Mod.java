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
        // First, so that an error in any step below is kept instead of taking Spotify down.
        CrashGuard.install(appContext);
        SharedPreferences prefs = appContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
        adBlock = prefs.getBoolean(KEY_AD_BLOCK, true);
        privacy = prefs.getBoolean(KEY_PRIVACY, true);
        hideUpsells = prefs.getBoolean(KEY_HIDE_UPSELLS, true);
        lyrics = prefs.getBoolean(KEY_LYRICS, true);
        redesigned = prefs.getBoolean(KEY_REDESIGN, false) && Redesign.available();
        // Each feature on its own: one that fails is written down and the others still start.
        for (int step = 0; step < STEPS.length; step++) {
            try {
                start(step, prefs);
            } catch (Throwable t) {
                CrashGuard.caught("init: " + STEPS[step], t);
            }
        }
    }

    private static final String[] STEPS = {"retrofit gate", "flags", "lyrics", "lyrics sources", "translation",
            "audio effects", "music haptics", "trees", "speed and pitch", "artist block", "listening stats",
            "player watch", "track edits", "tree recorder", "counters", "font", "palette", "control haptics",
            "crash report", "settings entry", "welcome", "redesign", "player button", "login help",
            "apple music lyrics"};

    private static void start(int step, SharedPreferences prefs) {
        android.app.Application app = appContext instanceof android.app.Application
                ? (android.app.Application) appContext : null;
        switch (step) {
            case 0: RetrofitGate.install(hideUpsells); break;
            case 1: Flags.install(prefs, adBlock, hideUpsells); break;
            case 2:
                LyricsHook.enabled = lyrics;
                LyricsHook.wordByWord = prefs.getBoolean(LyricsPage.KEY_WORD_BY_WORD, true);
                break;
            case 3:
                com.taurus.mod.lyrics.MoreSources.spicyKey = prefs.getString(LyricsSources.KEY_SPICY, null);
                SettingsActivity.applyLyricsOptions(prefs);
                LyricsSources.configure(prefs.getString(LyricsSources.KEY_ORDER, null),
                        new java.io.File(appContext.getFilesDir(), "taurus"));
                break;
            case 4: LyricsPage.applyTranslation(appContext); break;
            case 5: Effects.configure(prefs.getBoolean(KEY_AUDIO, false), prefs.getInt(KEY_AUDIO_PRESET, 7)); break;
            case 6:
                com.taurus.mod.haptics.MusicHaptics.install(appContext,
                        prefs.getBoolean(com.taurus.mod.haptics.MusicHaptics.KEY, false),
                        prefs.getInt(com.taurus.mod.haptics.MusicHaptics.KEY_STRENGTH, 70));
                break;
            case 7: TreeRecorder.enabled = prefs.getBoolean(KEY_TREES, false); break;
            case 8:
                SpeedPitch.configure(prefs.getInt(SpeedPitch.KEY_SPEED, 100), prefs.getInt(SpeedPitch.KEY_PITCH, 100),
                        prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true));
                SpeedPitch.configureReverb(prefs.getInt(SpeedPitch.KEY_REVERB, 0));
                break;
            case 9: ArtistBlock.install(appContext); break;
            case 10:
                ListeningStats.enabled = prefs.getBoolean(ListeningStats.KEY, true);
                ListeningStats.install(appContext);
                break;
            case 11: PlayerWatch.install(); break;
            case 12: com.taurus.mod.edits.TrackEdits.install(appContext, prefs); break;
            case 13: if (app != null) TreeRecorder.install(app); break;
            case 14: if (app != null) Counters.install(app); break;
            case 15: if (app != null) AppFont.install(app, prefs.getInt(AppFont.KEY, AppFont.SPOTIFY)); break;
            case 16:
                if (app == null) break;
                // The redesign is black throughout with its own accent; the native look has the switch.
                if (redesigned) {
                    Palette.install(app, true, prefs.getInt(Palette.KEY_REDESIGN_ACCENT, Palette.SPOTIFY_GREEN));
                } else {
                    Palette.install(app, prefs.getBoolean(Palette.KEY_AMOLED, false),
                            prefs.getInt(Palette.KEY_ACCENT, Palette.SPOTIFY_GREEN));
                }
                break;
            case 17:
                if (app != null) {
                    com.taurus.mod.haptics.ControlHaptics.install(app,
                            prefs.getBoolean(com.taurus.mod.haptics.ControlHaptics.KEY, false));
                }
                break;
            case 18: if (app != null) CrashReport.install(app); break;
            case 19: if (app != null) SettingsEntry.install(app); break;
            case 20: if (app != null) Welcome.install(app); break;
            case 21: if (app != null && redesigned) Redesign.install(app); break;
            case 22: if (app != null && prefs.getBoolean(PlayerButton.KEY, true)) PlayerButton.install(app); break;
            case 23: if (app != null) LoginHelp.install(app); break;
            case 24:
                if (app != null && lyrics) {
                    com.taurus.mod.lyrics.KaraokePage.menu = new PlayerButton.FromLyrics();
                    com.taurus.mod.lyrics.KaraokePage.install(app);
                    com.taurus.mod.lyrics.KaraokeCard.install(app);
                }
                break;
            default: break;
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
