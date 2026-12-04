package com.taurus.mod;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.Toast;
import com.taurus.mod.lyrics.LocalLyrics;
import com.taurus.mod.lyrics.LyricLine;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.io.File;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

/**
 * Mod Settings > Lyrics for local songs: link an .lrc file to the local song playing now, and read its lines
 * as the song plays. Spotify shows no lyrics for local files at all, so this page is where they appear.
 */
final class LocalLyricsPage {
    static final int REQUEST_PICK = 64;
    private static final long TICK_MS = 250;

    private final Activity activity;
    private LinearLayout root;
    private final List<TextView> lineViews = new ArrayList<TextView>();
    private List<LyricLine> lines;
    private String uri;
    private int shown = -2;

    LocalLyricsPage(Activity activity) {
        this.activity = activity;
    }

    static File dir(Activity a) {
        return new File(a.getFilesDir(), "taurus/local-lyrics");
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
        root.postDelayed(new Tick(this), TICK_MS);
    }

    private void build() {
        Activity a = activity;
        lineViews.clear();
        shown = -2;
        root.addView(Ui.title(a, "Lyrics for local songs"));
        Track t = PlayerWatch.current();
        uri = t == null ? null : t.uri;
        if (!LocalLyrics.isLocal(uri)) {
            lines = null;
            root.addView(Ui.note(a, "Play one of your local files in Spotify, then come back here to link an .lrc file "
                    + "to it. Its lines then show here as the song plays."));
            return;
        }
        root.addView(Ui.text(a, t.title, 17, Color.WHITE, 0, 0));
        root.addView(Ui.text(a, t.artist(), 14, Color.GRAY, 0, Ui.dp(a, 8)));
        lines = LocalLyrics.lines(dir(a), uri);
        root.addView(Ui.button(a, lines == null ? "Link an .lrc file" : "Link another .lrc file", new Pick(a)));
        if (lines == null) {
            root.addView(Ui.note(a, "No lyrics are linked to this song yet."));
            return;
        }
        root.addView(Ui.button(a, "Remove the lyrics", new Unlink(this)));
        for (LyricLine line : lines) {
            TextView v = Ui.text(a, line.text.isEmpty() ? "♪" : line.text, 22, Color.GRAY, Ui.dp(a, 6), Ui.dp(a, 6));
            lineViews.add(v);
            root.addView(v);
        }
    }

    void rebuild() {
        root.removeAllViews();
        build();
    }

    /** Called with the picked file; links it to the song that was playing when the page was drawn. */
    void onPicked(Intent data) {
        if (uri == null || !LocalLyrics.isLocal(uri) || data.getData() == null) return;
        try {
            InputStream in = activity.getContentResolver().openInputStream(data.getData());
            try {
                LocalLyrics.link(dir(activity), uri, LocalLyrics.read(in));
            } finally {
                if (in != null) in.close();
            }
            Toast.makeText(activity, "Lyrics linked.", Toast.LENGTH_SHORT).show();
        } catch (Exception e) {
            Toast.makeText(activity, "Could not link that file: " + e.getMessage(), Toast.LENGTH_LONG).show();
        }
    }

    private void tick() {
        Track t = PlayerWatch.current();
        String now = t == null ? null : t.uri;
        if (now == null ? uri != null : !now.equals(uri)) {
            rebuild();
            return;
        }
        if (lines == null || lineViews.isEmpty()) return;
        int at = LocalLyrics.lineAt(lines, PlayerWatch.positionMs());
        if (at == shown) return;
        if (shown >= 0 && shown < lineViews.size()) lineViews.get(shown).setTextColor(Color.GRAY);
        shown = at;
        if (at >= 0) {
            TextView v = lineViews.get(at);
            v.setTextColor(Color.WHITE);
            View scroll = (View) root.getParent();
            if (scroll != null) scroll.scrollTo(0, Math.max(0, v.getTop() - scroll.getHeight() / 3));
        }
    }

    private static final class Tick implements Runnable {
        private final LocalLyricsPage page;

        Tick(LocalLyricsPage page) {
            this.page = page;
        }

        @Override
        public void run() {
            if (!page.root.isAttachedToWindow() || page.activity.isFinishing()) return;
            page.tick();
            page.root.postDelayed(this, TICK_MS);
        }
    }

    private static final class Pick implements View.OnClickListener {
        private final Activity activity;

        Pick(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT);
            pick.addCategory(Intent.CATEGORY_OPENABLE);
            pick.setType("*/*");
            try {
                activity.startActivityForResult(pick, REQUEST_PICK);
            } catch (Exception e) {
                Toast.makeText(activity, "No file picker on this phone.", Toast.LENGTH_LONG).show();
            }
        }
    }

    private static final class Unlink implements View.OnClickListener {
        private final LocalLyricsPage page;

        Unlink(LocalLyricsPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            LocalLyrics.unlink(dir(page.activity), page.uri);
            page.rebuild();
        }
    }
}
