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

    private SharedPreferences prefs;
    private TextView presetValue;
    private TextView speedValue;
    private TextView pitchValue;
    private SeekBar speedBar;
    private SeekBar pitchBar;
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
            showRoot();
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

    private void showRoot() {
        LinearLayout root = Ui.column(this);
        root.addView(Ui.title(this, "Taurus Mod"));
        root.addView(Ui.note(this, "The look, Ad Block, Hide upsells, Privacy and Lyrics apply at Spotify's next start. Everything "
                + "else applies at once."));
        String newer = UpdateCheck.newerBuild(this);
        if (newer != null) {
            root.addView(Ui.section(this, "Update"));
            root.addView(Ui.link(this, "A newer Taurus is out", "Built " + newer + ". Opens the download page.",
                    new OpenUrl(this, UpdateCheck.RELEASE_PAGE)));
        }
        UpdateCheck.refresh(this, new Redraw(this));

        root.addView(Ui.section(this, "Look"));
        LinearLayout look = Ui.switchRow(this, "Redesigned UI",
                Redesign.available() ? "Glass tab bar and now playing bar, the page showing through." : "Needs Android 12.",
                prefs.getBoolean(Mod.KEY_REDESIGN, false), new PlainToggle(prefs, Mod.KEY_REDESIGN));
        if (!Redesign.available()) {
            Ui.switchOf(look).setChecked(false);
            Ui.switchOf(look).setEnabled(false);
        }
        root.addView(look);
        if (!redesignStored()) {
            // The redesign is black throughout; only the native look has the switch.
            root.addView(Ui.switchRow(this, "AMOLED black", "Spotify's dark greys turn black. Applies at the next start.",
                    prefs.getBoolean(Palette.KEY_AMOLED, false), new PlainToggle(prefs, Palette.KEY_AMOLED)));
        }
        root.addView(Ui.link(this, "Accent colour", accentLabel(prefs.getInt(accentKey(), Palette.SPOTIFY_GREEN))
                + " · in place of Spotify's green, at the next start", new AccentClick(this)));
        root.addView(Ui.link(this, "Font", AppFont.NAMES[fontChoice()] + " · applies at the next start",
                new FontClick(this)));

        root.addView(Ui.section(this, "Behaviour"));
        root.addView(Ui.switchRow(this, "Ad Block", "Blocks Spotify's ad-serving calls.",
                prefs.getBoolean(Mod.KEY_AD_BLOCK, true), new PlainToggle(prefs, Mod.KEY_AD_BLOCK)));
        root.addView(Ui.switchRow(this, "Hide upsells", "Premium prompts, in-app messages and upsell offers answered "
                + "empty.", prefs.getBoolean(Mod.KEY_HIDE_UPSELLS, true), new PlainToggle(prefs, Mod.KEY_HIDE_UPSELLS)));
        root.addView(Ui.switchRow(this, "Privacy", "Disables Comscore and spoofs the advertising ID.",
                prefs.getBoolean(Mod.KEY_PRIVACY, true), new PlainToggle(prefs, Mod.KEY_PRIVACY)));
        root.addView(Ui.link(this, "Blocked so far", "Ad calls, upsells and tracker calls stopped", new Open(this, PAGE_BLOCKED)));
        root.addView(Ui.switchRow(this, "Lyrics", "Lyrics from Musixmatch, NetEase and LRCLIB where Spotify has none, "
                + "word by word where they have it.", prefs.getBoolean(Mod.KEY_LYRICS, true), new PlainToggle(prefs, Mod.KEY_LYRICS)));
        root.addView(Ui.link(this, "Lyrics sources", "Order, sources on and off, word by word", new Open(this, PAGE_LYRICS)));
        root.addView(Ui.link(this, "Lyrics for local songs", "Link an .lrc file to a local song and read along",
                new Open(this, PAGE_LOCAL_LYRICS)));

        root.addView(Ui.section(this, "Player"));
        addSpeedPitch(root);
        int blocked = ArtistBlock.list(this).size();
        root.addView(Ui.link(this, "Blocked artists", blocked == 0 ? "None" : blocked + (blocked == 1 ? " artist" : " artists"),
                new Open(this, PAGE_ARTISTS)));
        root.addView(Ui.link(this, "Listening stats", "Your top songs, artists and albums", new Open(this, PAGE_STATS)));
        root.addView(Ui.link(this, "Concerts", "Upcoming concerts of the artists playing now", new Open(this, PAGE_CONCERTS)));
        root.addView(Ui.link(this, "Edit info", "The song playing now under your title, artist, album and cover",
                new Open(this, PAGE_EDIT_INFO)));
        root.addView(Ui.link(this, "Meanings", "What Genius says about the lines of the song playing now",
                new Open(this, PAGE_MEANINGS)));

        root.addView(Ui.section(this, "Audio effects"));
        root.addView(Ui.switchRow(this, "Audio effects", "Applies the preset below to Spotify's output: 15 bands, compressor "
                + "and limiter from Android 9 (DynamicsProcessing), the system equalizer below; widening and reverb.", prefs.getBoolean(Mod.KEY_AUDIO, false),
                new AudioToggle(this)));
        presetValue = Ui.text(this, presetLabel(), 13, Ui.ACCENT, 0, Ui.dp(this, 6));
        LinearLayout presetRow = new LinearLayout(this);
        presetRow.setOrientation(LinearLayout.VERTICAL);
        presetRow.setPadding(0, Ui.dp(this, 8), 0, Ui.dp(this, 8));
        presetRow.addView(Ui.text(this, "Preset", 17, Color.WHITE, 0, 0));
        presetRow.addView(presetValue);
        presetRow.setOnClickListener(new PresetClick(this));
        root.addView(presetRow);
        root.addView(Ui.switchRow(this, "Music haptics", "The phone taps along with the kicks and the bass. Android guards "
                + "listening to the music behind the microphone permission; nothing is recorded.",
                prefs.getBoolean(MusicHaptics.KEY, false) && MusicHaptics.permitted(this), new HapticsToggle(this)));
        hapticsValue = Ui.text(this, "", 15, Color.WHITE, Ui.dp(this, 4), 0);
        root.addView(hapticsValue);
        hapticsBar = new SeekBar(this);
        hapticsBar.setMax(9);
        hapticsBar.setProgress(Math.max(0, Math.min(9, prefs.getInt(MusicHaptics.KEY_STRENGTH, 70) / 10 - 1)));
        hapticsBar.setOnSeekBarChangeListener(new HapticsStrength(this));
        root.addView(hapticsBar);
        refreshHaptics();
        root.addView(Ui.switchRow(this, "Vibration on controls", "A short tick for play, pause, skip, shuffle, repeat "
                + "and the heart.", prefs.getBoolean(ControlHaptics.KEY, false), new ControlHapticsToggle(prefs)));

        root.addView(Ui.section(this, "Spotify"));
        int forced = com.taurus.mod.flags.Flags.chosen(prefs).size();
        root.addView(Ui.link(this, "Spotify flags", "Labs, and every on/off flag Spotify reads"
                + (forced == 0 ? "" : " · " + forced + " forced"), new Open(this, PAGE_FLAGS)));

        root.addView(Ui.section(this, "Mod"));
        root.addView(Ui.button(this, "Restart Spotify", new Welcome.Restart(this)));
        root.addView(Ui.button(this, "Back up settings", new BackupClick(this, 0)));
        root.addView(Ui.button(this, "Restore settings", new BackupClick(this, 1)));
        root.addView(Ui.button(this, "Reset all settings", new BackupClick(this, 2)));
        root.addView(Ui.button(this, "Show the welcome page", new Open(this, PAGE_WELCOME)));
        int errors = CrashReport.caughtCount(this);
        root.addView(Ui.link(this, "Report a problem", (errors == 0 ? "Sends the last crash" : errors
                + (errors == 1 ? " error" : " errors") + " caught and kept from crashing Spotify; sends them and the last crash")
                + " to Taurus on GitHub", new ReportClick(this)));
        root.addView(Ui.link(this, "Taurus on GitHub", "Taurus " + BuildInfo.VERSION + " · build " + UpdateCheck.ownBuild(),
                new OpenUrl(this, UpdateCheck.RELEASE_PAGE)));

        root.addView(Ui.section(this, "Developer"));
        root.addView(Ui.switchRow(this, "Record view trees", "Writes each screen's view hierarchy to a file while Spotify "
                + "runs, so native tweaks can be built against real screens.", prefs.getBoolean(Mod.KEY_TREES, false),
                new TreeToggle(this)));
        root.addView(Ui.button(this, "Share latest recorded tree", new ShareClick(this)));

        Ui.show(this, root);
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

    // --- speed and pitch -----------------------------------------------------------------------

    private void addSpeedPitch(LinearLayout root) {
        boolean follow = prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true);
        speedValue = Ui.text(this, "", 17, Color.WHITE, Ui.dp(this, 8), 0);
        root.addView(speedValue);
        speedBar = bar(prefs.getInt(SpeedPitch.KEY_SPEED, 100));
        root.addView(speedBar);

        LinearLayout followRow = Ui.switchRow(this, "Pitch follows speed",
                "Like a record: faster is higher. Off, the speed changes and the pitch has its own slider.", follow,
                new FollowToggle(this));
        root.addView(followRow);

        pitchValue = Ui.text(this, "", 17, Color.WHITE, Ui.dp(this, 8), 0);
        root.addView(pitchValue);
        pitchBar = bar(prefs.getInt(SpeedPitch.KEY_PITCH, 100));
        root.addView(pitchBar);
        root.addView(Ui.button(this, "Reset speed and pitch", new ResetSpeed(this)));
        if (SpeedPitch.usingOboe()) {
            root.addView(Ui.note(this, "Spotify plays through Oboe on this phone, which speed and pitch cannot reach."));
        }
        speedBar.setOnSeekBarChangeListener(new SpeedChange(this));
        pitchBar.setOnSeekBarChangeListener(new SpeedChange(this));
        refreshSpeed();
    }

    // 50 % to 200 % in steps of 5.
    private SeekBar bar(int percent) {
        SeekBar b = new SeekBar(this);
        b.setMax(30);
        b.setProgress(Math.max(0, Math.min(30, (percent - 50) / 5)));
        return b;
    }

    private static int percentOf(SeekBar b) {
        return 50 + b.getProgress() * 5;
    }

    void speedChanged() {
        prefs.edit().putInt(SpeedPitch.KEY_SPEED, percentOf(speedBar)).putInt(SpeedPitch.KEY_PITCH, percentOf(pitchBar)).apply();
        refreshSpeed();
    }

    void refreshSpeed() {
        boolean follow = prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true);
        int speed = percentOf(speedBar);
        int pitch = follow ? speed : percentOf(pitchBar);
        speedValue.setText("Speed  " + speed / 100f + "×");
        pitchValue.setText("Pitch  " + pitch / 100f + "×" + (follow ? "  (follows speed)" : ""));
        pitchBar.setEnabled(!follow);
        pitchBar.setAlpha(follow ? 0.4f : 1f);
        SpeedPitch.configure(speed, percentOf(pitchBar), follow);
    }

    void resetSpeed() {
        speedBar.setProgress(10);
        pitchBar.setProgress(10);
        speedChanged();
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
        hapticsValue.setText("Strength  " + strength + " %");
        MusicHaptics.configure(prefs.getBoolean(MusicHaptics.KEY, false) && MusicHaptics.permitted(this), strength);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] results) {
        super.onRequestPermissionsResult(requestCode, permissions, results);
        if (requestCode != REQUEST_MIC) return;
        boolean granted = results.length > 0 && results[0] == android.content.pm.PackageManager.PERMISSION_GRANTED;
        prefs.edit().putBoolean(MusicHaptics.KEY, granted).apply();
        if (!granted) Toast.makeText(this, "Music haptics need the microphone permission.", Toast.LENGTH_LONG).show();
        showRoot();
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
        new AlertDialog.Builder(this).setTitle("Accent colour").setItems(Palette.ACCENT_NAMES, new AccentChosen(this))
                .show();
    }

    void setAccent(int index) {
        if (index >= Palette.ACCENTS.length) {
            EditText hex = new EditText(this);
            hex.setHint("#1ED760");
            hex.setSingleLine(true);
            int current = prefs.getInt(accentKey(), Palette.SPOTIFY_GREEN);
            if (current >= 0) hex.setText(String.format("#%06X", current));
            new AlertDialog.Builder(this).setTitle("Your own accent").setView(hex)
                    .setPositiveButton("Use", new HexEntered(this, hex)).setNegativeButton("Cancel", null).show();
            return;
        }
        saveAccent(Palette.ACCENTS[index]);
    }

    void saveAccent(int rgb) {
        prefs.edit().putInt(accentKey(), rgb).apply();
        Toast.makeText(this, "Restart Spotify for the colour to apply.", Toast.LENGTH_SHORT).show();
        showRoot();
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
        new AlertDialog.Builder(this).setTitle("Font").setItems(AppFont.NAMES, new FontChosen(this)).show();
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
        showRoot();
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
        new AlertDialog.Builder(this).setTitle("Preset").setItems(names, new PresetChosen(this)).show();
    }

    void setPreset(int index) {
        prefs.edit().putInt(Mod.KEY_AUDIO_PRESET, index).apply();
        Effects.configure(prefs.getBoolean(Mod.KEY_AUDIO, false), index);
        presetValue.setText(presetLabel());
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
        new AlertDialog.Builder(this)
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
            if (!owner.isFinishing() && owner.getIntent().getStringExtra(EXTRA_PAGE) == null) owner.showRoot();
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
            owner.showRoot();
        }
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

    private static final class FollowToggle implements CompoundButton.OnCheckedChangeListener {
        private final SettingsActivity owner;

        FollowToggle(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            owner.prefs.edit().putBoolean(SpeedPitch.KEY_FOLLOW, isChecked).apply();
            owner.refreshSpeed();
        }
    }

    private static final class SpeedChange implements SeekBar.OnSeekBarChangeListener {
        private final SettingsActivity owner;

        SpeedChange(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onProgressChanged(SeekBar bar, int progress, boolean fromUser) {
            if (fromUser) owner.speedChanged();
        }

        @Override
        public void onStartTrackingTouch(SeekBar bar) {}

        @Override
        public void onStopTrackingTouch(SeekBar bar) {}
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

    private static final class ResetSpeed implements View.OnClickListener {
        private final SettingsActivity owner;

        ResetSpeed(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            owner.resetSpeed();
        }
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
