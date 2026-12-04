package com.taurus.mod;

import android.app.Activity;
import android.content.Context;
import android.graphics.Color;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.Button;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

/** The few building blocks every Mod Settings page is drawn from: black, white text, green accents. */
final class Ui {
    static final int ACCENT = Color.rgb(29, 185, 84);

    private Ui() {}

    static int dp(Context c, int value) {
        return (int) (value * c.getResources().getDisplayMetrics().density);
    }

    static LinearLayout column(Context c) {
        LinearLayout root = new LinearLayout(c);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.BLACK);
        int pad = dp(c, 20);
        root.setPadding(pad, pad, pad, pad);
        return root;
    }

    static void show(Activity a, View content) {
        ScrollView scroll = new ScrollView(a);
        scroll.setBackgroundColor(Color.BLACK);
        scroll.addView(content);
        a.setContentView(scroll);
    }

    static TextView text(Context c, String s, int sp, int color, int top, int bottom) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextColor(color);
        t.setTextSize(sp);
        t.setPadding(0, top, 0, bottom);
        return t;
    }

    static TextView title(Context c, String s) {
        return text(c, s, 26, Color.WHITE, 0, dp(c, 4));
    }

    static TextView note(Context c, String s) {
        return text(c, s, 14, Color.GRAY, dp(c, 4), dp(c, 12));
    }

    static TextView section(Context c, String s) {
        return text(c, s.toUpperCase(), 12, ACCENT, dp(c, 20), dp(c, 4));
    }

    static Button button(Context c, String label, View.OnClickListener click) {
        Button b = new Button(c);
        b.setText(label);
        b.setAllCaps(false);
        if (click == null) {
            b.setEnabled(false);
        } else {
            b.setOnClickListener(click);
        }
        return b;
    }

    /** A row that opens something: a title, a line under it, the whole row tappable. */
    static LinearLayout link(Context c, String label, String detail, View.OnClickListener click) {
        LinearLayout row = new LinearLayout(c);
        row.setOrientation(LinearLayout.VERTICAL);
        row.setPadding(0, dp(c, 10), 0, dp(c, 10));
        row.addView(text(c, label + "  ›", 17, Color.WHITE, 0, 0));
        if (detail != null) row.addView(text(c, detail, 13, Color.GRAY, 0, 0));
        row.setOnClickListener(click);
        return row;
    }

    static LinearLayout switchRow(Context c, String label, String description, boolean checked,
                                  CompoundButton.OnCheckedChangeListener listener) {
        LinearLayout row = new LinearLayout(c);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(c, 10), 0, dp(c, 10));

        LinearLayout labels = new LinearLayout(c);
        labels.setOrientation(LinearLayout.VERTICAL);
        row.addView(labels, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        labels.addView(text(c, label, 17, Color.WHITE, 0, 0));
        if (description != null) labels.addView(text(c, description, 13, Color.GRAY, 0, 0));

        Switch toggle = new Switch(c);
        toggle.setChecked(checked);
        toggle.setOnCheckedChangeListener(listener);
        row.addView(toggle);
        return row;
    }

    /** The Switch at the end of a switchRow. */
    static Switch switchOf(LinearLayout row) {
        return (Switch) row.getChildAt(row.getChildCount() - 1);
    }

    /** "1 h 05 min" / "12 min". */
    static String duration(long ms) {
        long min = ms / 60000;
        if (min < 60) return min + " min";
        long h = min / 60;
        long m = min % 60;
        return h + " h " + (m < 10 ? "0" : "") + m + " min";
    }
}
