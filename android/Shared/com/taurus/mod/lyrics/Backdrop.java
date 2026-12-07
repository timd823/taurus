package com.taurus.mod.lyrics;

import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.RenderEffect;
import android.graphics.Shader;
import android.os.Build;
import android.os.SystemClock;
import android.view.View;

/**
 * The background of the lyrics page Taurus draws, made of the song's cover, in the styles of Taurus
 * iOS's player (Mod Settings → Player → Background style):
 *   Still   the cover blurred, standing still
 *   Colors  a gradient through three of the cover's colours
 *   Fluid   the blurred cover in slow drifting, turning layers, Apple Music's moving background
 *   Fill    the cover itself filling the page
 *   Animated  the song's Canvas on iOS; here the "Animated fallback" style, as iOS shows when a song has
 *           no Canvas, since Spotify's Canvas plays only in its own player
 * "Lyrics background blur" blurs whatever the style draws (Android 12+), and the two opacities set how
 * much of the cover shows over black. A paused song holds the background still.
 */
public final class Backdrop extends View {
    public static final int STILL = 0;
    public static final int COLORS = 1;
    public static final int FLUID = 2;
    public static final int ANIMATED = 3;
    public static final int FILL = 4;
    public static final String[] NAMES = {"Still", "Colors", "Fluid", "Animated", "Fill"};

    public static final String KEY_STYLE = "lyrics_background_style";
    public static final String KEY_FALLBACK = "lyrics_background_fallback";
    public static final String KEY_BLUR = "lyrics_background_blur";
    public static final String KEY_BLURRED_OPACITY = "lyrics_background_blurred_opacity";
    public static final String KEY_FILL_OPACITY = "lyrics_background_fill_opacity";

    public static volatile int style = ANIMATED;
    public static volatile int fallback = FLUID;
    public static volatile boolean blur = true;
    /** 0..100: how much of the blurred cover (Still, Fluid) shows over black. */
    public static volatile int blurredOpacity = 100;
    /** 0..100: how much of the cover shows in Fill. */
    public static volatile int fillOpacity = 100;

    private final Paint paint = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
    private final Paint scrim = new Paint();
    private final Matrix matrix = new Matrix();
    private final long born = SystemClock.uptimeMillis();
    private Bitmap cover;
    private Bitmap soft;
    private int[] colors;
    private LinearGradient gradient;
    private int gradientHeight;
    private int blurApplied = -1;
    private KaraokeView.Clock clock;
    private long held;
    private int drawn;

    public Backdrop(Context c) {
        super(c);
        scrim.setColor(Color.BLACK);
    }

    public void setClock(KaraokeView.Clock clock) {
        this.clock = clock;
    }

    /** The song's cover, or null for a plain dark background. */
    public void setCover(Bitmap b) {
        cover = b;
        soft = b == null ? null : Artwork.tiny(b, 14);
        colors = b == null ? null : Artwork.colors(b);
        gradient = null;
        invalidate();
    }

    /** The style drawn now: Animated shows its fallback. */
    static int shown() {
        int s = style;
        if (s == ANIMATED) s = fallback == ANIMATED ? FLUID : fallback;
        return s;
    }

    /** Redraws when a choice changed since the last frame (a still style draws only when asked). */
    public void refresh() {
        if (signature() != drawn) invalidate();
    }

    private static int signature() {
        return shown() * 31 * 31 * 31 + (blur ? 1 : 0) * 31 * 31 + blurredOpacity * 31 + fillOpacity * 7919;
    }

    private void applyBlur(int s) {
        if (Build.VERSION.SDK_INT < 31) return;
        // Still and Fluid are blurred by being drawn from a tiny cover; the blur softens the rest.
        int want = blur && (s == FILL || s == COLORS) ? 1 : blur ? 2 : 0;
        if (want == blurApplied) return;
        blurApplied = want;
        float r = want == 1 ? 90f : want == 2 ? 30f : 0f;
        setRenderEffect(r == 0 ? null : RenderEffect.createBlurEffect(r, r, Shader.TileMode.CLAMP));
    }

    @Override
    protected void onDraw(Canvas canvas) {
        int w = getWidth();
        int h = getHeight();
        canvas.drawColor(Color.BLACK);
        int s = shown();
        drawn = signature();
        applyBlur(s);
        if (cover == null) {
            canvas.drawColor(0xFF1C1C1E);
            return;
        }
        boolean playing = clock == null || clock.playing();
        long now = SystemClock.uptimeMillis();
        if (playing) held = now - born;
        float t = held / 1000f;
        switch (s) {
            case COLORS: {
                if (gradient == null || gradientHeight != h) {
                    gradientHeight = h;
                    gradient = new LinearGradient(0, 0, w * 0.3f, h, colors, null, Shader.TileMode.CLAMP);
                }
                paint.setShader(gradient);
                paint.setAlpha(255);
                canvas.drawRect(0, 0, w, h, paint);
                paint.setShader(null);
                scrim.setAlpha(40);
                canvas.drawRect(0, 0, w, h, scrim);
                break;
            }
            case FILL: {
                float scale = Math.max(w / (float) cover.getWidth(), h / (float) cover.getHeight());
                matrix.setScale(scale, scale);
                matrix.postTranslate((w - cover.getWidth() * scale) / 2f, (h - cover.getHeight() * scale) / 2f);
                paint.setAlpha(Math.round(255 * fillOpacity / 100f));
                canvas.drawBitmap(cover, matrix, paint);
                scrim.setAlpha(blur ? 70 : 120);
                canvas.drawRect(0, 0, w, h, scrim);
                break;
            }
            case FLUID: {
                int a = Math.round(255 * blurredOpacity / 100f);
                // Three copies of the blurred cover, each larger than the page, turning slowly about
                // points of their own in opposite directions: the colours drift into one another.
                layer(canvas, w, h, 1.9f, t * 6f, 0.30f, 0.30f, a);
                layer(canvas, w, h, 1.7f, -t * 4.5f + 120, 0.75f, 0.55f, Math.round(a * 0.75f));
                layer(canvas, w, h, 1.5f, t * 3.2f + 240, 0.40f, 0.85f, Math.round(a * 0.6f));
                scrim.setAlpha(70);
                canvas.drawRect(0, 0, w, h, scrim);
                if (playing && isShown()) postInvalidateOnAnimation();
                break;
            }
            case STILL:
            default: {
                float side = Math.max(w, h) * 1.15f;
                matrix.setScale(side / soft.getWidth(), side / soft.getHeight());
                matrix.postTranslate((w - side) / 2f, (h - side) / 2f);
                paint.setAlpha(Math.round(255 * blurredOpacity / 100f));
                canvas.drawBitmap(soft, matrix, paint);
                scrim.setAlpha(60);
                canvas.drawRect(0, 0, w, h, scrim);
                break;
            }
        }
    }

    private void layer(Canvas canvas, int w, int h, float size, float degrees, float cx, float cy, int alpha) {
        float side = Math.max(w, h) * size;
        matrix.setScale(side / soft.getWidth(), side / soft.getHeight());
        matrix.postTranslate(-side / 2f, -side / 2f);
        matrix.postRotate(degrees);
        matrix.postTranslate(w * cx, h * cy);
        paint.setAlpha(alpha);
        canvas.drawBitmap(soft, matrix, paint);
    }
}
