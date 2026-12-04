package com.taurus.mod;

import android.app.Activity;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.net.Uri;
import android.view.View;
import android.widget.LinearLayout;
import com.taurus.mod.lyrics.Meanings;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.ArrayList;
import java.util.List;

/** Mod Settings > Meanings: what Genius's annotations say about the lines of the song playing now. */
final class MeaningsPage {
    static final String KEY_LEVEL = "meanings_level";
    private static final String[] LEVELS = {"From the artist", "Artist and editors", "Everyone"};
    private static final String[] AUTHORS = {"The artist", "Genius editors", "Genius community"};

    private final Activity activity;
    private final SharedPreferences prefs;
    private LinearLayout root;
    private LinearLayout list;

    MeaningsPage(Activity activity) {
        this.activity = activity;
        this.prefs = activity.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private int level() {
        int l = prefs.getInt(KEY_LEVEL, Meanings.BY_COMMUNITY);
        return l < 0 || l > Meanings.BY_COMMUNITY ? Meanings.BY_COMMUNITY : l;
    }

    private void build() {
        Activity a = activity;
        root.addView(Ui.title(a, "Meanings"));
        root.addView(Ui.note(a, "Explanations of the song's lines from Genius. Tap one to read it on Genius."));
        root.addView(Ui.button(a, "Showing: " + LEVELS[level()], new NextLevel(this)));
        Track t = PlayerWatch.current();
        if (t == null || !t.isMusic()) {
            root.addView(Ui.note(a, "Nothing is playing. Start a song in Spotify, then come back here."));
            return;
        }
        root.addView(Ui.text(a, t.title, 17, Color.WHITE, Ui.dp(a, 8), 0));
        root.addView(Ui.text(a, t.artist(), 14, Color.GRAY, 0, Ui.dp(a, 8)));
        list = new LinearLayout(a);
        list.setOrientation(LinearLayout.VERTICAL);
        list.addView(Ui.note(a, "Asking Genius…"));
        root.addView(list);
        new Thread(new Load(this, t), "taurus-meanings").start();
    }

    void fill(LinearLayout into, List<Meanings.Meaning> meanings) {
        Activity a = activity;
        into.removeAllViews();
        int shown = 0;
        for (Meanings.Meaning m : meanings) {
            if (m.author > level()) continue;
            shown++;
            LinearLayout row = new LinearLayout(a);
            row.setOrientation(LinearLayout.VERTICAL);
            row.setPadding(0, Ui.dp(a, 10), 0, Ui.dp(a, 10));
            row.addView(Ui.text(a, m.fragment, 16, Color.WHITE, 0, Ui.dp(a, 4)));
            row.addView(Ui.text(a, m.body, 14, Color.LTGRAY, 0, Ui.dp(a, 2)));
            row.addView(Ui.text(a, AUTHORS[m.author], 12, Ui.ACCENT, 0, 0));
            if (m.url != null) row.setOnClickListener(new OpenLink(a, m.url));
            into.addView(row);
        }
        if (shown == 0) {
            into.addView(Ui.note(a, meanings.isEmpty() ? "Genius has no explanations for this song."
                    : "None at this level; show more above."));
        }
    }

    private static final class Load implements Runnable {
        private final MeaningsPage page;
        private final Track track;

        Load(MeaningsPage page, Track track) {
            this.page = page;
            this.track = track;
        }

        @Override
        public void run() {
            List<Meanings.Meaning> meanings;
            try {
                meanings = Meanings.of(track.uri, track.title, track.artist());
            } catch (Throwable t) {
                meanings = new ArrayList<Meanings.Meaning>();
            }
            page.activity.runOnUiThread(new Show(page, page.list, meanings));
        }
    }

    private static final class Show implements Runnable {
        private final MeaningsPage page;
        private final LinearLayout into;
        private final List<Meanings.Meaning> meanings;

        Show(MeaningsPage page, LinearLayout into, List<Meanings.Meaning> meanings) {
            this.page = page;
            this.into = into;
            this.meanings = meanings;
        }

        @Override
        public void run() {
            page.fill(into, meanings);
        }
    }

    private static final class NextLevel implements View.OnClickListener {
        private final MeaningsPage page;

        NextLevel(MeaningsPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            page.prefs.edit().putInt(KEY_LEVEL, (page.level() + 1) % LEVELS.length).apply();
            page.root.removeAllViews();
            page.build();
        }
    }

    private static final class OpenLink implements View.OnClickListener {
        private final Activity activity;
        private final String url;

        OpenLink(Activity activity, String url) {
            this.activity = activity;
            this.url = url;
        }

        @Override
        public void onClick(View v) {
            try {
                activity.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
            } catch (Exception ignored) {
                // No browser.
            }
        }
    }
}
