"""Downloads the decks the fans are put together from and renders every card to decks/<deck>/<code>.png.

All three are free to use without conditions:
  knoll      Byron Knoll, public domain, https://github.com/notpeter/Vector-Playing-Cards
  fomin      Dmitry Fomin, CC0, https://commons.wikimedia.org/wiki/Category:SVG_English_pattern_playing_cards
  saulspatz  jumbo index, public domain, https://github.com/saulspatz/SVGCards
"""

import hashlib
import re
import time
import urllib.error
import urllib.request
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import resvg_py

from cards import CODES

DECKS = Path(__file__).parent / 'decks'
WIDTH = 720

SUIT_NAMES = {'c': 'club', 'd': 'diamond', 'h': 'heart', 's': 'spade'}
RANK_NAMES = {'T': '10', 'J': 'jack', 'Q': 'queen', 'K': 'king', 'A': 'ace'}


def knoll(rank: str, suit: str) -> str:
    name = f"{'10' if rank == 'T' else rank}{suit.upper()}.svg"
    return f'https://raw.githubusercontent.com/notpeter/Vector-Playing-Cards/861b338eb931d635c442b568071e3829e552f383/cards-svg/{name}'


def saulspatz(rank: str, suit: str) -> str:
    name = f'{SUIT_NAMES[suit]}{RANK_NAMES.get(rank, rank).capitalize()}.svg'
    return f'https://raw.githubusercontent.com/saulspatz/SVGCards/f8df28774736ea2545fc8e7fb693eb55ce031945/Decks/Vertical2/svgs/{name}'


def fomin(rank: str, suit: str) -> str:
    name = f'English_pattern_{RANK_NAMES.get(rank, rank)}_of_{SUIT_NAMES[suit]}s.svg'
    digest = hashlib.md5(name.encode()).hexdigest()
    # Wikimedia asks for its thumbnails to be used rather than the originals.
    return f'https://thumb.wikimedia.org/wikipedia/commons/thumb/{digest[0]}/{digest[:2]}/{name}/960px-{name}.png'


def download(url: str) -> bytes:
    for attempt in range(6):
        try:
            request = urllib.request.Request(url, headers={'User-Agent': 'card-deck-fetch/1.0'})
            return urllib.request.urlopen(request, timeout=40).read()
        except urllib.error.HTTPError as error:
            if error.code != 429:
                raise
            time.sleep(int(error.headers.get('Retry-After') or 0) or 15 * (attempt + 1))
    raise RuntimeError(f'Too many requests: {url}')


def render(picture: bytes) -> bytes:
    if picture.startswith(b'\x89PNG'):
        return picture

    # resvg refuses sizes given in points; the proportions come from the view box or from the bare numbers.
    svg = re.sub(r'(<svg[^>]*?\s(?:width|height)="[\d.]+)(?:pt|px|mm)"', r'\1"', picture.decode('utf-8'))
    svg = re.sub(r'(<svg[^>]*?\s(?:width|height)="[\d.]+)(?:pt|px|mm)"', r'\1"', svg)
    return bytes(resvg_py.svg_to_bytes(svg_string=svg, width=WIDTH, background='white'))


def fetch(deck, pause: float) -> None:
    folder = DECKS / deck.__name__
    folder.mkdir(parents=True, exist_ok=True)

    for code in CODES:
        target = folder / f'{code}.png'
        if not target.exists():
            target.write_bytes(render(download(deck(*code))))
            time.sleep(pause)

    print(deck.__name__, len(list(folder.glob('*.png'))), flush=True)


if __name__ == '__main__':
    # Wikimedia turns away whoever asks faster than this.
    with ThreadPoolExecutor() as pool:
        for job in [pool.submit(fetch, knoll, 0), pool.submit(fetch, saulspatz, 0), pool.submit(fetch, fomin, 4)]:
            job.result()
