package com.taurus.mod;

import android.app.Activity;
import android.app.Application;
import android.app.AlertDialog;
import android.app.Dialog;
import android.content.Context;
import android.content.DialogInterface;
import android.content.Intent;
import android.content.SharedPreferences;
import android.graphics.Color;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.util.Log;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import com.taurus.mod.artistblock.ArtistBlock;
import com.taurus.mod.lyrics.LyricsSources;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.WeakHashMap;

/**
 * The player's speed button: the iOS player menu's "Speed & pitch" row, on Android. Spotify 9.2.8 draws
 * the player and its ⋯ menu in Compose, where no row can be added, so the button sits in the player's
 * header instead, just left of ⋯, on Spotify's own now playing container (res/layout/
 * now_playing_container_bottom_sheet.xml, id now_playing_container), and slides with it. It shows the
 * speed playing now (Spotify's own playback speed icons) and opens a sheet with speed, pitch and reverb.
 */
final class PlayerButton {
    static final String KEY = "player_speed_button";
    private static final String TAG = "Taurus";
    private static final WeakHashMap<View, Watch> watched = new WeakHashMap<View, Watch>();
    private static int containerId;

    private PlayerButton() {}

    static void install(Application app) {
        containerId = app.getResources().getIdentifier("now_playing_container", "id", app.getPackageName());
        if (containerId == 0) {
            Log.w(TAG, "player button: this Spotify has no now_playing_container");
            return;
        }
        app.registerActivityLifecycleCallbacks(new Callbacks());
    }

    private static final class Callbacks implements Application.ActivityLifecycleCallbacks {
        @Override public void onActivityCreated(Activity a, Bundle b) {}
        @Override public void onActivityStarted(Activity a) {}
        @Override public void onActivityPaused(Activity a) {}
        @Override public void onActivityStopped(Activity a) {}
        @Override public void onActivitySaveInstanceState(Activity a, Bundle b) {}
        @Override
        public void onActivityDestroyed(Activity a) {
            try {
                watched.remove(a.getWindow().getDecorView());
            } catch (Throwable ignored) {
                // nothing held
            }
        }

        @Override
        public void onActivityResumed(Activity activity) {
            try {
                if (activity instanceof SettingsActivity) return;
                View decor = activity.getWindow().getDecorView();
                Watch w = watched.get(decor);
                if (w == null) {
                    w = new Watch(activity, decor);
                    watched.put(decor, w);
                    decor.getViewTreeObserver().addOnGlobalLayoutListener(w);
                }
                w.onGlobalLayout();
                w.refreshIcon();
            } catch (Throwable t) {
                CrashGuard.caught("player button", t);
            }
        }
    }

    /** Puts the button into the now playing container whenever Spotify has one and it lacks the button. */
    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener {
        private final Activity activity;
        private final View decor;
        private FrameLayout button;
        private ImageView glyph;
        private TextView label;

        Watch(Activity activity, View decor) {
            this.activity = activity;
            this.decor = decor;
        }

        @Override
        public void onGlobalLayout() {
            try {
                bind();
            } catch (Throwable t) {
                CrashGuard.caught("player button: layout", t);
            }
        }

        private void bind() {
            View found = decor.findViewById(containerId);
            if (!(found instanceof ViewGroup)) return;
            ViewGroup container = (ViewGroup) found;
            if (button == null) build();
            if (button.getParent() != container) {
                if (button.getParent() instanceof ViewGroup) ((ViewGroup) button.getParent()).removeView(button);
                int size = Ui.dp(activity, 36);
                // A ConstraintLayout child with no constraints sits at the top left; translation places it.
                container.addView(button, size, size);
                Log.i(TAG, "player button: in " + container.getClass().getName());
            }
            place(container);
        }

        // Spotify draws edge to edge, the player under the status bar: the header starts below it.
        private void place(ViewGroup container) {
            int top = 0;
            WindowInsets insets = decor.getRootWindowInsets();
            if (insets != null) top = insets.getSystemWindowInsetTop();
            // The header is 56dp tall; ⋯ is its last 56dp.
            int header = Ui.dp(activity, 56);
            int size = Ui.dp(activity, 36);
            float x = container.getWidth() - header - size + Ui.dp(activity, 2);
            float y = top + (header - size) / 2f;
            if (button.getTranslationX() != x) button.setTranslationX(x);
            if (button.getTranslationY() != y) button.setTranslationY(y);
        }

        private void build() {
            Context c = activity;
            button = new FrameLayout(c);
            GradientDrawable bg = new GradientDrawable();
            bg.setShape(GradientDrawable.OVAL);
            bg.setColor(0x33000000);
            button.setBackground(bg);
            button.setTranslationZ(Ui.dp(c, 6));
            button.setOutlineProvider(null);
            button.setContentDescription("Taurus: speed, pitch, reverb, lyrics source");
            glyph = new ImageView(c);
            glyph.setColorFilter(Color.WHITE);
            button.addView(glyph, new FrameLayout.LayoutParams(Ui.dp(c, 22), Ui.dp(c, 22), Gravity.CENTER));
            label = new TextView(c);
            label.setTextColor(Color.WHITE);
            label.setTextSize(11);
            label.setGravity(Gravity.CENTER);
            button.addView(label, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                    ViewGroup.LayoutParams.MATCH_PARENT));
            button.setOnClickListener(new Open(this));
            refreshIcon();
        }

        void refreshIcon() {
            if (button == null) return;
            SharedPreferences prefs = activity.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
            float speed = SpeedPanel.currentSpeed(prefs);
            // At normal speed the button is the menu's (Spotify's sparkle); changed, it shows the speed.
            String icon = Math.abs(speed - 1f) < 0.001f ? "encore_icon_enhance_24" : speedIcon(speed);
            int id = activity.getResources().getIdentifier(icon, "drawable", activity.getPackageName());
            if (id != 0) {
                try {
                    glyph.setImageDrawable(activity.getDrawable(id));
                    glyph.setVisibility(View.VISIBLE);
                    label.setVisibility(View.GONE);
                    return;
                } catch (Throwable ignored) {
                    // falls back to the text
                }
            }
            glyph.setVisibility(View.GONE);
            label.setVisibility(View.VISIBLE);
            label.setText(SpeedPanel.times(speed));
        }

        void open() {
            Sheet.show(activity, this);
        }
    }

    /** Spotify's own icon for a speed, to the nearest 0.1: encore_icon_playback_speed_1_point_2x_24. */
    static String speedIcon(float speed) {
        int tenths = Math.max(5, Math.min(30, Math.round(speed * 10)));
        String name = tenths % 10 == 0 ? (tenths / 10) + "x"
                : (tenths / 10) + "_point_" + (tenths % 10) + "x";
        return "encore_icon_playback_speed_" + name.toLowerCase(Locale.ROOT) + "_24";
    }

    private static final class Open implements View.OnClickListener {
        private final Watch watch;

        Open(Watch watch) {
            this.watch = watch;
        }

        @Override
        public void onClick(View v) {
            try {
                watch.open();
            } catch (Throwable t) {
                CrashGuard.caught("player button: open", t);
            }
        }
    }

    /**
     * The sheet: the iOS player menu's Taurus rows (Redesigned/Player/PlayerMenu.x) — speed, pitch and
     * reverb, the lyrics source for this song, Edit info, Concerts, blocking the artist — from the bottom.
     */
    static final class Sheet {
        private Sheet() {}

        static void show(Activity activity, Watch watch) {
            Dialog dialog = new Dialog(activity);
            dialog.requestWindowFeature(Window.FEATURE_NO_TITLE);
            LinearLayout page = Ui.column(activity);
            page.setBackground(null);
            page.setPadding(0, 0, 0, Ui.dp(activity, 12));
            Track track = PlayerWatch.current();

            LinearLayout sheet = new LinearLayout(activity);
            sheet.setOrientation(LinearLayout.VERTICAL);
            GradientDrawable bg = new GradientDrawable();
            bg.setColor(0xFF121212);
            float r = Ui.dp(activity, 20);
            bg.setCornerRadii(new float[] {r, r, r, r, 0, 0, 0, 0});
            sheet.setBackground(bg);
            View grapple = new View(activity);
            GradientDrawable g = new GradientDrawable();
            g.setColor(0x66FFFFFF);
            g.setCornerRadius(Ui.dp(activity, 3));
            grapple.setBackground(g);
            LinearLayout.LayoutParams glp = new LinearLayout.LayoutParams(Ui.dp(activity, 36), Ui.dp(activity, 5));
            glp.gravity = Gravity.CENTER_HORIZONTAL;
            glp.topMargin = Ui.dp(activity, 8);
            sheet.addView(grapple, glp);
            TextView title = Ui.text(activity, track != null && track.title != null ? track.title : "Taurus", 20,
                    Color.WHITE, Ui.dp(activity, 12), 0);
            title.setTypeface(android.graphics.Typeface.DEFAULT_BOLD);
            title.setSingleLine(true);
            title.setEllipsize(android.text.TextUtils.TruncateAt.END);
            title.setPadding(Ui.dp(activity, 20), title.getPaddingTop(), Ui.dp(activity, 20), 0);
            sheet.addView(title);
            if (track != null && !track.artist().isEmpty()) {
                TextView artist = Ui.text(activity, track.artist(), 14, Ui.GREY, 0, Ui.dp(activity, 4));
                artist.setSingleLine(true);
                artist.setPadding(Ui.dp(activity, 20), 0, Ui.dp(activity, 20), artist.getPaddingBottom());
                sheet.addView(artist);
            }

            page.addView(Ui.section(activity, "Speed, pitch and reverb"));
            SpeedPanel.addTo(activity, page);

            BackgroundOptions.addToSheet(activity, page, dialog);

            page.addView(Ui.section(activity, "This song"));
            String id = trackId(track);
            if (id != null) {
                String picked = LyricsSources.chosen(id);
                page.addView(Ui.link(activity, "encore_icon_subtitles_24", "Lyrics source",
                        "Where this song's lyrics come from", picked == null ? "Automatic" : LyricsSources.name(picked),
                        new PickSource(activity, dialog, id)));
            }
            page.addView(Ui.link(activity, "encore_icon_edit_24", "Edit info", "Your title, artist, album and cover",
                    null, new OpenPage(activity, dialog, SettingsActivity.PAGE_EDIT_INFO)));
            page.addView(Ui.link(activity, "encore_icon_events_24", "Concerts", "Upcoming concerts of this artist",
                    null, new OpenPage(activity, dialog, SettingsActivity.PAGE_CONCERTS)));
            if (track != null && !track.artistUris.isEmpty() && !track.artistNames.isEmpty()) {
                page.addView(Ui.link(activity, "encore_icon_ban_24", "Block " + track.artistNames.get(0),
                        "Their songs are skipped as they start", null,
                        new BlockArtist(activity, dialog, track.artistUris.get(0), track.artistNames.get(0))));
            }
            page.addView(Ui.section(activity, ""));
            page.addView(Ui.link(activity, "encore_icon_more_android_24", "Mod Settings", null, null,
                    new OpenPage(activity, dialog, null)));

            ScrollView scroll = new ScrollView(activity);
            scroll.addView(page);
            sheet.addView(scroll);

            dialog.setContentView(sheet);
            dialog.setOnDismissListener(new Dismissed(watch));
            Window w = dialog.getWindow();
            if (w != null) {
                w.setBackgroundDrawable(new ColorDrawable(Color.TRANSPARENT));
                w.setGravity(Gravity.BOTTOM);
                w.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
                w.setWindowAnimations(android.R.style.Animation_InputMethod);
                w.addFlags(WindowManager.LayoutParams.FLAG_DIM_BEHIND);
                w.setDimAmount(0.45f);
                w.setNavigationBarColor(0xFF121212);
            }
            dialog.show();
        }
    }

    /** The sheet from the lyrics page's ⋯ (KaraokePage), where the player's button is out of sight. */
    static final class FromLyrics implements com.taurus.mod.lyrics.KaraokePage.Menu {
        @Override
        public void open(Activity activity) {
            try {
                Sheet.show(activity, null);
            } catch (Throwable t) {
                CrashGuard.caught("player sheet from lyrics", t);
            }
        }
    }

    static String trackId(Track t) {
        if (t == null || t.uri == null || !t.uri.startsWith("spotify:track:")) return null;
        String id = t.uri.substring("spotify:track:".length());
        return id.isEmpty() ? null : id;
    }

    private static final class OpenPage implements View.OnClickListener {
        private final Activity activity;
        private final Dialog dialog;
        private final String page;

        OpenPage(Activity activity, Dialog dialog, String page) {
            this.activity = activity;
            this.dialog = dialog;
            this.page = page;
        }

        @Override
        public void onClick(View v) {
            dialog.dismiss();
            Intent i = new Intent(activity, SettingsActivity.class);
            if (page != null) i.putExtra(SettingsActivity.EXTRA_PAGE, page);
            activity.startActivity(i);
        }
    }

    /** iOS's "Lyrics Source": one source for this song, or the order. */
    private static final class PickSource implements View.OnClickListener, DialogInterface.OnClickListener {
        private final Activity activity;
        private final Dialog sheet;
        private final String trackId;
        private List<String> keys;

        PickSource(Activity activity, Dialog sheet, String trackId) {
            this.activity = activity;
            this.sheet = sheet;
            this.trackId = trackId;
        }

        @Override
        public void onClick(View v) {
            keys = new ArrayList<String>();
            keys.add(null);
            keys.addAll(LyricsSources.order());
            String[] names = new String[keys.size()];
            String picked = LyricsSources.chosen(trackId);
            int checked = 0;
            for (int i = 0; i < keys.size(); i++) {
                names[i] = keys.get(i) == null ? "Automatic (the order in Mod Settings)" : LyricsSources.name(keys.get(i));
                if (keys.get(i) != null && keys.get(i).equals(picked)) checked = i;
            }
            Ui.dialog(activity)
                    .setTitle("Lyrics source for this song")
                    .setSingleChoiceItems(names, checked, this)
                    .setNegativeButton("Cancel", null)
                    .show();
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            d.dismiss();
            LyricsSources.choose(trackId, keys.get(which));
            sheet.dismiss();
            android.widget.Toast.makeText(activity, "Applies the next time this song's lyrics load",
                    android.widget.Toast.LENGTH_LONG).show();
        }
    }

    private static final class BlockArtist implements View.OnClickListener, DialogInterface.OnClickListener {
        private final Activity activity;
        private final Dialog sheet;
        private final String uri;
        private final String name;

        BlockArtist(Activity activity, Dialog sheet, String uri, String name) {
            this.activity = activity;
            this.sheet = sheet;
            this.uri = uri;
            this.name = name;
        }

        @Override
        public void onClick(View v) {
            Ui.dialog(activity)
                    .setTitle("Block " + name + "?")
                    .setMessage("Their songs are skipped as they start. Unblock them under Mod Settings → Player → Blocked artists.")
                    .setPositiveButton("Block", this)
                    .setNegativeButton("Cancel", null)
                    .show();
        }

        @Override
        public void onClick(DialogInterface d, int which) {
            ArtistBlock.block(activity, uri, name);
            sheet.dismiss();
        }
    }

    private static final class Dismissed implements DialogInterface.OnDismissListener {
        private final Watch watch;

        Dismissed(Watch watch) {
            this.watch = watch;
        }

        @Override
        public void onDismiss(DialogInterface d) {
            if (watch != null) watch.refreshIcon();
        }
    }
}
