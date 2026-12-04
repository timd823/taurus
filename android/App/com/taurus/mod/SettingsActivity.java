package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Bundle;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;
import android.widget.Toast;
import com.taurus.mod.audio.AudioPreset;
import com.taurus.mod.audio.Effects;
import com.taurus.mod.redesign.Redesign;
import com.taurus.mod.tree.TreeRecorder;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.IOException;

public final class SettingsActivity extends Activity {
    private SharedPreferences prefs;
    private TextView presetValue;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        prefs = getSharedPreferences(Mod.PREFS, MODE_PRIVATE);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.BLACK);
        int pad = dp(20);
        root.setPadding(pad, pad, pad, pad);

        root.addView(text("Taurus Mod", 26, Color.WHITE, 0, 0));
        root.addView(text("The look, Ad Block, Privacy and Lyrics apply at Spotify's next start. Audio effects and the "
                + "view tree recorder apply immediately.", 14, Color.GRAY, dp(4), dp(20)));

        root.addView(section("Look"));
        LinearLayout look = switchRow("Redesigned UI",
                Redesign.available() ? "Glass tab bar and now playing bar, the page showing through. Applies at Spotify's next start."
                        : "Needs Android 12.",
                Mod.KEY_REDESIGN, false, new PlainToggle(prefs, Mod.KEY_REDESIGN));
        if (!Redesign.available()) {
            View toggle = look.getChildAt(look.getChildCount() - 1);
            ((Switch) toggle).setChecked(false);
            toggle.setEnabled(false);
        }
        root.addView(look);

        root.addView(section("Behaviour"));
        root.addView(switchRow("Ad Block", "Blocks Spotify's ad-serving calls.", Mod.KEY_AD_BLOCK, true, new PlainToggle(prefs, Mod.KEY_AD_BLOCK)));
        root.addView(switchRow("Privacy", "Disables Comscore and spoofs the advertising ID.", Mod.KEY_PRIVACY, true, new PlainToggle(prefs, Mod.KEY_PRIVACY)));
        root.addView(switchRow("Lyrics", "Fetches synced lyrics from LRCLIB when Spotify has none.", Mod.KEY_LYRICS, true, new PlainToggle(prefs, Mod.KEY_LYRICS)));

        root.addView(section("Audio effects"));
        root.addView(switchRow("Audio effects", "Applies the preset below to Spotify's output through Android's system equalizer, bass boost, virtualizer and reverb.",
                Mod.KEY_AUDIO, false, new AudioToggle(this)));
        presetValue = text(presetLabel(), 13, Color.rgb(29, 185, 84), 0, dp(6));
        LinearLayout presetRow = new LinearLayout(this);
        presetRow.setOrientation(LinearLayout.VERTICAL);
        presetRow.setPadding(0, dp(8), 0, dp(8));
        presetRow.addView(text("Preset", 17, Color.WHITE, 0, 0));
        presetRow.addView(presetValue);
        presetRow.setOnClickListener(new PresetClick(this));
        root.addView(presetRow);

        root.addView(section("Developer"));
        root.addView(switchRow("Record view trees", "Writes each screen's view hierarchy to a file while Spotify runs, so native tweaks can be built against real screens.",
                Mod.KEY_TREES, false, new TreeToggle(this)));
        Button share = new Button(this);
        share.setText("Share latest recorded tree");
        share.setOnClickListener(new ShareClick(this));
        root.addView(share);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Color.BLACK);
        scroll.addView(root);
        setContentView(scroll);
    }

    private String presetLabel() {
        int i = prefs.getInt(Mod.KEY_AUDIO_PRESET, 7);
        if (i < 0 || i >= AudioPreset.BUILT_IN.length) i = 7;
        return AudioPreset.BUILT_IN[i].name + " — " + AudioPreset.BUILT_IN[i].detail;
    }

    void pickPreset() {
        String[] names = new String[AudioPreset.BUILT_IN.length];
        for (int i = 0; i < names.length; i++) names[i] = AudioPreset.BUILT_IN[i].name;
        new AlertDialog.Builder(this)
                .setTitle("Preset")
                .setItems(names, new PresetChosen(this))
                .show();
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

    private TextView text(String s, int sp, int color, int top, int bottom) {
        TextView t = new TextView(this);
        t.setText(s);
        t.setTextColor(color);
        t.setTextSize(sp);
        t.setPadding(0, top, 0, bottom);
        return t;
    }

    private TextView section(String s) {
        return text(s.toUpperCase(), 12, Color.rgb(29, 185, 84), dp(20), dp(4));
    }

    private LinearLayout switchRow(String label, String description, String key, boolean def, CompoundButton.OnCheckedChangeListener listener) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(10), 0, dp(10));

        LinearLayout labels = new LinearLayout(this);
        labels.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams labelParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        row.addView(labels, labelParams);
        labels.addView(text(label, 17, Color.WHITE, 0, 0));
        labels.addView(text(description, 13, Color.GRAY, 0, 0));

        Switch toggle = new Switch(this);
        toggle.setChecked(prefs.getBoolean(key, def));
        toggle.setOnCheckedChangeListener(listener);
        row.addView(toggle);
        return row;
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

    private int dp(int value) {
        return (int) (value * getResources().getDisplayMetrics().density);
    }
}
