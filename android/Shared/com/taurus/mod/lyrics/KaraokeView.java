package com.taurus.mod.lyrics;

import android.content.Context;
import android.graphics.Canvas;
import android.os.SystemClock;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;

/**
 * The full screen lyrics (KaraokePage): KaraokeRenderer's lines in a band of the page, on whatever is
 * behind the view. Drag to look around (the lines follow the song again three seconds later), tap a
 * line to play from it. Only the band between lineTop and lineBottom is the view's; a touch outside it
 * goes through.
 */
public final class KaraokeView extends View {
    /** Blur the lines away from the sung one (iOS: they blur with distance). */
    public static void setBlurDistance(boolean on) {
        KaraokeRenderer.blurDistance = on;
    }

    public interface Clock {
        long positionMs();

        boolean playing();

        /** Plays from ms; false when it could not. */
        boolean seekTo(long ms);
    }

    private static final long FOLLOW_AFTER_TOUCH_MS = 3000;

    private final KaraokeRenderer renderer;
    private final int touchSlop;
    private Clock clock;
    private int lineTop;
    private int lineBottom;
    private boolean touching;
    private boolean dragging;
    private float downY;
    private float dragFrom;
    private long followAt;
    private long lastFrame;

    public KaraokeView(Context c) {
        super(c);
        renderer = new KaraokeRenderer(c, 32, 28, 0.24f);
        touchSlop = ViewConfiguration.get(c).getScaledTouchSlop();
    }

    public void setClock(Clock clock) {
        this.clock = clock;
    }

    /** The band the lines are shown in, in the view's own coordinates. */
    public void setLineBand(int top, int bottom) {
        if (top == lineTop && bottom == lineBottom) return;
        lineTop = top;
        lineBottom = bottom;
        invalidate();
    }

    /** Whether "Lyrics from …" follows the last line (off where the page shows it elsewhere). */
    public void showCredit(boolean show) {
        renderer.showCredit(show);
    }

    public Lyrics lyrics() {
        return renderer.lyrics();
    }

    public void setLyrics(Lyrics l) {
        renderer.setLyrics(l);
        followAt = 0;
        invalidate();
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        lastFrame = 0;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        long now = SystemClock.uptimeMillis();
        float dt = lastFrame == 0 ? 0.016f : Math.min(0.1f, (now - lastFrame) / 1000f);
        lastFrame = now;
        long t = clock == null ? 0 : clock.positionMs();
        boolean following = !touching && now >= followAt;
        int bottom = lineBottom > lineTop ? lineBottom : getHeight();
        renderer.draw(canvas, getWidth(), lineTop, bottom, t, dt, following, !following);
        if (isShown()) postInvalidateOnAnimation();
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int bottom = lineBottom > lineTop ? lineBottom : getHeight();
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                if (e.getY() < lineTop || e.getY() > bottom || renderer.lyrics() == null) return false;
                touching = true;
                dragging = false;
                downY = e.getY();
                dragFrom = renderer.scroll;
                return true;
            case MotionEvent.ACTION_MOVE:
                if (!dragging && Math.abs(e.getY() - downY) > touchSlop) dragging = true;
                if (dragging) {
                    renderer.scroll = dragFrom - (e.getY() - downY);
                    invalidate();
                }
                return true;
            case MotionEvent.ACTION_UP:
                touching = false;
                if (!dragging) tapAt(e.getY());
                followAt = SystemClock.uptimeMillis() + (dragging ? FOLLOW_AFTER_TOUCH_MS : 0);
                dragging = false;
                invalidate();
                return true;
            case MotionEvent.ACTION_CANCEL:
                touching = false;
                dragging = false;
                followAt = SystemClock.uptimeMillis() + FOLLOW_AFTER_TOUCH_MS;
                return true;
            default:
                return true;
        }
    }

    private void tapAt(float y) {
        if (!renderer.synced() || clock == null) return;
        KaraokeRenderer.Row r = renderer.rowAt(y);
        if (r != null && clock.seekTo(r.start)) {
            followAt = 0;
            renderer.forgetPlaces();
        }
    }
}
