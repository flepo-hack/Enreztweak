package com.enrez.island;

import android.content.Context;
import android.content.Intent;
import android.content.IntentFilter;
import android.os.BatteryManager;

import java.io.BufferedReader;
import java.io.File;
import java.io.FileReader;
import java.util.Locale;

public final class StatusReader {
    public static final class Status {
        public int battery = -1;
        public boolean charging;
        public int temp = -1;
        public String profile = "";
        public String state = "";
        public int cap = -1;
        public String game = "";
    }

    private StatusReader() {
    }

    public static Status read(Context context) {
        Status status = new Status();
        Intent battery = context.registerReceiver(null, new IntentFilter(Intent.ACTION_BATTERY_CHANGED));
        if (battery != null) {
            status.battery = battery.getIntExtra(BatteryManager.EXTRA_LEVEL, -1);
            int state = battery.getIntExtra(BatteryManager.EXTRA_STATUS, -1);
            status.charging = state == BatteryManager.BATTERY_STATUS_CHARGING
                    || state == BatteryManager.BATTERY_STATUS_FULL;
        }

        File file = new File(context.getExternalFilesDir(null), "status");
        if (!file.canRead()) {
            file = new File("/data/local/tmp/enreztweak_public");
        }
        if (file.canRead()) {
            readKeyValues(file, status);
        }
        if (status.temp <= 0) {
            status.temp = readThermal();
        }
        return status;
    }

    private static void readKeyValues(File file, Status status) {
        try (BufferedReader reader = new BufferedReader(new FileReader(file))) {
            String line;
            while ((line = reader.readLine()) != null) {
                int eq = line.indexOf('=');
                if (eq <= 0) {
                    continue;
                }
                String key = line.substring(0, eq).trim();
                String value = line.substring(eq + 1).trim();
                switch (key) {
                    case "profile":
                        status.profile = value;
                        break;
                    case "state":
                        status.state = value;
                        break;
                    case "cap":
                        status.cap = parseInt(value, -1);
                        break;
                    case "temp":
                        status.temp = parseInt(value, -1);
                        break;
                    case "battery":
                        if (status.battery < 0) {
                            status.battery = parseInt(value, -1);
                        }
                        break;
                    case "charging":
                        status.charging = "1".equals(value) || "yes".equalsIgnoreCase(value);
                        break;
                    case "game":
                        status.game = value;
                        break;
                    default:
                        break;
                }
            }
        } catch (Exception ignored) {
        }
    }

    private static int readThermal() {
        int max = -1;
        File dir = new File("/sys/class/thermal");
        File[] zones = dir.listFiles();
        if (zones == null) {
            return max;
        }
        for (File zone : zones) {
            if (!zone.getName().startsWith("thermal_zone")) {
                continue;
            }
            try (BufferedReader reader = new BufferedReader(new FileReader(new File(zone, "temp")))) {
                String line = reader.readLine();
                if (line == null) {
                    continue;
                }
                int value = Integer.parseInt(line.trim());
                if (value > 1000) {
                    value /= 1000;
                }
                if (value > -40 && value < 150) {
                    max = Math.max(max, value);
                }
            } catch (Exception ignored) {
            }
        }
        return max;
    }

    private static int parseInt(String value, int fallback) {
        try {
            return Integer.parseInt(value.trim());
        } catch (Exception e) {
            return fallback;
        }
    }

    public static String label(Status status) {
        StringBuilder out = new StringBuilder();
        if (status.profile != null && !status.profile.isEmpty()) {
            out.append(status.profile);
        }
        if (status.temp > 0) {
            if (out.length() > 0) {
                out.append(" · ");
            }
            out.append(status.temp).append("°C");
        }
        if (status.battery >= 0) {
            if (out.length() > 0) {
                out.append(" · ");
            }
            out.append(status.battery).append('%');
        }
        return out.length() == 0 ? "EnreZ" : out.toString();
    }

    public static String batteryLabel(Status status) {
        if (status.battery < 0) {
            return "";
        }
        return String.format(Locale.US, "%d%%", status.battery);
    }
}
