package com.taurus.mod;

import android.content.Context;
import android.content.SharedPreferences;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;
import com.taurus.mod.player.SpeedPitch;
import java.util.Locale;

/**
 * Speed, pitch and reverb, the three sliders of the iOS player menu's "Speed & pitch" row
 * (Shared/Player/SpeedPitchMenu.x): speed 0.5× to 2× in steps of 0.05, pitch ±12 semitones in half
 * steps (or with the speed, like a record), reverb 0 to 100. Tapping a value puts it back to normal.
 * The same rows sit in Mod Settings → Player and in the sheet the player's speed button opens, and every
 * change applies at once.
 */
final class SpeedPanel implements SeekBar.OnSeekBarChangeListener, CompoundButton.OnCheckedChangeListener {
    private static final int SPEED_STEPS = 30;   // 0.5 .. 2.0 by 0.05
    private static final int PITCH_STEPS = 48;   // -12 .. +12 by 0.5
    private static final int REVERB_STEPS = 20;  // 0 .. 100 by 5

    private final SharedPreferences prefs;
    private final SeekBar speed;
    private final SeekBar pitch;
    private final SeekBar reverb;
    private TextView speedValue;
    private TextView pitchValue;
    private TextView reverbValue;
    private LinearLayout pitchRow;

    private SpeedPanel(Context c) {
        prefs = c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
        speed = new SeekBar(c);
        speed.setMax(SPEED_STEPS);
        speed.setProgress(clamp(Math.round((prefs.getInt(SpeedPitch.KEY_SPEED, 100) - 50) / 5f), SPEED_STEPS));
        pitch = new SeekBar(c);
        pitch.setMax(PITCH_STEPS);
        pitch.setProgress(clamp(Math.round(semitones(prefs.getInt(SpeedPitch.KEY_PITCH, 100)) * 2) + 24, PITCH_STEPS));
        reverb = new SeekBar(c);
        reverb.setMax(REVERB_STEPS);
        reverb.setProgress(clamp(Math.round(prefs.getInt(SpeedPitch.KEY_REVERB, 0) / 5f), REVERB_STEPS));
    }

    /** Adds the rows to a page (they gather on one card) and returns nothing to keep: the rows hold it. */
    static void addTo(Context c, LinearLayout root) {
        SpeedPanel p = new SpeedPanel(c);
        LinearLayout speedRow = Ui.slider(c, "Speed", p.speed);
        p.speedValue = Ui.sliderValue(speedRow);
        root.addView(speedRow);
        root.addView(Ui.switchRow(c, "Pitch follows speed", "Like a record: faster is higher",
                p.prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true), p));
        p.pitchRow = Ui.slider(c, "Pitch", p.pitch);
        p.pitchValue = Ui.sliderValue(p.pitchRow);
        root.addView(p.pitchRow);
        LinearLayout reverbRow = Ui.slider(c, "Reverb", p.reverb);
        p.reverbValue = Ui.sliderValue(reverbRow);
        root.addView(reverbRow);
        root.addView(Ui.button(c, "Reset speed, pitch and reverb", new Reset(p, 0)));
        p.speed.setOnSeekBarChangeListener(p);
        p.pitch.setOnSeekBarChangeListener(p);
        p.reverb.setOnSeekBarChangeListener(p);
        p.speedValue.setOnClickListener(new Reset(p, 1));
        p.pitchValue.setOnClickListener(new Reset(p, 2));
        p.reverbValue.setOnClickListener(new Reset(p, 3));
        if (SpeedPitch.usingOboe()) {
            root.addView(Ui.note(c, "Spotify plays through Oboe on this phone, which speed, pitch and reverb cannot reach."));
        } else {
            root.addView(Ui.note(c, "Tap a value to put it back to normal. Changes apply at once."));
        }
        p.refresh();
    }

    /** What the speed button shows: the speed when it is not normal. */
    static float currentSpeed(SharedPreferences prefs) {
        return prefs.getInt(SpeedPitch.KEY_SPEED, 100) / 100f;
    }

    @Override
    public void onProgressChanged(SeekBar bar, int progress, boolean fromUser) {
        if (fromUser) save();
    }

    @Override
    public void onStartTrackingTouch(SeekBar bar) {}

    @Override
    public void onStopTrackingTouch(SeekBar bar) {}

    @Override
    public void onCheckedChanged(CompoundButton button, boolean isChecked) {
        prefs.edit().putBoolean(SpeedPitch.KEY_FOLLOW, isChecked).apply();
        save();
    }

    void reset(int which) {
        if (which == 0 || which == 1) speed.setProgress(10);
        if (which == 0 || which == 2) pitch.setProgress(24);
        if (which == 0 || which == 3) reverb.setProgress(0);
        save();
    }

    private void save() {
        int speedPercent = 50 + speed.getProgress() * 5;
        int pitchPercent = Math.round(100f * (float) Math.pow(2, pitchSemitones() / 12.0));
        int reverbPercent = reverb.getProgress() * 5;
        prefs.edit().putInt(SpeedPitch.KEY_SPEED, speedPercent).putInt(SpeedPitch.KEY_PITCH, pitchPercent)
                .putInt(SpeedPitch.KEY_REVERB, reverbPercent).apply();
        refresh();
    }

    private void refresh() {
        boolean follow = prefs.getBoolean(SpeedPitch.KEY_FOLLOW, true);
        int speedPercent = 50 + speed.getProgress() * 5;
        int pitchPercent = Math.round(100f * (float) Math.pow(2, pitchSemitones() / 12.0));
        int reverbPercent = reverb.getProgress() * 5;
        speedValue.setText(times(speedPercent / 100f));
        pitchValue.setText(follow ? "With the speed" : semitoneLabel(pitchSemitones()));
        reverbValue.setText(reverbPercent == 0 ? "Off" : reverbPercent + " %");
        pitch.setEnabled(!follow);
        pitchRow.setAlpha(follow ? 0.45f : 1f);
        try {
            SpeedPitch.configure(speedPercent, pitchPercent, follow);
            SpeedPitch.configureReverb(reverbPercent);
        } catch (Throwable t) {
            CrashGuard.caught("speed panel", t);
        }
    }

    private float pitchSemitones() {
        return (pitch.getProgress() - 24) / 2f;
    }

    static String times(float value) {
        String s = String.format(Locale.ROOT, "%.2f", value);
        while (s.endsWith("0")) s = s.substring(0, s.length() - 1);
        if (s.endsWith(".")) s = s.substring(0, s.length() - 1);
        return s + "×";
    }

    private static String semitoneLabel(float st) {
        if (st == 0) return "Normal";
        String n = st == Math.rint(st) ? String.valueOf((int) Math.abs(st)) : String.valueOf(Math.abs(st));
        return (st > 0 ? "+" : "−") + n + (Math.abs(st) == 1 ? " semitone" : " semitones");
    }

    private static float semitones(int percent) {
        if (percent <= 0) return 0;
        return (float) (12 * Math.log(percent / 100.0) / Math.log(2));
    }

    private static int clamp(int v, int max) {
        return Math.max(0, Math.min(max, v));
    }

    private static final class Reset implements View.OnClickListener {
        private final SpeedPanel panel;
        private final int which;

        Reset(SpeedPanel panel, int which) {
            this.panel = panel;
            this.which = which;
        }

        @Override
        public void onClick(View v) {
            panel.reset(which);
        }
    }
}
