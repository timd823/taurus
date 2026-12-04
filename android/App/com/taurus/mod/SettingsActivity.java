package com.taurus.mod;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Bundle;
import android.view.Gravity;
import android.view.ViewGroup;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.Switch;
import android.widget.TextView;

public final class SettingsActivity extends Activity {

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);

        final SharedPreferences prefs = getSharedPreferences(Mod.PREFS, MODE_PRIVATE);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setBackgroundColor(Color.BLACK);
        int pad = dp(20);
        root.setPadding(pad, pad, pad, pad);

        TextView title = new TextView(this);
        title.setText("Taurus Mod");
        title.setTextColor(Color.WHITE);
        title.setTextSize(26);
        root.addView(title);

        TextView subtitle = new TextView(this);
        subtitle.setText("Spotify runs this version's build settings below. Restart Spotify after changing one.");
        subtitle.setTextColor(Color.GRAY);
        subtitle.setTextSize(14);
        subtitle.setPadding(0, dp(4), 0, dp(24));
        root.addView(subtitle);

        root.addView(switchRow("Ad Block", "Blocks Spotify's ad-serving calls.", prefs, Mod.KEY_AD_BLOCK));
        root.addView(switchRow("Privacy", "Disables Comscore and spoofs the advertising ID.", prefs, Mod.KEY_PRIVACY));

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(Color.BLACK);
        scroll.addView(root);
        setContentView(scroll);
    }

    private LinearLayout switchRow(String label, String description, final SharedPreferences prefs, final String key) {
        LinearLayout row = new LinearLayout(this);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(0, dp(12), 0, dp(12));

        LinearLayout labels = new LinearLayout(this);
        labels.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams labelParams = new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f);
        row.addView(labels, labelParams);

        TextView title = new TextView(this);
        title.setText(label);
        title.setTextColor(Color.WHITE);
        title.setTextSize(17);
        labels.addView(title);

        TextView desc = new TextView(this);
        desc.setText(description);
        desc.setTextColor(Color.GRAY);
        desc.setTextSize(13);
        labels.addView(desc);

        final Switch toggle = new Switch(this);
        toggle.setChecked(prefs.getBoolean(key, true));
        toggle.setOnCheckedChangeListener(new PrefToggleListener(prefs, key));
        row.addView(toggle);

        return row;
    }

    private static final class PrefToggleListener implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;
        private final String key;

        PrefToggleListener(SharedPreferences prefs, String key) {
            this.prefs = prefs;
            this.key = key;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(key, isChecked).apply();
        }
    }

    private int dp(int value) {
        return (int) (value * getResources().getDisplayMetrics().density);
    }
}
