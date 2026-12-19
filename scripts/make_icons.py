"""Dessine le logo de BlibloNas et les catalogues d'icônes. Nécessite Pillow."""
import json
import shutil
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent / "Resources"
TOP, BOTTOM = (168, 85, 247), (79, 70, 229)
INFO = {"info": {"author": "xcode", "version": 1}}


def mark(size):
    """Le signe seul, sur fond transparent : un B en deux étagères, ouvert par un triangle de lecture."""
    n = size * 4
    u = n / 1000
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)
    box = lambda x0, y0, x1, y1, r, fill=255: d.rounded_rectangle((x0 * u, y0 * u, x1 * u, y1 * u), r * u, fill=fill)
    # Dos du livre.
    box(150, 90, 290, 910, 60)
    # Deux panses : la lettre B.
    box(330, 90, 770, 440, 175)
    box(330, 480, 850, 910, 215)
    box(330, 90, 620, 440, 40)
    box(330, 480, 660, 910, 40)
    # Triangle de lecture découpé dans la panse du bas.
    d.polygon([(490 * u, 575 * u), (490 * u, 815 * u), (700 * u, 695 * u)], fill=0)
    d.ellipse((470 * u, 200 * u, 600 * u, 330 * u), fill=0)

    gradient = Image.new("RGBA", (1, n))
    for y in range(n):
        t = y / (n - 1)
        gradient.putpixel((0, y), tuple(round(a + (b - a) * t) for a, b in zip(TOP, BOTTOM)) + (255,))
    image = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    image.paste(gradient.resize((n, n)), (0, 0), mask)
    return image.resize((size, size), Image.LANCZOS)


def canvas(width, height, background=True, logo=True, scale=0.72):
    image = Image.new("RGBA", (width, height), (0, 0, 0, 255 if background else 0))
    if logo:
        m = mark(round(min(width, height) * scale))
        image.alpha_composite(m, ((width - m.width) // 2, (height - m.height) // 2))
    return image


def write(folder, contents):
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "Contents.json").write_text(json.dumps({**contents, **INFO}, indent=1) + "\n")


def imageset(folder, width, height, idiom="tv", scales=(1, 2), opaque=False, **kwargs):
    images = []
    folder.mkdir(parents=True, exist_ok=True)
    for s in scales:
        name = f"image@{s}x.png"
        image = canvas(width * s, height * s, **kwargs)
        (image.convert("RGB") if opaque else image).save(folder / name)
        images.append({"filename": name, "idiom": idiom, "scale": f"{s}x"})
    write(folder, {"images": images})


def stack(folder, width, height, scales):
    layers = ["Devant", "Fond"]
    write(folder, {"layers": [{"filename": f"{n}.imagestacklayer"} for n in layers]})
    for name in layers:
        layer = folder / f"{name}.imagestacklayer"
        write(layer, {})
        front = name == "Devant"
        imageset(layer / "Content.imageset", width, height, scales=scales,
                 background=not front, logo=front, opaque=not front)


def main():
    shutil.rmtree(ROOT, ignore_errors=True)
    common = ROOT / "Common.xcassets"
    write(common, {})
    imageset(common / "Logo.imageset", 256, 256, idiom="universal", scales=(1, 2), background=False, scale=1.0)

    ios = ROOT / "iOS.xcassets"
    write(ios, {})
    icon = ios / "AppIcon.appiconset"
    icon.mkdir(parents=True, exist_ok=True)
    canvas(1024, 1024).convert("RGB").save(icon / "icon.png")
    write(icon, {"images": [{"filename": "icon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}]})

    tv = ROOT / "tvOS.xcassets"
    write(tv, {})
    brand = tv / "Brand.brandassets"
    stack(brand / "App Icon.imagestack", 400, 240, (1, 2))
    stack(brand / "App Store.imagestack", 1280, 768, (1,))
    imageset(brand / "Top Shelf.imageset", 1920, 720, opaque=True)
    imageset(brand / "Top Shelf Wide.imageset", 2320, 720, opaque=True)
    write(brand, {"assets": [
        {"filename": "App Icon.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "400x240"},
        {"filename": "App Store.imagestack", "idiom": "tv", "role": "primary-app-icon", "size": "1280x768"},
        {"filename": "Top Shelf.imageset", "idiom": "tv", "role": "top-shelf-image", "size": "1920x720"},
        {"filename": "Top Shelf Wide.imageset", "idiom": "tv", "role": "top-shelf-image-wide", "size": "2320x720"},
    ]})
    print("Icônes écrites dans", ROOT)


if __name__ == "__main__":
    main()
