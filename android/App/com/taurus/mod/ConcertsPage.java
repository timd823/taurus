package com.taurus.mod;

import android.app.Activity;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.view.View;
import android.widget.LinearLayout;
import com.taurus.mod.concerts.Concerts;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.text.SimpleDateFormat;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Locale;
import java.util.TimeZone;

/** Mod Settings > Concerts: upcoming concerts of the artists of the song playing now, from Songkick. */
final class ConcertsPage {
    private static final int MAX_ARTISTS = 3;

    private final Activity activity;
    private LinearLayout root;

    ConcertsPage(Activity activity) {
        this.activity = activity;
    }

    void show() {
        root = Ui.column(activity);
        Activity a = activity;
        root.addView(Ui.title(a, "Concerts"));
        root.addView(Ui.note(a, "Upcoming concerts of the artists playing now, from Songkick's public pages "
                + "(Bandsintown if Songkick doesn't answer). No account needed."));
        Track t = PlayerWatch.current();
        if (t == null || !t.isMusic()) {
            root.addView(Ui.note(a, "Nothing is playing. Start a song in Spotify, then come back here."));
        } else {
            for (int i = 0; i < t.artistNames.size() && i < MAX_ARTISTS; i++) {
                String name = t.artistNames.get(i);
                if (name == null || name.isEmpty()) continue;
                root.addView(Ui.section(a, name));
                LinearLayout list = new LinearLayout(a);
                list.setOrientation(LinearLayout.VERTICAL);
                list.addView(Ui.note(a, "Looking…"));
                root.addView(list);
                new Thread(new Load(this, name, list), "taurus-concerts").start();
            }
        }
        Ui.show(activity, root);
    }

    void fill(LinearLayout list, List<Concerts.Concert> concerts) {
        Activity a = activity;
        list.removeAllViews();
        if (concerts.isEmpty()) {
            list.addView(Ui.note(a, "No upcoming concerts."));
            return;
        }
        SimpleDateFormat day = new SimpleDateFormat("EEE d MMM yyyy", Locale.getDefault());
        SimpleDateFormat time = new SimpleDateFormat("HH:mm", Locale.getDefault());
        day.setTimeZone(TimeZone.getTimeZone("UTC"));
        time.setTimeZone(TimeZone.getTimeZone("UTC"));
        for (Concerts.Concert c : concerts) {
            Date when = new Date(c.date);
            String place = join(c.venue, join(c.city, c.country));
            LinearLayout row = new LinearLayout(a);
            row.setOrientation(LinearLayout.VERTICAL);
            row.setPadding(0, Ui.dp(a, 8), 0, Ui.dp(a, 8));
            row.addView(Ui.text(a, day.format(when) + (c.hasTime ? " · " + time.format(when) : ""), 16, Color.WHITE, 0, 0));
            if (!place.isEmpty()) row.addView(Ui.text(a, place, 13, Color.GRAY, 0, 0));
            if (c.ticketUrl != null) {
                row.addView(Ui.text(a, "Tickets ›", 13, Ui.ACCENT, 0, 0));
                row.setOnClickListener(new OpenLink(a, c.ticketUrl));
            }
            list.addView(row);
        }
    }

    private static String join(String a, String b) {
        if (a == null || a.isEmpty()) return b == null ? "" : b;
        if (b == null || b.isEmpty()) return a;
        return a + ", " + b;
    }

    private static final class Load implements Runnable {
        private final ConcertsPage page;
        private final String artist;
        private final LinearLayout list;

        Load(ConcertsPage page, String artist, LinearLayout list) {
            this.page = page;
            this.artist = artist;
            this.list = list;
        }

        @Override
        public void run() {
            List<Concerts.Concert> concerts;
            try {
                concerts = Concerts.fetch(artist);
            } catch (Throwable t) {
                concerts = new ArrayList<Concerts.Concert>();
            }
            page.activity.runOnUiThread(new Show(page, list, concerts));
        }
    }

    private static final class Show implements Runnable {
        private final ConcertsPage page;
        private final LinearLayout list;
        private final List<Concerts.Concert> concerts;

        Show(ConcertsPage page, LinearLayout list, List<Concerts.Concert> concerts) {
            this.page = page;
            this.list = list;
            this.concerts = concerts;
        }

        @Override
        public void run() {
            page.fill(list, concerts);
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
