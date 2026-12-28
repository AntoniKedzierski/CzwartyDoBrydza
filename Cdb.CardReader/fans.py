"""Photographs of a hand of cards that nobody took: a fan held in a hand or cards spread on a table, with everything that is in the picture known.

    python fans.py --count 12 --seed 1    writes samples/<seed>.jpg and samples/sheet.jpg with the corners marked
"""

import argparse
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass
from pathlib import Path

import cv2
import numpy as np

from cards import CODES
from faces import WIDTH, face, random_deck

# Each photograph is made in a process of its own, so OpenCV must not start threads on top of that.
cv2.setNumThreads(1)

# Drawing fresh noise for every pixel would take longer than everything else, so each picture takes a piece of the same one.
GRAIN = np.random.default_rng(0).standard_normal((1400, 1400, 3), np.float32)


@dataclass
class Corner:
    """A printed corner in the picture. One seen only in part is neither there nor missing, so the training leaves it out."""

    code: str
    x: float
    y: float
    size: float
    seen: float

    @property
    def visible(self) -> bool:
        return self.seen >= 0.8

    @property
    def doubtful(self) -> bool:
        return 0.2 < self.seen < 0.8


def move(x: float, y: float) -> np.ndarray:
    return np.array([[1, 0, x], [0, 1, y], [0, 0, 1]], float)


def turn(angle: float) -> np.ndarray:
    c, s = np.cos(angle), np.sin(angle)
    return np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])


def scale(factor: float) -> np.ndarray:
    return np.diag([factor, factor, 1.0])


def project(matrix: np.ndarray, points) -> np.ndarray:
    points = np.column_stack([np.asarray(points, float), np.ones(len(points))]) @ matrix.T
    return points[:, :2] / points[:, 2:]


# --- Where the cards lie ---

def fan(rng: np.random.Generator, count: int, height: int) -> list[np.ndarray]:
    """Cards turned about a point somewhere under the hand, each lying on the one before it."""
    reach = height * rng.uniform(1.1, 2.3)
    # Whoever takes the picture spreads the cards until the corners show, though not always evenly.
    spread = min(WIDTH * rng.uniform(0.19, 0.33) / reach * (count - 1), np.radians(150))
    steps = np.cumsum(np.concatenate([[0], rng.uniform(0.75, 1.25, count - 1)])) if count > 1 else np.zeros(1)
    angles = (steps / max(steps[-1], 1) - 0.5) * spread + rng.normal(0, 0.012, count)
    return [turn(angle) @ move(rng.normal(0, 4), rng.normal(0, 7)) @ move(-WIDTH / 2, -reach) for angle in angles]


def rows(rng: np.random.Generator, count: int, height: int) -> list[np.ndarray]:
    """Cards laid on the table in one to three rows, with only a strip of each showing."""
    lines = int(rng.integers(1, 4)) if count > 6 else 1
    step = WIDTH * rng.uniform(0.24, 0.5)
    drop = height * rng.uniform(0.35, 1.08)
    placed = []
    for line, indices in enumerate(np.array_split(np.arange(count), lines)):
        for place, _ in enumerate(indices):
            tilt = turn(rng.normal(0, 0.03))
            placed.append(move(place * step + rng.normal(0, 6), line * drop + rng.normal(0, 7)) @ tilt)
    return placed


def camera(rng: np.random.Generator, outlines: np.ndarray, size: tuple[int, int]) -> np.ndarray:
    """Tilts the cards, looks at them at a slant and brings them into the frame, though never so close that a single card fills it."""
    height, width = size
    center = outlines.mean(axis=0)
    extent = np.ptp(outlines, axis=0).max()
    slant = np.eye(3)
    slant[2, :2] = rng.uniform(-0.28, 0.28, 2) / extent
    view = slant @ turn(rng.normal(0, 0.2)) @ move(*-center)

    seen = project(view, outlines)
    low, high = seen.min(axis=0), seen.max(axis=0)
    factor = min(width / (high[0] - low[0]), height / (high[1] - low[1])) * rng.uniform(0.72, 1.04)
    factor = min(factor, min(size) * rng.uniform(0.3, 0.55) / WIDTH)
    shift = np.array([width, height]) * (0.5 + rng.normal(0, 0.03, 2))
    return move(*shift) @ scale(factor) @ move(*-(low + high) / 2) @ view


# --- What is around them ---

def smooth_noise(rng: np.random.Generator, size: tuple[int, int], cells: int) -> np.ndarray:
    grid = rng.random((cells, cells, 3)).astype(np.float32)
    return cv2.resize(grid, (size[1], size[0]), interpolation=cv2.INTER_CUBIC)


def background(rng: np.random.Generator, size: tuple[int, int]) -> np.ndarray:
    height, width = size
    kind = rng.random()
    base = rng.uniform(20, 225, 3) if kind < 0.7 else np.array([rng.uniform(30, 80), rng.uniform(80, 130), rng.uniform(20, 70)])
    image = np.full((height, width, 3), base, np.float32)
    image += (smooth_noise(rng, size, int(rng.integers(2, 6))) - 0.5) * rng.uniform(10, 110)

    if kind < 0.3:
        grain = np.tile(rng.normal(0, 1, (height, 1, 1)).astype(np.float32), (1, width, 1))
        grain = cv2.GaussianBlur(grain, (0, 0), sigmaX=1, sigmaY=rng.uniform(1, 5)).reshape(height, width, 1)
        image += grain / max(grain.std(), 1e-3) * rng.uniform(4, 16)

    # OpenCV writes only on whole numbers.
    image = np.clip(image, 0, 255).astype(np.uint8)
    for _ in range(int(rng.integers(0, 14))):
        color = tuple(float(value) for value in rng.uniform(0, 255, 3))
        x, y = int(rng.integers(0, width)), int(rng.integers(0, height))
        shape = rng.random()
        if shape < 0.45:
            box = cv2.boxPoints(((x, y), tuple(rng.uniform(30, 420, 2)), rng.uniform(0, 90)))
            cv2.fillConvexPoly(image, box.astype(np.int32), color)
        elif shape < 0.7:
            cv2.ellipse(image, (x, y), tuple(int(v) for v in rng.integers(10, 170, 2)), rng.uniform(0, 180), 0, 360, color, -1)
        else:
            # Letters and digits that are not on any card.
            text = ''.join(rng.choice(list('AKQJDW0123456789abcdefghijk'), int(rng.integers(1, 8))))
            cv2.putText(image, text, (x, y), int(rng.integers(0, 5)), rng.uniform(0.6, 2.6), color, int(rng.integers(1, 5)), cv2.LINE_AA)

    if rng.random() < 0.7:
        image = cv2.GaussianBlur(image, (0, 0), rng.uniform(0.6, 9))
    return image.astype(np.float32)


def finger(rng: np.random.Generator, image: np.ndarray, owner: np.ndarray, tip: np.ndarray, away: np.ndarray, thick: float, skin: np.ndarray) -> None:
    end = tip + away * thick * rng.uniform(4, 9)
    height, width = owner.shape
    x0, y0 = np.maximum(np.minimum(tip, end) - thick, 0).astype(int)
    x1, y1 = np.minimum(np.maximum(tip, end) + thick, [width, height]).astype(int)
    if x0 >= x1 or y0 >= y1:
        return

    image, owner = image[y0:y1, x0:x1], owner[y0:y1, x0:x1]
    mask = np.zeros(owner.shape, np.uint8)
    cv2.line(mask, (int(tip[0] - x0), int(tip[1] - y0)), (int(end[0] - x0), int(end[1] - y0)), 255, max(3, int(thick)), cv2.LINE_AA)
    shade = cv2.GaussianBlur(mask, (0, 0), max(1.0, thick / 5)).astype(np.float32)[..., None] / 255
    alpha = mask.astype(np.float32)[..., None] / 255
    image[:] = image * (1 - alpha) + skin * (0.55 + 0.5 * shade) * alpha
    owner[mask > 127] = -1


# --- What the camera does ---

def develop(rng: np.random.Generator, image: np.ndarray) -> np.ndarray:
    height, width = image.shape[:2]
    image = image * (1 + (smooth_noise(rng, (height, width), 2)[..., :1] - 0.5) * np.float32(rng.uniform(0, 0.8)))

    if rng.random() < 0.35:
        glare = np.zeros((height, width), np.float32)
        middle = (int(rng.integers(0, width)), int(rng.integers(0, height)))
        cv2.ellipse(glare, middle, (int(rng.integers(30, 260)), int(rng.integers(12, 80))), rng.uniform(0, 180), 0, 360, 1, -1)
        image = image + cv2.GaussianBlur(glare, (0, 0), rng.uniform(12, 50))[..., None] * np.float32(rng.uniform(20, 120))

    # Exposure, white balance and contrast, one curve for each color.
    levels = np.arange(256, dtype=np.float32)[:, None] * (rng.uniform(0.45, 1.2) * rng.uniform(0.82, 1.12, 3))
    curves = (255 * (np.clip(levels, 0, 255) / 255) ** rng.uniform(0.75, 1.3)).astype(np.uint8)
    image = cv2.LUT(np.clip(image, 0, 255).astype(np.uint8), curves[:, None, :]).astype(np.float32)

    blur = rng.random()
    if blur < 0.45:
        image = cv2.GaussianBlur(image, (0, 0), rng.uniform(0.4, 1.7))
    elif blur < 0.65:
        length = int(rng.integers(3, 9))
        kernel = np.zeros((length, length), np.float32)
        kernel[length // 2] = 1 / length
        kernel = cv2.warpAffine(kernel, cv2.getRotationMatrix2D((length / 2 - 0.5, length / 2 - 0.5), rng.uniform(0, 180), 1), (length, length))
        image = cv2.filter2D(image, -1, kernel / kernel.sum())

    y, x = int(rng.integers(0, 1400 - height + 1)), int(rng.integers(0, 1400 - width + 1))
    image = image + GRAIN[y:y + height, x:x + width] * np.float32(rng.uniform(0.5, 11))
    _, packed = cv2.imencode('.jpg', np.clip(image, 0, 255).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, int(rng.integers(45, 96))])
    return cv2.imdecode(packed, cv2.IMREAD_COLOR)


# --- Putting it together ---

def lay(image: np.ndarray, owner: np.ndarray, place: np.ndarray, picture: np.ndarray, index: int, shadow: float) -> None:
    """Draws one card over what is already there, with the shadow it throws on it."""
    height, width = owner.shape
    tall = picture.shape[0]
    outline = project(place, [(0, 0), (WIDTH, 0), (WIDTH, tall), (0, tall)])
    x0, y0 = np.maximum(np.floor(outline.min(axis=0)).astype(int) - 14, 0)
    x1, y1 = np.minimum(np.ceil(outline.max(axis=0)).astype(int) + 14, [width, height])
    if x0 >= x1 or y0 >= y1:
        return

    shape = np.zeros((tall, WIDTH), np.uint8)
    radius = 16
    cv2.rectangle(shape, (radius, 0), (WIDTH - radius - 1, tall - 1), 255, -1)
    cv2.rectangle(shape, (0, radius), (WIDTH - 1, tall - radius - 1), 255, -1)
    for x in (radius, WIDTH - radius - 1):
        for y in (radius, tall - radius - 1):
            cv2.circle(shape, (x, y), radius, 255, -1)

    local, size = move(-x0, -y0) @ place, (int(x1 - x0), int(y1 - y0))
    alpha = cv2.warpPerspective(shape, local, size, flags=cv2.INTER_LINEAR).astype(np.float32)[..., None] / 255
    card = cv2.warpPerspective(picture, local, size, flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE).astype(np.float32)

    # Printers leave an edge that shows where one white card ends and the next begins; so does the shadow.
    edge = cv2.erode(alpha[..., 0], np.ones((3, 3)))[..., None]
    dark = cv2.blur(cv2.blur(alpha[..., 0], (11, 11)), (11, 11))[..., None] * np.float32(shadow)

    area = image[y0:y1, x0:x1]
    area *= (1 - dark) * (1 - alpha)
    area += card * (alpha * (1 - np.float32(0.35) * (alpha - edge)))
    owner[y0:y1, x0:x1][alpha[..., 0] > 0.5] = index


def seen_part(owner: np.ndarray, index: int, polygon: np.ndarray) -> float:
    height, width = owner.shape
    x0, y0 = np.floor(polygon.min(axis=0)).astype(int)
    x1, y1 = np.ceil(polygon.max(axis=0)).astype(int) + 1
    mask = np.zeros((y1 - y0, x1 - x0), np.uint8)
    cv2.fillConvexPoly(mask, np.round(polygon - [x0, y0]).astype(np.int32), 1)

    left, top, right, bottom = max(x0, 0), max(y0, 0), min(x1, width), min(y1, height)
    if left >= right or top >= bottom:
        return 0.0
    inside = mask[top - y0:bottom - y0, left - x0:right - x0] == 1
    return float(np.count_nonzero(owner[top:bottom, left:right][inside] == index) / max(1, mask.sum()))


def photograph(seed: int, size: tuple[int, int] = (768, 1024)) -> tuple[np.ndarray, list[Corner]]:
    """One picture with the corners of its cards. The same seed always gives the same one."""
    rng = np.random.default_rng(seed)
    deck = random_deck(rng)

    count = 13 if rng.random() < 0.7 else int(rng.integers(1, 14))
    codes = [CODES[index] for index in rng.permutation(52)[:count]]
    if rng.random() < 0.75:
        suits, ranks = ''.join(rng.permutation(list('cdhs'))), 'AKQJT98765432'
        codes.sort(key=lambda code: (suits.index(code[1]), ranks.index(code[0])))

    faces = [face(deck, code) for code in codes]
    tall = faces[0].image.shape[0]
    held = rng.random() < 0.72
    places = (fan if held else rows)(rng, count, tall)

    edges = [(0, 0), (WIDTH, 0), (WIDTH, tall), (0, tall)]
    view = camera(rng, np.vstack([project(place, edges) for place in places]), size)
    places = [view @ place for place in places]

    image = background(rng, size)
    owner = np.full(size, -1, np.int16)
    shadow = rng.uniform(0.1, 0.55)
    for index, (place, card) in enumerate(zip(places, faces)):
        lay(image, owner, place, card.image, index, shadow)

    if held:
        skin = np.array([[95, 125, 190], [120, 155, 215], [140, 175, 230], [60, 85, 135], [40, 60, 100]][int(rng.integers(0, 5))], np.float32)
        middle = places[count // 2]
        thick = np.linalg.norm(np.diff(project(middle, [(0, tall), (WIDTH, tall)]), axis=0)) * rng.uniform(0.24, 0.34)
        down = np.diff(project(middle, [(WIDTH / 2, tall / 2), (WIDTH / 2, tall)]), axis=0)[0]
        down /= np.linalg.norm(down)
        for _ in range(int(rng.integers(1, 5))):
            tip = project(middle, [(WIDTH * rng.uniform(-0.6, 1.6), tall * rng.uniform(0.62, 1.02))])[0]
            finger(rng, image, owner, tip, down @ turn(rng.normal(0, 0.4))[:2, :2], thick, skin)

    corners = []
    for index, (place, card, code) in enumerate(zip(places, faces, codes)):
        for x0, y0, x1, y1, _ in card.corners:
            half = (y0 + y1) / 2
            # Both the rank and the suit have to show, or the card cannot be told.
            parts = [project(place, [(x0, a), (x1, a), (x1, b), (x0, b)]) for a, b in ((y0, half), (half, y1))]
            (x, y), = project(place, [((x0 + x1) / 2, half)])
            tallness = np.linalg.norm(np.diff(project(place, [(x0, y0), (x0, y1)]), axis=0))
            corners.append(Corner(code, float(x), float(y), float(tallness), min(seen_part(owner, index, part) for part in parts)))

    return develop(rng, image), corners


def marked(image: np.ndarray, corners: list[Corner]) -> np.ndarray:
    image = image.copy()
    for corner in corners:
        if corner.visible or corner.doubtful:
            color = (0, 200, 0) if corner.visible else (0, 160, 255)
            cv2.circle(image, (round(corner.x), round(corner.y)), round(corner.size * 0.62), color, 2, cv2.LINE_AA)
            cv2.putText(image, corner.code, (round(corner.x) - 14, round(corner.y - corner.size * 0.7)), 0, 0.65, color, 2, cv2.LINE_AA)
    return image


def sample(seed: int) -> np.ndarray:
    size = (1024, 768) if seed % 3 == 0 else (768, 1024)
    image, corners = photograph(seed, size)
    cv2.imwrite(str(Path(__file__).parent / 'samples' / f'{seed}.jpg'), image)
    tile = np.zeros((1024, 1024, 3), np.uint8)
    tile[:size[0], :size[1]] = marked(image, corners)
    return tile


if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('--count', type=int, default=12)
    parser.add_argument('--seed', type=int, default=0)
    options = parser.parse_args()

    folder = Path(__file__).parent / 'samples'
    folder.mkdir(exist_ok=True)
    with ProcessPoolExecutor(8) as pool:
        tiles = list(pool.map(sample, range(options.seed, options.seed + options.count)))

    lines = [np.hstack((tiles[start:start + 3] + [np.zeros_like(tiles[0])] * 2)[:3]) for start in range(0, len(tiles), 3)]
    cv2.imwrite(str(folder / 'sheet.jpg'), cv2.resize(np.vstack(lines), None, fx=0.6, fy=0.6, interpolation=cv2.INTER_AREA))
