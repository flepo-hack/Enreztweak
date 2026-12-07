package com.enrez.island;

import android.animation.Animator;
import android.animation.AnimatorListenerAdapter;
import android.animation.ValueAnimator;
import android.content.Context;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.graphics.Typeface;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.GradientDrawable;
import android.text.TextUtils;
import android.util.TypedValue;
import android.view.Gravity;
import android.view.View;
import android.view.animation.OvershootInterpolator;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ProgressBar;
import android.widget.TextView;

/**
 * Apple-like Dynamic Island surface: a black pill that expands into a rounded
 * card. It is an independent Android implementation, not Apple code.
 */
public class IslandView extends FrameLayout {
    public interface ResizeListener {
        void resize(int width, int height);
    }

    private static final int WHITE = 0xFFFFFFFF;
    private static final int DIM = 0xFFB8B8C0;
    private static final int ACCENT = 0xFFB388FF;

    private final int collapsedWidth;
    private final int collapsedHeight;
    private final int collapsedRadius;
    private final int expandedWidth;
    private final int expandedHeight;
    private final int expandedRadius;

    private final LinearLayout content;
    private final View camera;
    private final ImageView icon;
    private final LinearLayout textBox;
    private final TextView title;
    private final TextView subtitle;
    private final ImageView action;
    private final TextView irisButton;
    private final ProgressBar progress;
    private final GradientDrawable background;

    private ResizeListener resizeListener;
    private Runnable hideListener;
    private Runnable clickAction;
    private Runnable musicToggle;
    private Runnable irisListener;
    private ValueAnimator animator;

    private boolean musicMode;
    private String mode = "idle";
    private String lastProfile = "";
    private int lastTemp = -1;
    private int lastBattery = -1;
    private boolean lastCharging;
    private int currentRadius;

    public IslandView(Context context) {
        super(context);
        int screen = getResources().getDisplayMetrics().widthPixels;
        collapsedWidth = dp(124);
        collapsedHeight = dp(36);
        collapsedRadius = dp(18);
        expandedWidth = Math.min(screen - dp(24), dp(372));
        expandedHeight = dp(78);
        expandedRadius = dp(34);
        currentRadius = collapsedRadius;

        setClickable(true);
        setLongClickable(true);
        setElevation(dp(12));
        setClipToOutline(true);

        background = new GradientDrawable();
        background.setColor(Color.BLACK);
        background.setCornerRadius(collapsedRadius);
        background.setStroke(dp(1), 0x22FFFFFF);
        setBackground(background);

        content = new LinearLayout(context);
        content.setOrientation(LinearLayout.HORIZONTAL);
        content.setGravity(Gravity.CENTER_VERTICAL | Gravity.END);
        content.setPadding(dp(14), 0, dp(12), 0);
        addView(content, new FrameLayout.LayoutParams(
                LayoutParams.MATCH_PARENT, LayoutParams.MATCH_PARENT));

        camera = new View(context);
        GradientDrawable cameraBg = new GradientDrawable();
        cameraBg.setShape(GradientDrawable.OVAL);
        cameraBg.setColor(0xFF141416);
        cameraBg.setStroke(dp(1), 0x44FFFFFF);
        camera.setBackground(cameraBg);
        LinearLayout.LayoutParams cameraParams = new LinearLayout.LayoutParams(dp(8), dp(8));
        cameraParams.leftMargin = dp(6);
        content.addView(camera, cameraParams);

        icon = new ImageView(context);
        icon.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        icon.setVisibility(GONE);
        content.addView(icon, new LinearLayout.LayoutParams(dp(36), dp(36)));

        textBox = new LinearLayout(context);
        textBox.setOrientation(LinearLayout.VERTICAL);
        textBox.setPadding(dp(11), 0, dp(6), 0);
        textBox.setVisibility(GONE);
        title = text(15, WHITE, true);
        subtitle = text(12, DIM, false);
        textBox.addView(title);
        textBox.addView(subtitle);
        content.addView(textBox, new LinearLayout.LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f));

        action = new ImageView(context);
        action.setScaleType(ImageView.ScaleType.CENTER_INSIDE);
        action.setPadding(dp(5), dp(5), dp(5), dp(5));
        action.setVisibility(GONE);
        action.setOnClickListener(v -> {
            if (musicToggle != null) {
                musicToggle.run();
            }
        });
        content.addView(action, new LinearLayout.LayoutParams(dp(34), dp(34)));

        irisButton = new TextView(context);
        irisButton.setText("Iris");
        irisButton.setTextSize(TypedValue.COMPLEX_UNIT_SP, 11);
        irisButton.setTextColor(WHITE);
        irisButton.setTypeface(Typeface.create("sans-serif", Typeface.BOLD));
        irisButton.setGravity(Gravity.CENTER);
        irisButton.setPadding(dp(10), 0, dp(10), 0);
        GradientDrawable irisBg = new GradientDrawable();
        irisBg.setColor(0x33B388FF);
        irisBg.setCornerRadius(dp(14));
        irisBg.setStroke(dp(1), 0x66B388FF);
        irisButton.setBackground(irisBg);
        irisButton.setVisibility(GONE);
        irisButton.setOnClickListener(v -> {
            if (irisListener != null) {
                irisListener.run();
            }
        });
        LinearLayout.LayoutParams irisParams = new LinearLayout.LayoutParams(
                LayoutParams.WRAP_CONTENT, dp(28));
        irisParams.leftMargin = dp(6);
        content.addView(irisButton, irisParams);

        progress = new ProgressBar(context, null, android.R.attr.progressBarStyleHorizontal);
        progress.setMax(1000);
        progress.setProgress(0);
        progress.setVisibility(GONE);
        progress.setProgressTintList(ColorStateList.valueOf(ACCENT));
        progress.setProgressBackgroundTintList(ColorStateList.valueOf(0x33FFFFFF));
        FrameLayout.LayoutParams progressParams = new FrameLayout.LayoutParams(
                LayoutParams.MATCH_PARENT, dp(2));
        progressParams.gravity = Gravity.BOTTOM;
        progressParams.bottomMargin = dp(7);
        progressParams.leftMargin = dp(18);
        progressParams.rightMargin = dp(18);
        addView(progress, progressParams);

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
        view.setTypeface(Typeface.create("sans-serif", bold ? Typeface.BOLD : Typeface.NORMAL));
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

    public void setOnIrisListener(Runnable listener) {
        irisListener = listener;
    }

    public boolean isMusicMode() {
        return musicMode;
    }

    public void setCollapsed(boolean animate) {
        camera.setVisibility(VISIBLE);
        icon.setVisibility(GONE);
        textBox.setVisibility(GONE);
        action.setVisibility(GONE);
        irisButton.setVisibility(GONE);
        progress.setVisibility(GONE);
        content.setGravity(Gravity.CENTER_VERTICAL | Gravity.END);
        musicMode = false;
        mode = "idle";
        clickAction = null;
        resize(collapsedWidth, collapsedHeight, collapsedRadius, animate);
    }

    private void expand(int width, int height, int radius, boolean animate) {
        camera.setVisibility(GONE);
        icon.setVisibility(VISIBLE);
        textBox.setVisibility(VISIBLE);
        content.setGravity(Gravity.CENTER_VERTICAL | Gravity.START);
        resize(width, height, radius, animate);
    }

    private void resize(int width, int height, int radius, boolean animate) {
        if (!animate) {
            currentRadius = radius;
            setCornerRadius(radius);
            if (resizeListener != null) {
                resizeListener.resize(width, height);
            }
            return;
        }
        int currentWidth = getWidth() > 0 ? getWidth() : collapsedWidth;
        int currentHeight = getHeight() > 0 ? getHeight() : collapsedHeight;
        int startRadius = currentRadius;
        if (animator != null) {
            animator.cancel();
        }
        animator = ValueAnimator.ofFloat(0f, 1f);
        animator.setDuration(320L);
        animator.setInterpolator(new OvershootInterpolator(0.65f));
        animator.addUpdateListener(a -> {
            float f = a.getAnimatedFraction();
            int w = Math.max(1, Math.round(currentWidth + (width - currentWidth) * f));
            int h = Math.max(1, Math.round(currentHeight + (height - currentHeight) * f));
            int r = Math.round(startRadius + (radius - startRadius) * f);
            currentRadius = r;
            setCornerRadius(r);
            if (resizeListener != null) {
                resizeListener.resize(w, h);
            }
        });
        animator.addListener(new AnimatorListenerAdapter() {
            @Override
            public void onAnimationEnd(Animator animation) {
                currentRadius = radius;
                setCornerRadius(radius);
            }
        });
        animator.start();
    }

    private void setCornerRadius(int radius) {
        background.setCornerRadius(Math.max(0, radius));
        invalidate();
    }

    public void showNotification(Drawable drawable, String textTitle, String textSubtitle,
                                 int progressValue, int progressMax, Runnable click) {
        setContent(drawable, textTitle, textSubtitle, false, null);
        if (progressMax > 0 && progressValue >= 0) {
            setProgress(progressValue, progressMax);
        } else {
            progress.setVisibility(GONE);
        }
        clickAction = click != null ? click : () -> setCollapsed(true);
        musicMode = false;
        mode = "notification";
        expand(expandedWidth, expandedHeight, expandedRadius, true);
    }

    public void showCharging(int level) {
        Drawable drawable = getResources().getDrawable(
                android.R.drawable.ic_lock_idle_charging, getContext().getTheme());
        setContent(drawable, "Charging", level >= 0 ? level + "%" : "", false, null);
        if (level >= 0) {
            setProgress(level, 100);
        } else {
            progress.setVisibility(GONE);
        }
        clickAction = () -> setCollapsed(true);
        musicMode = false;
        mode = "charging";
        expand(expandedWidth, expandedHeight, expandedRadius, true);
    }

    public void showMusic(Drawable drawable, String textTitle, String textSubtitle,
                          boolean playing, Runnable toggle) {
        setContent(drawable, textTitle, textSubtitle, true, toggle);
        progress.setVisibility(GONE);
        clickAction = toggle;
        musicMode = true;
        mode = "music";
        setMusicPlaying(playing);
        expand(expandedWidth, expandedHeight, expandedRadius, true);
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
        if (charging) {
            if (detail.length() > 0) {
                detail.append(" · ");
            }
            detail.append("charging");
        }
        Drawable drawable = getResources().getDrawable(R.drawable.ic_island, getContext().getTheme());
        setContent(drawable, name, detail.toString(), false, null);
        irisButton.setVisibility(VISIBLE);
        progress.setVisibility(GONE);
        clickAction = () -> setCollapsed(true);
        musicMode = false;
        mode = "status";
        expand(expandedWidth, expandedHeight, expandedRadius, true);
    }

    private void setContent(Drawable drawable, String textTitle, String textSubtitle,
                            boolean showAction, Runnable toggle) {
        icon.setImageDrawable(drawable);
        title.setText(textTitle == null ? "" : textTitle);
        subtitle.setText(textSubtitle == null ? "" : textSubtitle);
        if (showAction) {
            action.setVisibility(VISIBLE);
            action.setImageResource(android.R.drawable.ic_media_pause);
            musicToggle = toggle;
        } else {
            action.setVisibility(GONE);
            musicToggle = null;
        }
        irisButton.setVisibility(GONE);
    }

    private void setProgress(int value, int max) {
        if (max <= 0) {
            progress.setVisibility(GONE);
            return;
        }
        progress.setMax(max);
        progress.setProgress(Math.max(0, Math.min(max, value)));
        progress.setVisibility(VISIBLE);
    }

    public void setMusicPlaying(boolean playing) {
        action.setImageResource(playing
                ? android.R.drawable.ic_media_pause
                : android.R.drawable.ic_media_play);
    }

    public void setMusicProgress(long position, long duration) {
        if (duration <= 0) {
            progress.setVisibility(GONE);
            return;
        }
        progress.setMax(1000);
        int value = (int) Math.max(0, Math.min(1000, position * 1000 / duration));
        progress.setProgress(value);
        progress.setVisibility(VISIBLE);
    }

    public void setNotificationProgress(int value, int max) {
        if (max > 0 && value >= 0) {
            setProgress(value, max);
        } else {
            progress.setVisibility(GONE);
        }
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
        GradientDrawable cameraBg = new GradientDrawable();
        cameraBg.setShape(GradientDrawable.OVAL);
        cameraBg.setColor(0xFF141416);
        cameraBg.setStroke(dp(1), (color & 0x00FFFFFF) | 0x99000000);
        camera.setBackground(cameraBg);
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
