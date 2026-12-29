"""Crop a shot to a CSS-pixel box, at the shot's device scale.

    uv run --with pillow python tern/demo/crop.py SRC DST X Y W H [SCALE]

The box comes from the shot's layout JSON: the `.wgc` element's `rect` for the
card, expanded by the margin you want around it.
"""
import sys

from PIL import Image

src, dst, x, y, w, h = sys.argv[1:7]
scale = float(sys.argv[7]) if len(sys.argv) > 7 else 1.0
image = Image.open(src)
box = (
    round(float(x) * scale),
    round(float(y) * scale),
    round((float(x) + float(w)) * scale),
    round((float(y) + float(h)) * scale),
)
image.crop(box).save(dst)
print(dst, image.crop(box).size)
