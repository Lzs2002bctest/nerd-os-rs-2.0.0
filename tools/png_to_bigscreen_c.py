#!/usr/bin/env python3
"""Regenerate the 480x320 LVGL C images of a theme from its PNGs.

Reads   main/displays/images/themes/<theme>/Raw Images/resized_<screen>.png
Writes  main/displays/images/themes/<theme>/bigscreen/ui_img_<screen>_png.c

The artwork is authored for the 320x170 panel; the 480x320 variant is the same
art stretched to the wide panel (a Lanczos resize, which is what the upstream
NerdQaxePlus2 resized_*.png files are). `--resize` creates the missing
resized_*.png from Raw Images/<screen>.png at --width/--height.

Output format matches the existing files: LV_IMG_CF_INDEXED_8BIT (256-entry
BGRA8888 palette + 8-bit indices), RGB565 values stored MSB-first because the
firmware builds with CONFIG_LV_COLOR_16_SWAP=y (lv_conf.h is not used).

If a PNG has more than 256 distinct RGB565 colours it is quantized to 256
colours with Pillow's MEDIANCUT, no dithering. Transparent pixels are composited
on black (the screen background).
"""
import argparse
import pathlib
import sys

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1]
THEMES = ROOT / "main" / "displays" / "images" / "themes"


def load_rgb(png: pathlib.Path) -> Image.Image:
    im = Image.open(png)
    if im.mode == "RGBA":
        bg = Image.new("RGBA", im.size, (0, 0, 0, 255))
        im = Image.alpha_composite(bg, im)
    return im.convert("RGB")


def to_indexed(im: Image.Image):
    """Return (palette_rgb565[<=256], indices bytes, was_quantized)."""
    pixels = list(im.getdata())
    vals = [((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3) for r, g, b in pixels]
    colors = list(dict.fromkeys(vals))
    if len(colors) <= 256:
        lookup = {v: i for i, v in enumerate(colors)}
        return colors, bytes(lookup[v] for v in vals), False

    q = im.quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    pal = q.getpalette() or []
    pal565 = []
    for i in range(256):
        r, g, b = (pal[i * 3:i * 3 + 3] if len(pal) >= i * 3 + 3 else (0, 0, 0))
        pal565.append(((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3))
    return pal565, bytes(q.getdata()), True


def encode_palette_entry(val: int) -> bytes:
    """RGB565 -> expanded RGB888, stored as LVGL BGRA8888."""
    r, g, b = (val >> 11) & 31, (val >> 5) & 63, val & 31
    return bytes(((b << 3) | (b >> 2), (g << 2) | (g >> 4), (r << 3) | (r >> 2), 255))


def make_c(theme: str, screen: str, png_name: str, w: int, h: int, palette, indices: bytes, quantized: bool) -> str:
    palette_bytes = bytearray()
    for val in palette[:256]:
        palette_bytes.extend(encode_palette_entry(val))
    raw = bytes(palette_bytes) + indices
    lines = ['    ' + ', '.join(f'0x{x:02X}' for x in raw[i:i + 16]) + ',' for i in range(0, len(raw), 16)]
    var = f"ui_img_{theme}_{screen}_png"
    kind = "quantized 256-color" if quantized else "lossless"
    return (
        '#include "lvgl.h"\n\n'
        '#ifndef LV_ATTRIBUTE_MEM_ALIGN\n'
        '    #define LV_ATTRIBUTE_MEM_ALIGN\n'
        '#endif\n\n'
        f'// Indexed RGB565 palette ({kind}, tools/png_to_bigscreen_c.py)\n'
        f'// IMAGE DATA: {png_name}\n'
        f'const LV_ATTRIBUTE_MEM_ALIGN uint8_t {var}_data[] = {{\n'
        + '\n'.join(lines) + '\n'
        '};\n\n'
        f'const lv_img_dsc_t {var} = {{\n'
        '    .header.always_zero = 0,\n'
        f'    .header.w = {w},\n'
        f'    .header.h = {h},\n'
        f'    .data_size = sizeof({var}_data),\n'
        '    .header.cf = LV_IMG_CF_INDEXED_8BIT,\n'
        f'    .data = {var}_data\n'
        '};\n'
    )


def write_preview(out_path: pathlib.Path, w: int, h: int, palette, indices: bytes):
    rgb = bytearray()
    for i in indices:
        val = palette[i] if i < len(palette) else 0
        e = encode_palette_entry(val)
        rgb.extend((e[2], e[1], e[0]))
    Image.frombytes("RGB", (w, h), bytes(rgb)).save(out_path)


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--theme", default="NerdQaxePlus2", help="theme directory name (default: NerdQaxePlus2)")
    ap.add_argument("--width", type=int, default=480)
    ap.add_argument("--height", type=int, default=320)
    ap.add_argument("--resize", action="store_true",
                    help="create Raw Images/resized_*.png from Raw Images/<screen>.png when missing")
    ap.add_argument("--preview-dir", help="also write decoded preview PNGs here")
    args = ap.parse_args()

    theme_dir = THEMES / args.theme
    raw_dir = theme_dir / "Raw Images"
    if not raw_dir.is_dir():
        sys.exit(f"No {raw_dir}")

    if args.resize:
        for png in sorted(raw_dir.glob("*.png")):
            if png.name.startswith("resized_"):
                continue
            out = raw_dir / f"resized_{png.name}"
            if out.exists():
                continue
            im = load_rgb(png)
            im.resize((args.width, args.height), Image.LANCZOS).save(out)
            print(f"{out.name}: {im.size[0]}x{im.size[1]} -> {args.width}x{args.height}")

    preview_dir = pathlib.Path(args.preview_dir) if args.preview_dir else None
    if preview_dir:
        preview_dir.mkdir(parents=True, exist_ok=True)

    pngs = sorted(raw_dir.glob("resized_*.png"))
    if not pngs:
        sys.exit(f"No resized_*.png found in {raw_dir} (use --resize)")

    for png in pngs:
        screen = png.stem[len("resized_"):]
        im = load_rgb(png)
        w, h = im.size
        palette, indices, quantized = to_indexed(im)
        out = theme_dir / "bigscreen" / f"ui_img_{screen}_png.c"
        out.parent.mkdir(parents=True, exist_ok=True)
        out.write_text(
            make_c(args.theme, screen, png.name, w, h, palette, indices, quantized),
            encoding="ascii", newline="\n")
        used = len(set(indices))
        print(f"{out.name}: {w}x{h}, {used} colors, {'quantized' if quantized else 'lossless'}, "
              f"{1024 + len(indices)} bytes")
        if preview_dir:
            write_preview(preview_dir / f"{screen}.png", w, h, palette, indices)


if __name__ == "__main__":
    main()
