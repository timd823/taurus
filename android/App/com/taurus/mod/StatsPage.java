package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.net.Uri;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import android.widget.Toast;
import com.taurus.mod.stats.Export;
import com.taurus.mod.stats.ListeningStats;
import com.taurus.mod.stats.Play;
import com.taurus.mod.stats.PlayLog;
import java.io.BufferedInputStream;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.util.ArrayList;
import java.util.List;

/**
 * Mod Settings > Listening stats: the tops of a week, a month, a year and all time, counted on the
 * phone, with Spotify's own data export merged in. Nothing leaves the phone.
 */
final class StatsPage {
    static final int REQUEST_IMPORT = 41;
    private static final String[] PERIODS = {"Week", "Month", "Year", "All time"};
    private static final long[] PERIOD_DAYS = {7, 30, 365, 0};
    private static final int TOP = 10;

    private final Activity activity;
    private LinearLayout root;
    private int period = 1;

    StatsPage(Activity activity) {
        this.activity = activity;
    }

    void show() {
        root = Ui.column(activity);
        build();
        Ui.show(activity, root);
    }

    void rebuild() {
        root.removeAllViews();
        build();
    }

    private void build() {
        Activity a = activity;
        SharedPreferences prefs = a.getSharedPreferences(Mod.PREFS, Activity.MODE_PRIVATE);
        root.addView(Ui.title(a, "Listening stats"));
        root.addView(Ui.note(a, "Songs count once they have played 30 seconds. Kept on this phone only."));
        root.addView(Ui.switchRow(a, "Record plays", null, prefs.getBoolean(ListeningStats.KEY, true), new Record(prefs)));

        LinearLayout periods = new LinearLayout(a);
        periods.setOrientation(LinearLayout.HORIZONTAL);
        for (int i = 0; i < PERIODS.length; i++) {
            android.widget.Button b = Ui.pill(a, PERIODS[i], new Period(this, i));
            Ui.chosen(b, i == period);
            LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f);
            lp.leftMargin = Ui.dp(a, 3);
            lp.rightMargin = Ui.dp(a, 3);
            periods.addView(b, lp);
        }
        root.addView(periods);

        long since = PERIOD_DAYS[period] == 0 ? 0 : System.currentTimeMillis() / 1000 - PERIOD_DAYS[period] * 86400;
        PlayLog.Stats s = PlayLog.since(ListeningStats.log(a).snapshot(), since, TOP);
        root.addView(Ui.text(a, s.plays + " plays · " + Ui.duration(s.ms), 20, Color.WHITE, Ui.dp(a, 12), 0));

        list("Top songs", s.tracks);
        list("Top artists", s.artists);
        list("Top albums", s.albums);

        root.addView(Ui.section(a, "Data"));
        root.addView(Ui.note(a, "Spotify sends your full history on request (Account > Privacy > Download your data). "
                + "Import the zip or its JSON files; a play already here is not added twice."));
        root.addView(Ui.button(a, "Import Spotify data export", new Import(this)));
        root.addView(Ui.button(a, "Erase all plays", new Erase(this)));
    }

    private void list(String heading, List<PlayLog.Entry> entries) {
        Activity a = activity;
        root.addView(Ui.section(a, heading));
        if (entries.isEmpty()) {
            root.addView(Ui.note(a, "Nothing yet."));
            return;
        }
        int rank = 1;
        for (PlayLog.Entry e : entries) {
            String detail = (e.detail.isEmpty() ? "" : e.detail + " · ") + e.plays + (e.plays == 1 ? " play" : " plays")
                    + " · " + Ui.duration(e.ms);
            LinearLayout row = new LinearLayout(a);
            row.setOrientation(LinearLayout.VERTICAL);
            row.setPadding(0, Ui.dp(a, 6), 0, Ui.dp(a, 6));
            row.addView(Ui.text(a, rank++ + ".  " + e.name, 16, Color.WHITE, 0, 0));
            row.addView(Ui.text(a, detail, 13, Color.GRAY, 0, 0));
            root.addView(row);
        }
    }

    void pickExport() {
        Intent pick = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        pick.addCategory(Intent.CATEGORY_OPENABLE);
        pick.setType("*/*");
        pick.putExtra(Intent.EXTRA_MIME_TYPES, new String[] {"application/zip", "application/json", "text/plain",
                "application/octet-stream"});
        pick.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
        activity.startActivityForResult(pick, REQUEST_IMPORT);
    }

    void onPicked(Intent data) {
        List<Uri> uris = new ArrayList<Uri>();
        if (data.getClipData() != null) {
            for (int i = 0; i < data.getClipData().getItemCount(); i++) uris.add(data.getClipData().getItemAt(i).getUri());
        } else if (data.getData() != null) {
            uris.add(data.getData());
        }
        if (uris.isEmpty()) return;
        Toast.makeText(activity, "Importing…", Toast.LENGTH_SHORT).show();
        new Importer(this, uris).start();
    }

    private static final class Importer extends Thread {
        private final StatsPage page;
        private final List<Uri> uris;

        Importer(StatsPage page, List<Uri> uris) {
            this.page = page;
            this.uris = uris;
        }

        @Override
        public void run() {
            int added = 0;
            int files = 0;
            String problem = null;
            List<Play> plays = new ArrayList<Play>();
            for (Uri uri : uris) {
                try {
                    InputStream in = new BufferedInputStream(page.activity.getContentResolver().openInputStream(uri));
                    in.mark(4);
                    boolean zip = in.read() == 'P' && in.read() == 'K';
                    in.reset();
                    List<String> texts = new ArrayList<String>();
                    if (zip) {
                        texts.addAll(Export.jsonFilesInZip(in));
                    } else {
                        ByteArrayOutputStream buf = new ByteArrayOutputStream();
                        byte[] b = new byte[16384];
                        int n;
                        while ((n = in.read(b)) > 0) buf.write(b, 0, n);
                        texts.add(new String(buf.toByteArray(), "UTF-8"));
                    }
                    in.close();
                    for (String t : texts) {
                        List<Play> p = Export.plays(t);
                        if (p == null) continue;
                        files++;
                        plays.addAll(p);
                    }
                } catch (Throwable t) {
                    problem = "Could not read a file: " + t.getMessage();
                }
            }
            if (!plays.isEmpty()) added = ListeningStats.log(page.activity).merge(plays);
            String msg = files == 0 ? (problem != null ? problem : "No listening history found in that file.")
                    : "Added " + added + " plays from " + files + (files == 1 ? " file." : " files.");
            page.activity.runOnUiThread(new Done(page, msg));
        }
    }

    private static final class Done implements Runnable {
        private final StatsPage page;
        private final String message;

        Done(StatsPage page, String message) {
            this.page = page;
            this.message = message;
        }

        @Override
        public void run() {
            Toast.makeText(page.activity, message, Toast.LENGTH_LONG).show();
            page.rebuild();
        }
    }

    private static final class Record implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;

        Record(SharedPreferences prefs) {
            this.prefs = prefs;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(ListeningStats.KEY, isChecked).apply();
            ListeningStats.enabled = isChecked;
        }
    }

    private static final class Period implements View.OnClickListener {
        private final StatsPage page;
        private final int index;

        Period(StatsPage page, int index) {
            this.page = page;
            this.index = index;
        }

        @Override
        public void onClick(View v) {
            page.period = index;
            page.rebuild();
        }
    }

    private static final class Import implements View.OnClickListener {
        private final StatsPage page;

        Import(StatsPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            page.pickExport();
        }
    }

    private static final class Erase implements View.OnClickListener, DialogInterface.OnClickListener {
        private final StatsPage page;

        Erase(StatsPage page) {
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            new AlertDialog.Builder(page.activity)
                    .setTitle("Erase all plays?")
                    .setMessage("The counted plays and everything imported are deleted from this phone.")
                    .setPositiveButton("Erase", this)
                    .setNegativeButton("Cancel", null)
                    .show();
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            ListeningStats.log(page.activity).erase();
            page.rebuild();
        }
    }
}
