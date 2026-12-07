package com.enrez.island;

import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.app.Service;
import android.content.BroadcastReceiver;
import android.content.ComponentName;
import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.graphics.Bitmap;
import android.graphics.PixelFormat;
import android.graphics.drawable.BitmapDrawable;
import android.graphics.drawable.Drawable;
import android.media.MediaMetadata;
import android.media.session.MediaController;
import android.media.session.MediaSessionManager;
import android.media.session.PlaybackState;
import android.os.Build;
import android.os.Handler;
import android.os.IBinder;
import android.os.Looper;
import android.provider.Settings;
import android.view.Gravity;
import android.view.WindowManager;

import java.util.List;

public class IslandService extends Service {
    public static final String ACTION_START = "com.enrez.island.START";
    public static final String ACTION_HIDE = "com.enrez.island.HIDE";
    public static final String ACTION_REFRESH = "com.enrez.island.REFRESH";

    private static final String CHANNEL_ID = "enrez_island";
    private static final int NOTIFICATION_ID = 1;

    private static IslandService instance;

    private final Handler handler = new Handler(Looper.getMainLooper());
    private WindowManager windowManager;
    private IslandView view;
    private WindowManager.LayoutParams params;
    private MediaSessionManager mediaSessionManager;
    private BroadcastReceiver batteryReceiver;
    private BroadcastReceiver screenReceiver;
    private BroadcastReceiver hideReceiver;

    private boolean lastCharging;
    private int lastLevel = -1;
    private String lastMusicKey = "";

    private final Runnable refreshRunnable = new Runnable() {
        @Override
        public void run() {
            refresh();
            long delay = view != null && view.isMusicMode() ? 2000L : 5000L;
            handler.postDelayed(this, delay);
        }
    };

    public static IslandService get() {
        return instance;
    }

    public static boolean isRunning() {
        return instance != null;
    }

    @Override
    public void onCreate() {
        super.onCreate();
        instance = this;
        createChannel();
        startForeground(NOTIFICATION_ID, buildNotification());
        if (!Settings.canDrawOverlays(this)) {
            stopSelf();
            return;
        }
        windowManager = (WindowManager) getSystemService(WINDOW_SERVICE);
        mediaSessionManager = (MediaSessionManager) getSystemService(MEDIA_SESSION_SERVICE);
        addOverlay();
        registerReceivers();
        handler.post(refreshRunnable);
    }

    @Override
    public int onStartCommand(Intent intent, int flags, int startId) {
        if (intent != null && ACTION_START.equals(intent.getAction())) {
            Prefs.setEnabled(this, true);
            Prefs.setHideUntil(this, 0L);
        }
        if (intent != null && ACTION_HIDE.equals(intent.getAction())) {
            hideFor(5);
        }
        if (Prefs.isHidden(this)) {
            removeOverlay();
        } else {
            addOverlay();
        }
        refresh();
        return START_STICKY;
    }

    @Override
    public void onDestroy() {
        instance = null;
        handler.removeCallbacksAndMessages(null);
        removeOverlay();
        unregisterReceivers();
        super.onDestroy();
    }

    @Override
    public IBinder onBind(Intent intent) {
        return null;
    }

    private void createChannel() {
        NotificationManager manager = (NotificationManager) getSystemService(NOTIFICATION_SERVICE);
        NotificationChannel channel = new NotificationChannel(
                CHANNEL_ID,
                getString(R.string.channel_name),
                NotificationManager.IMPORTANCE_LOW);
        channel.setDescription(getString(R.string.channel_desc));
        channel.setShowBadge(false);
        channel.setSound(null, null);
        manager.createNotificationChannel(channel);
    }

    private Notification buildNotification() {
        Intent open = new Intent(this, MainActivity.class);
        PendingIntent pending = PendingIntent.getActivity(
                this, 0, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        return new Notification.Builder(this, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_island)
                .setContentTitle(getString(R.string.service_title))
                .setContentText(getString(R.string.service_text))
                .setContentIntent(pending)
                .setOngoing(true)
                .setShowWhen(false)
                .setCategory(Notification.CATEGORY_SERVICE)
                .setPriority(Notification.PRIORITY_LOW)
                .build();
    }

    private void addOverlay() {
        if (view != null || !Settings.canDrawOverlays(this) || Prefs.isHidden(this)) {
            return;
        }
        view = new IslandView(this);
        view.setResizeListener(this::resize);
        view.setOnHideListener(() -> hideFor(5));
        view.setOnMusicToggle(this::toggleMusic);
        view.setOnIrisListener(this::openIris);
        params = new WindowManager.LayoutParams(
                dp(124), dp(36),
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE
                        | WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
                        | WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN
                        | WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
                PixelFormat.TRANSLUCENT);
        params.gravity = Gravity.TOP | Gravity.CENTER_HORIZONTAL;
        params.y = dp(10);
        params.setTitle("EnreZ Island");
        if (Build.VERSION.SDK_INT >= 28) {
            params.layoutInDisplayCutoutMode =
                    WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES;
        }
        try {
            windowManager.addView(view, params);
        } catch (Exception e) {
            view = null;
            return;
        }
        view.setStatus(StatusReader.read(this));
        view.setCollapsed(false);
    }

    private void removeOverlay() {
        if (view != null && windowManager != null) {
            try {
                windowManager.removeView(view);
            } catch (Exception ignored) {
            }
        }
        view = null;
    }

    private void resize(int width, int height) {
        if (view == null || params == null || windowManager == null) {
            return;
        }
        params.width = Math.max(dp(90), width);
        params.height = Math.max(dp(30), height);
        try {
            windowManager.updateViewLayout(view, params);
        } catch (Exception ignored) {
        }
    }

    private int dp(int value) {
        return Math.round(value * getResources().getDisplayMetrics().density);
    }

    private void registerReceivers() {
        batteryReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                int level = intent.getIntExtra("level", -1);
                int status = intent.getIntExtra("status", -1);
                boolean charging = status == android.os.BatteryManager.BATTERY_STATUS_CHARGING
                        || status == android.os.BatteryManager.BATTERY_STATUS_FULL;
                onBattery(level, charging);
            }
        };
        registerReceiver(batteryReceiver, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));

        screenReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                if (view == null) {
                    return;
                }
                if (Intent.ACTION_SCREEN_OFF.equals(intent.getAction())) {
                    view.setCollapsed(true);
                } else if (Intent.ACTION_SCREEN_ON.equals(intent.getAction()) && !Prefs.isHidden(IslandService.this)) {
                    view.setCollapsed(true);
                }
            }
        };
        IntentFilter screenFilter = new IntentFilter();
        screenFilter.addAction(Intent.ACTION_SCREEN_ON);
        screenFilter.addAction(Intent.ACTION_SCREEN_OFF);
        registerReceiver(screenReceiver, screenFilter);

        hideReceiver = new BroadcastReceiver() {
            @Override
            public void onReceive(Context context, Intent intent) {
                hideFor(5);
            }
        };
        IntentFilter hideFilter = new IntentFilter(ACTION_HIDE);
        if (Build.VERSION.SDK_INT >= 33) {
            registerReceiver(hideReceiver, hideFilter, Context.RECEIVER_NOT_EXPORTED);
        } else {
            registerReceiver(hideReceiver, hideFilter);
        }
    }

    private void unregisterReceivers() {
        for (BroadcastReceiver receiver : new BroadcastReceiver[]{batteryReceiver, screenReceiver, hideReceiver}) {
            if (receiver != null) {
                try {
                    unregisterReceiver(receiver);
                } catch (Exception ignored) {
                }
            }
        }
        batteryReceiver = null;
        screenReceiver = null;
        hideReceiver = null;
    }

    private void onBattery(int level, boolean charging) {
        boolean wasCharging = lastCharging;
        boolean started = charging && !wasCharging;
        boolean changed = level != lastLevel && level % 5 == 0;
        lastLevel = level;
        lastCharging = charging;
        if (view == null) {
            return;
        }
        if (charging && Prefs.showBattery(this) && (started || changed)) {
            view.showCharging(level);
            collapseLater(3500L);
        } else if (!charging && wasCharging) {
            view.setCollapsed(true);
        }
    }

    public void showNotification(String pkg, String title, String text, PendingIntent pending,
                                 int progress, int progressMax) {
        if (view == null || Prefs.isHidden(this) || !Prefs.showNotifications(this)) {
            return;
        }
        Drawable icon = null;
        try {
            icon = getPackageManager().getApplicationIcon(pkg);
        } catch (Exception ignored) {
        }
        if (icon == null) {
            icon = getResources().getDrawable(R.drawable.ic_island, getTheme());
        }
        final PendingIntent target = pending;
        Runnable click = target == null ? null : () -> {
            try {
                target.send();
            } catch (Exception ignored) {
            }
        };
        view.showNotification(icon, title == null ? pkg : title, text == null ? "" : text,
                progress, progressMax, click);
        collapseLater(4500L);
    }

    public void onListenerConnected() {
        updateMusic();
        refresh();
    }

    public void updateMusic() {
        if (view == null || !Prefs.showMusic(this) || Prefs.isHidden(this)) {
            return;
        }
        MediaController controller = currentController();
        if (controller == null) {
            if (view.isMusicMode()) {
                view.setCollapsed(true);
            }
            return;
        }
        MediaMetadata metadata = controller.getMetadata();
        PlaybackState playback = controller.getPlaybackState();
        if (metadata == null || playback == null) {
            return;
        }
        String title = text(metadata.getText(MediaMetadata.METADATA_KEY_TITLE));
        String artist = text(metadata.getText(MediaMetadata.METADATA_KEY_ARTIST));
        if (title == null) {
            return;
        }
        boolean playing = playback.getState() == PlaybackState.STATE_PLAYING;
        long duration = metadata.getLong(MediaMetadata.METADATA_KEY_DURATION);
        long position = playback.getPosition();
        String key = title + "|" + artist + "|" + playing;
        if (key.equals(lastMusicKey) && view.isMusicMode()) {
            view.setMusicPlaying(playing);
            view.setMusicProgress(position, duration);
            return;
        }
        if (key.equals(lastMusicKey) && !view.isMusicMode()) {
            return;
        }
        lastMusicKey = key;
        Drawable icon = null;
        Bitmap art = metadata.getBitmap(MediaMetadata.METADATA_KEY_ALBUM_ART);
        if (art == null) {
            art = metadata.getBitmap(MediaMetadata.METADATA_KEY_ART);
        }
        if (art != null) {
            icon = new BitmapDrawable(getResources(), art);
        } else {
            icon = getResources().getDrawable(android.R.drawable.ic_media_play, getTheme());
        }
        view.showMusic(icon, title, artist == null ? "" : artist, playing, this::toggleMusic);
        view.setMusicPlaying(playing);
        view.setMusicProgress(position, duration);
        collapseLater(6000L);
    }

    private void openIris() {
        try {
            Intent intent = new Intent(this, IrisActivity.class);
            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            startActivity(intent);
        } catch (Exception ignored) {
        }
        if (view != null) {
            view.setCollapsed(true);
        }
    }

    private void toggleMusic() {
        MediaController controller = currentController();
        if (controller == null) {
            return;
        }
        PlaybackState state = controller.getPlaybackState();
        if (state != null && state.getState() == PlaybackState.STATE_PLAYING) {
            controller.getTransportControls().pause();
        } else {
            controller.getTransportControls().play();
        }
        handler.postDelayed(this::updateMusic, 400L);
    }

    private MediaController currentController() {
        if (mediaSessionManager == null) {
            return null;
        }
        try {
            List<MediaController> controllers = mediaSessionManager.getActiveSessions(
                    new ComponentName(this, IslandNotificationListener.class));
            for (MediaController controller : controllers) {
                if (controller.getPlaybackState() != null) {
                    return controller;
                }
            }
        } catch (Exception ignored) {
        }
        return null;
    }

    private void refresh() {
        if (!Prefs.enabled(this)) {
            stopSelf();
            return;
        }
        if (Prefs.isHidden(this)) {
            removeOverlay();
            return;
        }
        if (view == null) {
            addOverlay();
        }
        if (view != null) {
            StatusReader.Status status = StatusReader.read(this);
            if (!Prefs.showProfile(this)) {
                status.profile = "";
                status.temp = -1;
            }
            view.setStatus(status);
        }
        updateMusic();
    }

    private void collapseLater(long delayMs) {
        handler.postDelayed(() -> {
            if (view != null) {
                view.setCollapsed(true);
            }
        }, delayMs);
    }

    private void hideFor(int minutes) {
        Prefs.setHideUntil(this, System.currentTimeMillis() + minutes * 60000L);
        removeOverlay();
        handler.postDelayed(() -> {
            if (!Prefs.isHidden(this)) {
                addOverlay();
            }
        }, minutes * 60000L + 1000L);
    }

    private static String text(CharSequence value) {
        return value == null ? null : value.toString();
    }
}
