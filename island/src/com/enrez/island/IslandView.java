package com.enrez.island;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.animation.DecelerateInterpolator;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

public class IslandView extends LinearLayout {
    public interface ResizeListener {
        void resize(int width, int height);
    }

    private static final int WHITE = 0xFFFFFFFF;
    private static final int DIM = 0xFFB0B0B8;
    private static final int ACCENT = 0xFFB388FF;

    private final int collapsedWidth;
    private final int collapsedHeight;
    private final int expandedWidth;
    private final int expandedHeight;

    private final View dot;
    private final ImageView icon;
    private final LinearLayout textBox;
    private final TextView title;
    private final TextView subtitle;
    private final TextView meta;
    private final ImageView action;

    private ResizeListener resizeListener;
    private Runnable hideListener;
    private Runnable clickAction;
    private Runnable musicToggle;
    private ValueAnimator animator;

    private boolean musicMode;
    private String mode = "idle";
    private String lastProfile = "";
    private int lastTemp = -1;
    private int lastBattery = -1;
    private boolean lastCharging;

    public IslandView(Context context) {
        super(context);
        int screen = getResources().getDisplayMetrics().widthPixels;
        collapsedWidth = dp(56);
        collapsedHeight = dp(28);
        expandedWidth = Math.min(screen - dp(32), dp(360));
        expandedHeight = dp(64);

        setOrientation(HORIZONTAL);
        setGravity(Gravity.CENTER_VERTICAL);
        setPadding(dp(12), 0, dp(12), 0);
        setClickable(true);
        setLongClickable(true);
        setElevation(dp(10));

        GradientDrawable background = new GradientDrawable();
        background.setColor(Color.BLACK);
        background.setCornerRadius(dp(24));
        background.setStroke(dp(1), 0x33FFFFFF);
        setBackground(background);

        dot = new View(context);
        GradientDrawable dotBg = new GradientDrawable();
        dotBg.setShape(GradientDrawable.OVAL);
        dotBg.setColor(ACCENT);
        dot.setBackground(dotBg);
        addView(dot, new LayoutParams(dp(8), dp(8)));

        icon = new ImageView(context);
        icon.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        icon.setVisibility(GONE);
        addView(icon, new LayoutParams(dp(28), dp(28)));

        textBox = new LinearLayout(context);
        textBox.setOrientation(VERTICAL);
        textBox.setPadding(dp(10), 0, dp(6), 0);
        textBox.setVisibility(GONE);
        title = text(13, WHITE, true);
        subtitle = text(10, DIM, false);
        textBox.addView(title);
        textBox.addView(subtitle);
        addView(textBox, new LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f));

        meta = text(10, ACCENT, false);
        meta.setVisibility(GONE);
        addView(meta);

        action = new ImageView(context);
        action.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        action.setPadding(dp(4), dp(4), dp(4), dp(4));
        action.setVisibility(GONE);
        action.setOnClickListener(v -> {
            if (musicToggle != null) {
                musicToggle.run();
            }
        });
        addView(action, new LayoutParams(dp(30), dp(30)));

        setOnClickListener(v -> {
            if (clickAction != null) {
                clickAction.run();
            } else {
                showStatus(lastProfile, lastTemp, lastBattery, lastCharging);
            }
        });
        setOnLongClickListener(v -> {
            if (hideListener != null) {
                hideListener.run();
            }
            return true;
        });
    }

    private TextView text(int size, int color, boolean bold) {
        TextView view = new TextView(getContext());
        view.setTextSize(TypedValue.COMPLEX_UNIT_SP, size);
        view.setTextColor(color);
        view.setSingleLine(true);
        view.setEllipsize(TextUtils.TruncateAt.END);
        if (bold) {
            view.setTypeface(Typeface.DEFAULT_BOLD);
        }
        return view;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    public void setResizeListener(ResizeListener listener) {
        resizeListener = listener;
    }

    public void setOnHideListener(Runnable listener) {
        hideListener = listener;
    }

    public void setOnMusicToggle(Runnable listener) {
        musicToggle = listener;
    }

    public boolean isMusicMode() {
        return musicMode;
    }

    public void setCollapsed(boolean animate) {
        dot.setVisibility(VISIBLE);
        icon.setVisibility(GONE);
        textBox.setVisibility(GONE);
        meta.setVisibility(GONE);
        action.setVisibility(GONE);
        musicMode = false;
        mode = "idle";
        clickAction = null;
        resize(collapsedWidth, collapsedHeight, animate);
    }

    private void expand(int width, int height, boolean animate) {
        dot.setVisibility(GONE);
        icon.setVisibility(VISIBLE);
        textBox.setVisibility(VISIBLE);
        resize(width, height, animate);
    }

    private void resize(int width, int height, boolean animate) {
        if (!animate) {
            if (resizeListener != null) {
                resizeListener.resize(width, height);
            }
            return;
        }
        int currentWidth = getWidth() > 0 ? getWidth() : collapsedWidth;
        int currentHeight = getHeight() > 0 ? getHeight() : collapsedHeight;
        if (animator != null) {
            animator.cancel();
        }
        animator = ValueAnimator.ofFloat(0f, 1f);
        animator.setDuration(220L);
        animator.setInterpolator(new DecelerateInterpolator());
        animator.addUpdateListener(a -> {
            float f = a.getAnimatedFraction();
            int w = Math.round(currentWidth + (width - currentWidth) * f);
            int h = Math.round(currentHeight + (height - currentHeight) * f);
            if (resizeListener != null) {
                resizeListener.resize(w, h);
            }
        });
        animator.start();
    }

    public void showNotification(Drawable drawable, String textTitle, String textSubtitle, Runnable click) {
        setContent(drawable, textTitle, textSubtitle, "", false, null);
        clickAction = click;
        musicMode = false;
        mode = "notification";
        expand(expandedWidth, expandedHeight, true);
    }

    public void showCharging(int level) {
        Drawable drawable = getResources().getDrawable(android.R.drawable.ic_lock_idle_charging, getContext().getTheme());
        setContent(drawable, "Charging", level >= 0 ? level + "%" : "", "", false, null);
        clickAction = () -> setCollapsed(true);
        musicMode = false;
        mode = "charging";
        expand(expandedWidth, expandedHeight, true);
    }

    public void showMusic(Drawable drawable, String textTitle, String textSubtitle, boolean playing, Runnable toggle) {
        setContent(drawable, textTitle, textSubtitle, "", true, toggle);
        clickAction = toggle;
        musicMode = true;
        mode = "music";
        expand(expandedWidth, expandedHeight, true);
    }

    public void showStatus(String profile, int temp, int battery, boolean charging) {
        String name = profile == null || profile.isEmpty() ? "EnreZ" : profile;
        StringBuilder detail = new StringBuilder();
        if (temp > 0) {
            detail.append(temp).append("°C");
        }
        if (battery >= 0) {
            if (detail.length() > 0) {
                detail.append(" · ");
            }
            detail.append(battery).append('%');
        }
        Drawable drawable = getResources().getDrawable(R.drawable.ic_island, getContext().getTheme());
        setContent(drawable, name, detail.toString(), charging ? "charging" : "tap to hide", false, null);
        clickAction = () -> setCollapsed(true);
        musicMode = false;
        mode = "status";
        expand(expandedWidth, expandedHeight, true);
    }

    private void setContent(Drawable drawable, String textTitle, String textSubtitle, String textMeta,
                            boolean showAction, Runnable toggle) {
        icon.setImageDrawable(drawable);
        title.setText(textTitle == null ? "" : textTitle);
        subtitle.setText(textSubtitle == null ? "" : textSubtitle);
        meta.setText(textMeta == null ? "" : textMeta);
        meta.setVisibility(textMeta == null || textMeta.isEmpty() ? GONE : VISIBLE);
        if (showAction) {
            action.setVisibility(VISIBLE);
            action.setImageResource(android.R.drawable.ic_media_pause);
            musicToggle = toggle;
        } else {
            action.setVisibility(GONE);
            musicToggle = null;
        }
    }

    public void setMusicPlaying(boolean playing) {
        action.setImageResource(playing ? android.R.drawable.ic_media_pause : android.R.drawable.ic_media_play);
    }

    public void setStatus(StatusReader.Status status) {
        lastProfile = status.profile == null ? "" : status.profile;
        lastTemp = status.temp;
        lastBattery = status.battery;
        lastCharging = status.charging;
        int color = ACCENT;
        switch (lastProfile) {
            case "performance":
                color = 0xFFFF5252;
                break;
            case "battery":
                color = 0xFF69F0AE;
                break;
            case "balanced":
                color = 0xFF40C4FF;
                break;
            case "gaming":
                color = 0xFFFFAB40;
                break;
            default:
                break;
        }
        GradientDrawable dotBg = new GradientDrawable();
        dotBg.setShape(GradientDrawable.OVAL);
        dotBg.setColor(color);
        dot.setBackground(dotBg);
        if ("idle".equals(mode)) {
            meta.setText("");
            meta.setVisibility(GONE);
        }
    }

    public String getMode() {
        return mode;
    }

    @Override
    protected void onDetachedFromWindow() {
        if (animator != null) {
            animator.cancel();
        }
        super.onDetachedFromWindow();
    }
}
