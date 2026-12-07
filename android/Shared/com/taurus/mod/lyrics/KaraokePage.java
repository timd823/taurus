package com.taurus.mod.lyrics;

import android.app.Activity;
import android.app.Application;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Rect;
import android.graphics.drawable.Drawable;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.PixelCopy;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.taurus.mod.player.PlayerControl;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.WeakHashMap;

/**
 * Taurus iOS's karaoke page (Redesigned/Lyrics/KaraokePage.x) on Android: KaraokeView laid over
 * Spotify's full screen lyrics page, with the song at the top and Spotify's own seek bar and play
 * button left showing at the bottom.
 *
 * Spotify 9.2.8 draws that page in Compose (PageActivity, page_container > compose_view, recorded on a
 * Galaxy S25 Ultra), so nothing in it can be restyled; what can be found is its seek bar (id seekbar) and
 * play button (nowplaying_elements_playpause_button) inside page_container, which no other page has
 * together with nothing but a compose_view. The lines are the ones LyricsHook sent Spotify for the song
 * (LyricsHook.shown), else the sources' when Spotify answered from its own cache. The background is
 * sampled from Spotify's page just above its seek bar, so the part left showing matches.
 */
public final class KaraokePage {
    public static final String KEY = "lyrics_apple_music";
    public static final String KEY_BLUR = "lyrics_blur_distance";
    public static volatile boolean enabled = true;

    private static final String TAG = "Taurus";
    private static final long WAIT_SOURCES_MS = 8000;
    private static final long RECHECK_MS = 1000;
    private static final WeakHashMap<View, Watch> watched = new WeakHashMap<View, Watch>();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static int pageId;
    private static int seekId;
    private static int playId;
    private static int composeId;
    private static int chevronId;

    private KaraokePage() {}

    public static void install(Application app) {
        String pkg = app.getPackageName();
        pageId = app.getResources().getIdentifier("page_container", "id", pkg);
        seekId = app.getResources().getIdentifier("seekbar", "id", pkg);
        playId = app.getResources().getIdentifier("nowplaying_elements_playpause_button", "id", pkg);
        composeId = app.getResources().getIdentifier("compose_view", "id", pkg);
        chevronId = app.getResources().getIdentifier("encore_icon_chevron_down_24", "drawable", pkg);
        if (pageId == 0 || seekId == 0 || playId == 0 || composeId == 0) {
            Log.w(TAG, "karaoke: this Spotify lacks the lyrics page's ids");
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
        public void onActivityResumed(Activity a) {
            try {
                if (!enabled || !a.getClass().getName().startsWith("com.spotify.")) return;
                View decor = a.getWindow().getDecorView();
                Watch w = watched.get(decor);
                if (w == null) {
                    w = new Watch(a, decor);
                    watched.put(decor, w);
                    decor.getViewTreeObserver().addOnGlobalLayoutListener(w);
                }
                w.onGlobalLayout();
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: resume", t);
            }
        }
    }

    private static final class Clock implements KaraokeView.Clock {
        @Override
        public long positionMs() {
            PlayerWatch.poll();
            return PlayerWatch.positionMs();
        }

        @Override
        public boolean playing() {
            return PlayerWatch.isPlaying();
        }

        @Override
        public boolean seekTo(long ms) {
            return PlayerControl.seekTo(ms);
        }
    }

    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener {
        private final Activity activity;
        private final View decor;
        private FrameLayout host;
        private KaraokeView view;
        private LinearLayout header;
        private TextView title;
        private TextView artist;
        private String trackId;
        private String loading;
        private boolean failed;
        private final Recheck recheck = new Recheck(this);

        Watch(Activity activity, View decor) {
            this.activity = activity;
            this.decor = decor;
        }

        @Override
        public void onGlobalLayout() {
            if (failed) return;
            try {
                bind();
            } catch (Throwable t) {
                failed = true;
                Log.w(TAG, "karaoke: layout", t);
                if (host != null) host.setVisibility(View.GONE);
            }
        }

        private void bind() {
            View page = decor.findViewById(pageId);
            View seek = page == null ? null : page.findViewById(seekId);
            boolean lyricsPage = seek != null && page.findViewById(playId) != null && page.findViewById(composeId) != null
                    && seek.isShown();
            if (!lyricsPage) {
                if (host != null) host.setVisibility(View.GONE);
                return;
            }
            ViewGroup content = (ViewGroup) decor.findViewById(android.R.id.content);
            if (content == null) return;
            if (host == null) build();
            if (host.getParent() != content) {
                if (host.getParent() instanceof ViewGroup) ((ViewGroup) host.getParent()).removeView(host);
                content.addView(host, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));
            } else if (content.getChildAt(content.getChildCount() - 1) != host) {
                host.bringToFront();
            }
            place(seek);
            follow();
        }

        private void build() {
            host = new FrameLayout(activity);
            host.setVisibility(View.GONE);
            view = new KaraokeView(activity);
            view.setClock(new Clock());
            host.addView(view, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT));

            header = new LinearLayout(activity);
            header.setOrientation(LinearLayout.HORIZONTAL);
            header.setGravity(Gravity.CENTER_VERTICAL);
            int side = dp(20);
            header.setPadding(side, 0, side, 0);
            ImageView close = new ImageView(activity);
            Drawable chevron = chevronId == 0 ? null : activity.getResources().getDrawable(chevronId, activity.getTheme());
            if (chevron != null) {
                chevron = chevron.mutate();
                chevron.setTint(Color.WHITE);
                close.setImageDrawable(chevron);
            }
            close.setScaleType(ImageView.ScaleType.CENTER);
            close.setContentDescription("Close lyrics");
            close.setOnClickListener(new Close(activity));
            header.addView(close, new LinearLayout.LayoutParams(dp(44), dp(44)));
            LinearLayout texts = new LinearLayout(activity);
            texts.setOrientation(LinearLayout.VERTICAL);
            texts.setPadding(dp(12), 0, 0, 0);
            title = text(16, true, 1f);
            artist = text(14, false, 0.6f);
            texts.addView(title);
            texts.addView(artist);
            header.addView(texts, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            host.addView(header, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(64), Gravity.TOP));
        }

        private TextView text(int sp, boolean bold, float alpha) {
            TextView t = new TextView(activity);
            t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
            t.setTextColor(Color.WHITE);
            t.setAlpha(alpha);
            t.setSingleLine(true);
            t.setEllipsize(TextUtils.TruncateAt.END);
            if (bold) t.setTypeface(android.graphics.Typeface.create("sans-serif", android.graphics.Typeface.BOLD));
            return t;
        }

        // The song at the top, under the status bar; the lines between it and Spotify's seek bar.
        private void place(View seek) {
            int top = 0;
            WindowInsets insets = decor.getRootWindowInsets();
            if (insets != null) top = insets.getSystemWindowInsetTop();
            FrameLayout.LayoutParams lp = (FrameLayout.LayoutParams) header.getLayoutParams();
            if (lp.topMargin != top + dp(8)) {
                lp.topMargin = top + dp(8);
                header.setLayoutParams(lp);
            }
            int[] at = new int[2];
            int[] mine = new int[2];
            seek.getLocationInWindow(at);
            host.getLocationInWindow(mine);
            int bottom = at[1] - mine[1] - dp(4);
            view.setLineBand(top + dp(8) + dp(64) + dp(8), Math.max(bottom, top + dp(200)));
        }

        /** Shows the lines of the song playing now, once they are at hand, and hides while they are not. */
        private void follow() {
            Track t = PlayerWatch.current();
            String id = t == null ? null : LyricsSources.idOf(t.uri);
            if (id == null) {
                host.setVisibility(View.GONE);
                return;
            }
            if (id.equals(trackId)) return;
            trackId = id;
            host.setVisibility(View.GONE);
            title.setText(t.title == null ? "" : t.title);
            artist.setText(t.artist() == null ? "" : t.artist());
            LyricsHook.Shown s = LyricsHook.shown(id);
            if (s != null) {
                show(id, s.lyrics, s.background);
                return;
            }
            if (!LyricsHook.enabled || id.equals(loading)) return;
            loading = id;
            new Thread(new Fetch(this, id, t), "taurus-karaoke").start();
        }

        void show(String id, Lyrics l, int known) {
            if (!id.equals(trackId) || l == null || l.lines.isEmpty()) return;
            view.setLyrics(l);
            if (known != 0) view.setBackgroundArgb(known);
            // Spotify's own colour, sampled once its page has settled into it; the lines show after.
            MAIN.postDelayed(new Sample(this, id, known), 350);
        }

        void reveal(String id, int color) {
            if (!id.equals(trackId)) return;
            if (color != 0) view.setBackgroundArgb(color);
            host.setVisibility(View.VISIBLE);
            host.bringToFront();
            MAIN.removeCallbacks(recheck);
            MAIN.postDelayed(recheck, RECHECK_MS);
        }

        /** The next song can start with the page open and nothing laid out anew: look once a second. */
        void recheck() {
            if (host == null || !host.isAttachedToWindow() || activity.isFinishing()) return;
            onGlobalLayout();
            if (host.getVisibility() == View.VISIBLE || trackId != null) MAIN.postDelayed(recheck, RECHECK_MS);
        }

        void sample(String id, int known) {
            View seek = decor.findViewById(seekId);
            if (Build.VERSION.SDK_INT < 26 || seek == null || !host.isAttachedToWindow()) {
                reveal(id, known);
                return;
            }
            int[] at = new int[2];
            seek.getLocationInWindow(at);
            int x = Math.max(1, dp(6));
            int y = Math.max(1, at[1] - dp(6));
            Bitmap one = Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888);
            try {
                PixelCopy.request(activity.getWindow(), new Rect(x, y, x + 1, y + 1), one, new Sampled(this, id, known, one), MAIN);
            } catch (Throwable t) {
                reveal(id, known);
            }
        }

        void fetched(String id, Lyrics l) {
            if (id.equals(loading)) loading = null;
            if (l != null) show(id, l, 0);
        }

        private int dp(float v) {
            return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, activity.getResources().getDisplayMetrics()));
        }
    }

    private static final class Sample implements Runnable {
        private final Watch watch;
        private final String id;
        private final int known;

        Sample(Watch watch, String id, int known) {
            this.watch = watch;
            this.id = id;
            this.known = known;
        }

        @Override
        public void run() {
            try {
                watch.sample(id, known);
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: sample", t);
            }
        }
    }

    private static final class Fetch implements Runnable {
        private final Watch watch;
        private final String id;
        private final Track track;

        Fetch(Watch watch, String id, Track track) {
            this.watch = watch;
            this.id = id;
            this.track = track;
        }

        @Override
        public void run() {
            Lyrics l = null;
            try {
                Lyrics found = LyricsSources.get(id, track, WAIT_SOURCES_MS);
                l = found == null || !found.synced ? found : LyricsHook.prepared(found);
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: sources", t);
            }
            MAIN.post(new Fetched(watch, id, l));
        }
    }

    private static final class Fetched implements Runnable {
        private final Watch watch;
        private final String id;
        private final Lyrics lyrics;

        Fetched(Watch watch, String id, Lyrics lyrics) {
            this.watch = watch;
            this.id = id;
            this.lyrics = lyrics;
        }

        @Override
        public void run() {
            try {
                watch.fetched(id, lyrics);
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: fetched", t);
            }
        }
    }

    private static final class Sampled implements PixelCopy.OnPixelCopyFinishedListener {
        private final Watch watch;
        private final String id;
        private final int known;
        private final Bitmap pixel;

        Sampled(Watch watch, String id, int known, Bitmap pixel) {
            this.watch = watch;
            this.id = id;
            this.known = known;
            this.pixel = pixel;
        }

        @Override
        public void onPixelCopyFinished(int result) {
            try {
                int c = result == PixelCopy.SUCCESS ? pixel.getPixel(0, 0) : 0;
                watch.reveal(id, c != 0 ? c : known);
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: sampled", t);
            }
        }
    }

    private static final class Recheck implements Runnable {
        private final Watch watch;

        Recheck(Watch watch) {
            this.watch = watch;
        }

        @Override
        public void run() {
            try {
                watch.recheck();
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: recheck", t);
            }
        }
    }

    private static final class Close implements View.OnClickListener {
        private final Activity activity;

        Close(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            activity.onBackPressed();
        }
    }
}
