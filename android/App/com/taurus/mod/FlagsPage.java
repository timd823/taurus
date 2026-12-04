package com.taurus.mod;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.View;
import android.widget.EditText;
import android.widget.LinearLayout;
import com.taurus.mod.flags.Flags;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;

/**
 * Mod Settings > Spotify flags: Labs (features Spotify built and did not ship), what you forced, and a
 * search over every on/off flag Spotify asked for since it started. A tap cycles a flag through
 * Spotify's value, forced on and forced off; it applies at the next start.
 */
final class FlagsPage {
    // Labs, the iOS page's rows mapped to this Android build's flags.
    private static final String[][] LABS = {
        {"AI chat on Home", "android-system-home-evopage:interactive_entrypoint_element_enabled"},
        {"AI chat: Martini behind it", "android-system-home-evopage:interactive_entrypoint_martini_enabled"},
        {"AI chat: floating chat", "android-system-home-evopage:interactive_entrypoint_floating_chat_enabled"},
        {"AI chat: microphone", "android-system-home-evopage:interactive_entrypoint_mic_enabled"},
        {"AI chat: voice recording", "android-system-home-evopage:interactive_entrypoint_voice_recording_enabled"},
        {"AI chat: glowing pill", "android-martini-flags:home_pill_glow_animation_enabled"},
        {"AI chat: mini chat", "android-martini-flags:minichat_enabled"},
        {"AI chat: thinking glow", "android-martini-flags:minichat_thinking_glow_enabled"},
        {"AI chat in the player", "android-martini-flags:npv_floating_chat_enabled"},
        {"AI card in the player", "android-npv-martini-card:enable_card_in_npv"},
        {"Sleep timer: fade out", "sleeptimer-handler:enable_sleeptimer_fade_out"},
        {"Sleep timer: options dialogs", "sleeptimer-dialogs:enable_sleeptimer_dialogs"},
        {"Snake on the cover art", "android-system-cover-art-snake:cover_art_snake_enabled"},
        {"Podcast comments card", "android-feature-podcast-episode:enable_comments_card"},
    };
    private static final int MAX_RESULTS = 150;

    private final Activity activity;
    private final SharedPreferences prefs;
    private LinearLayout root;
    private LinearLayout results;
    private String query = "";

    FlagsPage(Activity activity) {
        this.activity = activity;
        this.prefs = activity.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private void build() {
        Activity a = activity;
        root.addView(Ui.title(a, "Spotify flags"));
        root.addView(Ui.note(a, "Tap a flag to go from Spotify's value to forced on, forced off and back. Changes "
                + "apply after you restart Spotify. Some flags do nothing on this version."));

        root.addView(Ui.section(a, "Labs"));
        for (String[] lab : LABS) root.addView(row(lab[0], lab[1]));

        Map<String, Boolean> chosen = new TreeMap<String, Boolean>(Flags.chosen(prefs));
        root.addView(Ui.section(a, "Forced by you"));
        if (chosen.isEmpty()) root.addView(Ui.note(a, "None."));
        for (String key : chosen.keySet()) root.addView(row(null, key));
        if (!chosen.isEmpty()) root.addView(Ui.button(a, "Give every flag back to Spotify", new ClearAll(this)));

        List<String> seen = Flags.seen();
        root.addView(Ui.section(a, "All flags"));
        root.addView(Ui.note(a, seen.isEmpty() ? "Spotify hasn't asked for any flag yet in this run."
                : seen.size() + " on/off flags Spotify asked for since it started."));
        EditText search = new EditText(a);
        search.setHint("Search, e.g. lyrics or upsell");
        search.setTextColor(Color.WHITE);
        search.setHintTextColor(Color.GRAY);
        search.setSingleLine(true);
        search.setText(query);
        search.addTextChangedListener(new Search(this));
        root.addView(search);
        results = new LinearLayout(a);
        results.setOrientation(LinearLayout.VERTICAL);
        root.addView(results);
        fillResults();
    }

    private void rebuild() {
        root.removeAllViews();
        build();
    }

    private void fillResults() {
        results.removeAllViews();
        String q = query.trim().toLowerCase();
        if (q.length() < 2) {
            results.addView(Ui.note(activity, "Type two letters or more."));
            return;
        }
        List<String> matches = new ArrayList<String>();
        for (String key : Flags.seen()) {
            if (key.toLowerCase().contains(q)) matches.add(key);
        }
        for (int i = 0; i < matches.size() && i < MAX_RESULTS; i++) results.addView(row(null, matches.get(i)));
        if (matches.isEmpty()) results.addView(Ui.note(activity, "No flag matches."));
        if (matches.size() > MAX_RESULTS) {
            results.addView(Ui.note(activity, (matches.size() - MAX_RESULTS) + " more; narrow the search."));
        }
    }

    private LinearLayout row(String label, String key) {
        Activity a = activity;
        LinearLayout row = new LinearLayout(a);
        row.setOrientation(LinearLayout.VERTICAL);
        row.setPadding(0, Ui.dp(a, 8), 0, Ui.dp(a, 8));
        Boolean locked = Flags.forcedBySwitches(key, Mod.adBlock, Mod.hideUpsells);
        Boolean forced = locked != null ? locked
                : prefs.contains(Flags.PREFIX + key) ? Boolean.valueOf(prefs.getBoolean(Flags.PREFIX + key, false)) : null;
        String state = forced == null ? "Spotify's" : forced ? "Forced on" : "Forced off";
        row.addView(Ui.text(a, label != null ? label : key, label != null ? 17 : 14,
                forced == null ? Color.WHITE : Ui.ACCENT, 0, 0));
        row.addView(Ui.text(a, (label != null ? key + "\n" : "") + state + " · " + spotifyValue(key)
                + (locked != null ? " · locked while " + (Flags.forcedBySwitches(key, true, false) != null ? "Ad Block" : "Hide upsells")
                        + " is on" : ""), 12, Color.GRAY, 0, 0));
        if (locked == null) row.setOnClickListener(new Cycle(this, key));
        return row;
    }

    private static String spotifyValue(String key) {
        Boolean live = Flags.live(key);
        if (live != null) return "Spotify: " + (live ? "on" : "off");
        Boolean fallback = Flags.inCodeDefault(key);
        return fallback == null ? "not asked for yet" : "Spotify: " + (fallback ? "on" : "off") + " (default)";
    }

    private static final class Cycle implements View.OnClickListener {
        private final FlagsPage page;
        private final String key;

        Cycle(FlagsPage page, String key) {
            this.page = page;
            this.key = key;
        }

        @Override
        public void onClick(View v) {
            String pref = Flags.PREFIX + key;
            SharedPreferences.Editor edit = page.prefs.edit();
            if (!page.prefs.contains(pref)) {
                edit.putBoolean(pref, true);
            } else if (page.prefs.getBoolean(pref, false)) {
                edit.putBoolean(pref, false);
            } else {
                edit.remove(pref);
            }
            edit.apply();
            page.rebuild();
        }
    }

    private static final class ClearAll implements View.OnClickListener {
        private final FlagsPage page;

        ClearAll(FlagsPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            SharedPreferences.Editor edit = page.prefs.edit();
            for (String key : Flags.chosen(page.prefs).keySet()) edit.remove(Flags.PREFIX + key);
            edit.apply();
            page.rebuild();
        }
    }

    private static final class Search implements TextWatcher {
        private final FlagsPage page;

        Search(FlagsPage page) {
            this.page = page;
        }

        @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) {}
        @Override public void onTextChanged(CharSequence s, int start, int before, int count) {}

        @Override
        public void afterTextChanged(Editable s) {
            page.query = s.toString();
            page.fillResults();
        }
    }
}
