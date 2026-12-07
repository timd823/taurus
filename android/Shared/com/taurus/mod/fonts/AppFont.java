package com.taurus.mod.fonts;

import android.app.Activity;
import android.app.Application;
import android.graphics.Typeface;
import android.os.Build;
import android.os.Bundle;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.widget.TextView;
import java.io.File;
import java.util.HashMap;
import java.util.Map;
import java.util.WeakHashMap;

/**
 * One font for the whole app, as the iOS side's Fonts.x: Spotify's own (untouched), a family Android carries,
 * or a font file of the user's own. Spotify draws its text in TextViews with its own typefaces; once a window
 * lays out, every TextView in it gets the chosen family at the weight and slant it had. Text Spotify draws
 * with Compose keeps Spotify's font. Read at launch like every switch.
 */
public final class AppFont {
    public static final String KEY = "app_font";
    public static final int SPOTIFY = 0;
    public static final int OWN = 6;
    /** Index = stored choice. */
    public static final String[] NAMES = {"Spotify's own", "Roboto", "Serif", "Monospace", "Condensed", "Casual", "Your own font"};
    static final String[] FAMILIES = {null, "sans-serif", "serif", "monospace", "sans-serif-condensed", "casual", null};

    private static Typeface base;
    private static final Map<Integer, Typeface> styled = new HashMap<Integer, Typeface>();
    /** Typefaces this class handed out, so a TextView already done is skipped. */
    private static final Map<Typeface, Boolean> ours = new WeakHashMap<Typeface, Boolean>();

    private AppFont() {}

    /** The imported file's place. */
    public static File ownFile(File filesDir) {
        return new File(filesDir, "taurus/fonts/own-font");
    }

    public static void install(Application app, int choice) {
        if (choice <= SPOTIFY || choice >= NAMES.length) return;
        try {
            base = choice == OWN ? Typeface.createFromFile(ownFile(app.getFilesDir())) : Typeface.create(FAMILIES[choice], Typeface.NORMAL);
        } catch (RuntimeException e) {
            base = null;
        }
        if (base == null) return;
        app.registerActivityLifecycleCallbacks(new Windows());
    }

    /** Whether the file can be read as a font. */
    public static boolean readable(File file) {
        try {
            Typeface t = Typeface.createFromFile(file);
            return t != null && t != Typeface.DEFAULT;
        } catch (RuntimeException e) {
            return false;
        }
    }

    static Typeface styledLike(Typeface current) {
        int weight;
        boolean italic;
        if (current == null) {
            weight = 400;
            italic = false;
        } else if (Build.VERSION.SDK_INT >= 28) {
            weight = current.getWeight();
            italic = current.isItalic();
        } else {
            weight = current.isBold() ? 700 : 400;
            italic = current.isItalic();
        }
        int key = weight * 2 + (italic ? 1 : 0);
        synchronized (styled) {
            Typeface t = styled.get(key);
            if (t == null) {
                t = Build.VERSION.SDK_INT >= 28 ? Typeface.create(base, weight, italic)
                        : Typeface.create(base, (weight >= 600 ? Typeface.BOLD : 0) | (italic ? Typeface.ITALIC : 0));
                styled.put(key, t);
                ours.put(t, Boolean.TRUE);
            }
            return t;
        }
    }

    static void apply(View view) {
        if (view instanceof TextView) {
            TextView text = (TextView) view;
            Typeface current = text.getTypeface();
            boolean done;
            synchronized (styled) {
                done = current != null && ours.containsKey(current);
            }
            if (!done && !isGlyph(text.getText())) text.setTypeface(styledLike(current));
        }
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = 0; i < group.getChildCount(); i++) apply(group.getChildAt(i));
        }
    }

    /** An icon drawn from an icon font: one or two characters from the private use area. Left alone. */
    static boolean isGlyph(CharSequence text) {
        if (text == null || text.length() == 0 || text.length() > 2) return false;
        char c = text.charAt(0);
        return (c >= '\uE000' && c <= '\uF8FF') || Character.isHighSurrogate(c);
    }

    static final class Windows implements Application.ActivityLifecycleCallbacks {
        @Override
        public void onActivityResumed(Activity activity) {
            try {
                resumed(activity);
            } catch (Throwable t) {
                android.util.Log.w("Taurus", "font: could not watch a window", t);
            }
        }

        private void resumed(Activity activity) {
            View decor = activity.getWindow() == null ? null : activity.getWindow().getDecorView();
            if (decor == null || decor.getTag(TAG) != null) return;
            Layout listener = new Layout(decor);
            decor.setTag(TAG, listener);
            decor.getViewTreeObserver().addOnGlobalLayoutListener(listener);
            apply(decor);
        }

        @Override public void onActivityCreated(Activity activity, Bundle state) {}
        @Override public void onActivityStarted(Activity activity) {}
        @Override public void onActivityPaused(Activity activity) {}
        @Override public void onActivityStopped(Activity activity) {}
        @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
        @Override public void onActivityDestroyed(Activity activity) {}
    }

    // A key of the mod's own for View.setTag(int, Object): an id resource's shape (0x7f......) would clash with
    // Spotify's, so it is one the app's package can't have (package 0x7e).
    static final int TAG = 0x7e0a0f01;

    static final class Layout implements ViewTreeObserver.OnGlobalLayoutListener {
        private final View root;

        Layout(View root) {
            this.root = root;
        }

        @Override
        public void onGlobalLayout() {
            try {
                relayout();
            } catch (Throwable t) {
                android.util.Log.w("Taurus", "font: could not apply", t);
            }
        }

        private void relayout() {
            apply(root);
        }
    }
}
