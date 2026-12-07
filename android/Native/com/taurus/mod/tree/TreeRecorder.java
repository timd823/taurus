package com.taurus.mod.tree;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import java.io.File;
import java.io.FileOutputStream;
import java.io.IOException;

// The Android counterpart of `make session`: while on, dumps each screen's view hierarchy (class,
// resource id, bounds, visibility, text length) to a file so Native tweaks can be built against a
// recorded tree instead of guessed. Off by default; toggled from the mod's settings.
public final class TreeRecorder {
    private static final String TAG = "Taurus";
    private static final long SETTLE_MS = 2000;
    private static Context appContext;

    private TreeRecorder() {}

    public static void install(Application app) {
        appContext = app.getApplicationContext();
        app.registerActivityLifecycleCallbacks(new Callbacks());
    }

    public static File latest(Context context) {
        File dir = dir(context);
        File[] files = dir.listFiles();
        File best = null;
        if (files != null) {
            for (File f : files) if (best == null || f.lastModified() > best.lastModified()) best = f;
        }
        return best;
    }

    /** Every recorded tree, oldest first. */
    public static File[] all(Context context) {
        File[] files = dir(context).listFiles();
        if (files == null) return new File[0];
        // Sorted by hand: d8 here breaks on the bridge a Comparator would bring.
        for (int i = 1; i < files.length; i++) {
            File f = files[i];
            int j = i - 1;
            while (j >= 0 && files[j].lastModified() > f.lastModified()) {
                files[j + 1] = files[j];
                j--;
            }
            files[j + 1] = f;
        }
        return files;
    }

    /** Deletes every recorded tree. */
    public static void clear(Context context) {
        for (File f : all(context)) f.delete();
        lastSignature = 0;
    }

    public static File dir(Context context) {
        File base = context.getExternalFilesDir(null);
        if (base == null) base = context.getFilesDir();
        File d = new File(base, "trees");
        d.mkdirs();
        return d;
    }

    private static final class Callbacks implements Application.ActivityLifecycleCallbacks {
        @Override public void onActivityCreated(Activity a, Bundle b) {}
        @Override public void onActivityStarted(Activity a) {}
        @Override public void onActivityPaused(Activity a) {}
        @Override public void onActivityStopped(Activity a) {}
        @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
        @Override public void onActivityDestroyed(Activity a) {}

        @Override
        public void onActivityResumed(Activity activity) {
            if (!enabled) return;
            Watch w = new Watch(activity);
            w.schedule();
            // Spotify is one activity: its screens (player, lyrics, a playlist) change inside it, so each
            // settled layout is recorded too, once the screen is still for a moment.
            View decor = activity.getWindow().getDecorView();
            if (decor.getTag(TAG_WATCHED) == null) {
                decor.setTag(TAG_WATCHED, Boolean.TRUE);
                decor.getViewTreeObserver().addOnGlobalLayoutListener(w);
            }
        }
    }

    // A key the app's own package cannot have (0x7e), for View.setTag(int, Object).
    private static final int TAG_WATCHED = 0x7e0a0f03;
    private static final int KEPT_FILES = 80;
    private static volatile int lastSignature;
    private static final Handler MAIN = new Handler(Looper.getMainLooper());

    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener {
        private final Dump dump;

        Watch(Activity activity) {
            dump = new Dump(activity);
        }

        void schedule() {
            MAIN.removeCallbacks(dump);
            MAIN.postDelayed(dump, SETTLE_MS);
        }

        @Override
        public void onGlobalLayout() {
            if (enabled) schedule();
        }
    }

    public static volatile boolean enabled = false;

    private static final class Dump implements Runnable {
        private final Activity activity;

        Dump(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void run() {
            if (!enabled || activity.isFinishing()) return;
            StringBuilder shape = new StringBuilder();
            shapeOf(activity.getWindow().getDecorView(), shape);
            int signature = shape.toString().hashCode();
            if (signature == lastSignature) return;   // the same screen as the last recording
            lastSignature = signature;
            StringBuilder sb = new StringBuilder();
            sb.append(activity.getClass().getName()).append('\n');
            walk(activity.getWindow().getDecorView(), 0, sb);
            String name = activity.getClass().getSimpleName() + "-" + System.currentTimeMillis() + ".txt";
            try {
                FileOutputStream out = new FileOutputStream(new File(dir(appContext), name));
                try {
                    out.write(sb.toString().getBytes("UTF-8"));
                } finally {
                    out.close();
                }
                Log.i(TAG, "view tree recorded: " + name + " (" + sb.length() + " chars)");
                File[] files = all(appContext);
                for (int i = 0; i < files.length - KEPT_FILES; i++) files[i].delete();
            } catch (IOException e) {
                Log.w(TAG, "view tree write failed", e);
            }
        }
    }

    /** The visible views' classes and ids, without positions or text: what makes one screen another. */
    static void shapeOf(View v, StringBuilder sb) {
        if (v.getVisibility() != View.VISIBLE) return;
        sb.append(v.getClass().getName()).append(v.getId()).append('(');
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            int n = Math.min(g.getChildCount(), 12);   // lists differ by their rows; the first few are enough
            for (int i = 0; i < n; i++) shapeOf(g.getChildAt(i), sb);
        }
        sb.append(')');
    }

    static void walk(View v, int depth, StringBuilder sb) {
        for (int i = 0; i < depth; i++) sb.append("  ");
        sb.append(v.getClass().getName());
        int id = v.getId();
        if (id != View.NO_ID) {
            try {
                sb.append(" #").append(v.getResources().getResourceEntryName(id));
            } catch (Exception e) {
                sb.append(" #0x").append(Integer.toHexString(id));
            }
        }
        sb.append(" [").append(v.getLeft()).append(',').append(v.getTop()).append(' ')
                .append(v.getWidth()).append('x').append(v.getHeight()).append(']');
        if (v.getVisibility() != View.VISIBLE) sb.append(v.getVisibility() == View.GONE ? " GONE" : " INVISIBLE");
        CharSequence desc = v.getContentDescription();
        if (desc != null) sb.append(" desc=\"").append(desc).append('"');
        if (v instanceof android.widget.TextView) {
            CharSequence t = ((android.widget.TextView) v).getText();
            if (t != null && t.length() > 0) sb.append(" text=\"").append(t.length() > 40 ? t.subSequence(0, 40) + "…" : t).append('"');
        }
        sb.append('\n');
        if (v instanceof ViewGroup) {
            ViewGroup g = (ViewGroup) v;
            for (int i = 0; i < g.getChildCount(); i++) walk(g.getChildAt(i), depth + 1, sb);
        }
    }
}
