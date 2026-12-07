package com.taurus.mod;

import android.app.Activity;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.text.InputType;
import android.text.TextWatcher;
import android.text.Editable;
import android.widget.CompoundButton;
import android.widget.EditText;
import android.widget.LinearLayout;
import com.taurus.mod.lyrics.LyricsHook;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.lyrics.Translator;
import java.util.List;

/**
 * Mod Settings > Lyrics sources: which sources are asked, in what order (the first with timed lyrics
 * answers), and whether word-timed lyrics replace Spotify's own line-timed ones. Applies at once.
 */
final class LyricsPage {
    static final String KEY_WORD_BY_WORD = "lyrics_word_by_word";
    static final String KEY_TRANSLATE = "lyrics_translate";
    static final String KEY_TRANSLATE_LANGUAGE = "lyrics_translate_language";
    /** The Gemini key lives in a settings file of its own, so a settings backup never carries it. */
    static final String SECRET_PREFS = "taurus_mod_secret";
    static final String KEY_GEMINI = "gemini_api_key";

    private final Activity activity;
    private final SharedPreferences prefs;
    private LinearLayout root;

    LyricsPage(Activity activity) {
        this.activity = activity;
        this.prefs = activity.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private void rebuild() {
        root.removeAllViews();
        build();
    }

    private List<String[]> order() {
        return LyricsSources.parse(prefs.getString(LyricsSources.KEY_ORDER, null));
    }

    private void save(List<String[]> order) {
        String spec = LyricsSources.format(order);
        prefs.edit().putString(LyricsSources.KEY_ORDER, spec).apply();
        LyricsSources.configure(spec, null);
        rebuild();
    }

    private void build() {
        Activity a = activity;
        root.addView(Ui.title(a, "Sources"));
        root.addView(Ui.note(a, "Asked from the top down; the first with timed lyrics answers. They fill in where Spotify "
                + "has no lyrics, and with Word by word they also replace Spotify's line-timed lyrics."));
        List<String[]> order = order();
        int on = 0;
        for (String[] e : order) if ("1".equals(e[1])) on++;
        root.addView(Ui.section(a, on == 0 ? "None on" : "Asked in this order"));
        int number = 1;
        for (int i = 0; i < order.size(); i++) {
            if ("1".equals(order.get(i)[1])) root.addView(sourceRow(order, i, number++));
        }
        if (on < order.size()) {
            root.addView(Ui.section(a, "Off"));
            for (int i = 0; i < order.size(); i++) {
                if (!"1".equals(order.get(i)[1])) root.addView(sourceRow(order, i, 0));
            }
        }

        root.addView(Ui.section(a, "Spicy Lyrics"));
        SharedPreferences secret = a.getSharedPreferences(SECRET_PREFS, Activity.MODE_PRIVATE);
        EditText spicy = field(prefs.getString(LyricsSources.KEY_SPICY, ""), "sl_pk_…");
        spicy.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        spicy.addTextChangedListener(new Saver(this, prefs, LyricsSources.KEY_SPICY));
        root.addView(spicy);
        root.addView(Ui.note(a, "A publishable key from developers.spicylyrics.org with \"No origin header\" allowed. "
                + "Without one Spicy Lyrics passes the song on to the next source."));

        root.addView(Ui.section(a, "Translation"));
        root.addView(Ui.switchRow(a, "Translate lyrics", "Gemini, on your own API key",
                prefs.getBoolean(KEY_TRANSLATE, false), new TranslateToggle(this)));
        EditText keyField = field(secret.getString(KEY_GEMINI, ""), "Gemini API key (AIza…)");
        keyField.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_VARIATION_PASSWORD);
        keyField.addTextChangedListener(new Saver(this, secret, KEY_GEMINI));
        root.addView(keyField);
        EditText lang = field(prefs.getString(KEY_TRANSLATE_LANGUAGE, java.util.Locale.getDefault().getLanguage()),
                "Language code: de, en, es, ja");
        lang.addTextChangedListener(new Saver(this, prefs, KEY_TRANSLATE_LANGUAGE));
        root.addView(lang);
        root.addView(Ui.note(a, "Free keys at aistudio.google.com. Only the lyrics' text and the language go to Google. "
                + "Spotify shows the translation under its lyrics."));
    }

    /** A source: its place, name and what it is, arrows to move it, and its switch. */
    private View sourceRow(List<String[]> order, int i, int number) {
        Activity a = activity;
        String key = order.get(i)[0];
        boolean on = "1".equals(order.get(i)[1]);
        LinearLayout row = Ui.switchRow(a, (number > 0 ? number + ".  " : "") + LyricsSources.name(key),
                LyricsSources.detail(key), on, new SourceToggle(this, i));
        if (on) {
            int at = row.getChildCount() - 1;
            row.addView(arrow("encore_icon_chevron_up_24", "↑", i > 0 ? new Move(this, i, -1) : null), at);
            row.addView(arrow("encore_icon_chevron_down_24", "↓", i + 1 < order.size() ? new Move(this, i, 1) : null), at + 1);
        }
        return row;
    }

    private View arrow(String icon, String fallback, View.OnClickListener click) {
        Activity a = activity;
        View v = Ui.icon(a, icon, 20);
        if (v == null) v = Ui.text(a, fallback, 18, Color.WHITE, 0, 0);
        if (v instanceof android.widget.ImageView) ((android.widget.ImageView) v).setColorFilter(Color.WHITE);
        v.setPadding(Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 8), Ui.dp(a, 8));
        if (click == null) {
            v.setAlpha(0.25f);
        } else {
            v.setOnClickListener(click);
        }
        v.setLayoutParams(new LinearLayout.LayoutParams(Ui.dp(a, 38), Ui.dp(a, 38)));
        return v;
    }

    private EditText field(String value, String hint) {
        EditText e = new EditText(activity);
        e.setText(value);
        e.setHint(hint);
        e.setTextColor(Color.WHITE);
        e.setHintTextColor(0xFF8E8E93);
        e.setSingleLine(true);
        e.setBackground(null);
        e.setTextSize(16);
        e.setPadding(Ui.dp(activity, 16), Ui.dp(activity, 14), Ui.dp(activity, 16), Ui.dp(activity, 14));
        return Ui.asRow(e);
    }

    /** Hands the stored translation settings to the translator; also called at launch by Mod. */
    static void applyTranslation(android.content.Context c) {
        SharedPreferences p = c.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
        SharedPreferences secret = c.getSharedPreferences(SECRET_PREFS, Activity.MODE_PRIVATE);
        Translator.configure(p.getBoolean(KEY_TRANSLATE, false), secret.getString(KEY_GEMINI, null),
                p.getString(KEY_TRANSLATE_LANGUAGE, null));
    }

    void move(int index, int by) {
        List<String[]> order = order();
        int to = index + by;
        if (to < 0 || to >= order.size()) return;
        String[] e = order.remove(index);
        order.add(to, e);
        save(order);
    }

    void toggle(int index, boolean on) {
        List<String[]> order = order();
        order.get(index)[1] = on ? "1" : "0";
        save(order);
    }

    private static final class Move implements View.OnClickListener {
        private final LyricsPage page;
        private final int index;
        private final int by;

        Move(LyricsPage page, int index, int by) {
            this.page = page;
            this.index = index;
            this.by = by;
        }

        @Override
        public void onClick(View v) {
            page.move(index, by);
        }
    }

    private static final class SourceToggle implements CompoundButton.OnCheckedChangeListener {
        private final LyricsPage page;
        private final int index;

        SourceToggle(LyricsPage page, int index) {
            this.page = page;
            this.index = index;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            page.toggle(index, isChecked);
        }
    }

    private static final class TranslateToggle implements CompoundButton.OnCheckedChangeListener {
        private final LyricsPage page;

        TranslateToggle(LyricsPage page) {
            this.page = page;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            page.prefs.edit().putBoolean(KEY_TRANSLATE, isChecked).apply();
            applyTranslation(page.activity);
        }
    }

    private static final class Saver implements TextWatcher {
        private final LyricsPage page;
        private final SharedPreferences target;
        private final String key;

        Saver(LyricsPage page, SharedPreferences target, String key) {
            this.page = page;
            this.target = target;
            this.key = key;
        }

        @Override
        public void beforeTextChanged(CharSequence s, int start, int count, int after) {}

        @Override
        public void onTextChanged(CharSequence s, int start, int before, int count) {}

        @Override
        public void afterTextChanged(Editable s) {
            target.edit().putString(key, s.toString().trim()).apply();
            if (LyricsSources.KEY_SPICY.equals(key)) com.taurus.mod.lyrics.MoreSources.spicyKey = s.toString().trim();
            applyTranslation(page.activity);
        }
    }

    private static final class WordToggle implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;

        WordToggle(SharedPreferences prefs) {
            this.prefs = prefs;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(KEY_WORD_BY_WORD, isChecked).apply();
            LyricsHook.wordByWord = isChecked;
        }
    }
}
