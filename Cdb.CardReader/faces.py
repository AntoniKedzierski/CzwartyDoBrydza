"""Card faces: those of the downloaded decks, and the same art with corners drawn anew in another type, size and language."""

from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

from cards import CODES

DECKS = Path(__file__).parent / 'decks'
FONTS = Path('C:/Windows/Fonts')

WIDTH = 360

RANK_FONTS = [
    'arial', 'arialbd', 'ariblk', 'times', 'timesbd', 'pala', 'palab', 'verdana', 'tahoma', 'tahomabd', 'trebuc', 'trebucbd', 'calibri',
    'calibrib', 'cambriab', 'consolab', 'courbd', 'seguisb', 'framd', 'bahnschrift',
]
SUIT_FONTS = ['arial', 'times', 'tahomabd', 'consolab', 'courbd', 'seguisym', 'seguisb', 'framd']
SUIT_SIGNS = {'c': '♣', 'd': '♦', 'h': '♥', 's': '♠'}

# What a Polish deck prints instead of the queen and the jack.
POLISH = {'Q': 'D', 'J': 'W'}


@dataclass
class Face:
    image: np.ndarray
    # Where the rank with the suit under it is printed: x0, y0, x1, y1, and whether it stands upside down.
    corners: list[tuple[float, float, float, float, bool]]


@dataclass
class Deck:
    """One look shared by all the cards of a hand."""

    art: str
    redrawn: bool
    rank_font: str = ''
    suit_font: str = ''
    polish: bool = False
    four_corners: bool = False
    rank_height: float = 0
    suit_height: float = 0
    margin: float = 0
    ratio: float = 1.4
    paper: tuple[int, int, int] = (255, 255, 255)
    inks: dict[str, tuple[int, int, int]] | None = None


# The part of a card that holds the corner, as fractions of its width and height: for the court cards, whose frame comes close, and the rest.
CORNER_AREAS = {'knoll': ((0.128, 0.26), (0.165, 0.26)), 'saulspatz': ((0.25, 0.30), (0.25, 0.30)), 'fomin': ((0.13, 0.26), (0.165, 0.26))}


def available_decks() -> list[str]:
    return [name for name in CORNER_AREAS if len(list((DECKS / name).glob('*.png'))) == len(CODES)]


@lru_cache(maxsize=None)
def printed(art: str, code: str) -> Face:
    """A card just as it was downloaded."""
    image = cv2.imread(str(DECKS / art / f'{code}.png'), cv2.IMREAD_UNCHANGED)
    if image.shape[2] == 4:
        alpha = image[..., 3:] / 255
        image = (image[..., :3] * alpha + 255 * (1 - alpha)).astype(np.uint8)
    image = cv2.resize(image, (WIDTH, round(image.shape[0] * WIDTH / image.shape[1])), interpolation=cv2.INTER_AREA)
    height = image.shape[0]

    area = CORNER_AREAS[art][code[0] not in 'JQK']
    left, top, right, bottom = round(0.015 * WIDTH), round(0.012 * height), round(area[0] * WIDTH), round(area[1] * height)
    paper = image[round(0.03 * height), WIDTH // 2].astype(int)
    ink = np.abs(image[top:bottom, left:right].astype(int) - paper).max(axis=2) > 90
    ys, xs = np.nonzero(ink)
    x0, y0, x1, y1 = left + xs.min(), top + ys.min(), left + xs.max() + 1, top + ys.max() + 1

    return Face(image, [(x0, y0, x1, y1, False), (WIDTH - x1, height - y1, WIDTH - x0, height - y0, True)])


@lru_cache(maxsize=None)
def blank(art: str, code: str) -> np.ndarray:
    """A downloaded card with nothing in its corners."""
    card = printed(art, code)
    image = card.image.copy()
    for x0, y0, x1, y1, _ in card.corners:
        image[max(0, y0 - 3):y1 + 3, max(0, x0 - 3):x1 + 3] = image[round(0.03 * len(image)), WIDTH // 2]
    return image


@lru_cache(maxsize=4096)
def glyph(text: str, font: str, height: int, max_width: int) -> np.ndarray:
    """The coverage of a text as tall as asked for, squeezed when it would be too wide, which is what the ten needs."""
    typeface = ImageFont.truetype(str(FONTS / f'{font}.ttf'), 160)
    x0, y0, x1, y1 = typeface.getbbox(text)
    canvas = Image.new('L', (x1 - x0, y1 - y0))
    ImageDraw.Draw(canvas).text((-x0, -y0), text, fill=255, font=typeface)

    width = min(max_width, max(1, round((x1 - x0) * height / (y1 - y0))))
    return cv2.resize(np.asarray(canvas), (width, height), interpolation=cv2.INTER_AREA)


def stamp(image: np.ndarray, coverage: np.ndarray, x: int, y: int, ink: tuple[int, int, int]) -> None:
    height, width = coverage.shape
    area = image[y:y + height, x:x + width]
    alpha = coverage[:area.shape[0], :area.shape[1], None] / 255
    area[:] = area * (1 - alpha) + np.array(ink) * alpha


def redraw(deck: Deck, code: str) -> Face:
    rank, suit = code
    art = blank(deck.art, code)
    height = round(WIDTH * deck.ratio)
    image = np.full((height, WIDTH, 3), deck.paper, np.uint8)

    rank_height, suit_height = round(deck.rank_height * height), round(deck.suit_height * height)
    column = round(0.15 * WIDTH)
    text = '10' if rank == 'T' else POLISH.get(rank, rank) if deck.polish else rank
    mark = glyph(text, deck.rank_font, rank_height, column)
    sign = glyph(SUIT_SIGNS[suit], deck.suit_font, suit_height, column)

    # The middle of the card, cut out of the art inside of its own corners.
    side = 0.27 if deck.art == 'saulspatz' else 0.14
    lid = 0.24 if deck.art == 'saulspatz' else 0.09
    inner = art[round(lid * art.shape[0]):round((1 - lid) * art.shape[0]), round(side * WIDTH):round((1 - side) * WIDTH)]
    x, y = round(deck.margin * WIDTH) + column + 6, round(0.07 * height)
    inner = cv2.resize(inner, (WIDTH - 2 * x, height - 2 * y), interpolation=cv2.INTER_AREA)
    image[y:height - y, x:WIDTH - x] = np.minimum(inner, np.array(deck.paper, np.uint8))

    ink = deck.inks[suit]
    middle, top, gap = round(deck.margin * WIDTH) + column // 2, round(0.035 * height), round(0.012 * height)
    wide = max(mark.shape[1], sign.shape[1])
    corner = (middle - wide / 2, top, middle + wide / 2, top + rank_height + gap + suit_height)
    middles = [middle, WIDTH - middle] if deck.four_corners else [middle]

    for _ in range(2):
        for center in middles:
            stamp(image, mark, center - mark.shape[1] // 2, top, ink)
            stamp(image, sign, center - sign.shape[1] // 2, top + rank_height + gap, ink)
        image = image[::-1, ::-1].copy()

    x0, y0, x1, y1 = corner
    corners = [(x0, y0, x1, y1, False), (WIDTH - x1, height - y1, WIDTH - x0, height - y0, True)]
    if deck.four_corners:
        corners += [(WIDTH - x1, y0, WIDTH - x0, y1, False), (x0, height - y1, x1, height - y0, True)]

    return Face(image, corners)


def face(deck: Deck, code: str) -> Face:
    return redraw(deck, code) if deck.redrawn else printed(deck.art, code)


def random_deck(rng: np.random.Generator) -> Deck:
    art = str(rng.choice(available_decks()))
    if rng.random() < 0.35:
        return Deck(art, redrawn=False)

    def near(ink: tuple[int, int, int], spread: int) -> tuple[int, int, int]:
        return tuple(int(value) for value in np.clip(np.array(ink) + rng.integers(-spread, spread + 1, 3), 0, 255))

    red, black = near((35, 25, 200), 35), near((25, 25, 25), 25)
    inks = {'c': black, 'd': red, 'h': red, 's': black}
    if rng.random() < 0.12:
        inks |= {'c': near((50, 120, 20), 30), 'd': near((20, 110, 235) if rng.random() < 0.5 else (200, 90, 20), 25)}

    white = int(rng.integers(236, 256))
    return Deck(
        art,
        redrawn=True,
        rank_font=str(rng.choice(RANK_FONTS)),
        suit_font=str(rng.choice(SUIT_FONTS)),
        polish=bool(rng.random() < 0.5),
        four_corners=bool(rng.random() < 0.35),
        rank_height=rng.uniform(0.085, 0.15),
        suit_height=rng.uniform(0.06, 0.105),
        margin=rng.uniform(0.015, 0.04),
        ratio=rng.uniform(1.38, 1.58),
        paper=(int(white - rng.integers(0, 14)), white, white),
        inks=inks,
    )
