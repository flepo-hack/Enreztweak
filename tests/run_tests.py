#!/usr/bin/env python3
"""Offline tests for EnreZ Tweaks.

Runs the real shell scripts against a fake Android root and mocked commands.
No device and no root are needed.
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TMP = Path(tempfile.mkdtemp(prefix="et-test-"))
MOD = TMP / "module"
ROOTFS = TMP / "root"
MOCK = TMP / "mockstate"
MOCKBIN = ROOT / "tests" / "mock"

PASS = 0
FAIL = 0
FAILED: list[str] = []


def check(name: str, cond: bool, detail: str = "") -> None:
    global PASS, FAIL
    if cond:
        PASS += 1
        print(f"  ok   {name}")
    else:
        FAIL += 1
        FAILED.append(name)
        print(f"  FAIL {name}" + (f" — {detail}" if detail else ""))


def eq(name: str, got, want) -> None:
    check(name, str(got) == str(want), f"got {got!r}, want {want!r}")


def contains(name: str, hay: str, needle: str) -> None:
    check(name, needle in hay, f"{needle!r} not in {hay[:400]!r}")


def w(path: str, content) -> None:
    p = ROOTFS / path
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(str(content) + ("\n" if not str(content).endswith("\n") else ""))


def read(path: str) -> str:
    return (ROOTFS / path).read_text().strip()


def exists(path: str) -> bool:
    return (ROOTFS / path).exists()


def make_root() -> None:
    if ROOTFS.exists():
        shutil.rmtree(ROOTFS)
    for pol, cpus, mn, mx, freqs in [
        ("policy0", "0 1 2 3", "300000", "1800000",
         "300000 500000 800000 1000000 1300000 1500000 1800000"),
        ("policy4", "4 5 6 7", "500000", "2800000",
         "500000 800000 1200000 1600000 2000000 2400000 2800000"),
    ]:
        base = f"sys/devices/system/cpu/cpufreq/{pol}"
        w(base + "/scaling_governor", "schedutil")
        w(base + "/scaling_min_freq", mn)
        w(base + "/scaling_max_freq", mx)
        w(base + "/cpuinfo_min_freq", mn)
        w(base + "/cpuinfo_max_freq", mx)
        w(base + "/scaling_available_frequencies", freqs)
        w(base + "/scaling_available_governors", "performance powersave schedutil interactive")
        w(base + "/affected_cpus", cpus)
        w(base + "/scaling_cur_freq", freqs.split()[2])

    g = "sys/class/kgsl/kgsl-3d0"
    w(g + "/num_pwrlevels", "8")
    w(g + "/min_pwrlevel", "7")
    w(g + "/max_pwrlevel", "7")
    w(g + "/devfreq/governor", "msm-adreno-tz")
    w(g + "/devfreq/min_freq", "180000000")
    w(g + "/devfreq/max_freq", "800000000")
    w(g + "/devfreq/available_frequencies", "180000000 300000000 450000000 550000000 670000000 800000000")
    w(g + "/force_clk_on", "0")
    w(g + "/bus_split", "1")
    w(g + "/idle_timer", "80")

    w("sys/class/thermal/thermal_zone0/type", "cpu-0")
    w("sys/class/thermal/thermal_zone0/temp", "42000")
    w("sys/class/thermal/thermal_zone1/type", "gpu")
    w("sys/class/thermal/thermal_zone1/temp", "40000")

    w("sys/class/power_supply/battery/capacity", "80")
    w("sys/class/power_supply/battery/status", "Discharging")
    w("sys/class/power_supply/battery/health", "Good")
    w("sys/class/power_supply/battery/cycle_count", "123")
    w("sys/class/power_supply/battery/charge_full", "4500000")
    w("sys/class/power_supply/battery/charge_full_design", "5000000")
    w("sys/class/leds/lcd-backlight/brightness", "100")

    w("proc/meminfo", "MemTotal: 8388608 kB\nMemAvailable: 4194304 kB")
    w("proc/loadavg", "0.50 0.40 0.30 1/100 1234")
    w("proc/cpuinfo", "\n".join(f"processor\t: {i}" for i in range(8)))
    w("proc/device-tree/model", "SM8550")

    for k, v in [
        ("swappiness", "60"), ("dirty_ratio", "20"), ("dirty_background_ratio", "10"),
        ("vfs_cache_pressure", "100"), ("min_free_kbytes", "65536"),
        ("extra_free_kbytes", "0"), ("watermark_scale_factor", "10"),
        ("page-cluster", "3"), ("drop_caches", "0"),
    ]:
        w("proc/sys/vm/" + k, v)

    w("system/etc/fonts.xml", """<?xml version="1.0"?>
<familyset>
  <family name="sans-serif">
    <font weight="400" style="normal">Roboto-Regular.ttf</font>
    <font weight="700" style="normal">Roboto-Bold.ttf</font>
    <font weight="400" style="normal">NotoSansCJK-Regular.ttc</font>
  </family>
</familyset>""")
    w("system/fonts/Roboto-Regular.ttf", "dummy-regular")
    w("system/fonts/Roboto-Bold.ttf", "dummy-bold")
    w("system/fonts/NotoSansCJK-Regular.ttc", "dummy-cjk")
    w("system/fonts/NotoColorEmoji.ttf", "dummy-emoji")

    (ROOTFS / "data/adb/magisk").mkdir(parents=True, exist_ok=True)
    (ROOTFS / "data/adb/enreztweak").mkdir(parents=True, exist_ok=True)
    (ROOTFS / "dev/cpuset/top-app").mkdir(parents=True, exist_ok=True)
    enc = ROOTFS / "data/adb/modules/encore"
    enc.mkdir(parents=True, exist_ok=True)
    (enc / "module.prop").write_text("id=encore\nname=Encore Tweaks\nversion=1\n")


def make_mock(packages=None) -> None:
    if MOCK.exists():
        shutil.rmtree(MOCK)
    MOCK.mkdir(parents=True)
    default = [
        ("com.android.printspooler", 1, 0),
        ("com.google.android.apps.photos", 1, 0),
        ("com.android.systemui", 1, 0),
        ("com.oplus.obrain", 1, 0),
        ("com.example.userapp", 1, 0),
        ("com.agupta07505.smartisland", 0, 0),
    ]
    rows = packages if packages is not None else default
    (MOCK / "packages").write_text("\n".join(f"{p}|{i}|{d}" for p, i, d in rows) + "\n")
    (MOCK / "foreground").write_text("com.example.app\n")
    (MOCK / "settings.global").write_text(
        "wifi_scan_always_enabled=1\nble_scan_always_enabled=1\n"
        "adaptive_battery_management_enabled=0\napp_standby_enabled=0\n"
    )
    (MOCK / "chat.json").write_text(json.dumps({
        "choices": [{"message": {"content": "Hei \u00e4\n\"quoted\" line"}}]
    }))
    (MOCK / "ddg.html").write_text(
        '<html><body>\n'
        '<a rel="nofollow" class="result__a" href="#">Example result</a>\n'
        '<a class="result__snippet">A snippet about the example.</a>\n'
        '<a rel="nofollow" class="result__a" href="#">Second result</a>\n'
        '<a class="result__snippet">Another snippet.</a>\n'
        '</body></html>\n'
    )
    (MOCK / "download.bin").write_bytes(b"dummy")
    (MOCK / "update.json").write_text(json.dumps({
        "version": "9.9.9",
        "versionCode": 99999,
        "zipUrl": "https://example.test/EnreZ-Tweaks-9.9.9.zip",
        "sha256": "",
    }))


def env() -> dict:
    e = os.environ.copy()
    e["PATH"] = str(MOCKBIN) + ":" + e.get("PATH", "")
    e["ET_ROOT"] = str(ROOTFS)
    e["MODDIR"] = str(MOD)
    e["MOCK_STATE"] = str(MOCK)
    e["ET_QUIET"] = "1"
    e["ET_HTTP_TIMEOUT"] = "5"
    e["ET_NO_DAEMON"] = "1"
    return e


def run(script: Path, *args, timeout: int = 60) -> subprocess.CompletedProcess:
    return subprocess.run(
        ["sh", str(script), *[str(a) for a in args]],
        env=env(), capture_output=True, text=True, timeout=timeout,
        stdin=subprocess.DEVNULL,
    )


def run_et(*args, timeout: int = 60) -> subprocess.CompletedProcess:
    return run(MOD / "bin/et", *args, timeout=timeout)


def setup_module() -> None:
    if MOD.exists():
        shutil.rmtree(MOD)
    shutil.copytree(ROOT / "module", MOD)
    (MOD / "module.prop.orig").write_text((MOD / "module.prop").read_text())
    for p in (MOD / "bin").iterdir():
        p.chmod(0o755)
    for name in ["action.sh", "post-fs-data.sh", "service.sh", "uninstall.sh", "customize.sh"]:
        (MOD / name).chmod(0o755)
    (MOD / "webroot/cgi-bin/api").chmod(0o755)


def test_cpu_profiles() -> None:
    print("\nCPU profiles")
    make_root(); make_mock()
    p = run_et("profile", "smart")
    eq("smart rc", p.returncode, 0)
    eq("smart policy0 max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1500000")
    eq("smart policy4 max", read("sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq"), "2400000")
    eq("smart governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "schedutil")
    eq("smart min stays low", read("sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq"), "300000")
    contains("module.prop description", (MOD / "module.prop").read_text(), "description=smart")

    p = run_et("profile", "performance")
    eq("performance policy0 max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1800000")
    eq("performance policy0 min", read("sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq"), "1800000")
    eq("performance governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "performance")

    p = run_et("profile", "battery")
    eq("battery policy0 max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1000000")
    eq("battery governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "powersave")

    p = run_et("restore")
    eq("restore governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "schedutil")
    eq("restore min", read("sys/devices/system/cpu/cpufreq/policy0/scaling_min_freq"), "300000")
    eq("restore max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1800000")
    contains("restore message", p.stdout, "Restored stock values")


def test_gpu() -> None:
    print("\nGPU profiles")
    make_root(); make_mock()
    run_et("profile", "performance")
    base = "sys/class/kgsl/kgsl-3d0"
    eq("gpu perf min_freq", read(base + "/devfreq/min_freq"), "800000000")
    eq("gpu perf max_freq", read(base + "/devfreq/max_freq"), "800000000")
    eq("gpu perf governor", read(base + "/devfreq/governor"), "performance")
    eq("gpu perf force_clk_on", read(base + "/force_clk_on"), "1")
    eq("gpu perf bus_split", read(base + "/bus_split"), "0")
    eq("gpu perf min_pwrlevel", read(base + "/min_pwrlevel"), "0")
    eq("gpu perf max_pwrlevel", read(base + "/max_pwrlevel"), "0")

    run_et("profile", "smart")
    eq("gpu smart max_freq", read(base + "/devfreq/max_freq"), "670000000")
    eq("gpu smart min_freq", read(base + "/devfreq/min_freq"), "180000000")

    run_et("restore")
    eq("gpu restore governor", read(base + "/devfreq/governor"), "msm-adreno-tz")
    eq("gpu restore max", read(base + "/devfreq/max_freq"), "800000000")


def test_tweaks_cli() -> None:
    print("\nTweaks CLI")
    make_root(); make_mock()
    p = run_et("gpu-mode", "max")
    contains("gpu-mode max output", p.stdout, "GPU mode set to max")
    eq("gpu-mode config", read("data/adb/enreztweak/config.conf").split("GPU_MODE=")[1].split("\n")[0], "max")
    eq("gpu-mode applied", read("sys/class/kgsl/kgsl-3d0/devfreq/max_freq"), "800000000")

    run_et("vulkan", "on")
    check("vulkan flag", exists("data/adb/enreztweak/vulkan.on"))
    p = run_et("vulkan", "status")
    contains("vulkan status", p.stdout, "vulkan: on")
    run_et("vulkan", "off")
    check("vulkan flag removed", not exists("data/adb/enreztweak/vulkan.on"))

    run_et("autoswitch", "off")
    eq("autoswitch off config", read("data/adb/enreztweak/config.conf").split("AUTO_SWITCH=")[1].split("\n")[0], "0")

    p = run_et("optimize")
    contains("optimize output", p.stdout, "Recommended tuning applied")
    cfg = read("data/adb/enreztweak/config.conf")
    eq("optimize profile", cfg.split("PROFILE=")[1].split("\n")[0], "smart")
    eq("optimize auto switch", cfg.split("AUTO_SWITCH=")[1].split("\n")[0], "1")
    eq("optimize gpu mode", cfg.split("GPU_MODE=")[1].split("\n")[0], "auto")
    eq("optimize display", read("data/adb/enreztweak/state/display.mode"), "auto")
    p = run_et("api", "optimize")
    contains("api optimize ok", p.stdout, '"ok":true')

    p = run_et("ram-profile", "battery")
    contains("ram profile output", p.stdout, "RAM profile set to battery")
    eq("ram profile config", read("data/adb/enreztweak/config.conf").split("RAM_PROFILE=")[1].split("\n")[0], "battery")
    p = run_et("battery-profile", "aggressive")
    contains("battery profile output", p.stdout, "Battery profile set to aggressive")
    eq("battery profile config", read("data/adb/enreztweak/config.conf").split("BATTERY_PROFILE=")[1].split("\n")[0], "aggressive")
    p = run_et("demand", "off")
    contains("demand output", p.stdout, "Demand detection off")
    eq("demand config", read("data/adb/enreztweak/config.conf").split("DEMAND_DETECT=")[1].split("\n")[0], "0")
    p = run_et("thermal-relax", "on")
    contains("thermal relax output", p.stdout, "Thermal relax on")
    eq("thermal relax config", read("data/adb/enreztweak/config.conf").split("THERMAL_UNLOCK=")[1].split("\n")[0], "1")


def test_daemon() -> None:
    print("\nSmart daemon state machine")
    make_root(); make_mock()
    run_et("profile", "smart")
    (MOCK / "foreground").write_text("com.example.app\n")
    w("proc/loadavg", "7.00 7.00 7.00 1/100 1234")
    shutil.rmtree(ROOTFS / "data/adb/enreztweak/cache", ignore_errors=True)
    run(MOD / "bin/et-daemon.sh", "once")
    eq("demand cap 100", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1800000")
    eq("demand governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "performance")
    eq("demand state", read("data/adb/enreztweak/state/effective.state"), "demand")

    w("proc/loadavg", "0.10 0.10 0.10 1/100 1234")
    run(MOD / "bin/et-daemon.sh", "once")
    eq("demand hold prevents bounce", read("data/adb/enreztweak/state/effective.state"), "demand")

    cfg = ROOTFS / "data/adb/enreztweak/config.conf"
    cfg.write_text(cfg.read_text().replace("DEMAND_HOLD_SEC=20", "DEMAND_HOLD_SEC=0"))
    (ROOTFS / "data/adb/enreztweak/demand.hold").unlink(missing_ok=True)
    for _ in range(4):
        run(MOD / "bin/et-daemon.sh", "once")
    eq("normal cap 85", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1500000")
    eq("normal state", read("data/adb/enreztweak/state/effective.state"), "normal")

    w("sys/class/leds/lcd-backlight/brightness", "0")
    run(MOD / "bin/et-daemon.sh", "once")
    eq("idle cap 40", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "800000")
    eq("idle governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "powersave")


def test_update() -> None:
    print("\nModule update")
    make_root(); make_mock()
    p = run_et("update", "check")
    contains("update available", p.stdout, "Update available: 9.9.9")
    p = run_et("update", "download")
    out = p.stdout.strip().splitlines()[-1] if p.stdout.strip() else ""
    check("update downloaded", bool(out) and Path(out).exists(), out)
    p = run_et("update", "install")
    contains("update install fallback", p.stdout, "Could not install automatically")
    run_et("update", "auto", "off")
    eq("update auto off", read("data/adb/enreztweak/config.conf").split("AUTO_UPDATE=")[1].split("\n")[0], "0")
    run_et("update", "install-auto", "on")
    eq("update install auto on", read("data/adb/enreztweak/config.conf").split("AUTO_UPDATE_INSTALL=")[1].split("\n")[0], "1")
    p = run_et("update", "status")
    contains("update status", p.stdout, "installed=1.3.8")
    p = run_et("api", "update", "check")
    contains("api update ok", p.stdout, '"ok":true')


def test_debloat() -> None:
    print("\nDebloat")
    make_root(); make_mock()
    p = run(MOD / "bin/et-debloat.sh", "apply", "safe", "1")
    eq("debloat safe rc", p.returncode, 0)
    disabled = read_mock_pm_disabled()
    check("safe printspooler disabled", "com.android.printspooler" in disabled)
    check("safe oplus disabled", "com.oplus.obrain" in disabled)
    check("caution photos untouched", "com.google.android.apps.photos" not in disabled)
    check("never systemui untouched", "com.android.systemui" not in disabled)

    p = run(MOD / "bin/et-debloat.sh", "apply", "pkg:com.android.systemui", "1")
    log = (ROOTFS / "data/adb/enreztweak/logs/enreztweak.log").read_text()
    contains("protected refused", log, "refusing protected")

    p = run(MOD / "bin/et-debloat.sh", "bgstop")
    amlog = (MOCK / "am.log").read_text() if (MOCK / "am.log").exists() else ""
    contains("bgstop force-stops bloat", amlog, "force-stop com.android.printspooler")
    contains("bgstop kill-all", amlog, "kill-all")

    p = run(MOD / "bin/et-debloat.sh", "restore", "all")
    disabled = read_mock_pm_disabled()
    check("restore cleared", disabled.strip() == "")


def read_mock_pm_disabled() -> str:
    p = subprocess.run(["sh", str(MOCKBIN / "pm"), "list", "packages", "-d"],
                       env=env(), capture_output=True, text=True)
    return p.stdout.replace("package:", "")


def test_ram() -> None:
    print("\nRAM")
    make_root(); make_mock()
    run(MOD / "bin/et-ram.sh", "apply", "performance", "normal")
    eq("ram perf swappiness", read("proc/sys/vm/swappiness"), "100")
    eq("ram perf vfs", read("proc/sys/vm/vfs_cache_pressure"), "50")
    eq("ram perf min_free", read("proc/sys/vm/min_free_kbytes"), "83886")

    p = run(MOD / "bin/et-ram.sh", "free")
    contains("free output", p.stdout, "Freed")
    eq("drop_caches written", read("proc/sys/vm/drop_caches"), "3")
    amlog = (MOCK / "am.log").read_text() if (MOCK / "am.log").exists() else ""
    contains("am kill-all called", amlog, "kill-all")

    run(MOD / "bin/et-ram.sh", "restore")
    eq("ram restore swappiness", read("proc/sys/vm/swappiness"), "60")
    eq("ram restore vfs", read("proc/sys/vm/vfs_cache_pressure"), "100")


def test_battery() -> None:
    print("\nBattery")
    make_root(); make_mock()
    run(MOD / "bin/et-battery.sh", "apply", "battery", "idle")
    eq("battery wifi scan off", read_mock_setting("global", "wifi_scan_always_enabled"), "0")
    eq("battery adaptive on", read_mock_setting("global", "adaptive_battery_management_enabled"), "1")
    cmdlog = (MOCK / "cmd.log").read_text() if (MOCK / "cmd.log").exists() else ""
    contains("deviceidle enabled", cmdlog, "deviceidle enable")

    p = run(MOD / "bin/et-battery.sh", "status")
    contains("battery status level", p.stdout, "level=80%")

    run(MOD / "bin/et-battery.sh", "restore")
    eq("battery restore wifi", read_mock_setting("global", "wifi_scan_always_enabled"), "1")
    eq("battery restore adaptive", read_mock_setting("global", "adaptive_battery_management_enabled"), "0")


def read_mock_setting(ns: str, key: str) -> str:
    p = subprocess.run(["sh", str(MOCKBIN / "settings"), "get", ns, key],
                       env=env(), capture_output=True, text=True)
    return p.stdout.strip()


def test_font() -> None:
    print("\nFont and emoji")
    make_root(); make_mock()
    p = run(MOD / "bin/et-font.sh", "targets")
    contains("fonts.xml target regular", p.stdout, "Roboto-Regular.ttf|400|normal")
    contains("fonts.xml target bold", p.stdout, "Roboto-Bold.ttf|700|normal")
    check("CJK skipped", "NotoSansCJK" not in p.stdout)

    p = run(MOD / "bin/et-font.sh", "apply", "inter")
    eq("font apply rc", p.returncode, 0)
    out_reg = MOD / "system/fonts/Roboto-Regular.ttf"
    out_bold = MOD / "system/fonts/Roboto-Bold.ttf"
    check("regular overlay exists", out_reg.exists())
    check("bold overlay exists", out_bold.exists())
    if out_reg.exists():
        check("regular is Inter-Regular", out_reg.read_bytes() == (MOD / "assets/fonts/inter/Inter-Regular.ttf").read_bytes())
    if out_bold.exists():
        check("bold is Inter-Bold", out_bold.read_bytes() == (MOD / "assets/fonts/inter/Inter-Bold.ttf").read_bytes())
    check("no CJK overlay", not (MOD / "system/fonts/NotoSansCJK-Regular.ttc").exists())
    check("font target list", (ROOTFS / "data/adb/enreztweak/font.targets").exists())

    run(MOD / "bin/et-font.sh", "restore")
    check("font restore removed", not (MOD / "system/fonts").exists())

    p = run(MOD / "bin/et-font.sh", "emoji", "twemoji")
    eq("emoji apply rc", p.returncode, 0)
    emo = MOD / "system/fonts/NotoColorEmoji.ttf"
    check("emoji overlay exists", emo.exists())
    if emo.exists():
        check("emoji is Twemoji", emo.read_bytes() == (MOD / "assets/fonts/emoji/Twemoji.Mozilla.ttf").read_bytes())

    run(MOD / "bin/et-font.sh", "apply", "inter")
    check("emoji survives font apply", emo.exists())
    run(MOD / "bin/et-font.sh", "restore")
    check("emoji survives font restore", emo.exists())

    run(MOD / "bin/et-font.sh", "emoji", "off")
    check("emoji removed", not emo.exists())


def test_island() -> None:
    print("\nIsland")
    make_root(); make_mock()
    p = run_et("island", "install", "enrez")
    eq("island install rc", p.returncode, 0)
    contains("island install output", p.stdout, "Built-in island installed")
    p = run_et("island", "status")
    contains("island status own", p.stdout, "own=yes")
    contains("island status package", p.stdout, "com.enrez.island")
    p = run_et("api", "status")
    contains("island status json", p.stdout, '"island":"yes"')
    p = run_et("island", "stop")
    eq("island stop rc", p.returncode, 0)
    p = run_et("island", "uninstall")
    eq("island uninstall rc", p.returncode, 0)
    p = run_et("island", "status")
    contains("island status gone", p.stdout, "own=no")


def test_display() -> None:
    print("\nDisplay / OLED-like")
    make_root(); make_mock()
    p = run_et("display", "oled", "on")
    eq("display oled on rc", p.returncode, 0)
    contains("display oled on output", p.stdout, "OLED-like mode on")
    eq("display state", read("data/adb/enreztweak/state/display.mode"), "oled")
    check("display night mode", "ui_night_mode=2" in (MOCK / "settings.secure").read_text())
    check("display animations", "animator_duration_scale=0.5" in (MOCK / "settings.global").read_text())
    check("display refresh", "peak_refresh_rate=120" in (MOCK / "settings.system").read_text())
    p = run_et("display", "status")
    contains("display status oled", p.stdout, "oled=on")
    contains("display status refresh", p.stdout, "peak_refresh=120")
    p = run_et("display", "brightness", "50")
    eq("display brightness rc", p.returncode, 0)
    check("display brightness value", "screen_brightness=127" in (MOCK / "settings.system").read_text())
    p = run_et("display", "oled", "off")
    eq("display oled off rc", p.returncode, 0)
    eq("display state off", read("data/adb/enreztweak/state/display.mode") if exists("data/adb/enreztweak/state/display.mode") else "off", "off")
    check("display animations restored", "animator_duration_scale" not in (MOCK / "settings.global").read_text())
    check("display refresh restored", "peak_refresh_rate" not in (MOCK / "settings.system").read_text())

    p = run_et("display", "auto", "on")
    eq("display auto on rc", p.returncode, 0)
    contains("display auto output", p.stdout, "Auto display on")
    eq("display auto state", read("data/adb/enreztweak/state/display.mode"), "auto")
    check("display auto brightness", "screen_brightness_mode=1" in (MOCK / "settings.system").read_text())
    check("display auto refresh", "peak_refresh_rate=120" in (MOCK / "settings.system").read_text())
    p = run_et("display", "status")
    contains("display status auto", p.stdout, "auto=on")
    p = run_et("display", "auto", "off")
    eq("display auto off rc", p.returncode, 0)
    eq("display auto off state", read("data/adb/enreztweak/state/display.mode") if exists("data/adb/enreztweak/state/display.mode") else "off", "off")
    check("display auto brightness restored", "screen_brightness_mode" not in (MOCK / "settings.system").read_text())

    p = subprocess.run(
        ["sh", str(MOD / "bin/et-display.sh"), "custom"],
        env=env(), input="\n\n\n\n\n\n", capture_output=True, text=True, timeout=60,
    )
    eq("display custom rc", p.returncode, 0)
    contains("display custom output", p.stdout, "Custom display mode applied")
    eq("display custom state", read("data/adb/enreztweak/state/display.mode"), "custom")
    run_et("display", "restore")

    p = run_et("display", "set", "peak", "90")
    eq("display set peak rc", p.returncode, 0)
    check("display set peak value", "peak_refresh_rate=90" in (MOCK / "settings.system").read_text())
    eq("display set peak state", read("data/adb/enreztweak/state/display.mode"), "custom")
    p = run_et("api", "display", "set", "brightness", "50")
    contains("display api set brightness", p.stdout, '"ok":true')
    check("display api brightness value", "screen_brightness=127" in (MOCK / "settings.system").read_text())
    p = run_et("display", "color", "vivid")
    eq("display color rc", p.returncode, 0)
    check("display color vivid", "display_color_mode=1" in (MOCK / "settings.secure").read_text())
    p = run_et("display", "temp", "3400")
    eq("display temp rc", p.returncode, 0)
    check("display temp value", "night_display_color_temperature=3400" in (MOCK / "settings.secure").read_text())
    check("display temp night", "ui_night_mode=2" in (MOCK / "settings.secure").read_text())
    p = run_et("display", "restore")
    eq("display custom restore rc", p.returncode, 0)
    check("display custom color restored", "display_color_mode" not in (MOCK / "settings.secure").read_text())
    check("display custom peak restored", "peak_refresh_rate" not in (MOCK / "settings.system").read_text())

    # OnePlus Nord CE 3 Lite profile
    w("proc/device-tree/model", "SM6375")
    p = run_et("api", "status")
    contains("nord profile", p.stdout, '"device_profile":"oneplus-nord-ce3-lite"')
    contains("nord panel", p.stdout, '"panel":"IPS LCD 120Hz"')
    contains("nord refresh", p.stdout, '"refresh_max":120')
    p = run_et("device")
    contains("device name", p.stdout, "OnePlus Nord CE 3 Lite 5G")
    contains("device panel", p.stdout, "IPS LCD")
    p = run_et("api", "device-check")
    contains("device check pass", p.stdout, "PASS profile=oneplus-nord-ce3-lite")
    contains("device check summary", p.stdout, "summary:")


def test_json() -> None:
    print("\nJSON / API")
    make_root(); make_mock()
    p = run(MOD / "bin/et-detect.sh", "json")
    try:
        data = json.loads(p.stdout)
        check("detect json parses", True)
        eq("detect soc", data.get("soc"), "SM8550")
        eq("detect gpu", data.get("gpu"), "adreno")
    except Exception as e:
        check("detect json parses", False, str(e))

    run_et("profile", "smart")
    p = run_et("status", "json")
    try:
        data = json.loads(p.stdout)
        check("status json parses", True)
        eq("status profile", data.get("profile"), "smart")
        check("status has clusters", isinstance(data.get("clusters"), list) and len(data["clusters"]) == 2)
        check("status has daemon flag", "daemon_running" in data)
        eq("status display off", data.get("display"), "off")
    except Exception as e:
        check("status json parses", False, str(e))

    run_et("display", "auto", "on")
    p = run_et("status", "json")
    data = json.loads(p.stdout)
    eq("status display auto", data.get("display"), "auto")

    p = run_et("api", "profile", "smart")
    try:
        data = json.loads(p.stdout)
        check("api profile parses", True)
        eq("api profile ok", data.get("ok"), True)
    except Exception as e:
        check("api profile parses", False, str(e))

    p = run_et("api", "debloat-list", "safe")
    try:
        data = json.loads(p.stdout)
        check("api debloat-list parses", True)
        names = [x["package"] for x in data.get("packages", [])]
        check("api list has printspooler", "com.android.printspooler" in names)
        check("api list excludes systemui", "com.android.systemui" not in names)
    except Exception as e:
        check("api debloat-list parses", False, str(e))

    p = run_et("api", "debloat-apply", "safe")
    try:
        data = json.loads(p.stdout)
        eq("api debloat-apply ok", data.get("ok"), True)
    except Exception as e:
        check("api debloat-apply parses", False, str(e))
    p = run_et("api", "debloat-restore")
    try:
        data = json.loads(p.stdout)
        eq("api debloat-restore ok", data.get("ok"), True)
    except Exception as e:
        check("api debloat-restore parses", False, str(e))


def test_iris() -> None:
    print("\nIris")
    make_root(); make_mock()
    p = run(MOD / "bin/iris", "status")
    contains("iris default deepseek", p.stdout, "provider=deepseek-local")
    contains("iris default deepseek model", p.stdout, "model=deepseek-r1:1.5b")
    (ROOTFS / "data/adb/enreztweak").mkdir(parents=True, exist_ok=True)
    (ROOTFS / "data/adb/enreztweak/iris.conf").write_text(
        'IRIS_PROVIDER="custom"\n'
        'IRIS_MODEL="mock"\n'
        'IRIS_API_KEY="test"\n'
        'IRIS_BASE_URL="http://mock-chat"\n'
        'IRIS_SEARCH="ddg"\n'
        'IRIS_MAX_HISTORY="4"\n'
        'IRIS_SYSTEM="You are Iris."\n'
    )
    p = run(MOD / "bin/iris", "ask", "hello")
    contains("iris unicode", p.stdout, "Hei ä")
    contains("iris escaped quotes", p.stdout, '"quoted" line')
    check("iris rc", p.returncode == 0, p.stderr)

    p = run(MOD / "bin/iris", "search", "example")
    contains("iris search title", p.stdout, "Example result")
    contains("iris search snippet", p.stdout, "A snippet")

    p = run(MOD / "bin/iris", "status")
    contains("iris status provider", p.stdout, "provider=custom")
    contains("iris status key", p.stdout, "api_key=set")

    (ROOTFS / "data/adb/enreztweak/iris.conf").write_text(
        'IRIS_PROVIDER="local"\n'
        'IRIS_MODEL="grok"\n'
        'IRIS_API_KEY=""\n'
        'IRIS_BASE_URL="http://mock-chat"\n'
        'IRIS_SEARCH="ddg"\n'
        'IRIS_MAX_HISTORY="4"\n'
        'IRIS_SYSTEM="You are Iris."\n'
    )
    p = run(MOD / "bin/iris", "ask", "local hello")
    contains("iris local grok answer", p.stdout, "Hei ä")
    check("iris local rc", p.returncode == 0, p.stderr)
    p = run(MOD / "bin/iris", "status")
    contains("iris local provider", p.stdout, "provider=local")
    contains("iris local no key", p.stdout, "api_key=not set")

    (ROOTFS / "data/adb/enreztweak/iris.conf").write_text(
        'IRIS_PROVIDER="deepseek-local"\n'
        'IRIS_MODEL="deepseek-r1:1.5b"\n'
        'IRIS_API_KEY=""\n'
        'IRIS_BASE_URL="http://mock-chat"\n'
        'IRIS_SEARCH="ddg"\n'
        'IRIS_MAX_HISTORY="4"\n'
        'IRIS_SYSTEM="You are Iris."\n'
    )
    p = run(MOD / "bin/iris", "ask", "deepseek hello")
    contains("iris deepseek local answer", p.stdout, "Hei ä")
    check("iris deepseek local rc", p.returncode == 0, p.stderr)
    p = run(MOD / "bin/iris", "status")
    contains("iris deepseek local provider", p.stdout, "provider=deepseek-local")
    contains("iris deepseek local model", p.stdout, "model=deepseek-r1:1.5b")
    contains("iris deepseek local no key", p.stdout, "api_key=not set")

    (ROOTFS / "data/adb/enreztweak/iris.conf").write_text(
        'IRIS_PROVIDER="deepseek"\n'
        'IRIS_MODEL="deepseek-chat"\n'
        'IRIS_API_KEY="test"\n'
        'IRIS_BASE_URL="http://mock-chat"\n'
        'IRIS_SEARCH="ddg"\n'
        'IRIS_MAX_HISTORY="4"\n'
        'IRIS_SYSTEM="You are Iris."\n'
    )
    p = run(MOD / "bin/iris", "ask", "deepseek cloud hello")
    contains("iris deepseek cloud answer", p.stdout, "Hei ä")
    check("iris deepseek cloud rc", p.returncode == 0, p.stderr)
    p = run(MOD / "bin/iris", "status")
    contains("iris deepseek cloud provider", p.stdout, "provider=deepseek")
    contains("iris deepseek cloud key", p.stdout, "api_key=set")


def test_thermal() -> None:
    print("\nThermal guard")
    make_root(); make_mock()
    run_et("profile", "performance")
    w("sys/class/thermal/thermal_zone0/temp", "90000")
    run(MOD / "bin/et-daemon.sh", "once")
    eq("thermal restores governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "schedutil")
    eq("thermal restores max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1800000")
    eq("thermal effective", read("data/adb/enreztweak/state/effective.state"), "emergency")

    w("sys/class/thermal/thermal_zone0/temp", "40000")
    run(MOD / "bin/et-daemon.sh", "once")
    eq("thermal recovery applies profile", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "performance")

    run_et("thermal", "relax", "on", "--yes")
    eq("thermal relax limit", read("data/adb/enreztweak/config.conf").split("THERMAL_LIMIT_C=")[1].split("\n")[0], "85")
    eq("thermal relax emergency", read("data/adb/enreztweak/config.conf").split("THERMAL_EMERGENCY_C=")[1].split("\n")[0], "92")
    run_et("thermal", "relax", "off")
    eq("thermal relax off limit", read("data/adb/enreztweak/config.conf").split("THERMAL_LIMIT_C=")[1].split("\n")[0], "78")
    p = run_et("thermal", "status")
    contains("thermal status", p.stdout, "max_temp=")


def test_boot_guard() -> None:
    print("\nBoot guard")
    make_root(); make_mock()
    (MOD / "disable").unlink(missing_ok=True)
    for _ in range(3):
        run(MOD / "post-fs-data.sh")
    check("boot guard disabled module", (MOD / "disable").exists())
    (MOD / "disable").unlink(missing_ok=True)


def test_uninstall() -> None:
    print("\nUninstall")
    make_root(); make_mock()
    run_et("profile", "smart")
    check("state exists before uninstall", exists("data/adb/enreztweak/state/cpu.cpufreq_policy0.gov"))
    run(MOD / "uninstall.sh")
    check("state removed", not exists("data/adb/enreztweak/state"))
    eq("uninstall restored governor", read("sys/devices/system/cpu/cpufreq/policy0/scaling_governor"), "schedutil")
    eq("uninstall restored max", read("sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq"), "1800000")
    check("uninstall removed config", not exists("data/adb/enreztweak/config.conf"))


def test_cgi() -> None:
    print("\nCGI bridge")
    make_root(); make_mock()
    data = ROOTFS / "data/adb/enreztweak"
    data.mkdir(parents=True, exist_ok=True)
    (data / "webui.token").write_text("abc123")
    e = env()
    e["MODDIR"] = str(MOD)

    e["QUERY_STRING"] = "token=abc123&cmd=status&args="
    p = subprocess.run(["sh", str(MOD / "webroot/cgi-bin/api")], env=e, capture_output=True, text=True, timeout=30)
    check("cgi rc", p.returncode == 0, p.stderr[:200])
    body = p.stdout.split("\n\n", 1)[-1]
    try:
        d = json.loads(body)
        check("cgi status json", d.get("ok") is True and d.get("soc") == "SM8550", body[:200])
    except Exception as exc:
        check("cgi status json", False, f"{exc!r} body={body[:200]}")

    empty_mod = TMP / "empty-module"
    (empty_mod / "bin").mkdir(parents=True, exist_ok=True)
    e["MODDIR"] = str(empty_mod)
    e["QUERY_STRING"] = "token=abc123&cmd=status&args="
    p = subprocess.run(["sh", str(MOD / "webroot/cgi-bin/api")], env=e, capture_output=True, text=True, timeout=30)
    body = p.stdout.split("\n\n", 1)[-1]
    try:
        d = json.loads(body)
        check("cgi empty response is json", d.get("ok") is False and "empty response" in d.get("message", ""), body[:200])
    except Exception as exc:
        check("cgi empty response is json", False, f"{exc!r} body={body[:200]}")
    e["MODDIR"] = str(MOD)

    e["QUERY_STRING"] = "token=wrong&cmd=status&args="
    p = subprocess.run(["sh", str(MOD / "webroot/cgi-bin/api")], env=e, capture_output=True, text=True, timeout=30)
    contains("cgi rejects bad token", p.stdout, "forbidden")


def test_selftest_and_report() -> None:
    print("\nSelftest and report")
    make_root(); make_mock()
    p = run_et("selftest")
    check("selftest runs", "result" in p.stdout and ("PASS" in p.stdout or "LIMITED" in p.stdout))
    p = run(MOD / "bin/et-detect.sh", "report")
    contains("report header", p.stdout, "compatibility report")
    contains("report conflict", p.stdout, "encore")
    contains("report gpu node", p.stdout, "/sys/class/kgsl/kgsl-3d0")


def main() -> int:
    print(f"EnreZ Tweaks offline tests\nworkspace: {TMP}")
    setup_module()
    tests = [
        test_cpu_profiles, test_gpu, test_tweaks_cli, test_daemon, test_update, test_debloat, test_ram,
        test_battery, test_font, test_island, test_display, test_json, test_cgi, test_iris, test_thermal,
        test_boot_guard, test_uninstall, test_selftest_and_report,
    ]
    for t in tests:
        try:
            t()
        except Exception as e:
            check(t.__name__ + " crashed", False, repr(e))
    print(f"\n{PASS} passed, {FAIL} failed")
    if FAILED:
        print("failed:", ", ".join(FAILED))
    if not os.environ.get("ET_KEEP"):
        shutil.rmtree(TMP, ignore_errors=True)
    else:
        print("kept:", TMP)
    return 0 if FAIL == 0 else 1


if __name__ == "__main__":
    sys.exit(main())
