package com.taurus.mod.haptics;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.content.res.Resources;
import android.graphics.Rect;
import android.os.Build;
import android.os.Bundle;
import android.os.VibrationEffect;
import android.os.Vibrator;
import android.view.ActionMode;
import android.view.KeyEvent;
import android.view.Menu;
import android.view.MenuItem;
import android.view.MotionEvent;
import android.view.SearchEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowManager;
import android.view.accessibility.AccessibilityEvent;
import java.util.AbstractMap;
import java.util.Arrays;
import java.util.Collections;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;

/**
 * Vibrations on the controls, as the iOS side's ControlHaptics: a tap on play/pause, next, previous, shuffle,
 * repeat, the heart and the seek buttons answers with a short tick. The controls are found by their resource
 * names, which this Spotify keeps, under the finger as it lifts: every activity's window callback is wrapped
 * (nothing of Spotify's own listeners is replaced) and the touch is passed on first.
 *
 * The full player is drawn by Compose, whose buttons have no resource id. Its taps all end in one of the
 * player's command objects (pause, resume, skip, shuffle, repeat), and patch_commands.py hands each one's
 * construction to {@link #gate}: a command a moment after a finger lifted in Spotify's window ticks too, one
 * from Bluetooth, the notification or the car does not, and one tap never ticks twice. Applies at once.
 */
public final class ControlHaptics {
    public static final String KEY = "control_haptics";

    static final Set<String> CONTROLS = new HashSet<String>(Arrays.asList(
            "play_pause_button", "nowplaying_elements_playpause_button", "button_play_pause_toggle",
            "next_button", "previous_button", "accessible_next_button", "accessible_previous_button",
            "shuffle_button", "smart_shuffle_button", "repeat_button",
            "heart_button", "animated_heart_button", "add_to_button",
            "seek_backward_button", "seek_forward_button"));

    /** How long after a lifted finger a player command still counts as that tap's, and one tick lasts. */
    static final long WINDOW_MS = 600;

    /**
     * Read by the patched command constructors with sget-object (no method reference is added to Spotify's
     * full dex files); they call put(command, command) on it.
     */
    public static Map gate;

    private static volatile boolean enabled;
    private static Context appContext;
    private static volatile long lastUp = -WINDOW_MS * 2;
    private static volatile long lastTick = -WINDOW_MS * 2;
    private static final int TAG = 0x7e0a0f02;

    private ControlHaptics() {}

    public static void install(Application app, boolean on) {
        appContext = app;
        enabled = on;
        app.registerActivityLifecycleCallbacks(new Windows());
        gate = new Commands();
    }

    /** Whether a player command built at {@code now} answers a tap: soon after a lifted finger, not yet ticked. */
    public static boolean commandTicks(long now, long lastUp, long lastTick) {
        return now - lastUp >= 0 && now - lastUp < WINDOW_MS && now - lastTick >= WINDOW_MS;
    }

    public static void configure(boolean on) {
        enabled = on;
    }

    /** The resource name of the control under the point (screen coordinates), or null. */
    static String controlAt(View root, int x, int y) {
        View hit = deepest(root, x, y);
        Resources res = root.getResources();
        for (View v = hit; v != null; v = v.getParent() instanceof View ? (View) v.getParent() : null) {
            int id = v.getId();
            if (id == View.NO_ID || (id >>> 24) != 0x7f) continue;
            try {
                String name = res.getResourceEntryName(id);
                if (CONTROLS.contains(name)) return v.isEnabled() ? name : null;
            } catch (Resources.NotFoundException e) {
                // An id made at runtime.
            }
        }
        return null;
    }

    private static View deepest(View view, int x, int y) {
        if (view.getVisibility() != View.VISIBLE) return null;
        Rect r = new Rect();
        if (!view.getGlobalVisibleRect(r)) return null;
        int[] at = new int[2];
        view.getLocationOnScreen(at);
        r.set(at[0], at[1], at[0] + view.getWidth(), at[1] + view.getHeight());
        if (!r.contains(x, y)) return null;
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = group.getChildCount() - 1; i >= 0; i--) {
                View found = deepest(group.getChildAt(i), x, y);
                if (found != null) return found;
            }
        }
        return view;
    }

    static void tick() {
        lastTick = android.os.SystemClock.uptimeMillis();
        Context c = appContext;
        Vibrator vib = c == null ? null : (Vibrator) c.getSystemService(Context.VIBRATOR_SERVICE);
        if (vib == null || !vib.hasVibrator()) return;
        if (Build.VERSION.SDK_INT >= 29) {
            vib.vibrate(VibrationEffect.createPredefined(VibrationEffect.EFFECT_CLICK));
        } else if (Build.VERSION.SDK_INT >= 26) {
            vib.vibrate(VibrationEffect.createOneShot(12, 180));
        } else {
            vib.vibrate(12);
        }
    }

    /** The gate the patched player commands call: raw, so javac adds no bridge methods. */
    static final class Commands extends AbstractMap {
        @Override
        public Set entrySet() {
            return Collections.EMPTY_SET;
        }

        @Override
        public Object put(Object key, Object value) {
            // The command is still being built: nothing of it is read, not even hashCode.
            try {
                if (enabled && commandTicks(android.os.SystemClock.uptimeMillis(), lastUp, lastTick)) tick();
            } catch (Throwable ignored) {
                // Never in the way of the player.
            }
            return null;
        }
    }

    static final class Windows implements Application.ActivityLifecycleCallbacks {
        @Override
        public void onActivityResumed(Activity activity) {
            Window window = activity.getWindow();
            if (window == null) return;
            View decor = window.getDecorView();
            if (decor.getTag(TAG) != null) return;
            Window.Callback original = window.getCallback();
            if (original == null || original instanceof Touches) return;
            decor.setTag(TAG, Boolean.TRUE);
            window.setCallback(new Touches(original, decor));
        }

        @Override public void onActivityCreated(Activity activity, Bundle state) {}
        @Override public void onActivityStarted(Activity activity) {}
        @Override public void onActivityPaused(Activity activity) {}
        @Override public void onActivityStopped(Activity activity) {}
        @Override public void onActivitySaveInstanceState(Activity activity, Bundle state) {}
        @Override public void onActivityDestroyed(Activity activity) {}
    }

    /** The activity's own window callback, with a look at each lifted finger after the touch is handled. */
    static final class Touches implements Window.Callback {
        private final Window.Callback inner;
        private final View decor;

        Touches(Window.Callback inner, View decor) {
            this.inner = inner;
            this.decor = decor;
        }

        @Override
        public boolean dispatchTouchEvent(MotionEvent event) {
            boolean up = event.getActionMasked() == MotionEvent.ACTION_UP;
            // Before the touch goes in: Compose runs the click, and so builds the command, inside it.
            if (up) lastUp = event.getEventTime();
            boolean handled = inner.dispatchTouchEvent(event);
            if (enabled && up) {
                try {
                    if (controlAt(decor, (int) event.getRawX(), (int) event.getRawY()) != null
                            && event.getEventTime() - lastTick >= WINDOW_MS) {
                        tick();
                    }
                } catch (Throwable ignored) {
                    // Never in the way of the touch.
                }
            }
            return handled;
        }

        @Override public boolean dispatchKeyEvent(KeyEvent event) { return inner.dispatchKeyEvent(event); }
        @Override public boolean dispatchKeyShortcutEvent(KeyEvent event) { return inner.dispatchKeyShortcutEvent(event); }
        @Override public boolean dispatchTrackballEvent(MotionEvent event) { return inner.dispatchTrackballEvent(event); }
        @Override public boolean dispatchGenericMotionEvent(MotionEvent event) { return inner.dispatchGenericMotionEvent(event); }
        @Override public boolean dispatchPopulateAccessibilityEvent(AccessibilityEvent event) { return inner.dispatchPopulateAccessibilityEvent(event); }
        @Override public View onCreatePanelView(int featureId) { return inner.onCreatePanelView(featureId); }
        @Override public boolean onCreatePanelMenu(int featureId, Menu menu) { return inner.onCreatePanelMenu(featureId, menu); }
        @Override public boolean onPreparePanel(int featureId, View view, Menu menu) { return inner.onPreparePanel(featureId, view, menu); }
        @Override public boolean onMenuOpened(int featureId, Menu menu) { return inner.onMenuOpened(featureId, menu); }
        @Override public boolean onMenuItemSelected(int featureId, MenuItem item) { return inner.onMenuItemSelected(featureId, item); }
        @Override public void onWindowAttributesChanged(WindowManager.LayoutParams attrs) { inner.onWindowAttributesChanged(attrs); }
        @Override public void onContentChanged() { inner.onContentChanged(); }
        @Override public void onWindowFocusChanged(boolean hasFocus) { inner.onWindowFocusChanged(hasFocus); }
        @Override public void onAttachedToWindow() { inner.onAttachedToWindow(); }
        @Override public void onDetachedFromWindow() { inner.onDetachedFromWindow(); }
        @Override public void onPanelClosed(int featureId, Menu menu) { inner.onPanelClosed(featureId, menu); }
        @Override public boolean onSearchRequested() { return inner.onSearchRequested(); }
        @Override public boolean onSearchRequested(SearchEvent event) { return inner.onSearchRequested(event); }
        @Override public ActionMode onWindowStartingActionMode(ActionMode.Callback callback) { return inner.onWindowStartingActionMode(callback); }
        @Override public ActionMode onWindowStartingActionMode(ActionMode.Callback callback, int type) { return inner.onWindowStartingActionMode(callback, type); }
        @Override public void onActionModeStarted(ActionMode mode) { inner.onActionModeStarted(mode); }
        @Override public void onActionModeFinished(ActionMode mode) { inner.onActionModeFinished(mode); }
        @Override public void onPointerCaptureChanged(boolean hasCapture) { inner.onPointerCaptureChanged(hasCapture); }

        @Override
        public void onProvideKeyboardShortcuts(java.util.List<android.view.KeyboardShortcutGroup> data, Menu menu, int deviceId) {
            inner.onProvideKeyboardShortcuts(data, menu, deviceId);
        }
    }
}
