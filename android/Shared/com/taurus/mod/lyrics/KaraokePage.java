package com.taurus.mod.lyrics;

import android.app.Activity;
import android.app.Application;
import android.graphics.Bitmap;
import android.graphics.Color;
import android.graphics.Outline;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.TextUtils;
import android.util.Log;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewOutlineProvider;
import android.view.ViewTreeObserver;
import android.view.WindowInsets;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;
import com.taurus.mod.player.PlayerControl;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.Locale;
import java.util.WeakHashMap;

/**
 * Taurus iOS's lyrics page (Redesigned/Lyrics/KaraokePage.x) on Android, laid over the whole of
 * Spotify's full screen lyrics page: the song's cover as the background (Backdrop, in the style chosen
 * under Mod Settings → Lyrics), the song at the top with its cover, the Apple Music style lines
 * (KaraokeView), and under them a time bar and the transport, all Taurus's own.
 *
 * Spotify 9.2.8 draws that page in Compose (PageActivity, page_container > compose_view, recorded on a
 * Galaxy S25 Ultra), so nothing in it can be restyled; what tells it apart is its seek bar (id seekbar)
 * and play button (nowplaying_elements_playpause_button) inside page_container next to a compose_view.
 * The lines are the ones LyricsHook sent Spotify for the song (LyricsHook.shown), else the sources'
 * when Spotify answered from its own cache. While no lines are at hand Spotify's own page shows.
 */
public final class KaraokePage {
    public static final String KEY = "lyrics_apple_music";
    public static final String KEY_BLUR = "lyrics_blur_distance";
    public static volatile boolean enabled = true;

    /** Opens the player's ⋯ menu (App's PlayerButton sheet) from the page's ⋯; null hides the button. */
    public interface Menu {
        void open(Activity activity);
    }

    public static volatile Menu menu;

    private static final String TAG = "Taurus";
    private static final long WAIT_SOURCES_MS = 8000;
    private static final long TICK_MS = 250;
    private static final WeakHashMap<View, Watch> watched = new WeakHashMap<View, Watch>();
    private static final Handler MAIN = new Handler(Looper.getMainLooper());
    private static int pageId;
    private static int seekId;
    private static int playId;
    private static int composeId;
    private static int chevronId;
    private static int moreId;

    private KaraokePage() {}

    public static void install(Application app) {
        String pkg = app.getPackageName();
        pageId = app.getResources().getIdentifier("page_container", "id", pkg);
        seekId = app.getResources().getIdentifier("seekbar", "id", pkg);
        playId = app.getResources().getIdentifier("nowplaying_elements_playpause_button", "id", pkg);
        composeId = app.getResources().getIdentifier("compose_view", "id", pkg);
        chevronId = app.getResources().getIdentifier("encore_icon_chevron_down_24", "drawable", pkg);
        moreId = app.getResources().getIdentifier("encore_icon_more_android_24", "drawable", pkg);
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

    static final class Clock implements KaraokeView.Clock {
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

    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener, Artwork.Loaded {
        private final Activity activity;
        private final View decor;
        private final Clock clock = new Clock();
        private final Tick tick = new Tick(this);
        private FrameLayout host;
        private Backdrop backdrop;
        private KaraokeView view;
        private LinearLayout top;
        private LinearLayout bottom;
        private ImageView cover;
        private TextView title;
        private TextView artist;
        private TextView creditView;
        private TextView elapsed;
        private TextView remaining;
        private PageControls.TimeBar bar;
        private PageControls.Glyph play;
        private String trackId;
        private String image;
        private String loading;
        private boolean failed;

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
            place();
            follow();
        }

        private void build() {
            host = new FrameLayout(activity);
            host.setVisibility(View.GONE);
            // The page is Taurus's alone while it shows: no touch reaches Spotify's page under it.
            host.setOnTouchListener(new Swallow());
            backdrop = new Backdrop(activity);
            backdrop.setClock(clock);
            host.addView(backdrop, match());
            view = new KaraokeView(activity);
            view.setClock(clock);
            view.showCredit(false);
            host.addView(view, match());

            top = new LinearLayout(activity);
            top.setOrientation(LinearLayout.VERTICAL);
            int side = dp(20);
            top.setPadding(side, 0, side, dp(8));
            LinearLayout buttons = new LinearLayout(activity);
            buttons.setOrientation(LinearLayout.HORIZONTAL);
            buttons.setGravity(Gravity.CENTER_VERTICAL);
            buttons.addView(roundButton(chevronId, "Close lyrics", new Close(activity)), new LinearLayout.LayoutParams(dp(44), dp(44)));
            buttons.addView(new View(activity), new LinearLayout.LayoutParams(0, 1, 1f));
            if (menu != null) {
                buttons.addView(roundButton(moreId, "More", new OpenMenu(activity)), new LinearLayout.LayoutParams(dp(44), dp(44)));
            }
            top.addView(buttons);

            LinearLayout song = new LinearLayout(activity);
            song.setOrientation(LinearLayout.HORIZONTAL);
            song.setGravity(Gravity.CENTER_VERTICAL);
            song.setPadding(0, dp(14), 0, 0);
            cover = new ImageView(activity);
            cover.setScaleType(ImageView.ScaleType.CENTER_CROP);
            cover.setOutlineProvider(new Rounded(dp(8)));
            cover.setClipToOutline(true);
            cover.setElevation(dp(6));
            song.addView(cover, new LinearLayout.LayoutParams(dp(64), dp(64)));
            LinearLayout texts = new LinearLayout(activity);
            texts.setOrientation(LinearLayout.VERTICAL);
            texts.setPadding(dp(14), 0, 0, 0);
            title = text(20, true, 1f);
            artist = text(16, false, 0.65f);
            texts.addView(title);
            texts.addView(artist);
            song.addView(texts, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            top.addView(song);
            host.addView(top, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.TOP));

            bottom = new LinearLayout(activity);
            bottom.setOrientation(LinearLayout.VERTICAL);
            bottom.setPadding(dp(28), 0, dp(28), 0);
            creditView = text(12, false, 0.5f);
            creditView.setPadding(0, 0, 0, dp(14));
            bottom.addView(creditView);
            bar = new PageControls.TimeBar(activity);
            bar.setClock(clock);
            bar.setMoved(new Moved());
            bottom.addView(bar, new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, dp(28)));
            LinearLayout times = new LinearLayout(activity);
            times.setOrientation(LinearLayout.HORIZONTAL);
            elapsed = text(12, false, 0.6f);
            remaining = text(12, false, 0.6f);
            remaining.setGravity(Gravity.END);
            times.addView(elapsed, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            times.addView(remaining, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
            bottom.addView(times);
            LinearLayout transport = new LinearLayout(activity);
            transport.setOrientation(LinearLayout.HORIZONTAL);
            transport.setGravity(Gravity.CENTER);
            transport.setPadding(0, dp(10), 0, 0);
            transport.addView(glyph(PageControls.PREVIOUS), new LinearLayout.LayoutParams(dp(84), dp(76)));
            play = glyph(PageControls.PLAY);
            transport.addView(play, new LinearLayout.LayoutParams(dp(96), dp(76)));
            transport.addView(glyph(PageControls.NEXT), new LinearLayout.LayoutParams(dp(84), dp(76)));
            bottom.addView(transport);
            host.addView(bottom, new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM));
            host.addOnLayoutChangeListener(new Band(this));
        }

        private PageControls.Glyph glyph(int kind) {
            PageControls.Glyph g = new PageControls.Glyph(activity, kind);
            g.setClock(clock);
            g.setClickable(true);
            g.setOnClickListener(new Transport(kind, clock, this));
            return g;
        }

        private View roundButton(int icon, String description, View.OnClickListener click) {
            ImageView b = new ImageView(activity);
            Drawable d = icon == 0 ? null : activity.getResources().getDrawable(icon, activity.getTheme());
            if (d != null) {
                d = d.mutate();
                d.setTint(Color.WHITE);
                b.setImageDrawable(d);
            }
            b.setScaleType(ImageView.ScaleType.CENTER);
            GradientDrawable circle = new GradientDrawable();
            circle.setShape(GradientDrawable.OVAL);
            circle.setColor(0x33FFFFFF);
            b.setBackground(circle);
            b.setContentDescription(description);
            b.setOnClickListener(click);
            return b;
        }

        private TextView text(int sp, boolean bold, float alpha) {
            TextView t = new TextView(activity);
            t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
            t.setTextColor(Color.WHITE);
            t.setAlpha(alpha);
            t.setSingleLine(true);
            t.setEllipsize(TextUtils.TruncateAt.END);
            if (bold) t.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
            return t;
        }

        // Under the status bar at the top, over the navigation bar at the bottom.
        private void place() {
            int statusBar = 0;
            int navBar = 0;
            WindowInsets insets = decor.getRootWindowInsets();
            if (insets != null) {
                statusBar = insets.getSystemWindowInsetTop();
                navBar = insets.getSystemWindowInsetBottom();
            }
            if (top.getPaddingTop() != statusBar + dp(6)) top.setPadding(top.getPaddingLeft(), statusBar + dp(6), top.getPaddingRight(), top.getPaddingBottom());
            if (bottom.getPaddingBottom() != navBar + dp(18)) bottom.setPadding(bottom.getPaddingLeft(), bottom.getPaddingTop(), bottom.getPaddingRight(), navBar + dp(18));
        }

        void band() {
            if (top == null || bottom == null) return;
            view.setLineBand(top.getBottom(), bottom.getTop());
        }

        /** Shows the lines of the song playing now, once they are at hand, and hides while they are not. */
        private void follow() {
            Track t = PlayerWatch.current();
            String id = t == null ? null : LyricsSources.idOf(t.uri);
            if (id == null) {
                host.setVisibility(View.GONE);
                return;
            }
            if (id.equals(trackId)) {
                // Back on the page after it was hidden: the lines are still those of this song.
                if (host.getVisibility() != View.VISIBLE && view.lyrics() != null) show(id, view.lyrics());
                return;
            }
            trackId = id;
            host.setVisibility(View.GONE);
            view.setLyrics(null);
            title.setText(t.title == null ? "" : t.title);
            artist.setText(t.artist() == null ? "" : t.artist());
            bar.setDuration(t.durationMs);
            image = t.image;
            Bitmap known = Artwork.get(image, this);
            setCover(known);
            LyricsHook.Shown s = LyricsHook.shown(id);
            if (s != null) {
                show(id, s.lyrics);
                return;
            }
            if (!LyricsHook.enabled || id.equals(loading)) return;
            loading = id;
            new Thread(new Fetch(this, id, t), "taurus-karaoke").start();
        }

        @Override
        public void onArtwork(String forImage, Bitmap b) {
            if (forImage != null && forImage.equals(image)) setCover(b);
        }

        private void setCover(Bitmap b) {
            cover.setImageBitmap(b);
            cover.setVisibility(b == null ? View.GONE : View.VISIBLE);
            backdrop.setCover(b);
        }

        void show(String id, Lyrics l) {
            if (!id.equals(trackId) || l == null || l.lines.isEmpty()) return;
            view.setLyrics(l);
            creditView.setText(l.sourceName == null || l.sourceName.isEmpty() ? "" : "Lyrics from " + l.sourceName);
            host.setVisibility(View.VISIBLE);
            host.bringToFront();
            MAIN.removeCallbacks(tick);
            MAIN.post(tick);
        }

        /** Four times a second: the times, the play glyph, and whether the next song has started. */
        void tick() {
            if (host == null || !host.isAttachedToWindow() || activity.isFinishing()) return;
            onGlobalLayout();
            if (host.getVisibility() == View.VISIBLE) {
                play.refresh();
                backdrop.refresh();
                long d = bar.duration();
                long at = bar.dragging() ? (long) (bar.share() * d) : clock.positionMs();
                if (d > 0) at = Math.min(at, d);
                elapsed.setText(time(at));
                remaining.setText(d > 0 ? "-" + time(d - at) : "");
            }
            MAIN.postDelayed(tick, TICK_MS);
        }

        void fetched(String id, Lyrics l) {
            if (id.equals(loading)) loading = null;
            if (l != null) show(id, l);
        }

        private int dp(float v) {
            return Math.round(TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, activity.getResources().getDisplayMetrics()));
        }
    }

    static String time(long ms) {
        long s = Math.max(0, ms) / 1000;
        return String.format(Locale.ROOT, "%d:%02d", s / 60, s % 60);
    }

    private static FrameLayout.LayoutParams match() {
        return new FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
    }

    private static final class Band implements View.OnLayoutChangeListener {
        private final Watch watch;

        Band(Watch watch) {
            this.watch = watch;
        }

        @Override
        public void onLayoutChange(View v, int l, int t, int r, int b, int ol, int ot, int or, int ob) {
            watch.band();
        }
    }

    private static final class Swallow implements View.OnTouchListener {
        @Override
        public boolean onTouch(View v, MotionEvent e) {
            return true;
        }
    }

    private static final class Rounded extends ViewOutlineProvider {
        private final float radius;

        Rounded(float radius) {
            this.radius = radius;
        }

        @Override
        public void getOutline(View view, Outline outline) {
            outline.setRoundRect(0, 0, view.getWidth(), view.getHeight(), radius);
        }
    }

    private static final class Moved implements PageControls.TimeBar.Moved {
        @Override
        public void onMoved(long ms) {
            PlayerControl.seekTo(ms);
        }
    }

    private static final class Transport implements View.OnClickListener {
        private final int kind;
        private final Clock clock;
        private final Watch watch;

        Transport(int kind, Clock clock, Watch watch) {
            this.kind = kind;
            this.clock = clock;
            this.watch = watch;
        }

        @Override
        public void onClick(View v) {
            if (kind == PageControls.PREVIOUS) PlayerControl.transport(PlayerControl.PREVIOUS);
            else if (kind == PageControls.NEXT) PlayerControl.transport(PlayerControl.NEXT);
            else PlayerControl.transport(clock.playing() ? PlayerControl.PAUSE : PlayerControl.PLAY);
        }
    }

    private static final class Tick implements Runnable {
        private final Watch watch;

        Tick(Watch watch) {
            this.watch = watch;
        }

        @Override
        public void run() {
            try {
                watch.tick();
            } catch (Throwable t) {
                Log.w(TAG, "karaoke: tick", t);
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

    private static final class OpenMenu implements View.OnClickListener {
        private final Activity activity;

        OpenMenu(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            Menu m = menu;
            if (m != null) m.open(activity);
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
