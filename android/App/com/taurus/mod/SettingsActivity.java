package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.EditText;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;
import android.widget.Toast;
import com.taurus.mod.artistblock.ArtistBlock;
import com.taurus.mod.audio.AudioPreset;
import com.taurus.mod.audio.Effects;
import com.taurus.mod.fonts.AppFont;
import com.taurus.mod.look.Palette;
import com.taurus.mod.haptics.ControlHaptics;
import com.taurus.mod.haptics.MusicHaptics;
import com.taurus.mod.player.SpeedPitch;
import com.taurus.mod.lyrics.KaraokeCard;
import com.taurus.mod.lyrics.KaraokePage;
import com.taurus.mod.lyrics.KaraokeView;
import com.taurus.mod.lyrics.LyricsHook;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.lyrics.SpotifyLyricsEncoder;
import com.taurus.mod.redesign.Redesign;
import com.taurus.mod.tree.TreeRecorder;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;

/**
 * Mod Settings: the root page, and through the "page" extra its sub pages (Blocked artists, Listening
 * stats). One activity for all of them, so the manifest carries a single entry.
 */
public final class SettingsActivity extends Activity {
    static final String EXTRA_PAGE = "page";
    static final String PAGE_ARTISTS = "artists";
    static final String PAGE_STATS = "stats";
    static final String PAGE_WELCOME = "welcome";
    static final String PAGE_LYRICS = "lyrics";
    static final String PAGE_BLOCKED = "blocked";
    static final String PAGE_FLAGS = "flags";
    static final String PAGE_CONCERTS = "concerts";
    static final String PAGE_LOCAL_LYRICS = "local_lyrics";
    static final String PAGE_EDIT_INFO = "edit_info";
    static final String PAGE_MEANINGS = "meanings";
    static final int REQUEST_FONT = 65;
    static final int REQUEST_RECORDINGS = 53;

    private SharedPreferences prefs;
    private TextView presetValue;
    private StatsPage statsPage;
    private LocalLyricsPage localLyricsPage;
    private EditInfoPage editInfoPage;
    private TextView hapticsValue;
    private SeekBar hapticsBar;
    private static final int REQUEST_MIC = 61;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences(Mod.PREFS, MODE_PRIVATE);
    }

    @Override
    protected void onResume() {
        super.onResume();
        String page = getIntent().getStringExtra(EXTRA_PAGE);
        if (PAGE_ARTISTS.equals(page)) {
            new ArtistsPage(this).show();
        } else if (PAGE_LYRICS.equals(page)) {
            new LyricsPage(this).show();
        } else if (PAGE_EDIT_INFO.equals(page)) {
            editInfoPage = new EditInfoPage(this);
            editInfoPage.show();
        } else if (PAGE_MEANINGS.equals(page)) {
            new MeaningsPage(this).show();
        } else if (PAGE_CONCERTS.equals(page)) {
            new ConcertsPage(this).show();
        } else if (PAGE_LOCAL_LYRICS.equals(page)) {
            localLyricsPage = new LocalLyricsPage(this);
            localLyricsPage.show();
        } else if (PAGE_FLAGS.equals(page)) {
            new FlagsPage(this).show();
        } else if (PAGE_BLOCKED.equals(page)) {
            new BlockedPage(this).show();
        } else if (PAGE_WELCOME.equals(page)) {
            Welcome.show(this);
        } else if (PAGE_STATS.equals(page)) {
            if (statsPage == null) statsPage = new StatsPage(this);
            statsPage.show();
        } else {
            redraw();
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode == EditInfoPage.REQUEST_COVER && resultCode == RESULT_OK && data != null) {
            if (editInfoPage != null) editInfoPage.onCoverPicked(data);
        } else if (requestCode == LocalLyricsPage.REQUEST_PICK && resultCode == RESULT_OK && data != null) {
            if (localLyricsPage != null) localLyricsPage.onPicked(data);
        } else if (requestCode == REQUEST_FONT && resultCode == RESULT_OK && data != null && data.getData() != null) {
            importFont(data.getData());
        } else if (requestCode == StatsPage.REQUEST_IMPORT && resultCode == RESULT_OK && data != null) {
            if (statsPage == null) statsPage = new StatsPage(this);
            statsPage.onPicked(data);
        } else if (requestCode == REQUEST_RECORDINGS && resultCode == RESULT_OK && data != null && data.getData() != null) {
            saveRecordings(data.getData());
        } else if ((requestCode == Backup.REQUEST_SAVE || requestCode == Backup.REQUEST_OPEN)
                && resultCode == RESULT_OK && data != null && data.getData() != null) {
            try {
                if (requestCode == Backup.REQUEST_SAVE) {
                    Backup.save(this, data.getData());
                    Toast.makeText(this, "Settings saved.", Toast.LENGTH_SHORT).show();
                } else {
                    int n = Backup.restore(this, data.getData());
                    Toast.makeText(this, n + " settings restored. Restart Spotify for all of them to apply.",
                            Toast.LENGTH_LONG).show();
                }
            } catch (Exception e) {
                Toast.makeText(this, "Could not do that: " + e.getMessage(), Toast.LENGTH_LONG).show();
            }
        }
    }

    void open(String page) {
        startActivity(new Intent(this, SettingsActivity.class).putExtra(EXTRA_PAGE, page));
    }

    // --- the pages, as the iOS mod's Mod Settings (App/ModSettings.x, App/Pages.m) -------------

    static final String PAGE_APPEARANCE = "appearance";
    static final String PAGE_PLAYER = "player";
    static final String PAGE_LYRICS_SETTINGS = "lyrics_settings";
    static final String PAGE_AUDIO = "audio";
    static final String PAGE_VIBRATIONS = "vibrations";
    static final String PAGE_PRIVACY = "privacy";
    static final String PAGE_MOD = "mod";

    /** Draws the page this activity was opened for again, after a change that alters what it shows. */
    void redraw() {
        String page = getIntent().getStringExtra(EXTRA_PAGE);
        if (page == null) showRoot();
        else if (PAGE_APPEARANCE.equals(page)) showAppearance();
        else if (PAGE_PLAYER.equals(page)) showPlayer();
        else if (PAGE_LYRICS_SETTINGS.equals(page)) showLyricsSettings();
        else if (PAGE_AUDIO.equals(page)) showAudio();
        else if (PAGE_VIBRATIONS.equals(page)) showVibrations();
        else if (PAGE_PRIVACY.equals(page)) showPrivacy();
        else if (PAGE_MOD.equals(page)) showMod();
    }

    private void showRoot() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.masthead(this, "taurus"));
        root.addView(Ui.note(this, "Taurus " + BuildInfo.VERSION + " for Spotify"));

        String newer = UpdateCheck.newerBuild(this);
        if (newer != null) {
            root.addView(Ui.link(this, "encore_icon_arrow_down_24", "Taurus update available",
                    "Built " + newer + ". Tap to download and install it here.", null, new StartUpdate(this)));
        }
        UpdateCheck.refresh(this, new Redraw(this));
        root.addView(Ui.link(this, "encore_icon_repeat_24", "Search for updates",
                "Installs the newest Taurus for Android right here", null, new StartUpdate(this)));

        root.addView(Ui.section(this, ""));
        root.addView(Ui.link(this, "encore_icon_image_24", "Appearance", null,
                redesignStored() ? "Redesigned" : "Native", new Open(this, PAGE_APPEARANCE)));
        root.addView(Ui.link(this, "encore_icon_play_24", "Player", null, speedSummary(), new Open(this, PAGE_PLAYER)));
        root.addView(Ui.link(this, "encore_icon_subtitles_24", "Lyrics", null,
                prefs.getBoolean(Mod.KEY_LYRICS, true) ? "On" : "Off", new Open(this, PAGE_LYRICS_SETTINGS)));
        root.addView(Ui.link(this, "encore_icon_soundwave_24", "Audio effects", null,
                prefs.getBoolean(Mod.KEY_AUDIO, false) ? presetLabel() : "Off", new Open(this, PAGE_AUDIO)));
        root.addView(Ui.link(this, "encore_icon_device_mobile_24", "Vibrations", null,
                vibrationsSummary(), new Open(this, PAGE_VIBRATIONS)));
        root.addView(Ui.link(this, "encore_icon_medal_24", "Listening stats", null, null, new Open(this, PAGE_STATS)));

        root.addView(Ui.section(this, ""));
        root.addView(Ui.link(this, "encore_icon_ad_free_24", "Premium, ads & privacy", null,
                prefs.getBoolean(Mod.KEY_AD_BLOCK, true) ? "Ad Block on" : "Ad Block off", new Open(this, PAGE_PRIVACY)));
        int forced = com.taurus.mod.flags.Flags.chosen(prefs).size();
        root.addView(Ui.link(this, "encore_icon_enhance_24", "Labs & flags", null,
                forced == 0 ? null : forced + " forced", new Open(this, PAGE_FLAGS)));

        root.addView(Ui.section(this, ""));
        root.addView(Ui.link(this, "encore_icon_information_alt_24", "Mod", null, BuildInfo.VERSION, new Open(this, PAGE_MOD)));
        root.addView(Ui.note(this, "Taurus for Android · build " + UpdateCheck.ownBuild()));
        Ui.show(this, root);
    }

    private void showAppearance() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Appearance"));
        LinearLayout look = Ui.switchRow(this, "encore_icon_enhance_24", "Redesigned UI",
                Redesign.available() ? "Taurus's own look: glass tab bar and now playing bar, black throughout"
                        : "Needs Android 12",
                prefs.getBoolean(Mod.KEY_REDESIGN, false), new RestartToggle(this, Mod.KEY_REDESIGN));
        if (!Redesign.available()) {
            Ui.switchOf(look).setChecked(false);
            Ui.switchOf(look).setEnabled(false);
        }
        root.addView(look);
        if (!redesignStored()) {
            // The redesign is black throughout; only the native look has the switch.
            root.addView(Ui.switchRow(this, "encore_icon_hidden_24", "AMOLED black", "Spotify's dark greys turn black",
                    prefs.getBoolean(Palette.KEY_AMOLED, false), new RestartToggle(this, Palette.KEY_AMOLED)));
        }
        root.addView(Ui.link(this, "encore_icon_image_24", "Accent colour", "In place of Spotify's green",
                accentLabel(prefs.getInt(accentKey(), Palette.SPOTIFY_GREEN)), new AccentClick(this)));
        root.addView(Ui.link(this, "encore_icon_edit_24", "Font", "One font for the whole app",
                AppFont.NAMES[fontChoice()], new FontClick(this)));
        root.addView(Ui.note(this, "Some changes apply after you restart Spotify."));
        Ui.show(this, root);
    }

    private void showPlayer() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Player"));
        root.addView(Ui.section(this, "Speed & pitch"));
        SpeedPanel.addTo(this, root);
        root.addView(Ui.switchRow(this, "encore_icon_playback_speed_1x_24", "Taurus button on the player",
                "Left of ⋯: speed, pitch, reverb, the song's lyrics source and more",
                prefs.getBoolean(PlayerButton.KEY, true), new RestartToggle(this, PlayerButton.KEY)));
        BackgroundOptions.addTo(this, root);

        root.addView(Ui.section(this, ""));
        int blocked = ArtistBlock.list(this).size();
        root.addView(Ui.link(this, "encore_icon_ban_24", "Blocked artists", "Their songs are skipped as they start",
                blocked == 0 ? "None" : String.valueOf(blocked), new Open(this, PAGE_ARTISTS)));
        root.addView(Ui.link(this, "encore_icon_events_24", "Concerts", "Upcoming concerts of the artist playing now",
                null, new Open(this, PAGE_CONCERTS)));
        root.addView(Ui.link(this, "encore_icon_edit_24", "Edit info",
                "The song playing now under your title, artist, album and cover", null, new Open(this, PAGE_EDIT_INFO)));
        Ui.show(this, root);
    }

    private void showLyricsSettings() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Lyrics"));
        root.addView(Ui.section(this, "Sources"));
        root.addView(Ui.switchRow(this, "Lyrics for every track", "Even where Spotify has none",
                prefs.getBoolean(Mod.KEY_LYRICS, true), new RestartToggle(this, Mod.KEY_LYRICS)));
        root.addView(Ui.link(this, null, "Sources", "Order, sources on and off", LyricsSources.summary(prefs),
                new Open(this, PAGE_LYRICS)));
        root.addView(Ui.link(this, null, "Imported LRC files", "Link an .lrc file to a local song",
                null, new Open(this, PAGE_LOCAL_LYRICS)));
        root.addView(Ui.section(this, "Display"));
        root.addView(Ui.switchRow(this, "Apple Music style", "Taurus draws the full screen lyrics itself: big lines, words filling in, the rest dimmed",
                prefs.getBoolean(KaraokePage.KEY, true), new LyricsToggle(prefs, KaraokePage.KEY)));
        root.addView(Ui.switchRow(this, "Lyrics card in the player", "The player's lyrics preview in the same style, the sung word lit",
                prefs.getBoolean(KaraokeCard.KEY, true), new LyricsToggle(prefs, KaraokeCard.KEY)));
        root.addView(Ui.switchRow(this, "Blur lines further away", "In the Apple Music style lyrics, as on iOS",
                prefs.getBoolean(KaraokePage.KEY_BLUR, true), new LyricsToggle(prefs, KaraokePage.KEY_BLUR)));
        root.addView(Ui.switchRow(this, "Word by word", "Sweep each word as it is sung, where the source has the timing",
                prefs.getBoolean(LyricsPage.KEY_WORD_BY_WORD, true), new LyricsToggle(prefs, LyricsPage.KEY_WORD_BY_WORD)));
        root.addView(Ui.switchRow(this, "Simulate word timing", "Lyrics timed by the line swept word by word too",
                prefs.getBoolean(SpotifyLyricsEncoder.KEY_SIMULATE, true),
                new LyricsToggle(prefs, SpotifyLyricsEncoder.KEY_SIMULATE)));
        root.addView(Ui.section(this, "Timing"));
        SeekBar delay = new SeekBar(this);
        delay.setMax(40);
        delay.setProgress(Math.max(0, Math.min(40, prefs.getInt(SpotifyLyricsEncoder.KEY_DELAY, 0) / 25)));
        LinearLayout delayRow = Ui.slider(this, "General delay", delay);
        TextView delayValue = Ui.sliderValue(delayRow);
        delayValue.setText(delay.getProgress() * 25 + " ms");
        delay.setOnSeekBarChangeListener(new DelayChange(prefs, delayValue));
        root.addView(delayRow);
        root.addView(Ui.note(this, "Shows every line later, for headphones that lag. Applies to the lyrics of the mod's sources, from the next song."));
        root.addView(Ui.link(this, null, "Meanings", "What Genius says about the lines of the song playing now",
                null, new Open(this, PAGE_MEANINGS)));
        root.addView(Ui.note(this, "Turning lyrics on or off applies after you restart Spotify."));
        Ui.show(this, root);
    }

    private void showAudio() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Audio effects"));
        root.addView(Ui.switchRow(this, "encore_icon_soundwave_24", "Audio effects",
                "15-band equalizer, compressor and limiter, widening and reverb on Spotify's sound",
                prefs.getBoolean(Mod.KEY_AUDIO, false), new AudioToggle(this)));
        LinearLayout preset = Ui.link(this, null, "Preset", null, presetLabel(), new PresetClick(this));
        presetValue = (TextView) preset.getChildAt(1);
        root.addView(preset);
        root.addView(Ui.note(this, "Compressor and limiter need Android 9; below it the system equalizer plays the preset."));
        Ui.show(this, root);
    }

    private void showVibrations() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Vibrations"));
        root.addView(Ui.switchRow(this, "encore_icon_device_mobile_24", "Music haptics",
                "The phone taps along with the kicks and the bass",
                prefs.getBoolean(MusicHaptics.KEY, false) && MusicHaptics.permitted(this), new HapticsToggle(this)));
        hapticsBar = new SeekBar(this);
        hapticsBar.setMax(9);
        hapticsBar.setProgress(Math.max(0, Math.min(9, prefs.getInt(MusicHaptics.KEY_STRENGTH, 70) / 10 - 1)));
        LinearLayout strength = Ui.slider(this, "Strength", hapticsBar);
        hapticsValue = Ui.sliderValue(strength);
        root.addView(strength);
        hapticsBar.setOnSeekBarChangeListener(new HapticsStrength(this));
        refreshHaptics();
        root.addView(Ui.note(this, "Android guards listening to the music behind the microphone permission; nothing is recorded."));
        root.addView(Ui.switchRow(this, "encore_icon_play_24", "Vibration on controls",
                "A short tick for play, pause, skip, shuffle, repeat and the heart",
                prefs.getBoolean(ControlHaptics.KEY, false), new ControlHapticsToggle(prefs)));
        Ui.show(this, root);
    }

    private void showPrivacy() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Premium, ads & privacy"));
        root.addView(Ui.switchRow(this, "encore_icon_ad_free_24", "Ad Block", "Spotify's ad calls are answered empty",
                prefs.getBoolean(Mod.KEY_AD_BLOCK, true), new RestartToggle(this, Mod.KEY_AD_BLOCK)));
        root.addView(Ui.switchRow(this, "encore_icon_gem_24", "Hide upsells",
                "Premium prompts, in-app messages and upsell offers answered empty",
                prefs.getBoolean(Mod.KEY_HIDE_UPSELLS, true), new RestartToggle(this, Mod.KEY_HIDE_UPSELLS)));
        root.addView(Ui.switchRow(this, "encore_icon_locked_24", "Privacy",
                "Comscore off, the advertising ID zeroed",
                prefs.getBoolean(Mod.KEY_PRIVACY, true), new RestartToggle(this, Mod.KEY_PRIVACY)));
        root.addView(Ui.section(this, ""));
        root.addView(Ui.link(this, "encore_icon_chart_down_24", "Blocked so far",
                "Ad calls, upsells and tracker calls stopped", null, new Open(this, PAGE_BLOCKED)));
        root.addView(Ui.note(this, "Applies after you restart Spotify."));
        Ui.show(this, root);
    }

    private void showMod() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Mod"));
        root.addView(Ui.link(this, "encore_icon_information_alt_24", "Version", "Build " + UpdateCheck.ownBuild(),
                BuildInfo.VERSION, new OpenUrl(this, UpdateCheck.RELEASE_PAGE)));
        root.addView(Ui.link(this, "encore_icon_external_link_24", "Taurus on GitHub", null, null,
                new OpenUrl(this, UpdateCheck.RELEASE_PAGE)));
        int errors = CrashReport.caughtCount(this);
        root.addView(Ui.link(this, "encore_icon_report_abuse_24", "Report a problem",
                "Sends the last crash and the errors caught to Taurus on GitHub",
                errors == 0 ? null : errors + (errors == 1 ? " error" : " errors"), new ReportClick(this)));

        root.addView(Ui.section(this, "Settings"));
        root.addView(Ui.button(this, "Restart Spotify", new Welcome.Restart(this)));
        root.addView(Ui.button(this, "Back up settings", new BackupClick(this, 0)));
        root.addView(Ui.button(this, "Restore settings", new BackupClick(this, 1)));
        root.addView(Ui.button(this, "Reset all settings", new BackupClick(this, 2)));
        root.addView(Ui.button(this, "Show the welcome page", new Open(this, PAGE_WELCOME)));

        root.addView(Ui.section(this, "Developer"));
        root.addView(Ui.switchRow(this, "Record view trees", "Writes each screen's view hierarchy to a file",
                prefs.getBoolean(Mod.KEY_TREES, false), new TreeToggle(this)));
        root.addView(Ui.button(this, "Save recordings as a file", new RecordingsClick(this, 0)));
        root.addView(Ui.button(this, "Share the lyrics log", new RecordingsClick(this, 1)));
        root.addView(Ui.button(this, "Share latest recorded tree", new ShareClick(this)));
        root.addView(Ui.button(this, "Delete recordings", new RecordingsClick(this, 2)));
        root.addView(Ui.note(this, "With recording on, every screen you open is written down once it settles: "
                + TreeRecorder.all(this).length + " so far. The file holds them all and the lyrics log, "
                + "what happened to the last songs' lyrics."));
        Ui.show(this, root);
    }

    private String speedSummary() {
        int speed = prefs.getInt(SpeedPitch.KEY_SPEED, 100);
        return speed == 100 && prefs.getInt(SpeedPitch.KEY_PITCH, 100) == 100 ? null : speed / 100f + "×";
    }

    private String vibrationsSummary() {
        boolean music = prefs.getBoolean(MusicHaptics.KEY, false) && MusicHaptics.permitted(this);
        boolean controls = prefs.getBoolean(ControlHaptics.KEY, false);
        if (music && controls) return "Music, controls";
        if (music) return "Music";
        if (controls) return "Controls";
        return "Off";
    }

    /** A switch that needs a restart: saved, then the offer to restart now, as on iOS. */
    private static final class RestartToggle implements CompoundButton.OnCheckedChangeListener {
        private final SettingsActivity owner;
        private final String key;

        RestartToggle(SettingsActivity owner, String key) {
            this.owner = owner;
            this.key = key;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean on) {
            owner.prefs.edit().putBoolean(key, on).apply();
            Ui.dialog(owner)
                    .setTitle("Restart Spotify")
                    .setMessage("This applies when Spotify starts again.")
                    .setPositiveButton("Restart now", new RestartNow(owner))
                    .setNegativeButton("Later", null)
                    .show();
        }
    }

    private static final class RestartNow implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        RestartNow(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            Welcome.restartSpotify(owner);
        }
    }

    private static final class ReportClick implements View.OnClickListener {
        private final SettingsActivity activity;

        ReportClick(SettingsActivity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            CrashReport.reportNow(activity);
        }
    }

    // --- music haptics -------------------------------------------------------------------------

    void setHaptics(boolean on) {
        if (on && !MusicHaptics.permitted(this) && android.os.Build.VERSION.SDK_INT >= 23) {
            requestPermissions(new String[] {android.Manifest.permission.RECORD_AUDIO}, REQUEST_MIC);
            return;
        }
        prefs.edit().putBoolean(MusicHaptics.KEY, on).apply();
        refreshHaptics();
    }

    void refreshHaptics() {
        int strength = (hapticsBar.getProgress() + 1) * 10;
        prefs.edit().putInt(MusicHaptics.KEY_STRENGTH, strength).apply();
        hapticsValue.setText(strength + " %");
        MusicHaptics.configure(prefs.getBoolean(MusicHaptics.KEY, false) && MusicHaptics.permitted(this), strength);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(requestCode, permissions, results);
        if (requestCode != REQUEST_MIC) return;
        boolean granted = results.length > 0 && results[0] == android.content.pm.PackageManager.PERMISSION_GRANTED;
        prefs.edit().putBoolean(MusicHaptics.KEY, granted).apply();
        if (!granted) Toast.makeText(this, "Music haptics need the microphone permission.", Toast.LENGTH_LONG).show();
        redraw();
    }

    // --- accent colour -------------------------------------------------------------------------

    private boolean redesignStored() {
        return prefs.getBoolean(Mod.KEY_REDESIGN, false) && Redesign.available();
    }

    /** Each look keeps its own accent, as on iOS. */
    String accentKey() {
        return redesignStored() ? Palette.KEY_REDESIGN_ACCENT : Palette.KEY_ACCENT;
    }

    static String accentLabel(int rgb) {
        if (rgb < 0 || rgb > 0xFFFFFF) return Palette.ACCENT_NAMES[0];
        for (int i = 1; i < Palette.ACCENTS.length; i++) {
            if (Palette.ACCENTS[i] == rgb) return Palette.ACCENT_NAMES[i];
        }
        return String.format("#%06X", rgb);
    }

    void pickAccent() {
        Ui.dialog(this).setTitle("Accent colour").setItems(Palette.ACCENT_NAMES, new AccentChosen(this))
                .show();
    }

    void setAccent(int index) {
        if (index >= Palette.ACCENTS.length) {
            EditText hex = new EditText(this);
            hex.setHint("#1ED760");
            hex.setSingleLine(true);
            int current = prefs.getInt(accentKey(), Palette.SPOTIFY_GREEN);
            if (current >= 0) hex.setText(String.format("#%06X", current));
            Ui.dialog(this).setTitle("Your own accent").setView(hex)
                    .setPositiveButton("Use", new HexEntered(this, hex)).setNegativeButton("Cancel", null).show();
            return;
        }
        saveAccent(Palette.ACCENTS[index]);
    }

    void saveAccent(int rgb) {
        prefs.edit().putInt(accentKey(), rgb).apply();
        Toast.makeText(this, "Restart Spotify for the colour to apply.", Toast.LENGTH_SHORT).show();
        redraw();
    }

    /** "#RRGGBB" or "RRGGBB" as 0xRRGGBB, or -2 when it is not one. */
    static int parseHex(String text) {
        String t = text == null ? "" : text.trim();
        if (t.startsWith("#")) t = t.substring(1);
        if (t.length() != 6) return -2;
        try {
            return Integer.parseInt(t, 16);
        } catch (NumberFormatException e) {
            return -2;
        }
    }

    private static final class AccentClick implements View.OnClickListener {
        private final SettingsActivity owner;

        AccentClick(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            owner.pickAccent();
        }
    }

    private static final class AccentChosen implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        AccentChosen(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            owner.setAccent(which);
        }
    }

    private static final class HexEntered implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;
        private final EditText field;

        HexEntered(SettingsActivity owner, EditText field) {
            this.owner = owner;
            this.field = field;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            int rgb = parseHex(field.getText().toString());
            if (rgb < 0) {
                Toast.makeText(owner, "Six hex digits, like #1ED760.", Toast.LENGTH_LONG).show();
                return;
            }
            owner.saveAccent(rgb);
        }
    }

    // --- font ---------------------------------------------------------------------------------

    private int fontChoice() {
        int i = prefs.getInt(AppFont.KEY, AppFont.SPOTIFY);
        return i < 0 || i >= AppFont.NAMES.length ? AppFont.SPOTIFY : i;
    }

    void pickFont() {
        Ui.dialog(this).setTitle("Font").setItems(AppFont.NAMES, new FontChosen(this)).show();
    }

    void setFont(int index) {
        if (index == AppFont.OWN) {
            // A file is picked first; the choice is stored once it reads as a font.
            Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            pick.addCategory(Intent.CATEGORY_OPENABLE);
            pick.setType("*/*");
            try {
                startActivityForResult(pick, REQUEST_FONT);
            } catch (Exception e) {
                Toast.makeText(this, "No file picker on this phone.", Toast.LENGTH_LONG).show();
            }
            return;
        }
        prefs.edit().putInt(AppFont.KEY, index).apply();
        Toast.makeText(this, "Restart Spotify for the font to apply.", Toast.LENGTH_SHORT).show();
        redraw();
    }

    private void importFont(android.net.Uri uri) {
        File target = AppFont.ownFile(getFilesDir());
        File parent = target.getParentFile();
        if (parent != null && !parent.isDirectory()) parent.mkdirs();
        File temp = new File(target.getPath() + ".new");
        try {
            java.io.InputStream in = getContentResolver().openInputStream(uri);
            java.io.FileOutputStream out = new java.io.FileOutputStream(temp);
            try {
                byte[] b = new byte[16384];
                int n;
                while (in != null && (n = in.read(b)) > 0) out.write(b, 0, n);
            } finally {
                out.close();
                if (in != null) in.close();
            }
            if (!AppFont.readable(temp)) {
                temp.delete();
                Toast.makeText(this, "That file is not a font Android can read (.ttf or .otf).", Toast.LENGTH_LONG).show();
                return;
            }
            if (target.exists()) target.delete();
            if (!temp.renameTo(target)) throw new IOException("can't keep the file");
            prefs.edit().putInt(AppFont.KEY, AppFont.OWN).apply();
            Toast.makeText(this, "Font imported. Restart Spotify for it to apply.", Toast.LENGTH_LONG).show();
        } catch (Exception e) {
            temp.delete();
            Toast.makeText(this, "Could not import that font: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    private static final class ControlHapticsToggle implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;

        ControlHapticsToggle(SharedPreferences prefs) {
            this.prefs = prefs;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean on) {
            prefs.edit().putBoolean(ControlHaptics.KEY, on).apply();
            ControlHaptics.configure(on);
        }
    }

    private static final class FontClick implements View.OnClickListener {
        private final SettingsActivity owner;

        FontClick(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            owner.pickFont();
        }
    }

    private static final class FontChosen implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        FontChosen(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            owner.setFont(which);
        }
    }

    // --- audio effects and developer -----------------------------------------------------------

    private String presetLabel() {
        int i = prefs.getInt(Mod.KEY_AUDIO_PRESET, 7);
        if (i < 0 || i >= AudioPreset.BUILT_IN.length) i = 7;
        return AudioPreset.BUILT_IN[i].name + " — " + AudioPreset.BUILT_IN[i].detail;
    }

    void pickPreset() {
        String[] names = new String[AudioPreset.BUILT_IN.length];
        for (int i = 0; i < names.length; i++) names[i] = AudioPreset.BUILT_IN[i].name;
        Ui.dialog(this).setTitle("Preset").setItems(names, new PresetChosen(this)).show();
    }

    void setPreset(int index) {
        prefs.edit().putInt(Mod.KEY_AUDIO_PRESET, index).apply();
        Effects.configure(prefs.getBoolean(Mod.KEY_AUDIO, false), index);
        presetValue.setText(presetLabel());
    }

    void recordings(int what) {
        if (what == 0) {
            Intent i = new Intent(Intent.ACTION_CREATE_DOCUMENT);
            i.addCategory(Intent.CATEGORY_OPENABLE);
            i.setType("text/plain");
            i.putExtra(Intent.EXTRA_TITLE, "taurus-recordings.txt");
            startActivityForResult(i, REQUEST_RECORDINGS);
        } else if (what == 1) {
            String log = com.taurus.mod.lyrics.LyricsLog.text();
            if (log.isEmpty()) log = "(nothing yet: play a song and open its lyrics first)";
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("text/plain");
            send.putExtra(Intent.EXTRA_SUBJECT, "Taurus lyrics log");
            send.putExtra(Intent.EXTRA_TEXT, header() + "\n" + log);
            startActivity(Intent.createChooser(send, "Share the lyrics log"));
        } else {
            TreeRecorder.clear(this);
            Toast.makeText(this, "Recordings deleted.", Toast.LENGTH_SHORT).show();
            redraw();
        }
    }

    private String header() {
        String spotify = "?";
        try {
            spotify = getPackageManager().getPackageInfo(getPackageName(), 0).versionName;
        } catch (Throwable ignored) {
            // unknown
        }
        return "Taurus " + BuildInfo.VERSION + " (" + BuildInfo.COMMIT.substring(0, Math.min(7, BuildInfo.COMMIT.length()))
                + "), Spotify " + spotify + ", Android " + android.os.Build.VERSION.RELEASE + ", "
                + android.os.Build.MANUFACTURER + " " + android.os.Build.MODEL + "\n";
    }

    private void saveRecordings(android.net.Uri uri) {
        try {
            java.io.OutputStream out = getContentResolver().openOutputStream(uri);
            if (out == null) throw new IOException("no file");
            try {
                out.write(header().getBytes("UTF-8"));
                out.write("\n=== lyrics log ===\n".getBytes("UTF-8"));
                out.write(com.taurus.mod.lyrics.LyricsLog.text().getBytes("UTF-8"));
                File[] trees = TreeRecorder.all(this);
                byte[] buf = new byte[8192];
                for (File f : trees) {
                    out.write(("\n=== " + f.getName() + " ===\n").getBytes("UTF-8"));
                    FileInputStream in = new FileInputStream(f);
                    try {
                        int n;
                        while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
                    } finally {
                        in.close();
                    }
                }
            } finally {
                out.close();
            }
            Toast.makeText(this, "Saved: the lyrics log and " + TreeRecorder.all(this).length + " screens.",
                    Toast.LENGTH_LONG).show();
        } catch (Exception e) {
            Toast.makeText(this, "Could not save: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    private static final class RecordingsClick implements View.OnClickListener {
        private final SettingsActivity owner;
        private final int what;

        RecordingsClick(SettingsActivity owner, int what) {
            this.owner = owner;
            this.what = what;
        }

        @Override
        public void onClick(View v) {
            owner.recordings(what);
        }
    }

    void shareLatestTree() {
        File f = TreeRecorder.latest(this);
        if (f == null) {
            Toast.makeText(this, "No tree recorded yet: turn recording on and open a Spotify screen.", Toast.LENGTH_LONG).show();
            return;
        }
        try {
            FileInputStream in = new FileInputStream(f);
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            int total = 0;
            while ((n = in.read(buf)) > 0 && total < 200000) {
                out.write(buf, 0, n);
                total += n;
            }
            in.close();
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("text/plain");
            send.putExtra(Intent.EXTRA_SUBJECT, f.getName());
            send.putExtra(Intent.EXTRA_TEXT, new String(out.toByteArray(), "UTF-8"));
            startActivity(Intent.createChooser(send, "Share view tree"));
        } catch (IOException e) {
            Toast.makeText(this, "Could not read " + f.getName(), Toast.LENGTH_LONG).show();
        }
    }

    void confirmReset() {
        Ui.dialog(this)
                .setTitle("Reset all settings?")
                .setMessage("Every Taurus setting goes back to how it was installed, blocked artists included. "
                        + "Listening stats are kept.")
                .setPositiveButton("Reset", new ResetChosen(this))
                .setNegativeButton("Cancel", null)
                .show();
    }

    // --- listeners: named classes, d8 trips over anonymous ones in this setup --------------------

    private static final class Redraw implements Runnable {
        private final SettingsActivity owner;

        Redraw(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void run() {
            owner.runOnUiThread(new RedrawOnUi(owner));
        }
    }

    private static final class RedrawOnUi implements Runnable {
        private final SettingsActivity owner;

        RedrawOnUi(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void run() {
            if (!owner.isFinishing() && owner.getIntent().getStringExtra(EXTRA_PAGE) == null) owner.redraw();
        }
    }

    private static final class StartUpdate implements View.OnClickListener {
        private final SettingsActivity owner;

        StartUpdate(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            try {
                Updater.start(owner);
            } catch (Throwable t) {
                CrashGuard.caught("updater", t);
            }
        }
    }

    private static final class OpenUrl implements View.OnClickListener {
        private final SettingsActivity owner;
        private final String url;

        OpenUrl(SettingsActivity owner, String url) {
            this.owner = owner;
            this.url = url;
        }

        @Override
        public void onClick(View v) {
            try {
                owner.startActivity(new Intent(Intent.ACTION_VIEW, android.net.Uri.parse(url)));
            } catch (Exception e) {
                Toast.makeText(owner, url, Toast.LENGTH_LONG).show();
            }
        }
    }

    private static final class BackupClick implements View.OnClickListener {
        private final SettingsActivity owner;
        private final int what;

        BackupClick(SettingsActivity owner, int what) {
            this.owner = owner;
            this.what = what;
        }

        @Override
        public void onClick(View v) {
            if (what == 0) {
                Backup.pickSaveTarget(owner);
            } else if (what == 1) {
                Backup.pickBackup(owner);
            } else {
                owner.confirmReset();
            }
        }
    }

    private static final class ResetChosen implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        ResetChosen(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            Backup.reset(owner);
            Effects.configure(false, 7);
            SpeedPitch.configure(100, 100, true);
            Toast.makeText(owner, "Settings reset. Restart Spotify for all of them to apply.", Toast.LENGTH_LONG).show();
            owner.redraw();
        }
    }

    /** The lyrics options the hook and the encoder read, from the stored choices; at launch and on a change. */
    static void applyLyricsOptions(SharedPreferences p) {
        LyricsHook.wordByWord = p.getBoolean(LyricsPage.KEY_WORD_BY_WORD, true);
        SpotifyLyricsEncoder.simulateWords = p.getBoolean(SpotifyLyricsEncoder.KEY_SIMULATE, true);
        SpotifyLyricsEncoder.delayMs = p.getInt(SpotifyLyricsEncoder.KEY_DELAY, 0);
        KaraokePage.enabled = p.getBoolean(KaraokePage.KEY, true);
        KaraokeCard.enabled = p.getBoolean(KaraokeCard.KEY, true);
        KaraokeView.setBlurDistance(p.getBoolean(KaraokePage.KEY_BLUR, true));
        BackgroundOptions.apply(p);
    }

    private static final class LyricsToggle implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;
        private final String key;

        LyricsToggle(SharedPreferences prefs, String key) {
            this.prefs = prefs;
            this.key = key;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(key, isChecked).apply();
            applyLyricsOptions(prefs);
        }
    }

    private static final class DelayChange implements SeekBar.OnSeekBarChangeListener {
        private final SharedPreferences prefs;
        private final TextView value;

        DelayChange(SharedPreferences prefs, TextView value) {
            this.prefs = prefs;
            this.value = value;
        }

        @Override
        public void onProgressChanged(SeekBar bar, int progress, boolean fromUser) {
            value.setText(progress * 25 + " ms");
            if (!fromUser) return;
            prefs.edit().putInt(SpotifyLyricsEncoder.KEY_DELAY, progress * 25).apply();
            applyLyricsOptions(prefs);
        }

        @Override
        public void onStartTrackingTouch(SeekBar bar) {}

        @Override
        public void onStopTrackingTouch(SeekBar bar) {}
    }

    private static final class PlainToggle implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;
        private final String key;

        PlainToggle(SharedPreferences prefs, String key) {
            this.prefs = prefs;
            this.key = key;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(key, isChecked).apply();
        }
    }

    private static final class Open implements View.OnClickListener {
        private final SettingsActivity owner;
        private final String page;

        Open(SettingsActivity owner, String page) {
            this.owner = owner;
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            owner.open(page);
        }
    }

    private static final class HapticsToggle implements CompoundButton.OnCheckedChangeListener {
        private final SettingsActivity owner;

        HapticsToggle(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            owner.setHaptics(isChecked);
        }
    }

    private static final class HapticsStrength implements SeekBar.OnSeekBarChangeListener {
        private final SettingsActivity owner;

        HapticsStrength(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onProgressChanged(SeekBar bar, int progress, boolean fromUser) {
            if (fromUser) owner.refreshHaptics();
        }

        @Override
        public void onStartTrackingTouch(SeekBar bar) {}

        @Override
        public void onStopTrackingTouch(SeekBar bar) {}
    }

    private static final class AudioToggle implements CompoundButton.OnCheckedChangeListener {
        private final SettingsActivity owner;

        AudioToggle(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            owner.prefs.edit().putBoolean(Mod.KEY_AUDIO, isChecked).apply();
            Effects.configure(isChecked, owner.prefs.getInt(Mod.KEY_AUDIO_PRESET, 7));
        }
    }

    private static final class TreeToggle implements CompoundButton.OnCheckedChangeListener {
        private final SettingsActivity owner;

        TreeToggle(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            owner.prefs.edit().putBoolean(Mod.KEY_TREES, isChecked).apply();
            TreeRecorder.enabled = isChecked;
        }
    }

    private static final class PresetClick implements View.OnClickListener {
        private final SettingsActivity owner;

        PresetClick(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            owner.pickPreset();
        }
    }

    private static final class PresetChosen implements DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        PresetChosen(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            owner.setPreset(which);
        }
    }

    private static final class ShareClick implements View.OnClickListener {
        private final SettingsActivity owner;

        ShareClick(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            owner.shareLatestTree();
        }
    }
}
