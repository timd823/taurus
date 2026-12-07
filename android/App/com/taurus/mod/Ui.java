package com.taurus.mod;

import android.animation.ValueAnimator;
import android.app.Activity;
import android.content.Context;
import android.content.SharedPreferences;
import android.content.res.ColorStateList;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.LinearGradient;
import android.graphics.Paint;
import android.graphics.RectF;
import android.graphics.Shader;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.graphics.drawable.RippleDrawable;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.view.WindowInsets;
import android.widget.CompoundButton;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.SeekBar;
import android.widget.TextView;
import com.taurus.mod.look.Palette;

/**
 * The building blocks every Mod Settings page is drawn from, in the iOS mod's look (Settings/SGModPage,
 * SGPageStyle): rows grouped on rounded cards, a tile with an icon in front, the value and a chevron
 * behind, grey section headers and notes, its own switch, and the accent colour of the look.
 *
 * A page is a {@link Page}: rows added to it (link, switchRow, button, slider) gather on one card until
 * anything else comes in between, so every page gets the cards without building them itself.
 *
 * Icons are Spotify's own Encore drawables, looked up by name (resource names survive R8).
 */
final class Ui {
    /**
     * A dialog in the phone's own current style (One UI on a Galaxy, Material elsewhere), dark like
     * Spotify, instead of the old one Spotify's theme (Theme.Glue) hands every AlertDialog.
     */
    static android.app.AlertDialog.Builder dialog(Context c) {
        return new android.app.AlertDialog.Builder(c, android.R.style.Theme_DeviceDefault_Dialog_Alert);
    }

    /** The look's accent: Spotify's green or the colour picked for the look in Appearance. */
    static int ACCENT = 0xFF1ED760;
    static final int GREY = 0xFFB3B3B3;
    // A key the app's own package cannot have (0x7e), for View.setTag(int, Object).
    private static final int TAG_ROW = 0x7e0a0f02;
    private static int background = 0xFF121212;
    private static int card = 0xFF2A2A2A;

    private Ui() {}

    static int dp(Context c, int value) {
        return (int) (value * c.getResources().getDisplayMetrics().density + 0.5f);
    }

    /** Reads the look once per page: black and its card grey, or Spotify's greys; the accent. */
    static void readLook(Context c) {
        SharedPreferences p = c.getSharedPreferences(Mod.PREFS, Context.MODE_PRIVATE);
        boolean redesign = p.getBoolean(Mod.KEY_REDESIGN, false) && com.taurus.mod.redesign.Redesign.available();
        boolean black = redesign || p.getBoolean(Palette.KEY_AMOLED, false);
        background = black ? Color.BLACK : 0xFF121212;
        card = black ? 0xFF1C1C1E : 0xFF2A2A2A;
        int rgb = p.getInt(redesign ? Palette.KEY_REDESIGN_ACCENT : Palette.KEY_ACCENT, Palette.SPOTIFY_GREEN);
        ACCENT = rgb < 0 || rgb > 0xFFFFFF ? 0xFF1ED760 : 0xFF000000 | rgb;
    }

    static LinearLayout column(Context c) {
        readLook(c);
        Page root = new Page(c);
        root.setBackgroundColor(background);
        root.setPadding(0, dp(c, 8), 0, dp(c, 32));
        return root;
    }

    /** Shows a page: scrolling, below the status bar, with a back row on every page but the first. */
    static void show(Activity a, View content) {
        ScrollView scroll = new ScrollView(a);
        scroll.setBackgroundColor(background);
        scroll.setFillViewport(true);
        LinearLayout frame = new LinearLayout(a);
        frame.setOrientation(LinearLayout.VERTICAL);
        frame.setBackgroundColor(background);
        if (a.getIntent() != null && a.getIntent().getStringExtra(SettingsActivity.EXTRA_PAGE) != null) {
            frame.addView(backRow(a));
        }
        frame.addView(content);
        scroll.addView(frame);
        scroll.setOnApplyWindowInsetsListener(new Insets());
        a.setContentView(scroll);
        try {
            a.getWindow().setStatusBarColor(background);
            a.getWindow().setNavigationBarColor(background);
        } catch (Throwable ignored) {
            // colours of the bars are a nicety
        }
    }

    private static final class Insets implements View.OnApplyWindowInsetsListener {
        @Override
        public WindowInsets onApplyWindowInsets(View v, WindowInsets insets) {
            v.setPadding(insets.getSystemWindowInsetLeft(), insets.getSystemWindowInsetTop(),
                    insets.getSystemWindowInsetRight(), insets.getSystemWindowInsetBottom());
            return insets;
        }
    }

    private static View backRow(Activity a) {
        LinearLayout row = new LinearLayout(a);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        row.setPadding(dp(a, 8), dp(a, 8), dp(a, 16), 0);
        ImageView chevron = icon(a, "encore_icon_chevron_left_24", 24);
        if (chevron != null) {
            chevron.setColorFilter(ACCENT);
            row.addView(chevron, new LinearLayout.LayoutParams(dp(a, 28), dp(a, 28)));
        }
        TextView back = text(a, chevron == null ? "‹ Back" : "Back", 16, ACCENT, 0, 0);
        row.addView(back);
        row.setMinimumHeight(dp(a, 44));
        row.setOnClickListener(new Finish(a));
        row.setBackground(ripple(Color.TRANSPARENT, 0));
        return row;
    }

    private static final class Finish implements View.OnClickListener {
        private final Activity activity;

        Finish(Activity activity) {
            this.activity = activity;
        }

        @Override
        public void onClick(View v) {
            activity.finish();
        }
    }

    // --- text ----------------------------------------------------------------------------------

    static TextView text(Context c, String s, int sp, int color, int top, int bottom) {
        TextView t = new TextView(c);
        t.setText(s);
        t.setTextColor(color);
        t.setTextSize(TypedValue.COMPLEX_UNIT_SP, sp);
        t.setPadding(0, top, 0, bottom);
        return t;
    }

    /** A page's large title, as iOS's large navigation title. */
    static TextView title(Context c, String s) {
        TextView t = text(c, s, 32, Color.WHITE, dp(c, 4), dp(c, 8));
        t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    /** The root's wordmark: "taurus" in a rainbow, as the iOS Mod Settings masthead. */
    static TextView masthead(Context c, String s) {
        TextView t = text(c, s, 46, Color.WHITE, dp(c, 8), 0);
        t.setTypeface(Typeface.create(Typeface.DEFAULT, Typeface.BOLD));
        float width = t.getPaint().measureText(s);
        t.getPaint().setShader(new LinearGradient(0, 0, Math.max(1f, width), 0,
                new int[] {0xFFFF5F6D, 0xFFFFC371, 0xFF7CFF8A, 0xFF5AC8FA, 0xFFBF5AF2, 0xFFFF5F6D}, null,
                Shader.TileMode.CLAMP));
        return t;
    }

    /** Grey text between cards: a page's intro or a card's footer. */
    static TextView note(Context c, String s) {
        TextView t = text(c, s, 13, GREY, dp(c, 6), dp(c, 6));
        t.setPadding(dp(c, 16), dp(c, 6), dp(c, 16), dp(c, 6));
        return t;
    }

    /** A card's header. */
    static TextView section(Context c, String s) {
        TextView t = text(c, s, 14, GREY, dp(c, 22), dp(c, 6));
        t.setPadding(dp(c, 16), dp(c, 22), dp(c, 16), dp(c, 6));
        t.setTypeface(Typeface.DEFAULT_BOLD);
        return t;
    }

    // --- rows ----------------------------------------------------------------------------------

    /** An action: the label in the accent colour, alone on its row. */
    static LinearLayout button(Context c, String label, View.OnClickListener click) {
        LinearLayout row = row(c);
        TextView t = text(c, label, 16, click == null ? GREY : ACCENT, 0, 0);
        row.addView(t, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        if (click != null) {
            row.setOnClickListener(click);
        } else {
            row.setEnabled(false);
        }
        return row;
    }

    /** A small rounded button for choices side by side (a period, a filter): the chosen one in the accent. */
    static android.widget.Button pill(Context c, String label, View.OnClickListener click) {
        android.widget.Button b = new android.widget.Button(c);
        b.setText(label);
        b.setAllCaps(false);
        b.setTextColor(Color.WHITE);
        b.setTextSize(TypedValue.COMPLEX_UNIT_SP, 14);
        b.setMinHeight(dp(c, 34));
        b.setMinimumHeight(dp(c, 34));
        b.setPadding(dp(c, 14), 0, dp(c, 14), 0);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(card);
        bg.setCornerRadius(dp(c, 17));
        b.setBackground(bg);
        b.setStateListAnimator(null);
        if (click == null) b.setEnabled(false);
        else b.setOnClickListener(click);
        return b;
    }

    /** Marks a pill as the chosen one. */
    static void chosen(android.widget.Button pill, boolean on) {
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(on ? ACCENT : card);
        bg.setCornerRadius(dp(pill.getContext(), 17));
        pill.setBackground(bg);
        pill.setTextColor(on ? Color.BLACK : Color.WHITE);
    }

    /** A row that opens something: a title, a line under it, the chevron behind. */
    static LinearLayout link(Context c, String label, String detail, View.OnClickListener click) {
        return link(c, null, label, detail, null, click);
    }

    /** As {@link #link(Context, String, String, View.OnClickListener)}, with an icon tile and a value. */
    static LinearLayout link(Context c, String icon, String label, String detail, String value, View.OnClickListener click) {
        LinearLayout row = row(c);
        addTile(c, row, icon);
        row.addView(labels(c, label, detail), new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        if (value != null && !value.isEmpty()) {
            TextView v = text(c, value, 14, GREY, 0, 0);
            v.setSingleLine(true);
            v.setPadding(dp(c, 8), 0, dp(c, 4), 0);
            row.addView(v);
        }
        ImageView chevron = icon(c, "encore_icon_chevron_right_24", 16);
        if (chevron != null) {
            chevron.setColorFilter(0xFF8E8E93);
            row.addView(chevron, new LinearLayout.LayoutParams(dp(c, 16), dp(c, 16)));
        } else {
            row.addView(text(c, "›", 20, 0xFF8E8E93, 0, 0));
        }
        row.setOnClickListener(click);
        return row;
    }

    static LinearLayout switchRow(Context c, String label, String description, boolean checked,
                                  CompoundButton.OnCheckedChangeListener listener) {
        return switchRow(c, null, label, description, checked, listener);
    }

    /** A row with the mod's own switch; the whole row flips it. */
    static LinearLayout switchRow(Context c, String icon, String label, String description, boolean checked,
                                  CompoundButton.OnCheckedChangeListener listener) {
        LinearLayout row = row(c);
        addTile(c, row, icon);
        row.addView(labels(c, label, description), new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        Toggle toggle = new Toggle(c);
        toggle.setChecked(checked);
        toggle.jump();
        toggle.setOnCheckedChangeListener(listener);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.leftMargin = dp(c, 12);
        row.addView(toggle, lp);
        row.setOnClickListener(new Flip(toggle));
        return row;
    }

    private static final class Flip implements View.OnClickListener {
        private final Toggle toggle;

        Flip(Toggle toggle) {
            this.toggle = toggle;
        }

        @Override
        public void onClick(View v) {
            if (toggle.isEnabled()) toggle.toggle();
        }
    }

    /** The switch at the end of a switchRow. */
    static Toggle switchOf(LinearLayout row) {
        return (Toggle) row.getChildAt(row.getChildCount() - 1);
    }

    /**
     * A slider row: the label and its value on one line, the bar under them. The value TextView is the
     * row's tag, for the page to update.
     */
    static LinearLayout slider(Context c, String label, SeekBar bar) {
        LinearLayout row = row(c);
        row.setOrientation(LinearLayout.VERTICAL);
        row.setGravity(Gravity.NO_GRAVITY);
        row.setBackground(null);
        LinearLayout top = new LinearLayout(c);
        top.setOrientation(LinearLayout.HORIZONTAL);
        TextView name = text(c, label, 16, Color.WHITE, 0, 0);
        top.addView(name, new LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f));
        TextView value = text(c, "", 15, GREY, 0, 0);
        top.addView(value);
        row.addView(top);
        tint(bar);
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
        lp.topMargin = dp(c, 6);
        row.addView(bar, lp);
        row.setTag(value);
        return row;
    }

    static TextView sliderValue(LinearLayout sliderRow) {
        return (TextView) sliderRow.getTag();
    }

    static void tint(SeekBar bar) {
        bar.setProgressTintList(ColorStateList.valueOf(ACCENT));
        bar.setThumbTintList(ColorStateList.valueOf(Color.WHITE));
        bar.setProgressBackgroundTintList(ColorStateList.valueOf(0x29FFFFFF));
    }

    /** Marks any view as a row, so it sits on the card with the rows around it. */
    static <T extends View> T asRow(T view) {
        view.setTag(TAG_ROW, Boolean.TRUE);
        if (view.getPaddingLeft() == 0) {
            int side = dp(view.getContext(), 16);
            view.setPadding(side, view.getPaddingTop(), side, view.getPaddingBottom());
        }
        return view;
    }

    private static LinearLayout row(Context c) {
        LinearLayout row = new LinearLayout(c);
        row.setOrientation(LinearLayout.HORIZONTAL);
        row.setGravity(Gravity.CENTER_VERTICAL);
        int side = dp(c, 16);
        row.setPadding(side, dp(c, 11), side, dp(c, 11));
        row.setMinimumHeight(dp(c, 56));
        row.setBackground(ripple(Color.TRANSPARENT, 0));
        row.setTag(TAG_ROW, Boolean.TRUE);
        return row;
    }

    private static LinearLayout labels(Context c, String label, String detail) {
        LinearLayout labels = new LinearLayout(c);
        labels.setOrientation(LinearLayout.VERTICAL);
        TextView title = text(c, label, 16, Color.WHITE, 0, 0);
        labels.addView(title);
        if (detail != null && !detail.isEmpty()) labels.addView(text(c, detail, 13, GREY, dp(c, 1), 0));
        return labels;
    }

    private static void addTile(Context c, LinearLayout row, String icon) {
        if (icon == null) return;
        ImageView glyph = icon(c, icon, 18);
        FrameLayout tile = new FrameLayout(c);
        GradientDrawable bg = new GradientDrawable();
        bg.setColor(0x1FFFFFFF);
        bg.setCornerRadius(dp(c, 7));
        tile.setBackground(bg);
        if (glyph != null) {
            glyph.setColorFilter(Color.WHITE);
            tile.addView(glyph, new FrameLayout.LayoutParams(dp(c, 18), dp(c, 18), Gravity.CENTER));
        }
        LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(dp(c, 30), dp(c, 30));
        lp.rightMargin = dp(c, 14);
        row.addView(tile, lp);
        // The hairline under a row with a tile starts after the tile, as on iOS.
        row.setTag(TAG_ROW, "tile");
    }

    /** One of Spotify's Encore icons by resource name, or null when this Spotify has none by that name. */
    static ImageView icon(Context c, String name, int sizeDp) {
        int id = c.getResources().getIdentifier(name, "drawable", c.getPackageName());
        if (id == 0) return null;
        try {
            Drawable d = c.getDrawable(id);
            if (d == null) return null;
            ImageView v = new ImageView(c);
            v.setImageDrawable(d);
            v.setScaleType(ImageView.ScaleType.FIT_CENTER);
            return v;
        } catch (Throwable t) {
            return null;
        }
    }

    private static Drawable ripple(int color, float radius) {
        GradientDrawable mask = new GradientDrawable();
        mask.setColor(Color.WHITE);
        mask.setCornerRadius(radius);
        GradientDrawable content = new GradientDrawable();
        content.setColor(color);
        content.setCornerRadius(radius);
        return new RippleDrawable(ColorStateList.valueOf(0x22FFFFFF), content, mask);
    }

    // --- the page ------------------------------------------------------------------------------

    /** A page: rows gather on rounded cards with hairlines between them; anything else sits between cards. */
    static final class Page extends LinearLayout {
        private LinearLayout current;

        Page(Context c) {
            super(c);
            setOrientation(VERTICAL);
        }

        @Override
        public void addView(View child, int index, ViewGroup.LayoutParams params) {
            Object row = child.getTag(TAG_ROW);
            if (index != -1 || row == null) {
                current = null;
                super.addView(child, index, sides(params, 16));
                return;
            }
            Context c = getContext();
            if (current == null) {
                current = new LinearLayout(c);
                current.setOrientation(VERTICAL);
                GradientDrawable bg = new GradientDrawable();
                bg.setColor(card);
                bg.setCornerRadius(dp(c, 12));
                current.setBackground(bg);
                current.setClipToOutline(true);
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                        ViewGroup.LayoutParams.WRAP_CONTENT);
                lp.leftMargin = dp(c, 16);
                lp.rightMargin = dp(c, 16);
                lp.topMargin = dp(c, 6);
                lp.bottomMargin = dp(c, 6);
                super.addView(current, -1, lp);
            } else {
                View line = new View(c);
                line.setBackgroundColor(0x1FFFFFFF);
                LinearLayout.LayoutParams lp = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                        Math.max(1, dp(c, 1) / 2));
                lp.leftMargin = "tile".equals(row) ? dp(c, 60) : dp(c, 16);
                current.addView(line, lp);
            }
            ViewGroup.LayoutParams own = params instanceof LinearLayout.LayoutParams ? params
                    : new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT);
            own.width = ViewGroup.LayoutParams.MATCH_PARENT;
            current.addView(child, own);
        }

        @Override
        public void removeAllViews() {
            current = null;
            super.removeAllViews();
        }

        private ViewGroup.LayoutParams sides(ViewGroup.LayoutParams params, int sideDp) {
            LinearLayout.LayoutParams lp = params instanceof LinearLayout.LayoutParams
                    ? (LinearLayout.LayoutParams) params
                    : new LinearLayout.LayoutParams(params == null ? new LinearLayout.LayoutParams(
                            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT) : params);
            if (lp.leftMargin == 0 && lp.rightMargin == 0) {
                int side = dp(getContext(), sideDp);
                lp.leftMargin = side;
                lp.rightMargin = side;
            }
            return lp;
        }
    }

    // --- the switch ----------------------------------------------------------------------------

    /**
     * The mod's own switch, drawn as iOS draws one: a pill in the accent colour when on, the knob gliding
     * across. A CompoundButton, so checked-change listeners work as on Android's Switch.
     */
    static final class Toggle extends CompoundButton implements ValueAnimator.AnimatorUpdateListener {
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
        private final RectF rect = new RectF();
        private float position;
        private ValueAnimator animator;

        Toggle(Context c) {
            super(c, null, 0, 0);
            setBackground(null);
            setButtonDrawable(null);
            setText(null);
            setMinWidth(0);
            setMinHeight(0);
            setMinimumWidth(0);
            setMinimumHeight(0);
            setPadding(0, 0, 0, 0);
            setClickable(true);
            setFocusable(true);
            position = isChecked() ? 1f : 0f;
        }

        /** To the end without the glide, for a switch just made. */
        void jump() {
            if (animator != null) animator.cancel();
            position = isChecked() ? 1f : 0f;
            invalidate();
        }

        @Override
        public void setChecked(boolean checked) {
            boolean was = isChecked();
            super.setChecked(checked);
            if (paint == null || was == checked) return;
            if (animator != null) animator.cancel();
            if (!isAttachedToWindow()) {
                position = checked ? 1f : 0f;
                invalidate();
                return;
            }
            animator = ValueAnimator.ofFloat(position, checked ? 1f : 0f);
            animator.setDuration(180);
            animator.addUpdateListener(this);
            animator.start();
        }

        @Override
        public void onAnimationUpdate(ValueAnimator a) {
            position = (Float) a.getAnimatedValue();
            invalidate();
        }

        @Override
        public void setEnabled(boolean enabled) {
            super.setEnabled(enabled);
            setAlpha(enabled ? 1f : 0.4f);
        }

        @Override
        protected void onMeasure(int widthSpec, int heightSpec) {
            setMeasuredDimension(dp(getContext(), 51), dp(getContext(), 31));
        }

        @Override
        protected void onDraw(Canvas canvas) {
            float w = getWidth();
            float h = getHeight();
            int off = 0xFF39393D;
            paint.setStyle(Paint.Style.FILL);
            paint.setColor(blend(off, ACCENT, position));
            rect.set(0, 0, w, h);
            canvas.drawRoundRect(rect, h / 2f, h / 2f, paint);
            float inset = dp(getContext(), 2);
            float radius = h / 2f - inset;
            float x = inset + radius + (w - 2 * (inset + radius)) * position;
            paint.setColor(0x33000000);
            canvas.drawCircle(x, h / 2f + dp(getContext(), 1), radius, paint);
            paint.setColor(Color.WHITE);
            canvas.drawCircle(x, h / 2f, radius, paint);
        }

        private static int blend(int a, int b, float t) {
            int ar = (a >> 16) & 0xFF, ag = (a >> 8) & 0xFF, ab = a & 0xFF;
            int br = (b >> 16) & 0xFF, bg = (b >> 8) & 0xFF, bb = b & 0xFF;
            return 0xFF000000 | (Math.round(ar + (br - ar) * t) << 16) | (Math.round(ag + (bg - ag) * t) << 8)
                    | Math.round(ab + (bb - ab) * t);
        }
    }

    /** "1 h 05 min" / "12 min". */
    static String duration(long ms) {
        long min = ms / 60000;
        if (min < 60) return min + " min";
        long h = min / 60;
        long m = min % 60;
        return h + " h " + (m < 10 ? "0" : "") + m + " min";
    }
}
