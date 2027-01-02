"""Everybody who ever won Liège-Bastogne-Liège, on a banner each, for the road along the Amblève.

    python3 make_winners.py          (needs Pillow)

Writes doyenne_winners.png (4 banners of 768 x 96 beside each other) into game/assets/ardennes. In the order
of their last victory; the two of 2026 come last. Sources: Wikipedia and domestiquecycling.com, 1 January 2027.
A new winner: add the year here, and change WINNERS in venues/ardennes/ardennes_river.gd when there is a new name.
"""
import os, sys
from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "../roubaix_tour"))
from make_textures import SAIRA, INTER, fit

MEN = """1892 1893 1894 LÉON HOUA|1908 ANDRÉ TROUSSELIER|1909 VICTOR FASTRE|1911 JOSEPH VAN DAELE|1912 OMER VERSCHOORE|1913 MAURICE MORITZ
1919 LÉON DEVOS|1920 LÉON SCIEUR|1921 1922 LOUIS MOTTIAT|1923 1924 RENÉ VERMANDEL|1925 GEORGES RONSSE|1926 DIEUDONNÉ SMETS|1927 MAURICE RAES
1928 ERNEST MOTTARD|1929 1931 1935 ALFONS SCHEPERS|1930 HERMANN BUSE|1932 MARCEL HOUYOUX|1933 FRANÇOIS GARDIER|1934 THEO HERCKENRATH
1936 ALBERT BECKAERT|1937 ÉLOI MEULENBERG|1938 ALFONS DELOOR|1939 ALBERT RITSERVELDT|1943 1947 RICHARD DEPOORTER|1945 JEAN ENGELS
1946 1950 PROSPER DEPREDOMME|1948 MAURICE MOLLIN|1949 CAMILLE DANGUILLAUME|1951 1952 FERDI KÜBLER|1953 ALOÏS DE HERTOG|1954 MARCEL ERNZER
1955 STAN OCKERS|1956 1958 1959 FRED DE BRUYNE|1957 GERMAIN DERYCKE|1957 FRANS SCHOUBBEN|1960 AB GELDERMANS|1961 RIK VAN LOOY
1962 JEF PLANCKAERT|1963 FRANS MELCKENBEECK|1964 WILLY BOCKLANT|1965 CARMINE PREZIOSI|1966 JACQUES ANQUETIL|1967 WALTER GODEFROOT
1968 VALÈRE VAN SWEEVELT|1969 1971 1972 1973 1975 EDDY MERCKX|1970 ROGER DE VLAEMINCK|1974 GEORGES PINTENS|1976 1978 JOSEPH BRUYÈRE
1977 1980 BERNARD HINAULT|1979 DIETRICH THURAU|1981 JOSEF FUCHS|1982 SILVANO CONTINI|1983 STEVEN ROOKS|1984 1989 SEAN KELLY
1985 1986 1987 1991 MORENO ARGENTIN|1988 ADRIE VAN DER POEL|1990 ERIC VAN LANCKER|1992 DIRK DE WOLF|1993 ROLF SØRENSEN|1994 EVGENI BERZIN
1995 MAURO GIANETTI|1996 PASCAL RICHARD|1997 1998 MICHELE BARTOLI|1999 FRANK VANDENBROUCKE|2000 2002 PAOLO BETTINI|2001 OSCAR CAMENZIND
2003 TYLER HAMILTON|2004 DAVIDE REBELLIN|2005 2010 ALEXANDRE VINOKOUROV|2006 2008 2015 2017 ALEJANDRO VALVERDE|2007 DANILO DI LUCA
2009 ANDY SCHLECK|2011 PHILIPPE GILBERT|2012 MAXIM IGLINSKY|2013 DAN MARTIN|2014 SIMON GERRANS|2016 WOUT POELS|2018 BOB JUNGELS
2019 JAKOB FUGLSANG|2020 PRIMOŽ ROGLIČ|2021 2024 2025 2026 TADEJ POGAČAR|2022 2023 REMCO EVENEPOEL"""
WOMEN = """2017 2018 ANNA VAN DER BREGGEN|2019 2022 ANNEMIEK VAN VLEUTEN|2020 LIZZIE DEIGNAN|2021 2023 2026 DEMI VOLLERING|2024 GRACE BROWN|2025 KIM LE COURT"""
NOT_HELD = set(range(1895, 1908)) | {1910} | set(range(1914, 1919)) | {1940, 1941, 1942, 1944}
WIDE, TALL, ACROSS, ROWS = 768, 96, 4, 22
RED, YELLOW, CREAM, INK = (150, 24, 36), (246, 196, 40), (247, 241, 226), (40, 22, 22)


def everybody():
    found = []
    for turn, text in enumerate((WOMEN, MEN)):  # In the same year the men come last, as on the day itself.
        for item in text.replace("\n", "|").split("|"):
            words = item.split(); years = [int(w) for w in words if w.isdigit()]
            found.append((max(years), turn, years, " ".join(w for w in words if not w.isdigit())))
    years = sorted(y for _, turn, ys, _ in found if turn == 1 for y in ys)
    assert sorted(set(years)) == [y for y in range(1892, 2027) if y not in NOT_HELD] and len(years) == 113, "A year is missing or there twice"  # 1957 had two winners.
    assert sorted(y for _, turn, ys, _ in found if turn == 0 for y in ys) == list(range(2017, 2027))
    return [(name, ys) for _, _, ys, name in sorted(found, key=lambda q: (q[0], q[1], q[2][0]))]


def hills(d, x, y, side, ink):
    """The profile of the race, at both ends of the cloth."""
    line = [0, 22, 14, 40, 26, 58, 34, 50, 18, 44]
    pts = [(x + (k * 9 if side > 0 else -k * 9), y + TALL - h * .72 * (1 - k / 14)) for k, h in enumerate(reversed(line))]
    d.polygon([(x, y + TALL)] + pts + [(pts[-1][0], y + TALL)], fill=ink)


def main():
    list_ = everybody(); atlas = Image.new("RGB", (WIDE * ACROSS, TALL * ROWS), RED); d = ImageDraw.Draw(atlas)
    for i, (name, years) in enumerate(list_):
        x, y = i % ACROSS * WIDE, i // ACROSS * TALL
        back, ink, small, hill = ((RED, YELLOW, CREAM, (118, 14, 28)), (YELLOW, RED, INK, (226, 168, 24)), (CREAM, RED, INK, (226, 210, 180)))[(i + i // ACROSS) % 3]
        d.rectangle([x, y, x + WIDE - 1, y + TALL - 1], fill=back)
        hills(d, x, y, 1, hill); hills(d, x + WIDE - 1, y, -1, hill)
        d.rectangle([x, y, x + WIDE - 1, y + 4], fill=ink); d.rectangle([x, y + TALL - 5, x + WIDE - 1, y + TALL - 1], fill=ink)
        d.text((x + WIDE / 2, y + 40), name, font=fit(d, name, SAIRA, 54, 630), fill=ink, anchor="mm")
        text = " · ".join(str(q) for q in years)
        d.text((x + WIDE / 2, y + 76), text, font=fit(d, text, INTER, 27, 560), fill=small, anchor="mm")
    atlas.save(os.path.join(HERE, "../../ardennes/doyenne_winners.png"), optimize=True)
    print(len(list_), "banners; three or more:", [i for i, (_, ys) in enumerate(list_) if len(ys) > 2], "last:", list_[-2:])


if __name__ == "__main__": main()
