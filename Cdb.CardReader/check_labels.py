"""Lays out what the generator says is in its pictures: a row for each card, cut out of random photographs and stood upright.

A label that is wrong shows up as the odd one out in its row. Writes samples/labels_<suit>.jpg.
"""

from collections import defaultdict
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import cv2
import numpy as np

from cards import CODES, RANKS, SUITS
from fans import photograph

COLUMNS, TILE = 18, 72


def cut(seed: int):
    image, corners = photograph(seed)
    found, height = [], image.shape[0]
    for corner in corners:
        if corner.visible:
            half = round(corner.size * 0.75)
            padded = cv2.copyMakeBorder(image, half, half, half, half, cv2.BORDER_REPLICATE)
            x, y = round(corner.x), round(corner.y)
            found.append((corner.code, cv2.resize(padded[y:y + 2 * half, x:x + 2 * half], (TILE, TILE), interpolation=cv2.INTER_AREA)))
    whole = {corner.code for corner in corners if corner.visible}
    return found, len({corner.code for corner in corners}), len(whole), [corner.size for corner in corners if corner.visible]


if __name__ == '__main__':
    tiles, dealt, whole, sizes = defaultdict(list), [], [], []
    with ProcessPoolExecutor(16) as pool:
        for found, all_cards, seen, tall in pool.map(cut, range(10_000, 10_600), chunksize=10):
            dealt.append(all_cards)
            whole.append(seen)
            sizes += tall
            for code, tile in found:
                tiles[code].append(tile)

    folder = Path(__file__).parent / 'samples'
    folder.mkdir(exist_ok=True)
    for suit in SUITS:
        lines = [np.hstack((tiles[rank + suit] + [np.zeros((TILE, TILE, 3), np.uint8)] * COLUMNS)[:COLUMNS]) for rank in RANKS]
        cv2.imwrite(str(folder / f'labels_{suit}.jpg'), np.vstack(lines))

    dealt, whole = np.array(dealt), np.array(whole)
    print(f'{len(dealt)} zdjęć, {dealt.sum()} kart, z czytelnym rogiem {whole.sum() / dealt.sum():.1%}; całe ręce czytelne: {np.mean(dealt == whole):.0%}')
    print('przykładów na kartę:', min(len(tiles[code]) for code in CODES), '-', max(len(tiles[code]) for code in CODES))
    print('wysokość rogu w pikselach (5%, połowa, 95%):', np.percentile(sizes, [5, 50, 95]).round())
