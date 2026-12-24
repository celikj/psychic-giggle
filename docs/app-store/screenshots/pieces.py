"""Cuts the pieces of the app's own screens that the store set shows: raw/<locale>/ -> pieces/<locale>/.

Usage: python pieces.py   (needs Pillow and numpy)
"""
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).parent
# name: (screen, block, x, y inside the block, width, height), in points on a 402 pt wide phone.
PIECES = {
    'runner': ('dark-phone-today-done', 4, 79, 18, 29, 29),
    'week': ('dark-phone-today-done', 4, 16, 66, 370, 54),
    'sleep': ('dark-phone-sleep-setup', 1, 16, 68, 370, 170),
    'chart': ('dark-phone-block-stats', 0, 16, 134, 370, 190),
}


def blocks(image, scale, gap=5, top=54):
    """The top of each run of rows that is not plain page, in points."""
    rows = np.asarray(image).astype(int)
    drawn = (abs(rows - rows[int(56 * scale), 4]).max(2) > 5).any(1)
    tops, last = [], None
    for y in range(int(top * scale), len(drawn)):
        if drawn[y]:
            if last is None or y - last > gap * scale:
                tops.append(round(y / scale))
            last = y
    return tops


for locale in ['en-US', 'tr', 'de-DE', 'es-ES', 'fr-FR']:
    out = HERE / 'pieces' / locale
    out.mkdir(parents=True, exist_ok=True)
    for name, (screen, block, x, dy, w, h) in PIECES.items():
        image = Image.open(HERE / 'raw' / locale / f'{screen}.png').convert('RGB')
        scale = image.width / 402
        y = blocks(image, scale)[block] + dy
        image.crop([int(v * scale) for v in (x, y, x + w, y + h)]).save(out / f'{name}.png')
print('ok')
