package com.taurus.mod.lyrics;

import android.app.Activity;
import android.app.Application;
import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.os.Bundle;
import android.os.SystemClock;
import android.util.Log;
import android.view.View;
import android.view.ViewGroup;
import android.view.ViewTreeObserver;
import com.taurus.mod.player.PlayerWatch;
import com.taurus.mod.player.Track;
import java.util.WeakHashMap;

/**
 * The player's lyrics card in Taurus's look: the lines of the song playing now, the sung word lit and
 * glowing as on the full screen page, over Spotify's own preview.
 *
 * Spotify 9.2.8's player lists its cards in com.spotify.nowplaying.scroll.container.ScrollCardsContainer
 * (#widgets_container), inside a plain ViewGroup whose first child, a ComposeView, is the lyrics card
 * (recorded on a Galaxy S25 Ultra: widgets_container > p.sy91 > ComposeView 1320x1260, the artist
 * card after it). Compose draws it, so the card is covered rather than restyled: a drawable in the
 * ComposeView's overlay, drawn over its content, while touches still reach Spotify's card, which opens
 * the full screen lyrics (KaraokePage). It covers only when the lines LyricsHook sent Spotify for this
 * song are known, so a song without lyrics, whose first card is another, keeps Spotify's.
 */
public final class KaraokeCard {
    public static final String KEY = "lyrics_player_card";
    public static volatile boolean enabled = true;

    private static final String TAG = "Taurus";
    private static final String COMPOSE = "androidx.compose.ui.platform.ComposeView";
    private static final WeakHashMap<View, Watch> watched = new WeakHashMap<View, Watch>();
    private static int widgetsId;

    private KaraokeCard() {}

    public static void install(Application app) {
        widgetsId = app.getResources().getIdentifier("widgets_container", "id", app.getPackageName());
        if (widgetsId == 0) {
            Log.w(TAG, "karaoke card: this Spotify has no widgets_container");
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
                Log.w(TAG, "karaoke card: resume", t);
            }
        }
    }

    private static final class Watch implements ViewTreeObserver.OnGlobalLayoutListener {
        private final View decor;
        private final Card card;
        private View host;
        private boolean failed;

        Watch(Activity activity, View decor) {
            this.decor = decor;
            this.card = new Card(activity);
        }

        @Override
        public void onGlobalLayout() {
            if (failed) return;
            try {
                bind();
            } catch (Throwable t) {
                failed = true;
                Log.w(TAG, "karaoke card: layout", t);
                detach();
            }
        }

        private void bind() {
            View found = decor.findViewById(widgetsId);
            View target = null;
            if (found instanceof ViewGroup && ((ViewGroup) found).getChildCount() > 0) {
                View list = ((ViewGroup) found).getChildAt(0);
                if (list instanceof ViewGroup && ((ViewGroup) list).getChildCount() > 0) {
                    View first = ((ViewGroup) list).getChildAt(0);
                    if (first.getClass().getName().equals(COMPOSE) && first.getHeight() > 0) target = first;
                }
            }
            if (target != host) {
                detach();
                if (target != null) {
                    host = target;
                    card.host = target;
                    target.getOverlay().add(card);
                }
            }
            if (host == null) return;
            Rect b = card.getBounds();
            if (b.width() != host.getWidth() || b.height() != host.getHeight()) {
                card.setBounds(0, 0, host.getWidth(), host.getHeight());
            }
            card.follow();
        }

        private void detach() {
            if (host != null) {
                try {
                    host.getOverlay().remove(card);
                } catch (Throwable ignored) {
                    // the view is gone
                }
            }
            host = null;
            card.host = null;
        }
    }

    /** The card itself: a rounded panel in the lyrics' colour, "Lyrics" over it, then the lines. */
    static final class Card extends Drawable {
        private final KaraokeRenderer renderer;
        private final KaraokePage.Clock clock = new KaraokePage.Clock();
        private final Paint panel = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint heading = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path shape = new Path();
        private final RectF rect = new RectF();
        private final Rect visible = new Rect();
        private final float radius;
        private final float pad;
        private final float headingTop;
        private final float linesTop;
        View host;
        private String trackId;
        private boolean showing;
        private int color = 0xFF2A2A2A;
        private long lastFrame;
        private long lastFollow;

        Card(Context c) {
            renderer = new KaraokeRenderer(c, 24, 20, 0.12f);
            renderer.showCredit(false);
            radius = KaraokeRenderer.dp(c, 10);
            pad = KaraokeRenderer.dp(c, 20);
            heading.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
            heading.setTextSize(KaraokeRenderer.sp(c, 16));
            heading.setColor(Color.WHITE);
            headingTop = KaraokeRenderer.dp(c, 18);
            linesTop = KaraokeRenderer.dp(c, 58);
        }

        /** The lines of the song playing now, or nothing (Spotify's card shows) while they are unknown. */
        void follow() {
            Track t = PlayerWatch.current();
            String id = t == null ? null : LyricsSources.idOf(t.uri);
            LyricsHook.Shown s = LyricsHook.shown(id);
            boolean want = enabled && s != null && s.lyrics != null && !s.lyrics.lines.isEmpty();
            if (want && id.equals(trackId) && showing) return;
            if (!want) {
                if (showing) {
                    showing = false;
                    trackId = null;
                    renderer.setLyrics(null);
                    invalidateSelf();
                }
                return;
            }
            trackId = id;
            showing = true;
            renderer.setLyrics(s.lyrics);
            color = s.background != 0 ? opaque(s.background) : 0xFF2A2A2A;
            lastFrame = 0;
            invalidateSelf();
        }

        private static int opaque(int c) {
            return 0xFF000000 | (c & 0xFFFFFF);
        }

        @Override
        public void draw(Canvas canvas) {
            if (!showing) return;
            Rect b = getBounds();
            int w = b.width();
            int h = b.height();
            if (w <= 0 || h <= 0) return;
            long now = SystemClock.uptimeMillis();
            // The next song can start without a layout of the player: look twice a second.
            if (now - lastFollow > 500) {
                lastFollow = now;
                follow();
                if (!showing) return;
            }
            float dt = lastFrame == 0 ? 0.016f : Math.min(0.1f, (now - lastFrame) / 1000f);
            lastFrame = now;
            rect.set(0, 0, w, h);
            shape.reset();
            shape.addRoundRect(rect, radius, radius, Path.Direction.CW);
            panel.setColor(color);
            canvas.drawPath(shape, panel);
            canvas.save();
            canvas.clipPath(shape);
            canvas.drawText("Lyrics", pad, headingTop - heading.ascent(), heading);
            renderer.draw(canvas, w, Math.round(linesTop), h - Math.round(pad), clock.positionMs(), dt, true, false);
            canvas.restore();
            View v = host;
            if (v != null && v.isShown() && v.getGlobalVisibleRect(visible)) {
                if (clock.playing()) {
                    invalidateSelf();
                } else {
                    // Paused: the lines settle, then the card rests.
                    v.postInvalidateDelayed(250);
                }
            } else {
                lastFrame = 0;
            }
        }

        @Override
        public void setAlpha(int alpha) {}

        @Override
        public void setColorFilter(ColorFilter cf) {}

        @Override
        public int getOpacity() {
            return PixelFormat.TRANSLUCENT;
        }
    }
}
