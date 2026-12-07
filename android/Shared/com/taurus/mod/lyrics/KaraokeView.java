package com.taurus.mod.lyrics;

import android.content.Context;
import android.graphics.BlurMaskFilter;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Matrix;
import android.graphics.Paint;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.os.Build;
import android.os.SystemClock;
import android.util.TypedValue;
import android.view.MotionEvent;
import android.view.View;
import android.view.ViewConfiguration;
import java.util.ArrayList;
import java.util.List;

/**
 * Apple Music style lyrics, as Taurus iOS draws them (Redesigned/Lyrics/SGRKaraokeView.m): big bold
 * lines against the leading edge, the sung line lit word by word behind a feathered edge that slides
 * across it, each word floating up a little as it starts, the other lines dim and blurred more the
 * further they are, an instrumental break held by three breathing dots, the lines gliding up one
 * after another as the song moves on. A line timed by the line alone lights up whole as it starts.
 * Lyrics without timing are shown as plain text, every line lit.
 *
 * Touch: drag to look around (the lines follow the song again three seconds later), tap a line to play
 * from it. Only the band between lineTop and lineBottom is the view's; a touch outside it goes through.
 */
public final class KaraokeView extends View {
    /** Blur the lines away from the sung one (iOS: they blur with distance). */
    public static volatile boolean blurDistance = true;

    public interface Clock {
        long positionMs();

        boolean playing();

        /** Plays from ms; false when it could not. */
        boolean seekTo(long ms);
    }

    private static final long BREAK_MIN_MS = 7000;
    private static final float DIM_ALPHA = 0.38f;
    private static final int BLUR_LEVELS = 5;
    private static final long FOLLOW_AFTER_TOUCH_MS = 3000;

    /** A word placed: its row and where along it. */
    private static final class Box {
        String text;
        long start;
        long end;
        float x;
        float row;    // top of its row, from the line's top
        float width;
    }

    private static final class Row {
        final List<Box> boxes = new ArrayList<Box>();
        long start;
        long end;
        /** Lit whole as it starts, not swept: a line timed by the line alone. */
        boolean whole;
        /** An instrumental break: three dots instead of words. */
        boolean dots;
        float height;
        float shownHeight;
        float shownY = Float.NaN;
    }

    private final List<Row> rows = new ArrayList<Row>();
    private final Paint lit = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint[] dim = new Paint[BLUR_LEVELS];
    private final Paint sweep = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint background = new Paint();
    private final Paint credit = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Matrix sweepMatrix = new Matrix();
    private final float textSize;
    private final float rowHeight;
    private final float gap;
    private final float pad;
    private final float feather;
    private final float rise;
    private final float dotRadius;
    private final int touchSlop;

    private Clock clock;
    private boolean synced;
    private String creditText = "";
    private float laidWidth = -1;
    private Lyrics lyrics;
    private int lineTop;
    private int lineBottom;
    private float scroll;
    private boolean touching;
    private boolean dragging;
    private float downY;
    private float dragFrom;
    private long followAt;
    private long lastFrame;

    public KaraokeView(Context c) {
        super(c);
        textSize = sp(c, 30);
        rowHeight = textSize * 1.22f;
        gap = textSize * 0.85f;
        pad = dp(c, 28);
        feather = textSize * 0.6f;
        rise = dp(c, 2.5f);
        dotRadius = dp(c, 5);
        touchSlop = ViewConfiguration.get(c).getScaledTouchSlop();
        Typeface bold = Typeface.create("sans-serif", Typeface.BOLD);
        lit.setTypeface(bold);
        lit.setTextSize(textSize);
        lit.setColor(Color.WHITE);
        for (int i = 0; i < BLUR_LEVELS; i++) {
            Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
            p.setTypeface(bold);
            p.setTextSize(textSize);
            p.setColor(Color.WHITE);
            if (i > 0 && Build.VERSION.SDK_INT >= 28) p.setMaskFilter(new BlurMaskFilter(dp(c, 1.6f) * i, BlurMaskFilter.Blur.NORMAL));
            dim[i] = p;
        }
        sweep.setTypeface(bold);
        sweep.setTextSize(textSize);
        // Lit up to the cursor, fading out across the feather after it.
        sweep.setShader(new LinearGradient(0, 0, 2 * feather, 0, Color.WHITE, Color.TRANSPARENT, Shader.TileMode.CLAMP));
        dot.setColor(Color.WHITE);
        credit.setTextSize(sp(c, 13));
        credit.setColor(Color.WHITE);
        credit.setAlpha(110);
        background.setColor(0xFF4E4E4E);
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

    public void setBackgroundArgb(int argb) {
        background.setColor(argb | 0xFF000000);
        invalidate();
    }

    public Lyrics lyrics() {
        return lyrics;
    }

    public void setLyrics(Lyrics l) {
        lyrics = l;
        laidWidth = -1;
        rows.clear();
        scroll = 0;
        followAt = 0;
        creditText = l == null || l.sourceName == null || l.sourceName.isEmpty() ? "" : "Lyrics from " + l.sourceName;
        invalidate();
    }

    private void layOut(float width) {
        rows.clear();
        laidWidth = width;
        if (lyrics == null) return;
        synced = lyrics.synced;
        float room = Math.max(1, width - 2 * pad);
        float space = lit.measureText(" ");
        long lastEnd = 0;
        for (Lyrics.Line line : lyrics.lines) {
            if (synced && line.start - lastEnd >= BREAK_MIN_MS) {
                Row b = new Row();
                b.dots = true;
                b.start = lastEnd;
                b.end = line.start;
                b.height = dotRadius * 2 + gap * 0.3f;
                rows.add(b);
            }
            Row r = new Row();
            r.start = line.start;
            r.end = Math.max(line.end, line.start + 1);
            r.whole = line.words.isEmpty();
            List<Box> boxes = new ArrayList<Box>();
            if (r.whole) {
                String[] parts = line.text.trim().split("\\s+");
                for (String part : parts) {
                    if (part.isEmpty()) continue;
                    Box bx = new Box();
                    bx.text = part;
                    bx.start = r.start;
                    bx.end = r.end;
                    boxes.add(bx);
                }
            } else {
                for (Lyrics.Word w : line.words) {
                    Box bx = new Box();
                    bx.text = w.text;
                    bx.start = w.start;
                    bx.end = Math.max(w.end, w.start + 1);
                    boxes.add(bx);
                }
            }
            float x = 0;
            float rowTop = 0;
            for (int i = 0; i < boxes.size(); i++) {
                Box bx = boxes.get(i);
                bx.width = lit.measureText(bx.text);
                boolean joined = !r.whole && i > 0 && line.words.get(i).joined;
                float before = i == 0 || joined ? 0 : space;
                if (x > 0 && x + before + bx.width > room) {
                    rowTop += rowHeight;
                    x = 0;
                    before = 0;
                }
                bx.x = x + before;
                bx.row = rowTop;
                x = bx.x + bx.width;
            }
            r.boxes.addAll(boxes);
            r.height = rowTop + rowHeight;
            rows.add(r);
            lastEnd = r.end;
        }
    }

    @Override
    protected void onDetachedFromWindow() {
        super.onDetachedFromWindow();
        lastFrame = 0;
    }

    @Override
    protected void onDraw(Canvas canvas) {
        int w = getWidth();
        if (w <= 0 || lyrics == null) return;
        if (laidWidth != w) layOut(w);
        int top = lineTop;
        int bottom = lineBottom > lineTop ? lineBottom : getHeight();
        canvas.drawRect(0, 0, w, bottom, background);

        long now = SystemClock.uptimeMillis();
        float dt = lastFrame == 0 ? 0.016f : Math.min(0.1f, (now - lastFrame) / 1000f);
        lastFrame = now;
        long t = clock == null ? 0 : clock.positionMs();
        boolean following = synced && !touching && now >= followAt;

        // Which row is being sung: the last one started.
        int active = -1;
        if (synced) {
            for (int i = 0; i < rows.size(); i++) {
                Row r = rows.get(i);
                if (r.dots && !(t >= r.start && t < r.end)) continue;
                if (r.start <= t) active = i;
                else break;
            }
        }

        // Breaks open while they are held and close after.
        for (Row r : rows) {
            float want = !r.dots ? r.height : (t >= r.start && t < r.end ? r.height : 0);
            r.shownHeight += (want - r.shownHeight) * ease(dt, 0.18f);
            if (Math.abs(want - r.shownHeight) < 0.5f) r.shownHeight = want;
        }

        // Where every row would rest, the sung one a quarter down the band.
        float anchor = top + (bottom - top) * 0.22f;
        float y = 0;
        float activeY = 0;
        float total = 0;
        for (int i = 0; i < rows.size(); i++) {
            if (i == active) activeY = y;
            Row r = rows.get(i);
            y += r.shownHeight + (r.shownHeight > 0 ? gap : 0);
        }
        total = y;
        if (following) {
            float target = active < 0 ? 0 : activeY;
            scroll += (target - scroll) * ease(dt, 0.2f);
        }
        scroll = Math.max(-((bottom - top) * 0.5f), Math.min(scroll, Math.max(0, total)));

        canvas.save();
        canvas.clipRect(0, top, w, bottom);
        float fade = (bottom - top) * 0.12f;
        y = 0;
        for (int i = 0; i < rows.size(); i++) {
            Row r = rows.get(i);
            float rest = anchor + y - scroll;
            // Each row glides to its place, those further down a little later (Apple Music's ripple).
            float lag = following && active >= 0 && i > active ? 0.2f + 0.035f * Math.min(8, i - active) : 0.2f;
            if (Float.isNaN(r.shownY) || !following) r.shownY = rest;
            else r.shownY += (rest - r.shownY) * ease(dt, lag);
            y += r.shownHeight + (r.shownHeight > 0 ? gap : 0);
            float rowY = r.shownY;
            if (r.shownHeight <= 0 || rowY > bottom + rowHeight || rowY + r.shownHeight < top - rowHeight) continue;
            float edge = Math.min(1f, Math.max(0f, Math.min((rowY + r.shownHeight - top) / fade, (bottom - rowY) / fade)));
            if (r.dots) {
                drawDots(canvas, r, rowY, t, edge);
                continue;
            }
            boolean sung = synced && i == active && t < r.end + 400;
            int distance = active < 0 ? 0 : Math.abs(i - active);
            if (!synced) {
                drawRow(canvas, r, rowY, lit, edge);
            } else if (!sung) {
                Paint p = dim[blurDistance && !touching && now >= followAt ? Math.min(BLUR_LEVELS - 1, distance) : 0];
                drawRow(canvas, r, rowY, p, edge * DIM_ALPHA);
            } else {
                drawSung(canvas, r, rowY, t, edge);
            }
        }
        if (!creditText.isEmpty()) {
            float cy = anchor + total - scroll + gap;
            if (cy < bottom && cy > top) canvas.drawText(creditText, pad, cy, credit);
        }
        canvas.restore();
        if (isShown()) postInvalidateOnAnimation();
    }

    private void drawRow(Canvas canvas, Row r, float y, Paint p, float alpha) {
        p.setAlpha(Math.round(255 * Math.max(0, Math.min(1, alpha))));
        float base = -p.ascent();
        for (Box b : r.boxes) canvas.drawText(b.text, pad + b.x, y + b.row + base, p);
    }

    private void drawSung(Canvas canvas, Row r, float y, long t, float edge) {
        Paint under = dim[0];
        under.setAlpha(Math.round(255 * DIM_ALPHA * edge));
        lit.setAlpha(Math.round(255 * edge));
        sweep.setAlpha(Math.round(255 * edge));
        float base = -lit.ascent();
        if (r.whole) {
            // Lit as it starts, rising with the whole line.
            float k = Math.min(1f, (t - r.start) / 250f);
            float lift = rise * spring((t - r.start) / 600f);
            lit.setAlpha(Math.round(255 * edge * k));
            for (Box b : r.boxes) {
                canvas.drawText(b.text, pad + b.x, y + b.row + base, under);
                canvas.drawText(b.text, pad + b.x, y + b.row + base - lift, lit);
            }
            return;
        }
        for (Box b : r.boxes) {
            float x = pad + b.x;
            float by = y + b.row + base;
            if (t < b.start) {
                canvas.drawText(b.text, x, by, under);
                continue;
            }
            float lift = rise * spring((t - b.start) / (float) Math.max(450, b.end - b.start));
            if (t >= b.end) {
                canvas.drawText(b.text, x, by - lift, lit);
                continue;
            }
            float p = (t - b.start) / (float) (b.end - b.start);
            // The feathered edge is centred on the cursor and runs a feather past the word's ends,
            // so it is just reaching the word as it starts and has just left it as it ends.
            float cursor = x - feather + (b.width + 2 * feather) * p;
            canvas.drawText(b.text, x, by - lift, under);
            sweepMatrix.setTranslate(cursor - feather, 0);
            sweep.getShader().setLocalMatrix(sweepMatrix);
            canvas.drawText(b.text, x, by - lift, sweep);
        }
    }

    private void drawDots(Canvas canvas, Row r, float y, long t, float edge) {
        long span = Math.max(1, r.end - r.start);
        float p = Math.max(0, Math.min(1, (t - r.start) / (float) span));
        // Breathing in eight second cycles, swelling as the break ends and shrinking away.
        float breath = 1f + 0.12f * (float) Math.sin((t - r.start) / 4000.0 * Math.PI * 2);
        long left = r.end - t;
        if (left < 350) breath *= Math.max(0, left / 350f) * 1.2f;
        float cy = y + dotRadius;
        for (int k = 0; k < 3; k++) {
            float fill = Math.max(0, Math.min(1, p * 3 - k));
            dot.setAlpha(Math.round(255 * edge * (DIM_ALPHA + (1 - DIM_ALPHA) * fill)));
            canvas.drawCircle(pad + dotRadius + k * dotRadius * 3.2f, cy, dotRadius * breath, dot);
        }
    }

    @Override
    public boolean onTouchEvent(MotionEvent e) {
        int bottom = lineBottom > lineTop ? lineBottom : getHeight();
        switch (e.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                if (e.getY() < lineTop || e.getY() > bottom || lyrics == null) return false;
                touching = true;
                dragging = false;
                downY = e.getY();
                dragFrom = scroll;
                return true;
            case MotionEvent.ACTION_MOVE:
                if (!dragging && Math.abs(e.getY() - downY) > touchSlop) dragging = true;
                if (dragging) {
                    scroll = dragFrom - (e.getY() - downY);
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
        if (!synced || clock == null) return;
        for (Row r : rows) {
            if (r.dots || r.shownHeight <= 0) continue;
            if (y >= r.shownY - gap / 2 && y <= r.shownY + r.shownHeight + gap / 2) {
                if (clock.seekTo(r.start)) {
                    followAt = 0;
                    for (Row o : rows) o.shownY = Float.NaN;
                }
                return;
            }
        }
    }

    /** How far to move toward a target this frame, for an exponential approach with time constant tau. */
    private static float ease(float dt, float tau) {
        return 1f - (float) Math.exp(-dt / Math.max(0.001f, tau));
    }

    /** A critically damped spring let go at 0: 0 to 1, no overshoot, a soft landing. */
    private static float spring(float x) {
        if (x <= 0) return 0;
        float k = 5f * Math.min(x, 3f);
        return 1f - (1f + k) * (float) Math.exp(-k);
    }

    private static float dp(Context c, float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, c.getResources().getDisplayMetrics());
    }

    private static float sp(Context c, float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, c.getResources().getDisplayMetrics());
    }
}
