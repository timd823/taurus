package com.taurus.mod;

import android.content.Context;
import android.content.SharedPreferences;
import com.taurus.mod.json.Json;
import java.io.ByteArrayOutputStream;
import java.io.InputStream;
import java.net.HttpURLConnection;
import java.net.URL;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * The silent check against Taurus's GitHub release, as on iOS. Every push publishes the APK to one
 * rolling pre-release whose notes end in "Commit: <sha>"; a build whose own commit (BuildInfo) is not
 * that one is out of date. Asked at most every 6 hours, the answer kept in the settings.
 */
final class UpdateCheck {
    static final String RELEASE_PAGE = "https://github.com/timd823/taurus/releases/tag/taurus-android-spotify-9.2.2.2593";
    private static final String API = "https://api.github.com/repos/timd823/taurus/releases/tags/taurus-android-spotify-9.2.2.2593";
    private static final long EVERY_MS = 6L * 3600 * 1000;
    private static final String KEY_AT = "update_checked_at";
    private static final String KEY_SHA = "update_latest_commit";
    private static final String KEY_DATE = "update_latest_date";
    private static final Pattern COMMIT = Pattern.compile("Commit: ([0-9a-f]{7,40})");

    private UpdateCheck() {}

    /** The newer build's date ("2026-12-04") when one is out, else null. From the last answer kept. */
    static String newerBuild(Context c) {
        SharedPreferences p = prefs(c);
        String sha = p.getString(KEY_SHA, null);
        if (sha == null || BuildInfo.COMMIT.startsWith(sha) || sha.startsWith(BuildInfo.COMMIT)) return null;
        String date = p.getString(KEY_DATE, "");
        return date.length() >= 10 ? date.substring(0, 10) : "?";
    }

    static String ownBuild() {
        return BuildInfo.COMMIT.length() > 7 ? BuildInfo.COMMIT.substring(0, 7) : BuildInfo.COMMIT;
    }

    /** Asks GitHub on a thread of its own unless it was asked recently; `done` runs on it when the answer changed. */
    static void refresh(Context context, Runnable done) {
        SharedPreferences p = prefs(context);
        if (System.currentTimeMillis() - p.getLong(KEY_AT, 0) < EVERY_MS) return;
        new Asker(context.getApplicationContext(), done).start();
    }

    private static SharedPreferences prefs(Context c) {
        return c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
    }

    private static final class Asker extends Thread {
        private final Context context;
        private final Runnable done;

        Asker(Context context, Runnable done) {
            this.context = context;
            this.done = done;
        }

        @Override
        public void run() {
            try {
                HttpURLConnection c = (HttpURLConnection) new URL(API).openConnection();
                c.setConnectTimeout(8000);
                c.setReadTimeout(8000);
                c.setRequestProperty("Accept", "application/vnd.github+json");
                c.setRequestProperty("User-Agent", "Taurus-Android");
                if (c.getResponseCode() != 200) return;
                InputStream in = c.getInputStream();
                ByteArrayOutputStream out = new ByteArrayOutputStream();
                byte[] b = new byte[8192];
                int n;
                while ((n = in.read(b)) > 0) out.write(b, 0, n);
                in.close();
                Object release = Json.tryParse(new String(out.toByteArray(), "UTF-8"));
                String body = Json.str(release, "body");
                if (body == null) return;
                Matcher m = COMMIT.matcher(body);
                if (!m.find()) return;
                String date = Json.str(release, "published_at");
                SharedPreferences p = prefs(context);
                boolean changed = !m.group(1).equals(p.getString(KEY_SHA, null));
                p.edit().putLong(KEY_AT, System.currentTimeMillis()).putString(KEY_SHA, m.group(1))
                        .putString(KEY_DATE, date == null ? "" : date).apply();
                if (changed && done != null) done.run();
            } catch (Throwable ignored) {
                // offline or GitHub unreachable: asked again next time
            }
        }
    }
}
