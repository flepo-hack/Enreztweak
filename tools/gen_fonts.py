#!/usr/bin/env python3
"""Generate static Inter instances used by the font pack.

Source: https://github.com/google/fonts/tree/main/ofl/inter (SIL OFL 1.1).
Run from the repository root:
    python3 tools/gen_fonts.py
"""
from pathlib import Path
import sys

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "module" / "assets" / "fonts" / "inter"
CACHE = Path("/tmp/fonts")

WEIGHTS = {
    "Thin": 100,
    "Light": 300,
    "Regular": 400,
    "Medium": 500,
    "SemiBold": 600,
    "Bold": 700,
    "Black": 900,
}


def set_names(font: TTFont, family: str, subfamily: str, weight: int) -> None:
    name = font["name"]
    full = f"{family} {subfamily}" if subfamily != "Regular" else family
    ps = full.replace(" ", "")
    for platform, encoding, language in ((3, 1, 0x409),):
        name.setName(family, 1, platform, encoding, language)
        name.setName(subfamily, 2, platform, encoding, language)
        name.setName(f"{full};EnreZ", 3, platform, encoding, language)
        name.setName(full, 4, platform, encoding, language)
        name.setName(ps, 6, platform, encoding, language)
    font["OS/2"].usWeightClass = weight


def build(source: Path, italic: bool) -> None:
    for label, weight in WEIGHTS.items():
        font = TTFont(source)
        instance = instantiateVariableFont(font, {"wght": weight, "opsz": 14})
        sub = ("Italic" if italic else "Regular") if label == "Regular" else label + (" Italic" if italic else "")
        set_names(instance, "Inter", sub, weight)
        suffix = "-Italic" if italic else ""
        target = OUT / f"Inter-{label}{suffix}.ttf"
        instance.save(target)
        print(f"{target.relative_to(ROOT)}  {target.stat().st_size} bytes")


def main() -> int:
    OUT.mkdir(parents=True, exist_ok=True)
    regular = CACHE / "Inter-VF.ttf"
    italic = CACHE / "Inter-Italic-VF.ttf"
    if not regular.exists() or not italic.exists():
        print("Missing /tmp/fonts/Inter-VF.ttf or Inter-Italic-VF.ttf", file=sys.stderr)
        print("Download them from https://github.com/google/fonts/tree/main/ofl/inter", file=sys.stderr)
        return 1
    build(regular, italic=False)
    build(italic, italic=True)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
