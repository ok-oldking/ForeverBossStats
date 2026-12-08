"""Render the project's original geometric shield-and-bars emblem."""
from pathlib import Path
from PIL import Image, ImageDraw

assets = Path(__file__).resolve().parents[1] / "assets"
assets.mkdir(exist_ok=True)
image = Image.new("RGB", (512, 512), "#101a2a")
draw = ImageDraw.Draw(image)
shield = [(92, 76), (420, 76), (420, 248), (390, 340), (326, 405), (256, 448),
          (186, 405), (122, 340), (92, 248)]
draw.polygon(shield, fill="#243449", outline="#efbb55", width=14)
for x, top, color in [(162, 252, "#5aaebb"), (232, 204, "#e1993f"), (302, 152, "#efbb55")]:
    draw.rounded_rectangle((x, top, x + 48, 332), radius=7, fill=color)
draw.line((150, 356, 362, 356), fill="#efbb55", width=7)
image.save(assets / "icon.png")
image.resize((128, 128), Image.Resampling.LANCZOS).save(assets / "icon.tga")
print(assets / "icon.png")
