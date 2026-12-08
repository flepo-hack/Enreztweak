package com.enrez.island;

import android.content.Context;
import android.content.SharedPreferences;

public final class Prefs {
    private static final String FILE = "enrez_island";

    private Prefs() {
    }

    private static SharedPreferences get(Context context) {
        return context.getSharedPreferences(FILE, Context.MODE_PRIVATE);
    }

    public static boolean enabled(Context context) {
        return get(context).getBoolean("enabled", true);
    }

    public static void setEnabled(Context context, boolean value) {
        get(context).edit().putBoolean("enabled", value).apply();
    }

    public static boolean showNotifications(Context context) {
        return get(context).getBoolean("show_notifications", true);
    }

    public static boolean showMusic(Context context) {
        return get(context).getBoolean("show_music", true);
    }

    public static boolean showBattery(Context context) {
        return get(context).getBoolean("show_battery", true);
    }

    public static boolean showProfile(Context context) {
        return get(context).getBoolean("show_profile", true);
    }

    public static void set(Context context, String key, boolean value) {
        get(context).edit().putBoolean(key, value).apply();
    }

    public static long hideUntil(Context context) {
        return get(context).getLong("hide_until", 0L);
    }

    public static void setHideUntil(Context context, long value) {
        get(context).edit().putLong("hide_until", value).apply();
    }

    public static boolean isHidden(Context context) {
        return hideUntil(context) > System.currentTimeMillis();
    }
}
