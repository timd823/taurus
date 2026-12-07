package com.taurus.mod.lyrics;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.Path;
import android.graphics.RectF;
import android.view.MotionEvent;
import android.view.View;

/**
 * The lyrics page's own controls, drawn like the iOS player's: a thin time bar that thickens while it is
 * dragged, and the transport glyphs (◀◀ ▶ ❚❚ ▶▶) in white without circles.
 */
final class PageControls {
    private PageControls() {}

    static final int PREVIOUS = 0;
    static final int PLAY = 1;
    static final int NEXT = 2;

    /** One transport glyph; for PLAY, play or pause by the clock. */
    static final class Glyph extends View {
        private final int kind;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Path path = new Path();
        private final RectF bar = new RectF();
        private KaraokeView.Clock clock;
        private boolean shownPlaying;

        Glyph(Context c, int kind) {
            super(c);
            this.kind = kind;
            paint.setColor(Color.WHITE);
            paint.setStyle(Paint.Style.FILL);
            setContentDescription(kind == PREVIOUS ? "Previous" : kind == NEXT ? "Next" : "Play or pause");
        }

        void setClock(KaraokeView.Clock clock) {
            this.clock = clock;
        }

        /** Redraws when play turned to pause or back. */
        void refresh() {
            boolean p = clock != null && clock.playing();
            if (p != shownPlaying) {
                shownPlaying = p;
                invalidate();
            }
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float h = getHeight();
            float s = Math.min(w, h) * (kind == PLAY ? 0.5f : 0.42f);
            float cx = w / 2f;
            float cy = h / 2f;
            paint.setAlpha(isPressed() ? 150 : 255);
            if (kind == PLAY && shownPlaying) {
                float bw = s * 0.28f;
                float gap = s * 0.2f;
                float r = bw * 0.3f;
                bar.set(cx - gap / 2 - bw, cy - s / 2, cx - gap / 2, cy + s / 2);
                canvas.drawRoundRect(bar, r, r, paint);
                bar.set(cx + gap / 2, cy - s / 2, cx + gap / 2 + bw, cy + s / 2);
                canvas.drawRoundRect(bar, r, r, paint);
                return;
            }
            path.reset();
            if (kind == PLAY) {
                triangle(cx - s * 0.36f, cy, s * 0.86f, s, true);
            } else {
                boolean right = kind == NEXT;
                float tw = s * 0.62f;
                float start = cx - tw;
                triangle(start, cy, tw, s * 0.72f, right);
                triangle(start + tw, cy, tw, s * 0.72f, right);
            }
            canvas.drawPath(path, paint);
        }

        /** A triangle from x across width w, height h, pointing right or left. */
        private void triangle(float x, float cy, float w, float h, boolean right) {
            if (right) {
                path.moveTo(x, cy - h / 2);
                path.lineTo(x + w, cy);
                path.lineTo(x, cy + h / 2);
            } else {
                path.moveTo(x + w, cy - h / 2);
                path.lineTo(x, cy);
                path.lineTo(x + w, cy + h / 2);
            }
            path.close();
        }

        @Override
        protected void drawableStateChanged() {
            super.drawableStateChanged();
            invalidate();
        }
    }

    /** Where the song is, dragged to move it; the times under it are the page's. */
    static final class TimeBar extends View {
        interface Moved {
            void onMoved(long ms);
        }

        private final Paint track = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final Paint fill = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private final float thin;
        private final float thick;
        private KaraokeView.Clock clock;
        private long duration;
        private boolean dragging;
        private float dragShare;
        private float shownThickness;
        private Moved moved;

        TimeBar(Context c) {
            super(c);
            thin = KaraokeRenderer.dp(c, 6);
            thick = KaraokeRenderer.dp(c, 11);
            shownThickness = thin;
            track.setColor(Color.WHITE);
            track.setAlpha(60);
            fill.setColor(Color.WHITE);
            fill.setAlpha(215);
        }

        void setClock(KaraokeView.Clock clock) {
            this.clock = clock;
        }

        void setDuration(long ms) {
            duration = ms;
            invalidate();
        }

        void setMoved(Moved moved) {
            this.moved = moved;
        }

        /** The share shown: the dragged one while dragging. */
        float share() {
            if (dragging) return dragShare;
            if (clock == null || duration <= 0) return 0;
            return Math.max(0f, Math.min(1f, clock.positionMs() / (float) duration));
        }

        boolean dragging() {
            return dragging;
        }

        long duration() {
            return duration;
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float want = dragging ? thick : thin;
            shownThickness += (want - shownThickness) * 0.3f;
            float w = getWidth();
            float cy = getHeight() / 2f;
            float half = shownThickness / 2f;
            rect.set(0, cy - half, w, cy + half);
            canvas.drawRoundRect(rect, half, half, track);
            float share = share();
            if (share > 0) {
                rect.set(0, cy - half, Math.max(shownThickness, w * share), cy + half);
                canvas.drawRoundRect(rect, half, half, fill);
            }
            if (isShown()) postInvalidateOnAnimation();
        }

        @Override
        public boolean onTouchEvent(MotionEvent e) {
            if (duration <= 0) return false;
            float share = Math.max(0f, Math.min(1f, e.getX() / Math.max(1f, getWidth())));
            switch (e.getActionMasked()) {
                case MotionEvent.ACTION_DOWN:
                    getParent().requestDisallowInterceptTouchEvent(true);
                    dragging = true;
                    dragShare = share;
                    return true;
                case MotionEvent.ACTION_MOVE:
                    dragShare = share;
                    return true;
                case MotionEvent.ACTION_UP:
                    dragging = false;
                    if (moved != null) moved.onMoved((long) (share * duration));
                    return true;
                case MotionEvent.ACTION_CANCEL:
                    dragging = false;
                    return true;
                default:
                    return true;
            }
        }
    }
}
