package com.taurus.mod.redesign;

import android.app.Activity;
import android.app.Application;
import android.content.res.Resources;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.os.Build;
import android.os.Bundle;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import java.util.WeakHashMap;

// The redesigned look's glass on Spotify's own main layout (res/layout/vertical_main.xml and
// now_playing_bar.xml, ids by name): the bottom tab bar becomes a floating glass pill, the now playing
// bar a glass card, and the black gradient under them goes, so the page shows through. Only runs when
// the "Redesigned UI" switch was on at launch and the device has Android 12 (RenderEffect).
public final class Redesign {
    private static final String TAG = "Taurus";
    private static final WeakHashMap<View, Binder> bound = new WeakHashMap<View, Binder>();
    private static Ids ids;

    private Redesign() {}

    public static boolean available() {
        return Build.VERSION.SDK_INT >= 31;
    }

    public static void install(Application app) {
        if (!available()) return;
        ids = new Ids(app.getResources(), app.getPackageName());
        app.registerActivityLifecycleCallbacks(new Callbacks());
        Log.i(TAG, "redesign: installed (navigation_bar=" + ids.navigationBar + ", npb=" + ids.nowPlayingBar
                + ", source=" + ids.fragmentContainer + ")");
    }

    static final class Ids {
        final int navigationBar;
        final int nowPlayingBar;
        final int fragmentContainer;
        final int[] gradients;
        final int npbCorner;

        Ids(Resources res, String pkg) {
            navigationBar = res.getIdentifier("navigation_bar", "id", pkg);
            nowPlayingBar = res.getIdentifier("now_playing_bar_layout", "id", pkg);
            fragmentContainer = res.getIdentifier("fragment_container", "id", pkg);
            gradients = new int[] {
                res.getIdentifier("bottom_gradient", "id", pkg),
                res.getIdentifier("bottom_gradient_window_insets", "id", pkg),
                res.getIdentifier("bottom_gradient_black_fade", "id", pkg),
            };
            npbCorner = res.getIdentifier("floating_now_playing_bar_corner_radius", "dimen", pkg);
        }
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
            try {
                resumed(activity);
            } catch (Throwable t) {
                android.util.Log.w("Taurus", "redesign: could not bind a window", t);
            }
        }

        private void resumed(Activity activity) {
            View decor = activity.getWindow().getDecorView();
            if (bound.containsKey(decor)) return;
            Binder binder = new Binder(decor);
            bound.put(decor, binder);
            ViewTreeObserver vto = decor.getViewTreeObserver();
            vto.addOnGlobalLayoutListener(binder);
            vto.addOnPreDrawListener(binder);
            vto.addOnScrollChangedListener(binder);
            binder.onGlobalLayout();
        }
    }

    // Finds the views once they exist (the now playing bar is inflated late) and keeps them glass:
    // Spotify replaces backgrounds and animates the gradient's alpha, so each frame re-checks.
    // The glass has to redraw whenever the page under it changes. Invalidating from onPreDraw schedules
    // one more frame, so the frame our own invalidation caused is skipped (otherwise it never stops);
    // scrolling also refreshes it directly, so it follows the content every frame while scrolling.
    private static final class Binder implements ViewTreeObserver.OnGlobalLayoutListener,
            ViewTreeObserver.OnPreDrawListener, ViewTreeObserver.OnScrollChangedListener {
        private final View decor;
        private View nav;
        private View npb;
        private GlassDrawable navGlass;
        private GlassDrawable npbGlass;
        private final View[] gradients = new View[3];
        private boolean selfInvalidated;

        Binder(View decor) {
            this.decor = decor;
        }

        @Override
        public void onGlobalLayout() {
            try {
                bind();
            } catch (Throwable t) {
                android.util.Log.w("Taurus", "redesign: could not find the bars", t);
            }
        }

        private void bind() {
            View source = find(ids.fragmentContainer);
            if (source == null) return;
            float d = decor.getResources().getDisplayMetrics().density;

            View n = find(ids.navigationBar);
            if (n != null && (n != nav || navGlass == null || navGlass.source() != source)) {
                nav = n;
                navGlass = new GlassDrawable(n, source, 28 * d, 999 * d, Math.round(12 * d), Math.round(4 * d),
                        Color.argb(96, 22, 22, 24), Math.max(1f, 0.75f * d));
                n.setBackground(navGlass);
                clearChildBackgrounds(n, 2);
                Log.i(TAG, "redesign: glass tab bar on " + n.getClass().getName());
            }

            View p = find(ids.nowPlayingBar);
            if (p != null && (p != npb || npbGlass == null || npbGlass.source() != source)) {
                npb = p;
                float corner = 12 * d;
                if (ids.npbCorner != 0) {
                    try {
                        corner = p.getResources().getDimension(ids.npbCorner);
                    } catch (Resources.NotFoundException ignored) {
                    }
                }
                npbGlass = new GlassDrawable(p, source, 28 * d, corner, 0, 0,
                        Color.argb(110, 22, 22, 24), Math.max(1f, 0.75f * d));
                p.setBackground(npbGlass);
                p.setClipToOutline(true);
                Log.i(TAG, "redesign: glass now playing bar");
            }

            for (int i = 0; i < gradients.length; i++) {
                if (gradients[i] == null && ids.gradients[i] != 0) gradients[i] = find(ids.gradients[i]);
            }
        }

        @Override
        public boolean onPreDraw() {
            try {
                return keep();
            } catch (Throwable t) {
                android.util.Log.w("Taurus", "redesign: frame check failed", t);
                return true;
            }
        }

        private boolean keep() {
            // alpha, not visibility: Spotify's main layout constrains other views to these.
            for (View g : gradients) {
                if (g != null && g.getAlpha() != 0f) g.setAlpha(0f);
            }
            if (nav != null && navGlass != null && nav.getBackground() != navGlass) nav.setBackground(navGlass);
            if (npb != null && npbGlass != null && npb.getBackground() != npbGlass) npb.setBackground(npbGlass);
            if (selfInvalidated) {
                selfInvalidated = false;
                return true;
            }
            refresh();
            selfInvalidated = true;
            return true;
        }

        @Override
        public void onScrollChanged() {
            refresh();
        }

        private void refresh() {
            if (nav != null && navGlass != null) nav.invalidate();
            if (npb != null && npbGlass != null) npb.invalidate();
        }

        private View find(int id) {
            return id == 0 ? null : decor.findViewById(id);
        }
    }

    // The tab bar's own rows may paint an opaque colour over the glass; make plain colour fills clear.
    static void clearChildBackgrounds(View v, int depth) {
        if (depth == 0 || !(v instanceof ViewGroup)) return;
        ViewGroup g = (ViewGroup) v;
        for (int i = 0; i < g.getChildCount(); i++) {
            View c = g.getChildAt(i);
            Drawable bg = c.getBackground();
            if (bg instanceof ColorDrawable && Color.alpha(((ColorDrawable) bg).getColor()) > 0) {
                c.setBackground(null);
            }
            clearChildBackgrounds(c, depth - 1);
        }
    }
}
