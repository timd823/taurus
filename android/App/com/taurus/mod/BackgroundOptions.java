package com.taurus.mod;

import android.app.Activity;
import android.app.Dialog;
import android.content.Context;
import android.content.DialogInterface;
import android.content.SharedPreferences;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;
import com.taurus.mod.lyrics.Backdrop;

/**
 * Taurus iOS's player background options (Mod Settings → Player → Background) for the lyrics page
 * Taurus draws: the style chips, Lyrics background blur, the Animated fallback and the two opacities.
 * The same choices sit in the player's Taurus sheet as "Background Style" and "Lyrics Background Blur".
 * They apply at once.
 */
final class BackgroundOptions {
    /** The chips iOS shows, in its order; Visualiser has no Android counterpart. */
    private static final int[] CHIPS = {Backdrop.STILL, Backdrop.COLORS, Backdrop.FLUID, Backdrop.ANIMATED, Backdrop.FILL};
    /** What Animated falls back to: everything but itself. */
    private static final int[] FALLBACKS = {Backdrop.STILL, Backdrop.COLORS, Backdrop.FLUID, Backdrop.FILL};

    private BackgroundOptions() {}

    static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
    }

    /** The stored choices into Backdrop; at launch and after each change. */
    static void apply(SharedPreferences p) {
        Backdrop.style = clampStyle(p.getInt(Backdrop.KEY_STYLE, Backdrop.ANIMATED));
        int f = clampStyle(p.getInt(Backdrop.KEY_FALLBACK, Backdrop.FLUID));
        Backdrop.fallback = f == Backdrop.ANIMATED ? Backdrop.FLUID : f;
        Backdrop.blur = p.getBoolean(Backdrop.KEY_BLUR, true);
        Backdrop.blurredOpacity = clampPercent(p.getInt(Backdrop.KEY_BLURRED_OPACITY, 100));
        Backdrop.fillOpacity = clampPercent(p.getInt(Backdrop.KEY_FILL_OPACITY, 100));
    }

    private static int clampStyle(int s) {
        return s < 0 || s >= Backdrop.NAMES.length ? Backdrop.ANIMATED : s;
    }

    private static int clampPercent(int v) {
        return Math.max(10, Math.min(100, v));
    }

    /** The Background section of the Player page. */
    static void addTo(SettingsActivity a, LinearLayout root) {
        SharedPreferences p = prefs(a);
        root.addView(Ui.section(a, "Lyrics page background"));
        LinearLayout chips = new LinearLayout(a);
        chips.setOrientation(LinearLayout.HORIZONTAL);
        int side = Ui.dp(a, 13);
        chips.setPadding(side, Ui.dp(a, 6), side, Ui.dp(a, 6));
        int style = Backdrop.style;
        for (int s : CHIPS) {
            android.widget.Button b = Ui.pill(a, Backdrop.NAMES[s], new Chip(a, s));
            b.setPadding(0, 0, 0, 0);
            b.setTextSize(13);
            Ui.chosen(b, s == style);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            lp.leftMargin = Ui.dp(a, 3);
            lp.rightMargin = Ui.dp(a, 3);
            chips.addView(b, lp);
        }
        root.addView(chips);
        root.addView(Ui.note(a, "Behind Taurus's full screen lyrics, made of the song's cover. Animated is the song's "
                + "Canvas on iPhone; Spotify plays the Canvas only in its own player, so here it shows the "
                + "Animated fallback, as iOS does for songs without one."));
        root.addView(Ui.switchRow(a, "Lyrics background blur", "Soften the background behind the lines",
                p.getBoolean(Backdrop.KEY_BLUR, true), new Blur(p)));
        root.addView(Ui.link(a, null, "Animated fallback", "For Animated, here and for songs without a Canvas",
                Backdrop.NAMES[Backdrop.fallback], new PickFallback(a)));
        root.addView(opacity(a, p, "Blurred artwork opacity", Backdrop.KEY_BLURRED_OPACITY));
        root.addView(opacity(a, p, "Fill artwork opacity", Backdrop.KEY_FILL_OPACITY));
    }

    private static LinearLayout opacity(Context c, SharedPreferences p, String label, String key) {
        SeekBar bar = new SeekBar(c);
        bar.setMax(90);
        int v = clampPercent(p.getInt(key, 100));
        bar.setProgress(v - 10);
        LinearLayout row = Ui.slider(c, label, bar);
        TextView value = Ui.sliderValue(row);
        value.setText(v + "%");
        bar.setOnSeekBarChangeListener(new Opacity(p, key, value));
        return row;
    }

    /** The sheet's two rows. */
    static void addToSheet(Activity a, LinearLayout page, Dialog sheet) {
        page.addView(Ui.section(a, "Lyrics page"));
        page.addView(Ui.link(a, "encore_icon_lyrics_24", "Background Style", "Behind the full screen lyrics",
                Backdrop.NAMES[Backdrop.style], new PickStyle(a, sheet)));
        LinearLayout blur = Ui.switchRow(a, "Lyrics Background Blur", null, Backdrop.blur, new Blur(prefs(a)));
        page.addView(blur);
    }

    private static void store(SharedPreferences p, String key, int value) {
        p.edit().putInt(key, value).apply();
        apply(p);
    }

    private static final class Chip implements View.OnClickListener {
        private final SettingsActivity owner;
        private final int style;

        Chip(SettingsActivity owner, int style) {
            this.owner = owner;
            this.style = style;
        }

        @Override
        public void onClick(View v) {
            store(prefs(owner), Backdrop.KEY_STYLE, style);
            owner.redraw();
        }
    }

    private static final class Blur implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;

        Blur(SharedPreferences prefs) {
            this.prefs = prefs;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(Backdrop.KEY_BLUR, isChecked).apply();
            apply(prefs);
        }
    }

    private static final class PickFallback implements View.OnClickListener, DialogInterface.OnClickListener {
        private final SettingsActivity owner;

        PickFallback(SettingsActivity owner) {
            this.owner = owner;
        }

        @Override
        public void onClick(View v) {
            String[] names = new String[FALLBACKS.length];
            int checked = 0;
            for (int i = 0; i < FALLBACKS.length; i++) {
                names[i] = Backdrop.NAMES[FALLBACKS[i]];
                if (FALLBACKS[i] == Backdrop.fallback) checked = i;
            }
            Ui.dialog(owner).setTitle("Animated fallback").setSingleChoiceItems(names, checked, this)
                    .setNegativeButton("Cancel", null).show();
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            d.dismiss();
            store(prefs(owner), Backdrop.KEY_FALLBACK, FALLBACKS[which]);
            owner.redraw();
        }
    }

    private static final class PickStyle implements View.OnClickListener, DialogInterface.OnClickListener {
        private final Activity activity;
        private final Dialog sheet;

        PickStyle(Activity activity, Dialog sheet) {
            this.activity = activity;
            this.sheet = sheet;
        }

        @Override
        public void onClick(View v) {
            String[] names = new String[CHIPS.length];
            int checked = 0;
            for (int i = 0; i < CHIPS.length; i++) {
                names[i] = Backdrop.NAMES[CHIPS[i]];
                if (CHIPS[i] == Backdrop.style) checked = i;
            }
            Ui.dialog(activity).setTitle("Background Style").setSingleChoiceItems(names, checked, this)
                    .setNegativeButton("Cancel", null).show();
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            d.dismiss();
            store(prefs(activity), Backdrop.KEY_STYLE, CHIPS[which]);
            sheet.dismiss();
        }
    }

    private static final class Opacity implements SeekBar.OnSeekBarChangeListener {
        private final SharedPreferences prefs;
        private final String key;
        private final TextView value;

        Opacity(SharedPreferences prefs, String key, TextView value) {
            this.prefs = prefs;
            this.key = key;
            this.value = value;
        }

        @Override
        public void onProgressChanged(SeekBar bar, int progress, boolean fromUser) {
            value.setText(progress + 10 + "%");
            if (fromUser) store(prefs, key, progress + 10);
        }

        @Override
        public void onStartTrackingTouch(SeekBar bar) {}

        @Override
        public void onStopTrackingTouch(SeekBar bar) {}
    }
}
