package com.taurus.mod;

import android.app.Activity;
import android.app.Application;
import android.content.Intent;
import android.graphics.Color;
import android.graphics.Typeface;
import android.os.Bundle;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.taurus.mod.look.Palette;

/**
 * Puts a "Taurus" row at the top of Spotify's own Settings, where the iOS mod has its Mod Settings
 * row, so the mod's settings are found without the home-screen icon.
 *
 * Spotify's Settings page is the layout settings_page: a ConstraintLayout holding recycler_view and
 * quickscroll_container (resource names survive R8; the classes inflating it do not). The only other
 * layout with quickscroll_container, transcript_list_ui, sits in a FrameLayout, so a ConstraintLayout
 * parent holding both ids is the Settings page. The row is pinned above the list: the list's top
 * padding grows by the row's height and the row sits where the list used to begin.
 *
 * Only framework APIs: RecyclerView's and ConstraintLayout's methods are renamed in Spotify's build.
 * Both looks. No anonymous classes (d8 in this toolchain cannot take them).
 */
final class SettingsEntry implements Application.ActivityLifecycleCallbacks {
    private static final String TAG = "taurus-settings-entry";
    private static final int ROW_DP = 64;

    private final java.util.WeakHashMap<View, Boolean> watched = new java.util.WeakHashMap<View, Boolean>();

    private SettingsEntry() {}

    static void install(Application app) {
        app.registerActivityLifecycleCallbacks(new SettingsEntry());
    }

    @Override
    public void onActivityResumed(Activity activity) {
        if (activity instanceof SettingsActivity) return;
        try {
            View decor = activity.getWindow().getDecorView();
            // The decor view's own tag may be Spotify's, so the watched windows are kept here.
            if (watched.put(decor, Boolean.TRUE) != null) return;
            decor.getViewTreeObserver().addOnGlobalLayoutListener(new Watch(activity));
        } catch (Throwable t) {
            CrashGuard.caught("settings entry", t);
        }
    }

    /** Looks for the Settings page after each layout pass and adds the row once per page. */
    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener {
        private final Activity activity;
        private final int quickscrollId;
        private final int recyclerId;

        Watch(Activity activity) {
            this.activity = activity;
            String pkg = activity.getPackageName();
            quickscrollId = activity.getResources().getIdentifier("quickscroll_container", "id", pkg);
            recyclerId = activity.getResources().getIdentifier("recycler_view", "id", pkg);
        }

        @Override
        public void onGlobalLayout() {
            if (quickscrollId == 0 || recyclerId == 0) return;
            try {
                View quick = activity.getWindow().getDecorView().findViewById(quickscrollId);
                if (quick == null || !(quick.getParent() instanceof ViewGroup)) return;
                ViewGroup page = (ViewGroup) quick.getParent();
                if (!page.getClass().getName().contains("ConstraintLayout")) return;
                if (page.findViewWithTag(TAG) != null) return;
                View list = page.findViewById(recyclerId);
                if (list == null || list.getParent() != page) return;
                add(page, list);
            } catch (Throwable t) {
                CrashGuard.caught("settings entry", t);
            }
        }

        private void add(ViewGroup page, View list) {
            int height = Ui.dp(activity, ROW_DP);
            View row = row(activity, height);
            page.addView(row, new ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, height));
            Pad pad = new Pad(row, height);
            pad.apply(list);
            list.addOnLayoutChangeListener(pad);
        }
    }

    /** Keeps the list's top padding one row taller than Spotify sets it, and the row where the list began. */
    private static final class Pad implements View.OnLayoutChangeListener {
        private final View row;
        private final int height;
        private int set = -1;

        Pad(View row, int height) {
            this.row = row;
            this.height = height;
        }

        void apply(View list) {
            int top = list.getPaddingTop();
            if (top == set) return;
            // Spotify set the padding itself (first time, or insets changed): that is the new start.
            row.setTranslationY(top);
            set = top + height;
            list.setPadding(list.getPaddingLeft(), set, list.getPaddingRight(), list.getPaddingBottom());
        }

        @Override
        public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
            try {
                apply(v);
            } catch (Throwable e) {
                CrashGuard.caught("settings entry padding", e);
            }
        }
    }

    static View row(Activity a, int height) {
        LinearLayout row = new LinearLayout(a);
        row.setTag(TAG);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        int side = Ui.dp(a, 16);
        row.setPadding(side, 0, side, 0);
        row.setMinimumHeight(height);
        row.setBackgroundColor(Mod.redesigned ? Color.BLACK : Palette.i121212);
        row.setClickable(true);
        row.setContentDescription("Taurus mod settings");
        TypedValue ripple = new TypedValue();
        if (a.getTheme().resolveAttribute(android.R.attr.selectableItemBackground, ripple, true) && ripple.resourceId != 0) {
            row.setForeground(a.getDrawable(ripple.resourceId));
        }
        row.setOnClickListener(new Open(a));

        LinearLayout texts = new LinearLayout(a);
        texts.setOrientation(LinearLayout.VERTICAL);
        TextView title = new TextView(a);
        title.setText("Taurus");
        title.setTextColor(Color.WHITE);
        title.setTextSize(TypedValue.COMPLEX_UNIT_SP, 16);
        title.setTypeface(Typeface.DEFAULT_BOLD);
        TextView subtitle = new TextView(a);
        subtitle.setText("Mod settings, look, lyrics, ads and more");
        subtitle.setTextColor(0xFFB3B3B3);
        subtitle.setTextSize(TypedValue.COMPLEX_UNIT_SP, 13);
        subtitle.setSingleLine(true);
        texts.addView(title);
        texts.addView(subtitle);
        row.addView(texts, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));

        TextView chevron = new TextView(a);
        chevron.setText("›");
        chevron.setTextColor(0xFFB3B3B3);
        chevron.setTextSize(TypedValue.COMPLEX_UNIT_SP, 24);
        row.addView(chevron);
        return row;
    }

    private static final class Open implements View.OnClickListener {
        private final Activity activity;

        Open(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            try {
                activity.startActivity(new Intent(activity, SettingsActivity.class));
            } catch (Throwable t) {
                CrashGuard.caught("opening Mod Settings", t);
            }
        }
    }

    @Override public void onActivityCreated(Activity a, Bundle b) {}
    @Override public void onActivityStarted(Activity a) {}
    @Override public void onActivityPaused(Activity a) {}
    @Override public void onActivityStopped(Activity a) {}
    @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
    @Override public void onActivityDestroyed(Activity a) {}
}
