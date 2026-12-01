"""Generate the original waveform app icon. Requires Pillow; no source artwork."""

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw


def main():
    root = Path(__file__).resolve().parent.parent
    size = 1024
    image = Image.new("RGB", (size, size), (8, 13, 22))
    draw = ImageDraw.Draw(image)
    draw.ellipse((176, 176, 848, 848), outline=(81, 112, 138), width=12)
    points = []
    for x in range(248, 777):
        t = (x - 248) / 528
        envelope = math.sin(math.pi * t) ** 2
        y = 512 - 150 * envelope * math.sin(8 * math.pi * t)
        points.append((x, round(y)))
    draw.line(points, fill=(192, 222, 241), width=24, joint="curve")
    image.save(root / "icon.png")

    assets = root / "PrydaPlayer/Resources/Assets.xcassets/AppIcon.appiconset"
    manifest = json.loads((assets / "Contents.json").read_text())
    for item in manifest["images"]:
        width = round(float(item["size"].split("x")[0]) * float(item["scale"][:-1]))
        image.resize((width, width), Image.Resampling.LANCZOS).save(assets / item["filename"])


if __name__ == "__main__":
    main()
