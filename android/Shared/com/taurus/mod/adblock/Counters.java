package com.taurus.mod.adblock;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.content.SharedPreferences;
import android.os.Bundle;

/**
 * How many ad, upsell and tracker calls the mod stopped, for the "Blocked so far" page.
 *
 * The fields are counted where the call is stopped: the smali gates in Spotify's own dex files bump
 * them with sget/add-int/sput (field references only, since those dex files' method tables are full),
 * the Retrofit gate from Java. Neither is atomic, so a count can rarely go missing when two calls land
 * at once; for a counter that is fine. Counts collect in the fields and are added to the stored totals
 * whenever an activity pauses, so nothing is written on the thread a call runs on.
 */
public final class Counters {
    public static final String PREFS = "taurus_mod_counts";
    static final String KEY_ADS = "ads";
    static final String KEY_UPSELLS = "upsells";
    static final String KEY_TRACKERS = "trackers";
    static final String KEY_SINCE = "since";

    // Read and written by the smali gates (patch_ad_calls.py, patch_privacy.py).
    public static int ads;
    public static int upsells;
    public static int trackers;

    private Counters() {}

    public static void install(Application app) {
        app.registerActivityLifecycleCallbacks(new Flusher());
    }

    /** Adds what was counted since the last flush to the stored totals. */
    public static synchronized void flush(Context context) {
        int a = ads, u = upsells, t = trackers;
        if (a == 0 && u == 0 && t == 0) return;
        ads -= a;
        upsells -= u;
        trackers -= t;
        SharedPreferences prefs = prefs(context);
        SharedPreferences.Editor edit = prefs.edit();
        if (!prefs.contains(KEY_SINCE)) edit.putLong(KEY_SINCE, System.currentTimeMillis());
        edit.putLong(KEY_ADS, prefs.getLong(KEY_ADS, 0) + a)
                .putLong(KEY_UPSELLS, prefs.getLong(KEY_UPSELLS, 0) + u)
                .putLong(KEY_TRACKERS, prefs.getLong(KEY_TRACKERS, 0) + t)
                .apply();
    }

    /** Ads, upsells, trackers, and when counting started (0 if nothing was counted yet). */
    public static synchronized long[] totals(Context context) {
        flush(context);
        SharedPreferences prefs = prefs(context);
        return new long[] {
            prefs.getLong(KEY_ADS, 0), prefs.getLong(KEY_UPSELLS, 0), prefs.getLong(KEY_TRACKERS, 0),
            prefs.getLong(KEY_SINCE, 0),
        };
    }

    public static synchronized void reset(Context context) {
        ads = 0;
        upsells = 0;
        trackers = 0;
        prefs(context).edit().clear().apply();
    }

    private static SharedPreferences prefs(Context context) {
        return context.getApplicationContext().getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    static final class Flusher implements Application.ActivityLifecycleCallbacks {
        @Override public void onActivityPaused(Activity activity) { flush(activity); }
        @Override public void onActivityCreated(Activity activity, Bundle state) {}
        @Override public void onActivityStarted(Activity activity) {}
        @Override public void onActivityResumed(Activity activity) {}
        @Override public void onActivityStopped(Activity activity) {}
        @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
        @Override public void onActivityDestroyed(Activity activity) {}
    }
}
