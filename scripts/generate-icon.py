"""Generate missing app icons; preserve local artwork. Requires Pillow."""

import json
import math
from pathlib import Path

from PIL import Image, ImageDraw


def main():
    root = Path(__file__).resolve().parent.parent
    assets = root / "PrydaPlayer/Resources/Assets.xcassets/AppIcon.appiconset"
    manifest = json.loads((assets / "Contents.json").read_text())
    if (root / "icon.png").exists() and all((assets / item["filename"]).exists() for item in manifest["images"]):
        print("Keeping existing local app icon.")
        return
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
    if (root / "icon.png").exists():
        with Image.open(root / "icon.png") as local_image:
            image = local_image.convert("RGB")
    else:
        image.save(root / "icon.png")

    for item in manifest["images"]:
        if (assets / item["filename"]).exists():
            continue
        width = round(float(item["size"].split("x")[0]) * float(item["scale"][:-1]))
        image.resize((width, width), Image.Resampling.LANCZOS).save(assets / item["filename"])


if __name__ == "__main__":
    main()
