package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.Application;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.widget.Toast;
import com.taurus.mod.json.Json;
import java.io.ByteArrayOutputStream;
import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.net.URLEncoder;

/**
 * After a crash, the next launch asks whether to report it, and Mod Settings can send the errors the
 * guard caught (CrashGuard). A report becomes an issue on Taurus's GitHub, labelled crash and android,
 * so it can be read and fixed from there.
 *
 * No sign-in: the build carries a fine-grained token that can only open issues (BuildInfo, from the
 * TAURUS_CRASH_TOKEN secret). A build without one opens GitHub's issue form with the report filled in.
 */
final class CrashReport implements Application.ActivityLifecycleCallbacks {
    private static final String REPO = "timd823/taurus";
    private static final String API = "https://api.github.com/repos/" + REPO + "/issues";
    private static final String FORM = "https://github.com/" + REPO + "/issues/new";
    private static final String SHOWN = "shown.txt";
    // GitHub takes 65536 characters in a body; the form's link far fewer.
    private static final int MOST_BODY = 60000;
    private static final int MOST_FORM = 6000;

    private static boolean asked;

    private CrashReport() {}

    static void install(Application app) {
        if (!pending(app).isFile()) return;
        app.registerActivityLifecycleCallbacks(new CrashReport());
    }

    static File pending(Context c) {
        return new File(CrashGuard.folder(c), CrashGuard.PENDING);
    }

    static File caught(Context c) {
        return new File(CrashGuard.folder(c), CrashGuard.CAUGHT);
    }

    @Override
    public void onActivityResumed(Activity activity) {
        if (asked || activity.isFinishing()) return;
        asked = true;
        activity.getApplication().unregisterActivityLifecycleCallbacks(this);
        try {
            File file = pending(activity);
            String report = read(file);
            // Shown once: kept aside, so the same crash does not ask again on every launch.
            file.renameTo(new File(CrashGuard.folder(activity), SHOWN));
            if (report.isEmpty()) return;
            ask(activity, report);
        } catch (Throwable t) {
            CrashGuard.caught("crash report prompt", t);
        }
    }

    private static void ask(Activity a, String report) {
        new AlertDialog.Builder(a, android.R.style.Theme_DeviceDefault_Dialog_Alert)
                .setTitle("Spotify closed unexpectedly")
                .setMessage("Send the error report to Taurus on GitHub so it can be fixed? It holds the error, the "
                        + "Taurus, Spotify and Android versions and the phone model, nothing else."
                        + (hasToken() ? "" : "\n\nThis build has no reporting key, so GitHub's issue form opens and needs a sign-in."))
                .setPositiveButton("Report", new Send(a, report))
                .setNeutralButton("Share", new Share(a, report))
                .setNegativeButton("Not now", null)
                .show();
    }

    /** Mod Settings' "Report a problem": the last crash, then the errors caught, sent the same way. */
    static void reportNow(Activity a) {
        StringBuilder b = new StringBuilder();
        String crash = read(new File(CrashGuard.folder(a), SHOWN));
        if (crash.isEmpty()) crash = read(pending(a));
        if (!crash.isEmpty()) b.append(crash).append('\n');
        String errors = read(caught(a));
        if (!errors.isEmpty()) b.append(errors);
        if (b.length() == 0) {
            Toast.makeText(a, "Nothing to report: no crash and no caught error kept", Toast.LENGTH_LONG).show();
            return;
        }
        new Send(a, b.toString()).onClick(null, 0);
    }

    static int caughtCount(Context c) {
        String text = read(caught(c));
        int count = 0;
        for (int i = text.indexOf("=== caught"); i >= 0; i = text.indexOf("=== caught", i + 1)) count++;
        return count;
    }

    static void clear(Context c) {
        caught(c).delete();
        pending(c).delete();
        new File(CrashGuard.folder(c), SHOWN).delete();
    }

    static String read(File f) {
        if (!f.isFile()) return "";
        try {
            InputStream in = new FileInputStream(f);
            ByteArrayOutputStream out = new ByteArrayOutputStream();
            byte[] buf = new byte[8192];
            int n;
            while ((n = in.read(buf)) > 0) out.write(buf, 0, n);
            in.close();
            return new String(out.toByteArray(), "UTF-8");
        } catch (Throwable t) {
            return "";
        }
    }

    static boolean hasToken() {
        return BuildInfo.CRASH_TOKEN.length > 0;
    }

    private static String token() {
        StringBuilder b = new StringBuilder();
        for (int code : BuildInfo.CRASH_TOKEN) b.append((char) (code ^ BuildInfo.CRASH_KEY));
        return b.toString();
    }

    static String title(String report) {
        String fingerprint = "error";
        int at = report.indexOf("Fingerprint: ");
        if (at >= 0) {
            int end = report.indexOf('\n', at);
            fingerprint = report.substring(at + 13, end < 0 ? report.length() : end);
        }
        String kind = report.startsWith("=== crash") ? "crash" : "error";
        String title = "Android " + kind + ": " + fingerprint + " (Taurus " + BuildInfo.VERSION + ")";
        return title.length() > 200 ? title.substring(0, 200) : title;
    }

    static String body(String report, int most) {
        String text = report.length() > most ? report.substring(0, most) + "\n… (cut)" : report;
        return "Sent from the app's crash report.\n\n```\n" + text + "\n```\n";
    }

    /** Opens an issue through the API, or GitHub's form when that is not possible. */
    private static final class Send implements DialogInterface.OnClickListener, Runnable {
        private final Activity activity;
        private final String report;

        Send(Activity activity, String report) {
            this.activity = activity;
            this.report = report;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            if (!hasToken()) {
                openForm(activity, report);
                return;
            }
            Toast.makeText(activity, "Sending the report…", Toast.LENGTH_SHORT).show();
            new Thread(this, "taurus-crash-report").start();
        }

        @Override
        public void run() {
            String answer = null;
            try {
                HttpURLConnection c = (HttpURLConnection) new URL(API).openConnection();
                c.setConnectTimeout(10000);
                c.setReadTimeout(15000);
                c.setRequestMethod("POST");
                c.setDoOutput(true);
                c.setRequestProperty("Accept", "application/vnd.github+json");
                c.setRequestProperty("Authorization", "Bearer " + token());
                c.setRequestProperty("Content-Type", "application/json; charset=utf-8");
                c.setRequestProperty("User-Agent", "Taurus-Android");
                String json = "{\"title\":" + Json.quote(title(report)) + ",\"body\":" + Json.quote(body(report, MOST_BODY))
                        + ",\"labels\":[\"crash\",\"android\"]}";
                OutputStream out = c.getOutputStream();
                out.write(json.getBytes("UTF-8"));
                out.close();
                if (c.getResponseCode() == 201) {
                    InputStream in = c.getInputStream();
                    ByteArrayOutputStream got = new ByteArrayOutputStream();
                    byte[] buf = new byte[8192];
                    int n;
                    while ((n = in.read(buf)) > 0) got.write(buf, 0, n);
                    in.close();
                    Object issue = Json.tryParse(new String(got.toByteArray(), "UTF-8"));
                    String number = Json.str(issue, "number");
                    answer = "Report sent" + (number == null ? "" : " as issue #" + number) + ". Thank you!";
                }
            } catch (Throwable t) {
                CrashGuard.caught("sending a crash report", t);
            }
            new Handler(Looper.getMainLooper()).post(new Done(activity, report, answer));
        }
    }

    private static final class Done implements Runnable {
        private final Activity activity;
        private final String report;
        private final String answer;

        Done(Activity activity, String report, String answer) {
            this.activity = activity;
            this.report = report;
            this.answer = answer;
        }

        @Override
        public void run() {
            if (answer != null) {
                Toast.makeText(activity, answer, Toast.LENGTH_LONG).show();
                caught(activity).delete();
                return;
            }
            Toast.makeText(activity, "Could not send it directly; GitHub's form opens instead", Toast.LENGTH_LONG).show();
            openForm(activity, report);
        }
    }

    private static final class Share implements DialogInterface.OnClickListener {
        private final Activity activity;
        private final String report;

        Share(Activity activity, String report) {
            this.activity = activity;
            this.report = report;
        }

        @Override
        public void onClick(DialogInterface dialog, int which) {
            Intent send = new Intent(Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(Intent.EXTRA_SUBJECT, title(report)).putExtra(Intent.EXTRA_TEXT, report);
            activity.startActivity(Intent.createChooser(send, "Share the crash report"));
        }
    }

    static void openForm(Activity a, String report) {
        try {
            String url = FORM + "?labels=crash,android&title=" + URLEncoder.encode(title(report), "UTF-8")
                    + "&body=" + URLEncoder.encode(body(report, MOST_FORM), "UTF-8");
            a.startActivity(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        } catch (Throwable t) {
            CrashGuard.caught("opening the issue form", t);
        }
    }

    @Override public void onActivityCreated(Activity a, Bundle b) {}
    @Override public void onActivityStarted(Activity a) {}
    @Override public void onActivityPaused(Activity a) {}
    @Override public void onActivityStopped(Activity a) {}
    @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
    @Override public void onActivityDestroyed(Activity a) {}
}
