#!/usr/bin/env python3
"""Build the app icon assets from the v2.4 master artwork.

Input : Design/AppIcon-master.webp
        (1024x1024, RGB, NO alpha — the supplied cartoon artwork:
        a dazzled character shielding his eyes from a blindingly
        bright laptop, on a black squircle with opaque white
        outside the corners. Used exactly as drawn.)
        The artwork's squircle fills nearly the whole canvas:
        measured non-white edge samples (x-extent of the artwork at
        y = 20 / 60 / 120 px) fit a rounded rectangle spanning the
        full canvas with a corner radius of ~230 px (~22.5% of the
        edge), so the mask below uses exactly that geometry.
Output: Design/AppIcon-1024.png            (squircle-masked master)
        Design/AppIcon.iconset/*.png       (full Apple iconset)
        Resources/AppIcon.icns             (built with Pillow;
                                            Design/make_icns.sh is the
                                            native iconutil path on a Mac)
        website/AppIcon.png                (copy of the 1024 master)

Corner check: after building, the script asserts that all four
corner pixels of AppIcon-1024.png have alpha == 0 and prints them.
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
DESIGN = ROOT / "Design"
RESOURCES = ROOT / "Resources"
WEBSITE = ROOT / "website"
MASTER = DESIGN / "AppIcon-master.webp"

SIZE = 1024
# Squircle fitted to the artwork's own shape (measured, see header),
# so the white corners become transparent without clipping the art.
BOX = (0, 0, SIZE - 1, SIZE - 1)
RADIUS = 230  # ~22.5% of the edge


def masked_master() -> Image.Image:
    art = Image.open(MASTER).convert("RGB").resize((SIZE, SIZE), Image.LANCZOS)
    mask = Image.new("L", (SIZE, SIZE), 0)
    draw = ImageDraw.Draw(mask)
    draw.rounded_rectangle(BOX, radius=RADIUS, fill=255)
    # Slight blur softens the mask edge against the artwork's rim.
    mask = mask.filter(ImageFilter.GaussianBlur(1.0))
    out = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    out.paste(art, (0, 0), mask)
    return out


def main() -> None:
    master = masked_master()
    master_path = DESIGN / "AppIcon-1024.png"
    master.save(master_path)
    print("wrote", master_path, master.size, master.mode)

    # Corner-alpha verification (acceptance: all four corners == 0).
    px = master.load()
    corners = {
        "top-left": px[0, 0], "top-right": px[SIZE - 1, 0],
        "bottom-left": px[0, SIZE - 1], "bottom-right": px[SIZE - 1, SIZE - 1],
    }
    for name, rgba in corners.items():
        print(f"corner {name}: rgba={rgba} alpha={rgba[3]}")
    assert all(rgba[3] == 0 for rgba in corners.values()), "corner alpha != 0"

    iconset = DESIGN / "AppIcon.iconset"
    iconset.mkdir(exist_ok=True)
    entries = [
        ("icon_16x16.png", 16), ("icon_16x16@2x.png", 32),
        ("icon_32x32.png", 32), ("icon_32x32@2x.png", 64),
        ("icon_128x128.png", 128), ("icon_128x128@2x.png", 256),
        ("icon_256x256.png", 256), ("icon_256x256@2x.png", 512),
        ("icon_512x512.png", 512), ("icon_512x512@2x.png", 1024),
    ]
    for name, px_size in entries:
        master.resize((px_size, px_size), Image.LANCZOS).save(iconset / name)
    print("wrote iconset:", ", ".join(n for n, _ in entries))

    RESOURCES.mkdir(exist_ok=True)
    icns_path = RESOURCES / "AppIcon.icns"
    master.save(icns_path, format="ICNS",
                sizes=[(16, 16), (32, 32), (64, 64), (128, 128),
                       (256, 256), (512, 512), (1024, 1024)])
    print("wrote", icns_path, icns_path.stat().st_size, "bytes")

    if WEBSITE.is_dir():
        web_icon = WEBSITE / "AppIcon.png"
        master.save(web_icon)
        print("wrote", web_icon)


if __name__ == "__main__":
    main()
