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

    static File dir(Context context) {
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
            new Handler(Looper.getMainLooper()).postDelayed(new Dump(activity), SETTLE_MS);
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
            } catch (IOException e) {
                Log.w(TAG, "view tree write failed", e);
            }
        }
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
