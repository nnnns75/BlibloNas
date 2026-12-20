"""Affiches et fonds inventés pour les captures du README (aucune œuvre réelle)."""
import math, os, random
from PIL import Image, ImageDraw, ImageFont

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "art")
FONT = "/usr/share/fonts/noto/NotoSans-Bold.ttf"
TITLES = {
    "aurore": "L'Aurore de Verre", "phare": "Le Phare Oublié", "orbite1": "Orbite", "orbite2": "Orbite II",
    "jardin": "Jardin d'Hiver", "cargo": "Cargo de Nuit", "quartier": "Quartier Nord", "marees": "Les Marées",
    "kitsune": "Lame du Renard", "nuage": "Ciel Mécanique",
}


def scene(size, seed):
    random.seed(seed)
    w, h = size
    hue = random.random()

    def color(offset, light):
        import colorsys
        return tuple(int(255 * c) for c in colorsys.hls_to_rgb((hue + offset) % 1, light, 0.6))

    top, bottom = color(0, 0.16), color(0.12, 0.52)
    image = Image.new("RGB", size)
    draw = ImageDraw.Draw(image)
    for y in range(h):
        t = y / h
        draw.line([(0, y), (w, y)], fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bottom)))
    r = int(min(w, h) * random.uniform(0.14, 0.24))
    cx, cy = int(w * random.uniform(0.3, 0.75)), int(h * random.uniform(0.25, 0.42))
    draw.ellipse([cx - r, cy - r, cx + r, cy + r], fill=color(0.5, 0.75))
    for layer in range(3):
        base = h * (0.55 + 0.12 * layer)
        points = [(0, h)]
        phase = random.random() * 6
        for x in range(0, w + 40, 40):
            points.append((x, base + math.sin(x / w * 7 + phase) * h * 0.05 + random.uniform(-h, h) * 0.02))
        points.append((w, h))
        draw.polygon(points, fill=color(0.05 * layer, 0.22 - 0.07 * layer))
    return image


def title(image, text):
    draw = ImageDraw.Draw(image)
    w, h = image.size
    size = int(w * 0.13)
    while True:
        font = ImageFont.truetype(FONT, size)
        words, lines = text.upper().split(), [""]
        for word in words:
            trial = (lines[-1] + " " + word).strip()
            if draw.textlength(trial, font=font) <= w * 0.86 or not lines[-1]:
                lines[-1] = trial
            else:
                lines.append(word)
        if all(draw.textlength(line, font=font) <= w * 0.86 for line in lines):
            break
        size -= 4
    y = h * 0.92 - len(lines) * size * 1.15
    for line in lines:
        draw.text(((w - draw.textlength(line, font=font)) / 2, y), line, font=font, fill="white")
        y += size * 1.15


os.makedirs(OUT, exist_ok=True)
for n, (key, name) in enumerate(sorted(TITLES.items())):
    poster = scene((500, 750), n * 7 + 3)
    title(poster, name)
    poster.save(os.path.join(OUT, key + "-poster.jpg"), quality=85)
    scene((1280, 720), n * 7 + 3).save(os.path.join(OUT, key + "-back.jpg"), quality=82)
