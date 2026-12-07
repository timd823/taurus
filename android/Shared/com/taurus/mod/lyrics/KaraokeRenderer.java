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
import android.util.TypedValue;
import java.util.ArrayList;
import java.util.List;

/**
 * Apple Music style lyrics, as Taurus iOS draws them (Redesigned/Lyrics/SGRKaraokeView.m), drawn onto
 * any canvas: KaraokeView (the full screen page) and KaraokeCard (the lyrics card in the player) share
 * it. Big bold lines against the leading edge; the sung line lit word by word behind a feathered edge
 * that slides across it, the word being sung glowing and every word floating up a little as it starts;
 * the other lines dim and blurred more the further they are; an instrumental break held by three
 * breathing dots; the lines gliding up one after another as the song moves on. A line timed by the line
 * alone lights up whole as it starts. Lyrics without timing are plain text, every line lit.
 */
final class KaraokeRenderer {
    /** Blur the lines away from the sung one (iOS: they blur with distance). */
    static volatile boolean blurDistance = true;

    private static final long BREAK_MIN_MS = 7000;
    private static final float DIM_ALPHA = 0.36f;
    private static final int BLUR_LEVELS = 5;

    /** A word placed: its row and where along it. */
    private static final class Box {
        String text;
        long start;
        long end;
        float x;
        float row;    // top of its row, from the line's top
        float width;
    }

    static final class Row {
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

    final List<Row> rows = new ArrayList<Row>();
    private final Paint lit = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint glow = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint[] dim = new Paint[BLUR_LEVELS];
    private final Paint sweep = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint sweepGlow = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint dot = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint credit = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Matrix sweepMatrix = new Matrix();
    private final float textSize;
    private final float rowHeight;
    final float gap;
    final float pad;
    private final float feather;
    private final float rise;
    private final float dotRadius;
    private final float glowRadius;
    /** Where in the band the sung line rests, as a share of its height. */
    private final float anchorShare;

    private boolean synced;
    private String creditText = "";
    private boolean showCredit = true;
    private float laidWidth = -1;
    private Lyrics lyrics;
    float scroll;
    private float total;

    KaraokeRenderer(Context c, float textSp, float padDp, float anchorShare) {
        textSize = sp(c, textSp);
        rowHeight = textSize * 1.2f;
        gap = textSize * 0.9f;
        pad = dp(c, padDp);
        feather = textSize * 0.55f;
        rise = textSize * 0.07f;
        dotRadius = textSize * 0.17f;
        glowRadius = textSize * 0.28f;
        this.anchorShare = anchorShare;
        Typeface bold = Typeface.create("sans-serif", Typeface.BOLD);
        lit.setTypeface(bold);
        lit.setTextSize(textSize);
        lit.setColor(Color.WHITE);
        glow.setTypeface(bold);
        glow.setTextSize(textSize);
        glow.setColor(Color.WHITE);
        for (int i = 0; i < BLUR_LEVELS; i++) {
            Paint p = new Paint(Paint.ANTI_ALIAS_FLAG);
            p.setTypeface(bold);
            p.setTextSize(textSize);
            p.setColor(Color.WHITE);
            if (i > 0 && Build.VERSION.SDK_INT >= 28) {
                p.setMaskFilter(new BlurMaskFilter(textSize * 0.055f * i, BlurMaskFilter.Blur.NORMAL));
            }
            dim[i] = p;
        }
        // Lit up to the cursor, fading out across the feather after it.
        sweep.setTypeface(bold);
        sweep.setTextSize(textSize);
        sweep.setShader(new LinearGradient(0, 0, 2 * feather, 0, Color.WHITE, Color.TRANSPARENT, Shader.TileMode.CLAMP));
        sweepGlow.setTypeface(bold);
        sweepGlow.setTextSize(textSize);
        sweepGlow.setShader(new LinearGradient(0, 0, 2 * feather, 0, Color.WHITE, Color.TRANSPARENT, Shader.TileMode.CLAMP));
        dot.setColor(Color.WHITE);
        credit.setTextSize(sp(c, 13));
        credit.setColor(Color.WHITE);
    }

    void showCredit(boolean show) {
        showCredit = show;
    }

    Lyrics lyrics() {
        return lyrics;
    }

    boolean synced() {
        return synced;
    }

    void setLyrics(Lyrics l) {
        lyrics = l;
        laidWidth = -1;
        rows.clear();
        scroll = 0;
        creditText = l == null || l.sourceName == null || l.sourceName.isEmpty() ? "" : "Lyrics from " + l.sourceName;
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
                b.height = dotRadius * 2.6f;
                rows.add(b);
            }
            Row r = new Row();
            r.start = line.start;
            r.end = Math.max(line.end, line.start + 1);
            r.whole = line.words.isEmpty();
            if (r.whole) {
                for (String part : line.text.trim().split("\\s+")) {
                    if (part.isEmpty()) continue;
                    Box bx = new Box();
                    bx.text = part;
                    bx.start = r.start;
                    bx.end = r.end;
                    r.boxes.add(bx);
                }
            } else {
                for (Lyrics.Word w : line.words) {
                    Box bx = new Box();
                    bx.text = w.text;
                    bx.start = w.start;
                    bx.end = Math.max(w.end, w.start + 1);
                    r.boxes.add(bx);
                }
            }
            float x = 0;
            float rowTop = 0;
            for (int i = 0; i < r.boxes.size(); i++) {
                Box bx = r.boxes.get(i);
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
            r.height = rowTop + rowHeight;
            rows.add(r);
            lastEnd = r.end;
        }
    }

    /**
     * Draws the lines between top and bottom at time t, dt seconds after the last frame. following:
     * the lines keep the sung one in place (not while the person drags them); sharp: no distance blur.
     */
    void draw(Canvas canvas, int w, int top, int bottom, long t, float dt, boolean following, boolean sharp) {
        if (w <= 0 || lyrics == null) return;
        if (laidWidth != w) layOut(w);

        int active = -1;
        if (synced) {
            for (int i = 0; i < rows.size(); i++) {
                Row r = rows.get(i);
                if (r.dots && !(t >= r.start && t < r.end)) continue;
                if (r.start <= t) active = i;
                else break;
            }
        }
        for (Row r : rows) {
            float want = !r.dots ? r.height : (t >= r.start && t < r.end ? r.height : 0);
            r.shownHeight += (want - r.shownHeight) * ease(dt, 0.18f);
            if (Math.abs(want - r.shownHeight) < 0.5f) r.shownHeight = want;
        }

        float anchor = top + (bottom - top) * anchorShare;
        float y = 0;
        float activeY = 0;
        for (int i = 0; i < rows.size(); i++) {
            if (i == active) activeY = y;
            Row r = rows.get(i);
            y += r.shownHeight + (r.shownHeight > 0 ? gap : 0);
        }
        total = y;
        if (following && synced) {
            float target = active < 0 ? 0 : activeY;
            scroll += (target - scroll) * ease(dt, 0.22f);
        }
        scroll = Math.max(-((bottom - top) * anchorShare), Math.min(scroll, Math.max(0, total)));

        canvas.save();
        canvas.clipRect(0, top, w, bottom);
        float fade = (bottom - top) * 0.14f;
        boolean blur = blurDistance && !sharp;
        y = 0;
        for (int i = 0; i < rows.size(); i++) {
            Row r = rows.get(i);
            float rest = anchor + y - scroll;
            // Each row glides to its place, those further down a little later (Apple Music's ripple).
            float lag = following && active >= 0 && i > active ? 0.24f + 0.04f * Math.min(8, i - active) : 0.24f;
            if (Float.isNaN(r.shownY) || !following || !synced) r.shownY = rest;
            else r.shownY += (rest - r.shownY) * ease(dt, lag);
            y += r.shownHeight + (r.shownHeight > 0 ? gap : 0);
            float rowY = r.shownY;
            if (r.shownHeight <= 0 || rowY > bottom + rowHeight || rowY + r.shownHeight < top - rowHeight) continue;
            float edge = clamp01(Math.min((rowY + r.shownHeight - top) / fade, (bottom - rowY) / fade));
            if (r.dots) {
                drawDots(canvas, r, rowY, t, edge);
                continue;
            }
            boolean sung = synced && i == active && t < r.end + 400;
            int distance = active < 0 ? 0 : Math.abs(i - active);
            if (!synced) {
                drawRow(canvas, r, rowY, lit, edge);
            } else if (!sung) {
                drawRow(canvas, r, rowY, dim[blur ? Math.min(BLUR_LEVELS - 1, distance) : 0], edge * DIM_ALPHA);
            } else {
                drawSung(canvas, r, rowY, t, edge);
            }
        }
        if (showCredit && !creditText.isEmpty()) {
            float cy = anchor + total - scroll + gap * 0.5f;
            if (cy < bottom && cy > top) {
                credit.setAlpha(110);
                canvas.drawText(creditText, pad, cy, credit);
            }
        }
        canvas.restore();
    }

    /** The row under y (as last drawn), or null. */
    Row rowAt(float y) {
        for (Row r : rows) {
            if (r.dots || r.shownHeight <= 0 || Float.isNaN(r.shownY)) continue;
            if (y >= r.shownY - gap / 2 && y <= r.shownY + r.shownHeight + gap / 2) return r;
        }
        return null;
    }

    void forgetPlaces() {
        for (Row r : rows) r.shownY = Float.NaN;
    }

    private void drawRow(Canvas canvas, Row r, float y, Paint p, float alpha) {
        p.setAlpha(Math.round(255 * clamp01(alpha)));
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
            long len = Math.max(1, b.end - b.start);
            float lift = rise * spring((t - b.start) / (float) Math.max(450, len));
            // The glow: bright while the word is sung, the longer the word the brighter, fading after.
            float shine = t < b.end ? Math.min(1f, len / 900f) : Math.max(0f, 1f - (t - b.end) / 350f) * Math.min(1f, len / 900f);
            if (t >= b.end) {
                canvas.drawText(b.text, x, by - lift, lit);
                if (shine > 0.02f) drawGlow(canvas, b.text, x, by - lift, shine * edge, null);
                continue;
            }
            float p = (t - b.start) / (float) len;
            // The feathered edge is centred on the cursor and runs a feather past the word's ends,
            // so it is just reaching the word as it starts and has just left it as it ends.
            float cursor = x - feather + (b.width + 2 * feather) * p;
            canvas.drawText(b.text, x, by - lift, under);
            sweepMatrix.setTranslate(cursor - feather, 0);
            sweep.getShader().setLocalMatrix(sweepMatrix);
            canvas.drawText(b.text, x, by - lift, sweep);
            if (shine > 0.02f) drawGlow(canvas, b.text, x, by - lift, shine * edge, sweepMatrix);
        }
    }

    private void drawGlow(Canvas canvas, String text, float x, float y, float strength, Matrix sweptTo) {
        Paint p = sweptTo == null ? glow : sweepGlow;
        if (sweptTo != null) p.getShader().setLocalMatrix(sweptTo);
        p.setShadowLayer(glowRadius, 0, 0, Color.argb(Math.round(200 * clamp01(strength)), 255, 255, 255));
        p.setAlpha(Math.round(255 * clamp01(strength)));
        canvas.drawText(text, x, y, p);
    }

    private void drawDots(Canvas canvas, Row r, float y, long t, float edge) {
        long span = Math.max(1, r.end - r.start);
        float p = clamp01((t - r.start) / (float) span);
        // Breathing in eight second cycles, swelling as the break ends and shrinking away.
        float breath = 1f + 0.12f * (float) Math.sin((t - r.start) / 4000.0 * Math.PI * 2);
        long left = r.end - t;
        if (left < 350) breath *= Math.max(0, left / 350f) * 1.2f;
        float cy = y + dotRadius * 1.3f;
        for (int k = 0; k < 3; k++) {
            float fill = clamp01(p * 3 - k);
            dot.setAlpha(Math.round(255 * edge * (DIM_ALPHA + (1 - DIM_ALPHA) * fill)));
            canvas.drawCircle(pad + dotRadius + k * dotRadius * 3.2f, cy, dotRadius * breath, dot);
        }
    }

    static float ease(float dt, float tau) {
        return 1f - (float) Math.exp(-dt / Math.max(0.001f, tau));
    }

    /** A critically damped spring let go at 0: 0 to 1, no overshoot, a soft landing. */
    private static float spring(float x) {
        if (x <= 0) return 0;
        float k = 5f * Math.min(x, 3f);
        return 1f - (1f + k) * (float) Math.exp(-k);
    }

    private static float clamp01(float v) {
        return Math.max(0f, Math.min(1f, v));
    }

    static float dp(Context c, float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, c.getResources().getDisplayMetrics());
    }

    static float sp(Context c, float v) {
        return TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, v, c.getResources().getDisplayMetrics());
    }
}
