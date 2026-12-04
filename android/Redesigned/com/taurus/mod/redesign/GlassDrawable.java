package com.taurus.mod.redesign;

import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.ColorFilter;
import android.graphics.ColorMatrix;
import android.graphics.ColorMatrixColorFilter;
import android.graphics.Outline;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.RecordingCanvas;
import android.graphics.RenderEffect;
import android.graphics.RenderNode;
import android.graphics.Shader;
import android.graphics.drawable.Drawable;
import android.view.View;

// Android's stand-in for Liquid Glass (API 31+): the content behind the host (Spotify's page, the
// "source") is re-recorded into a RenderNode, blurred and saturated with a RenderEffect, clipped to a
// rounded shape and drawn as the host's background, under a dark tint and a hairline highlight.
// setTint is ignored on purpose: Spotify tints the now playing bar's background with the album colour.
final class GlassDrawable extends Drawable {
    private final View host;
    private final View source;
    private final float maxCorner;
    private final int insetH;
    private final int insetV;
    private final RenderNode content = new RenderNode("taurus-glass-content");
    private final RenderNode clip = new RenderNode("taurus-glass-clip");
    private final Paint tint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Paint stroke = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final Outline outline = new Outline();
    private final RectF r = new RectF();
    private final int[] sourceLoc = new int[2];
    private final int[] hostLoc = new int[2];
    private boolean drawing;
    private boolean failed;

    GlassDrawable(View host, View source, float blurPx, float maxCornerPx, int insetH, int insetV, int tintColor, float strokePx) {
        this.host = host;
        this.source = source;
        this.maxCorner = maxCornerPx;
        this.insetH = insetH;
        this.insetV = insetV;
        tint.setColor(tintColor);
        stroke.setStyle(Paint.Style.STROKE);
        stroke.setStrokeWidth(strokePx);
        stroke.setColor(Color.argb(46, 255, 255, 255));
        ColorMatrix saturation = new ColorMatrix();
        saturation.setSaturation(1.6f);
        content.setRenderEffect(RenderEffect.createChainEffect(
                RenderEffect.createColorFilterEffect(new ColorMatrixColorFilter(saturation)),
                RenderEffect.createBlurEffect(blurPx, blurPx, Shader.TileMode.CLAMP)));
    }

    View source() {
        return source;
    }

    private float corner() {
        return Math.min(maxCorner, Math.min(r.width(), r.height()) / 2f);
    }

    private void updateRect() {
        Rect b = getBounds();
        r.set(b.left + insetH, b.top + insetV, b.right - insetH, b.bottom - insetV);
    }

    @Override
    public void draw(Canvas canvas) {
        updateRect();
        if (r.width() <= 0 || r.height() <= 0) return;
        float corner = corner();
        if (canvas.isHardwareAccelerated() && !drawing && !failed && source.isAttachedToWindow()
                && source.getWidth() > 0 && source.getHeight() > 0) {
            drawing = true;
            try {
                content.setPosition(0, 0, source.getWidth(), source.getHeight());
                RecordingCanvas rc = content.beginRecording();
                try {
                    source.draw(rc);
                } finally {
                    content.endRecording();
                }
                source.getLocationInWindow(sourceLoc);
                host.getLocationInWindow(hostLoc);
                int w = Math.round(r.width());
                int h = Math.round(r.height());
                clip.setPosition(Math.round(r.left), Math.round(r.top), Math.round(r.left) + w, Math.round(r.top) + h);
                outline.setRoundRect(0, 0, w, h, corner);
                clip.setOutline(outline);
                clip.setClipToOutline(true);
                RecordingCanvas cc = clip.beginRecording();
                try {
                    cc.translate(sourceLoc[0] - hostLoc[0] - r.left, sourceLoc[1] - hostLoc[1] - r.top);
                    cc.drawRenderNode(content);
                } finally {
                    clip.endRecording();
                }
                canvas.drawRenderNode(clip);
            } catch (Throwable t) {
                // Never take Spotify down over the effect: fall back to the tint alone.
                failed = true;
                android.util.Log.w("Taurus", "redesign: glass blur disabled", t);
            } finally {
                drawing = false;
            }
        }
        canvas.drawRoundRect(r, corner, corner, tint);
        float half = stroke.getStrokeWidth() / 2f;
        r.inset(half, half);
        canvas.drawRoundRect(r, corner, corner, stroke);
    }

    @Override
    public void getOutline(Outline out) {
        updateRect();
        out.setRoundRect(Math.round(r.left), Math.round(r.top), Math.round(r.right), Math.round(r.bottom), corner());
    }

    @Override
    public void setTint(int color) {}

    @Override
    public void setTintList(android.content.res.ColorStateList tint) {}

    @Override
    public void setAlpha(int alpha) {}

    @Override
    public void setColorFilter(ColorFilter colorFilter) {}

    @Override
    public int getOpacity() {
        return PixelFormat.TRANSLUCENT;
    }
}
