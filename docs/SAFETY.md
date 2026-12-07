# Safety and recovery

EnreZ Tweaks changes kernel and framework settings. That is the point, and it
also means you should know how to undo everything before you start.

## Before flashing

1. Make a full backup (TWRP, Swift Backup, or your ROM's own tool).
2. Know how to reach Magisk Safe Mode on your device: hold **Volume Down**
   during boot, before the boot animation.
3. Keep a copy of your stock `boot.img` if you use a patched-boot root method.
4. Do not stack performance modules. Run `et report` and read the conflicts
   section. Encore, FDE, thermal disablers and governor changers write the same
   sysfs nodes.

## What the module writes

| Target | Written values | Restored by |
|---|---|---|
| `/sys/devices/system/cpu/**/cpufreq/*` | governor, min/max freq, a few governor tunables | `et restore` |
| `/sys/class/kgsl/kgsl-3d0/**` | devfreq governor, min/max freq, pwrlevels, force_clk_on, bus_split, idle_timer | `et restore` |
| `/sys/class/devfreq/*gpu*` | min/max freq, governor | `et restore` |
| `/proc/gpufreq*` (MediaTek) | OPP index / frequency | `et restore` |
| `/proc/sys/vm/*` | swappiness, dirty ratios, vfs_cache_pressure, min_free_kbytes, extra_free_kbytes, watermark_scale_factor, page-cluster | `et restore` |
| `settings global` | adaptive battery, Wi-Fi/BT scan, app standby | `et restore` |
| `/data/adb/modules/enreztweak/system/fonts/*` | opt-in font/emoji overlay | `et font restore`, `et emoji off` |
| `debug.hwui.renderer` (opt-in) | `skiavk` | `et vulkan off` + reboot |

Every original value is stored under
`/data/adb/enreztweak/state/` before it is overwritten.

## Recovery ladder

### 1. Restore from the Magisk Action button

Open **Magisk → EnreZ Tweaks → Action → 13) Restore stock values and stop**.
This stops the daemon, restores every snapshot and disables tuning. It does not
reboot. The same restore is available in the WebUI.

If the Action menu cannot open, use the panic CLI as a last resort.

### 2. Magisk Safe Mode

1. Force-reboot (hold Power).
2. As soon as the boot animation starts, hold **Volume Down**.
3. Keep holding until Android boots.
4. Magisk disables all modules for that boot. Open Magisk, disable or remove
   EnreZ Tweaks, then re-enable the other modules one at a time.

### 3. Manual disable from recovery or ADB

```sh
touch /data/adb/modules/enreztweak/disable
```

or, from a PC with ADB in recovery:

```sh
adb shell touch /data/adb/modules/enreztweak/disable
```

### 4. Remove the module

```sh
magisk --remove-modules
```

or delete `/data/adb/modules/enreztweak` in recovery. The next boot runs
`uninstall.sh`, which restores the snapshots.

### 5. Last resort

Reflash your stock or patched `boot.img`. A factory reset is only needed if the
data partition itself is damaged.

## Boot guard

`post-fs-data.sh` increments `/data/adb/enreztweak/boot.count` before Android
starts. `service.sh` resets it to zero after `sys.boot_completed=1`. If the
count reaches 3, the module writes its own `disable` file and stays off. This is
a second net on top of Magisk's own bootloop counter. A gap of more than ten
minutes between boots, or a manual re-enable after the guard fired, starts a
fresh count, so a deliberate reboot after Safe Mode does not immediately
trigger the guard again.

The guard does not run when the module is already disabled, and it does not
block early boot. All tuning happens in `service.sh` after boot.

## Thermal guard

Default behaviour:

- Above **78 °C** (configurable `THERMAL_LIMIT_C`), the daemon drops CPU and GPU
  to the battery profile and reports `thermal` in the module description.
- Above **85 °C** (`THERMAL_EMERGENCY_C`), it restores stock values and holds
  them until the device cools by at least 5 °C.
- The guard can be turned off in Tune → Thermal guard. That is not recommended.

Vendor thermal mitigation is **not** disabled. The opt-in relax mode only
raises the module's own backoff thresholds:

```sh
et thermal relax on    # 85 C backoff, 92 C emergency
et thermal relax off   # back to 78 C / 85 C
```

It does not write vendor trip points. The vendor thermal driver still throttles
the device, and the emergency cutoff still restores stock values.

## Vulkan

`debug.hwui.renderer=skiavk` is experimental. Some ROMs render the UI fine,
some flicker or crash SystemUI. If that happens:

1. Reboot.
2. Hold Volume Down for Magisk Safe Mode, or
3. run `et vulkan off` from a root shell and reboot.

The setting is applied in `post-fs-data.sh` only when
`/data/adb/enreztweak/vulkan.on` exists, so deleting that file is enough.

## Font overlay

A bad font file usually falls back to the system font; it rarely prevents boot.
If the UI looks wrong, run `et font restore` and reboot. Emoji overlays behave
the same way. The module never replaces a font file outside its own overlay
directory.

Apple SF Pro and Apple Color Emoji are user-supplied. `et font apple` and
`et emoji apple` refuse an `sbix` file, because Android cannot render it. Use
`tools/convert-apple-emoji.sh` on a PC first. Removing the module removes the
font/emoji overlay.

## Uninstall

`uninstall.sh`:

1. stops the daemon,
2. restores CPU/GPU/RAM/battery/display snapshots,
3. uninstalls the built-in EnreZ Island and removes its notification-listener
   entry,
4. removes the module's state, cache, config and Iris history,
5. removes the Iris API key file,
6. keeps `/data/adb/enreztweak/logs/` for diagnosis.

SmartIsland is optional and downloaded separately. The module also removes it
if it is installed. If you installed it manually, remove it with
`et island uninstall smartisland`.

## Display recovery

If a display setting makes the phone hard to use, open **Magisk → EnreZ
Tweaks → Action → 16) Screen / display modes → 25) Restore saved display**.

That restores night mode, reduced colours, animation scales, refresh rate and
brightness snapshots. The same restore runs from `et restore` and uninstall.
