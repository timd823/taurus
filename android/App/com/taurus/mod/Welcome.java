package com.taurus.mod;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import android.widget.CompoundButton;
import android.widget.LinearLayout;
import com.taurus.mod.redesign.Redesign;

/**
 * The welcome page on the first launch, as on iOS: what the mod does, the choice of look, and the way
 * to Mod Settings. Shown over Spotify the first time one of its screens comes up, offered again from
 * Mod Settings.
 */
final class Welcome implements Application.ActivityLifecycleCallbacks {
    static final String KEY_SEEN = "welcome_seen";
    private static boolean shownThisLaunch;

    private Welcome() {}

    static void install(Application app) {
        SharedPreferences p = app.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
        if (p.getBoolean(KEY_SEEN, false)) return;
        app.registerActivityLifecycleCallbacks(new Welcome());
    }

    @Override
    public void onActivityResumed(Activity activity) {
        if (shownThisLaunch || activity instanceof SettingsActivity) return;
        shownThisLaunch = true;
        activity.getApplication().unregisterActivityLifecycleCallbacks(this);
        activity.startActivity(new Intent(activity, SettingsActivity.class)
                .putExtra(SettingsActivity.EXTRA_PAGE, SettingsActivity.PAGE_WELCOME));
    }

    @Override public void onActivityCreated(Activity a, Bundle b) {}
    @Override public void onActivityStarted(Activity a) {}
    @Override public void onActivityPaused(Activity a) {}
    @Override public void onActivityStopped(Activity a) {}
    @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
    @Override public void onActivityDestroyed(Activity a) {}

    /** The page itself. */
    static void show(Activity a) {
        markSeen(a);
        SharedPreferences prefs = a.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
        LinearLayout root = Ui.column(a);
        root.addView(Ui.title(a, "Welcome to Taurus"));
        root.addView(Ui.note(a, "Spotify with Ad Block, Privacy, lyrics for every song, audio effects, speed and pitch, "
                + "blocked artists and your own listening stats. Everything is in Mod Settings: the "
                + "Taurus Settings row at the top of the profile menu (tap your avatar), or the \"Taurus Mod\" icon on your home screen."));

        root.addView(Ui.section(a, "Pick a look"));
        LinearLayout look = Ui.switchRow(a, "Redesigned UI",
                Redesign.available() ? "Glass tab bar and now playing bar over the page, like Taurus on iOS. Off keeps "
                        + "Spotify's own look." : "Needs Android 12; Spotify keeps its own look.",
                prefs.getBoolean(Mod.KEY_REDESIGN, false), new LookToggle(prefs));
        if (!Redesign.available()) {
            Ui.switchOf(look).setChecked(false);
            Ui.switchOf(look).setEnabled(false);
        }
        root.addView(look);
        root.addView(Ui.note(a, "A new look shows once Spotify restarts."));

        root.addView(Ui.button(a, "Restart Spotify now", new Restart(a)));
        root.addView(Ui.button(a, "Get started", new Done(a)));
        root.addView(Ui.text(a, "Taurus for Android · build " + UpdateCheck.ownBuild(), 12, Color.DKGRAY, Ui.dp(a, 16), 0));
        Ui.show(a, root);
    }

    static void markSeen(Context c) {
        c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY_SEEN, true).apply();
    }

    /** Starts Spotify afresh: its launcher activity in a new task, then this process ends. */
    static void restartSpotify(Activity a) {
        markSeen(a);
        Intent launch = a.getPackageManager().getLaunchIntentForPackage(a.getPackageName());
        if (launch == null) return;
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_CLEAR_TASK);
        a.startActivity(launch);
        a.finishAffinity();
        Runtime.getRuntime().exit(0);
    }

    private static final class LookToggle implements CompoundButton.OnCheckedChangeListener {
        private final SharedPreferences prefs;

        LookToggle(SharedPreferences prefs) {
            this.prefs = prefs;
        }

        @Override
        public void onCheckedChanged(CompoundButton button, boolean isChecked) {
            prefs.edit().putBoolean(Mod.KEY_REDESIGN, isChecked).apply();
        }
    }

    static final class Restart implements View.OnClickListener {
        private final Activity activity;

        Restart(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            restartSpotify(activity);
        }
    }

    private static final class Done implements View.OnClickListener {
        private final Activity activity;

        Done(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            markSeen(activity);
            activity.finish();
        }
    }
}
