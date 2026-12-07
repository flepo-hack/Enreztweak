package com.enrez.island;

import android.Manifest;
import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.content.res.ColorStateList;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.provider.Settings;
import android.view.View;
import android.widget.Button;
import android.widget.CheckBox;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

public class MainActivity extends Activity {
    private static final int REQ_NOTIFICATIONS = 10;
    private static final int BG = 0xFF0A0A0C;
    private static final int CARD = 0xFF17171C;
    private static final int WHITE = 0xFFFFFFFF;
    private static final int DIM = 0xFF9AA0A6;
    private static final int ACCENT = 0xFFB388FF;

    private TextView status;

    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        getWindow().setStatusBarColor(BG);
        getWindow().setNavigationBarColor(BG);

        ScrollView scroll = new ScrollView(this);
        scroll.setBackgroundColor(BG);
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(22), dp(28), dp(22), dp(32));
        scroll.addView(root);

        root.addView(text("EnreZ Island", 30, WHITE, true));
        root.addView(text("Built-in dynamic island for EnreZ Tweaks", 13, DIM, false), marginTop(4));
        root.addView(text("No ads. No network. Fully removable.", 12, ACCENT, false), marginTop(8));

        status = text("", 13, 0xFFE0E0E0, false);
        status.setBackgroundColor(CARD);
        status.setPadding(dp(14), dp(14), dp(14), dp(14));
        root.addView(status, marginTop(18));

        root.addView(button("1. Allow display over other apps", v -> openOverlay()), marginTop(18));
        root.addView(button("2. Enable notification access", v -> openListener()), marginTop(8));
        root.addView(button("Start island", v -> startIsland()), marginTop(18));
        root.addView(button("Stop island", v -> stopIsland()), marginTop(8));
        root.addView(button("Hide for 5 minutes", v -> hideForFive()), marginTop(8));
        root.addView(button("Open Iris AI", v -> startActivity(new Intent(this, IrisActivity.class))), marginTop(8));

        root.addView(text("What it shows", 15, WHITE, true), marginTop(24));
        root.addView(check("Notifications", Prefs.showNotifications(this), "show_notifications"), marginTop(8));
        root.addView(check("Music and media", Prefs.showMusic(this), "show_music"), marginTop(6));
        root.addView(check("Charging and battery", Prefs.showBattery(this), "show_battery"), marginTop(6));
        root.addView(check("Profile and temperature", Prefs.showProfile(this), "show_profile"), marginTop(6));

        root.addView(text("Tap the pill to expand. Tap Iris in the expanded card to ask a question. "
                + "Long-press the pill to hide for 5 minutes. The module removes the app and "
                + "its permissions from the Magisk Action menu.", 12, DIM, false), marginTop(18));
        root.addView(text("OnePlus Nord CE 3 Lite: this device has an IPS LCD, not OLED. "
                + "The OLED-like mode reduces white point and uses dark UI; it does not make the panel OLED.", 12, DIM, false), marginTop(10));

        setContentView(scroll);
    }

    @Override
    protected void onResume() {
        super.onResume();
        updateStatus();
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, String[] permissions, int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        updateStatus();
    }

    private void updateStatus() {
        boolean overlay = Settings.canDrawOverlays(this);
        boolean access = hasNotificationAccess();
        boolean running = IslandService.isRunning();
        StatusReader.Status value = StatusReader.read(this);
        status.setText("Overlay permission: " + (overlay ? "granted" : "missing") + "\n"
                + "Notification access: " + (access ? "granted" : "missing") + "\n"
                + "Service: " + (running ? "running" : "stopped") + "\n"
                + "Battery: " + (value.battery < 0 ? "?" : value.battery + "%")
                + (value.charging ? " (charging)" : "") + "\n"
                + "Profile: " + (value.profile == null || value.profile.isEmpty() ? "unknown" : value.profile)
                + (value.temp > 0 ? " · " + value.temp + "°C" : ""));
    }

    private boolean hasNotificationAccess() {
        String flat = Settings.Secure.getString(getContentResolver(), "enabled_notification_listeners");
        return flat != null && flat.contains(getPackageName());
    }

    private void openOverlay() {
        try {
            Intent intent = new Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + getPackageName()));
            startActivity(intent);
        } catch (ActivityNotFoundException e) {
            toast("Open Settings > Apps > Special access > Display over other apps");
        }
    }

    private void openListener() {
        try {
            startActivity(new Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS));
        } catch (ActivityNotFoundException e) {
            toast("Open Settings > Apps > Special access > Notification access");
        }
    }

    private void startIsland() {
        if (!Settings.canDrawOverlays(this)) {
            toast("Allow display over other apps first");
            openOverlay();
            return;
        }
        if (Build.VERSION.SDK_INT >= 33
                && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
            requestPermissions(new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQ_NOTIFICATIONS);
        }
        Prefs.setEnabled(this, true);
        Intent intent = new Intent(this, IslandService.class);
        if (Build.VERSION.SDK_INT >= 26) {
            startForegroundService(intent);
        } else {
            startService(intent);
        }
        toast("Island starting");
        updateStatus();
    }

    private void stopIsland() {
        Prefs.setEnabled(this, false);
        stopService(new Intent(this, IslandService.class));
        toast("Island stopped");
        updateStatus();
    }

    private void hideForFive() {
        Prefs.setHideUntil(this, System.currentTimeMillis() + 5 * 60000L);
        sendBroadcast(new Intent(IslandService.ACTION_HIDE).setPackage(getPackageName()));
        toast("Hidden for 5 minutes");
    }

    private TextView text(String value, int size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        view.setLineSpacing(dp(3), 1f);
        if (bold) {
            view.setTypeface(view.getTypeface(), android.graphics.Typeface.BOLD);
        }
        return view;
    }

    private Button button(String value, View.OnClickListener listener) {
        Button button = new Button(this);
        button.setText(value);
        button.setAllCaps(false);
        button.setTextColor(WHITE);
        button.setTextSize(14);
        button.setBackgroundTintList(ColorStateList.valueOf(CARD));
        button.setOnClickListener(listener);
        return button;
    }

    private CheckBox check(String value, boolean checked, String key) {
        CheckBox box = new CheckBox(this);
        box.setText(value);
        box.setTextColor(0xFFE0E0E0);
        box.setTextSize(14);
        box.setChecked(checked);
        box.setOnCheckedChangeListener((buttonView, isChecked) -> Prefs.set(this, key, isChecked));
        return box;
    }

    private LinearLayout.LayoutParams marginTop(int value) {
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT);
        params.topMargin = dp(value);
        return params;
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private void toast(String value) {
        Toast.makeText(this, value, Toast.LENGTH_SHORT).show();
    }
}
