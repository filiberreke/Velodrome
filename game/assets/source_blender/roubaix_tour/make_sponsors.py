"""The boards along the road: the same artwork as in the stadiums (assets/boarding, and
assets/kiosks for the chip stall and the coffee bar), packed into one picture so that a whole
street of them is drawn at once.

python3 make_sponsors.py            packs them into roubaix_tour/sponsors.jpg
python3 make_sponsors.py --euromax  first redraws assets/boarding/euromax-boarding.png

2 columns x 8 rows of 1024 x 340; the order is SPONSORS in tour_kit.gd.
"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw

ASSETS = Path(__file__).resolve().parents[2]
BOARDS = ASSETS / 'boarding'
W, H = 1024, 340
ORDER = ['velodrome-boarding', 'velodrome-boarding-licht', 'velodrome-boarding-rood', 'wielerpraat-boarding',
         'pelotonpredictor-boarding', 'euromax-boarding', 'tour-dambiance-vierkant', 'sjampanje-groen',
         'sjampanje-ivoor', 'eerlijke-stefs-donker', 'eerlijke-stefs-licht', 'chasse-patate-boarding',
         'kopwerk-koffie-boarding', 'roubaix-ville', 'roubaix-nord-pas-de-calais']


def euromax():
    """The logo of the channel on its own navy, with a red foot, in the size of the other boards."""
    logo = Image.open(ASSETS / 'commentary/textures/euromax_cycling_logo.png').convert('RGBA')
    logo = logo.crop(logo.getbbox())
    board = Image.new('RGB', (2172, 724), (24, 41, 104))
    ImageDraw.Draw(board).rectangle([0, 690, 2171, 723], fill=(214, 30, 45))
    k = 610 / logo.height
    logo = logo.resize((round(logo.width * k), 610), Image.LANCZOS)
    board.paste(logo, ((2172 - logo.width) // 2 - 20, 42), logo)
    board.save(BOARDS / 'euromax-boarding.png')


def main():
    if '--euromax' in sys.argv:
        euromax()
    sheet = Image.new('RGB', (W * 2, H * 8), (236, 232, 220))
    for i, name in enumerate(ORDER):
        file = BOARDS / f'{name}.png'
        art = Image.open(file if file.exists() else ASSETS / f'kiosks/{name}.png').convert('RGB')
        if art.width == art.height:  # A square: three of them fill a board, as on the track.
            row = Image.new('RGB', (art.width * 3, art.height))
            for k in range(3):
                row.paste(art, (k * art.width, 0))
            art = row
        tall = round(art.width / 3)
        if art.height > tall:  # Only empty cloth goes; these drawings sit just above the middle.
            top = round((art.height - tall) * .47)
            art = art.crop((0, top, art.width, top + tall))
        sheet.paste(art.resize((W, H), Image.LANCZOS), ((i % 2) * W, (i // 2) * H))
    sheet.save(ASSETS / 'roubaix_tour/sponsors.jpg', quality=93, subsampling=0)
    print(sheet.size)


if __name__ == '__main__':
    main()
