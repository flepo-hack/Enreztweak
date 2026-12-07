package com.enrez.island;

import android.app.Notification;
import android.os.Bundle;
import android.service.notification.NotificationListenerService;
import android.service.notification.StatusBarNotification;

public class IslandNotificationListener extends NotificationListenerService {
    @Override
    public void onListenerConnected() {
        IslandService service = IslandService.get();
        if (service != null) {
            service.onListenerConnected();
        }
    }

    @Override
    public void onNotificationPosted(StatusBarNotification sbn) {
        if (sbn == null || getPackageName().equals(sbn.getPackageName())) {
            return;
        }
        Notification notification = sbn.getNotification();
        if (notification == null) {
            return;
        }
        if ((notification.flags & Notification.FLAG_GROUP_SUMMARY) != 0) {
            return;
        }
        if (isMedia(notification)) {
            IslandService service = IslandService.get();
            if (service != null) {
                service.updateMusic();
            }
            return;
        }
        if (sbn.isOngoing() || !Prefs.showNotifications(this)) {
            return;
        }
        Bundle extras = notification.extras;
        if (extras == null) {
            return;
        }
        String title = text(extras.getCharSequence(Notification.EXTRA_TITLE));
        String body = text(extras.getCharSequence(Notification.EXTRA_BIG_TEXT));
        if (body == null || body.isEmpty()) {
            body = text(extras.getCharSequence(Notification.EXTRA_TEXT));
        }
        if ((title == null || title.isEmpty()) && (body == null || body.isEmpty())) {
            return;
        }
        int progress = extras.getInt(Notification.EXTRA_PROGRESS, -1);
        int progressMax = extras.getInt(Notification.EXTRA_PROGRESS_MAX, 0);
        IslandService service = IslandService.get();
        if (service != null) {
            service.showNotification(sbn.getPackageName(), title, body, notification.contentIntent,
                    progress, progressMax);
        }
    }

    private static boolean isMedia(Notification notification) {
        if (Notification.CATEGORY_TRANSPORT.equals(notification.category)) {
            return true;
        }
        return notification.extras != null
                && notification.extras.containsKey(Notification.EXTRA_MEDIA_SESSION);
    }

    private static String text(CharSequence value) {
        return value == null ? null : value.toString();
    }
}
