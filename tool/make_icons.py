"""Generates the QuickBite launcher icons (Android + web) from code.

Brand gradient (#FF4B3A -> #FF8A3D) with the Material "delivery dining"
scooter glyph in white. Run from the project root:

    python tool/make_icons.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
FONT = Path(r"D:\flutter\bin\cache\artifacts\material_fonts\MaterialIcons-Regular.otf")
GLYPH = chr(0xF699)  # Icons.delivery_dining_rounded
START, END = (0xFF, 0x4B, 0x3A), (0xFF, 0x8A, 0x3D)
S = 1024  # master size


def gradient(size: int) -> Image.Image:
    """Diagonal brand gradient, top-left to bottom-right."""
    img = Image.new("RGB", (size, size))
    px = img.load()
    for y in range(size):
        for x in range(size):
            t = (x + y) / (2 * (size - 1))
            px[x, y] = tuple(round(a + (b - a) * t) for a, b in zip(START, END))
    return img


def glyph_layer(size: int, scale: float) -> Image.Image:
    """White scooter glyph centred on a transparent canvas; scale = glyph/size."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    font = ImageFont.truetype(str(FONT), int(size * scale))
    d = ImageDraw.Draw(layer)
    l, t, r, b = d.textbbox((0, 0), GLYPH, font=font)
    d.text(((size - (r - l)) / 2 - l, (size - (b - t)) / 2 - t), GLYPH, font=font, fill="white")
    return layer


def rounded_icon(scale=0.66, radius=0.23) -> Image.Image:
    base = gradient(S).convert("RGBA")
    base.alpha_composite(glyph_layer(S, scale))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, S - 1, S - 1), radius=int(S * radius), fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(base, (0, 0), mask)
    return out


def full_bleed(scale: float) -> Image.Image:
    base = gradient(S).convert("RGBA")
    base.alpha_composite(glyph_layer(S, scale))
    return base


def save(img: Image.Image, size: int, path: Path) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    img.resize((size, size), Image.LANCZOS).save(path)
    print("wrote", path.relative_to(ROOT), f"{size}x{size}")


def main() -> None:
    rounded = rounded_icon()
    maskable = full_bleed(0.50)  # glyph inside the 80% safe zone
    foreground = glyph_layer(S, 0.42)  # adaptive icon foreground (66% safe zone)

    res = ROOT / "android/app/src/main/res"
    for folder, legacy, adaptive in [
        ("mipmap-mdpi", 48, 108),
        ("mipmap-hdpi", 72, 162),
        ("mipmap-xhdpi", 96, 216),
        ("mipmap-xxhdpi", 144, 324),
        ("mipmap-xxxhdpi", 192, 432),
    ]:
        save(rounded, legacy, res / folder / "ic_launcher.png")
        save(foreground, adaptive, res / folder / "ic_launcher_foreground.png")

    # iOS wants square, opaque icons (the system rounds the corners).
    ios = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    ios_icon = full_bleed(0.58).convert("RGB")
    for png in sorted(ios.glob("Icon-App-*.png")):
        size = Image.open(png).size[0]
        save(ios_icon, size, png)

    web = ROOT / "web"
    save(rounded, 192, web / "icons/Icon-192.png")
    save(rounded, 512, web / "icons/Icon-512.png")
    save(maskable, 192, web / "icons/Icon-maskable-192.png")
    save(maskable, 512, web / "icons/Icon-maskable-512.png")
    save(rounded, 64, web / "favicon.png")


if __name__ == "__main__":
    main()
