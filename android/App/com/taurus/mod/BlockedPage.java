package com.taurus.mod;

import android.app.Activity;
import android.graphics.Color;
import android.view.View;
import android.widget.LinearLayout;
import com.taurus.mod.adblock.Counters;
import java.text.DateFormat;
import java.util.Date;

/** Mod Settings > Blocked so far: what Ad Block, Hide upsells and Privacy stopped. */
final class BlockedPage {
    private final Activity activity;
    private LinearLayout root;

    BlockedPage(Activity activity) {
        this.activity = activity;
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    private void build() {
        Activity a = activity;
        long[] totals = Counters.totals(a);
        root.addView(Ui.title(a, "Blocked so far"));
        root.addView(Ui.note(a, totals[3] == 0 ? "Nothing counted yet. Counts grow as you use Spotify."
                : "Since " + DateFormat.getDateInstance(DateFormat.MEDIUM).format(new Date(totals[3])) + "."));
        row("Ad calls", totals[0], "Spotify's ad services asked for an ad and got none.");
        row("Upsells and Premium prompts", totals[1], "In-app messages, upsell checks and offers answered empty.");
        row("Tracker calls", totals[2], "Comscore starts and advertising ID lookups.");
        root.addView(Ui.button(a, "Reset counts", new Reset(this)));
    }

    private void row(String label, long count, String detail) {
        Activity a = activity;
        root.addView(Ui.text(a, label, 17, Color.WHITE, Ui.dp(a, 12), 0));
        root.addView(Ui.text(a, String.valueOf(count), 28, Ui.ACCENT, 0, 0));
        root.addView(Ui.text(a, detail, 13, Color.GRAY, 0, Ui.dp(a, 4)));
    }

    private static final class Reset implements View.OnClickListener {
        private final BlockedPage page;

        Reset(BlockedPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            Counters.reset(page.activity);
            page.root.removeAllViews();
            page.build();
        }
    }
}
