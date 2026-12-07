package com.taurus.mod;

import android.app.Activity;
import android.app.AlertDialog;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.content.pm.PackageInstaller;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.provider.Settings;
import android.util.Log;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;
import java.io.InputStream;
import java.io.OutputStream;
import java.net.HttpURLConnection;
import java.net.URL;

/**
 * Installs the newest Taurus from inside the app: the APK of the rolling release (UpdateCheck) streamed
 * straight into a PackageInstaller session, Android's own install prompt, and Spotify starts again on
 * the new build. The update keeps the login and every setting, as long as it is signed with the same key
 * as the installed build (every build from 1.6.0 is: the workflow's "Signing key" step). Android asks
 * once whether Spotify may install apps (REQUEST_INSTALL_PACKAGES, patch_manifest.py).
 */
final class Updater {
    private static final String TAG = "Taurus";
    private static final String ACTION = "com.taurus.mod.UPDATE_STATUS";
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static volatile boolean running;
    private static Receiver receiver;

    private Updater() {}

    /** Asks GitHub for the newest build and installs it, or says this one is the newest. */
    static void start(Activity a) {
        if (running) {
            Toast.makeText(a, "The update is already downloading", Toast.LENGTH_SHORT).show();
            return;
        }
        if (Build.VERSION.SDK_INT >= 26 && !a.getPackageManager().canRequestPackageInstalls()) {
            Ui.dialog(a).setTitle("Allow updates")
                    .setMessage("Android asks once whether Spotify may install apps, so Taurus can install its own updates. "
                            + "Turn on \"Allow from this source\", come back and tap Update again.")
                    .setPositiveButton("Open settings", new AllowInstalls(a))
                    .setNegativeButton("Cancel", null)
                    .show();
            return;
        }
        Toast.makeText(a, "Looking for the newest Taurus…", Toast.LENGTH_SHORT).show();
        UpdateCheck.refreshNow(a, new Checked(a));
    }

    private static final class AllowInstalls implements android.content.DialogInterface.OnClickListener {
        private final Activity activity;

        AllowInstalls(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(android.content.DialogInterface d, int which) {
            try {
                activity.startActivity(new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                        Uri.parse("package:" + activity.getPackageName())));
            } catch (Throwable t) {
                CrashGuard.caught("updater: settings", t);
            }
        }
    }

    /** Runs on UpdateCheck's thread once GitHub answered. */
    private static final class Checked implements Runnable {
        private final Activity activity;

        Checked(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            MAIN.post(new Offer(activity));
        }
    }

    private static final class Offer implements Runnable {
        private final Activity activity;

        Offer(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            if (activity.isFinishing()) return;
            String newer = UpdateCheck.newerBuild(activity);
            String url = UpdateCheck.apkUrl(activity);
            if (newer == null) {
                Toast.makeText(activity, "Taurus " + BuildInfo.VERSION + " is the newest", Toast.LENGTH_LONG).show();
                return;
            }
            if (url == null) {
                Toast.makeText(activity, "GitHub didn't answer, try again in a moment", Toast.LENGTH_LONG).show();
                return;
            }
            download(activity, url, newer);
        }
    }

    private static void download(Activity a, String url, String built) {
        LinearLayout box = new LinearLayout(a);
        box.setOrientation(LinearLayout.VERTICAL);
        int pad = Ui.dp(a, 24);
        box.setPadding(pad, Ui.dp(a, 8), pad, 0);
        TextView label = new TextView(a);
        label.setText("Downloading the build of " + built + "…");
        ProgressBar bar = new ProgressBar(a, null, android.R.attr.progressBarStyleHorizontal);
        bar.setMax(1000);
        box.addView(label);
        box.addView(bar);
        AlertDialog dialog = Ui.dialog(a).setTitle("Updating Taurus").setView(box).setCancelable(false).show();
        running = true;
        new Download(a.getApplicationContext(), url, bar, label, dialog).start();
    }

    private static final class Download extends Thread {
        private final Context context;
        private final String url;
        private final ProgressBar bar;
        private final TextView label;
        private final AlertDialog dialog;

        Download(Context context, String url, ProgressBar bar, TextView label, AlertDialog dialog) {
            super("taurus-update");
            this.context = context;
            this.url = url;
            this.bar = bar;
            this.label = label;
            this.dialog = dialog;
        }

        @Override
        public void run() {
            PackageInstaller.Session session = null;
            try {
                PackageInstaller installer = context.getPackageManager().getPackageInstaller();
                PackageInstaller.SessionParams params = new PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL);
                params.setAppPackageName(context.getPackageName());
                int id = installer.createSession(params);
                session = installer.openSession(id);

                HttpURLConnection c = (HttpURLConnection) new URL(url).openConnection();
                c.setInstanceFollowRedirects(true);
                c.setConnectTimeout(15000);
                c.setReadTimeout(30000);
                c.setRequestProperty("User-Agent", "Taurus-Android");
                long total = c.getContentLengthLong();
                InputStream in = c.getInputStream();
                OutputStream out = session.openWrite("taurus.apk", 0, total > 0 ? total : -1);
                byte[] b = new byte[1 << 16];
                long done = 0;
                int lastShown = -1;
                int n;
                while ((n = in.read(b)) > 0) {
                    out.write(b, 0, n);
                    done += n;
                    int permille = total > 0 ? (int) (done * 1000 / total) : 0;
                    if (permille != lastShown) {
                        lastShown = permille;
                        MAIN.post(new Progress(bar, label, permille, done, total));
                    }
                }
                session.fsync(out);
                out.close();
                in.close();

                MAIN.post(new Progress(bar, label, 1000, total, total));
                registerReceiver(context);
                Intent status = new Intent(ACTION).setPackage(context.getPackageName());
                int flags = PendingIntent.FLAG_UPDATE_CURRENT | (Build.VERSION.SDK_INT >= 31 ? 0x02000000 /* FLAG_MUTABLE */ : 0);
                PendingIntent pi = PendingIntent.getBroadcast(context, 7311, status, flags);
                session.commit(pi.getIntentSender());
                session.close();
                session = null;
                MAIN.post(new Finish(dialog, null));
            } catch (Throwable t) {
                Log.w(TAG, "update failed", t);
                if (session != null) {
                    try {
                        session.abandon();
                    } catch (Throwable ignored) {
                        // nothing to clean
                    }
                }
                running = false;
                MAIN.post(new Finish(dialog, "The download failed: " + t.getMessage()));
            }
        }
    }

    private static final class Progress implements Runnable {
        private final ProgressBar bar;
        private final TextView label;
        private final int permille;
        private final long done;
        private final long total;

        Progress(ProgressBar bar, TextView label, int permille, long done, long total) {
            this.bar = bar;
            this.label = label;
            this.permille = permille;
            this.done = done;
            this.total = total;
        }

        @Override
        public void run() {
            bar.setProgress(permille);
            if (total > 0) label.setText((done >> 20) + " of " + (total >> 20) + " MB");
        }
    }

    private static final class Finish implements Runnable {
        private final AlertDialog dialog;
        private final String error;

        Finish(AlertDialog dialog, String error) {
            this.dialog = dialog;
            this.error = error;
        }

        @Override
        public void run() {
            try {
                if (error == null) {
                    dialog.setMessage("Installing…");
                    return;
                }
                dialog.dismiss();
                Toast.makeText(dialog.getContext(), error, Toast.LENGTH_LONG).show();
            } catch (Throwable ignored) {
                // the activity went away
            }
        }
    }

    private static synchronized void registerReceiver(Context context) {
        if (receiver != null) return;
        receiver = new Receiver();
        IntentFilter filter = new IntentFilter(ACTION);
        if (Build.VERSION.SDK_INT >= 33) {
            context.registerReceiver(receiver, filter, 4 /* RECEIVER_NOT_EXPORTED */);
        } else {
            context.registerReceiver(receiver, filter);
        }
    }

    /** What Android says of the install: ask the person, or why it failed (Spotify is replaced on success). */
    private static final class Receiver extends BroadcastReceiver {
        @Override
        public void onReceive(Context context, Intent intent) {
            int status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE);
            if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                Intent confirm = intent.getParcelableExtra(Intent.EXTRA_INTENT);
                if (confirm != null) {
                    confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                    context.startActivity(confirm);
                }
                return;
            }
            running = false;
            if (status == PackageInstaller.STATUS_SUCCESS) return;
            String why = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE);
            String text = status == PackageInstaller.STATUS_FAILURE_CONFLICT || status == PackageInstaller.STATUS_FAILURE_INCOMPATIBLE
                    ? "This update is signed with another key than the Taurus installed. Uninstall Spotify once and install the update from GitHub; later updates install here."
                    : status == PackageInstaller.STATUS_FAILURE_ABORTED ? "Update cancelled"
                    : "The update failed" + (why == null ? "" : ": " + why);
            Toast.makeText(context, text, Toast.LENGTH_LONG).show();
            Log.w(TAG, "update status " + status + ": " + why);
        }
    }
}
