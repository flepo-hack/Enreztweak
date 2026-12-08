# Apple font and emoji support

Apple's SF Pro and Apple Color Emoji are proprietary. EnreZ Tweaks does not
download, bundle, or redistribute them. It does support files you already own
and are licensed to use.

## SF Pro (UI font)

1. Copy your SF Pro `.otf` or `.ttf` to the phone, for example
   `/sdcard/Download/SF-Pro.ttf`.
2. Open **Magisk → EnreZ Tweaks → Action → 9) iPhone-style font / emoji →
   2) Apply a custom TTF/OTF file** and enter the path.
3. Reboot.

The module maps the supplied file to the ROM's sans-serif family and keeps a
list of every file it replaced. Remove it from **Action → 9) → 5) Remove font
overlay**.

SF Pro is a CFF/OTF font. Most modern Android releases accept it. If your ROM
only accepts TTF, convert the OTF with an ordinary OTF-to-TTF tool first.

## Apple Color Emoji

Apple Color Emoji uses the `sbix` bitmap table. Android expects `CBDT`/`CBLC`
(or COLR). Copying `AppleColorEmoji.ttf` directly will not render.

The repository includes an MIT-licensed converter in `tools/apple_emoji/`:

```sh
python3 -m pip install fonttools Pillow PyYAML uharfbuzz
tools/convert-apple-emoji.sh /path/AppleColorEmoji.ttc /path/AndroidColorEmoji.ttf
```

Then copy the result to the phone and apply it from **Action → 9) → 4) Apply a
custom Android emoji font** with the path. Reboot. Remove it from **Action → 9)
→ 6) Remove emoji overlay**.

The converter is vendored from
[samuelngs/apple-emoji-ttf](https://github.com/samuelngs/apple-emoji-ttf) under
the MIT licence. The Apple font is not part of the module. Apple's licence
still applies to the font you supply.

## Why the module ships Inter and Twemoji

Inter (SIL OFL) and Twemoji (CC-BY 4.0) are redistributable. They give a clean
Apple-like UI and a colour emoji set without shipping Apple assets. Use the
Apple paths only with files you are allowed to use.

## OnePlus Nord CE 3 Lite

The Nord CE 3 Lite has a 6.72" IPS LCD, not an OLED panel. Apple-style fonts and
dark UI work normally. "OLED-like" mode is a dark/night/reduced-white mode; it
cannot make an LCD black like OLED.
