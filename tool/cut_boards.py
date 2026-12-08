#!/usr/bin/env python3
"""Cut one light and one dark square out of each board preview frame the app drew.

The picker's preview carries pieces, a move arrow and a couple of tinted squares, so a square is
only used when it is nearly free of piece pixels and its colour is the closest to the median of all
squares of its own kind: the tinted squares and the ones under pieces fall away.
"""
import glob, os, sys
from PIL import Image


def board_rows(im):
    """The board is the band of rows that carry the square edges across the width."""
    w, h = im.size
    px = im.load()
    good = []
    for y in range(120, min(h - 300, 1900), 2):
        edges = 0
        prev = px[4, y]
        for x in range(6, w - 6, 3):
            c = px[x, y]
            if abs(c[0] - prev[0]) + abs(c[1] - prev[1]) + abs(c[2] - prev[2]) > 60:
                edges += 1
            prev = c
        if edges >= 5:
            good.append(y)
    if not good:
        return 0, 0
    runs = []
    start = prev = good[0]
    for y in good[1:]:
        if y - prev <= 8:
            prev = y
        else:
            runs.append((start, prev))
            start = prev = y
    runs.append((start, prev))
    start, end = max(runs, key=lambda r: r[1] - r[0])
    return start, end


def piece_like(p):
    # the app's pieces are neutral: near-black or near-white with no colour in them, so a board
    # square's own dark brown or dark green is not mistaken for a piece
    lo, hi = min(p), max(p)
    s = sum(p)
    return (hi - lo) < 30 and (s < 330 or s > 650)


def mean_of(box):
    px = list(box.getdata())
    n = float(len(px))
    return tuple(sum(p[i] for p in px) / n for i in range(3))


def dist(a, b):
    return sum(abs(a[i] - b[i]) for i in range(3))


def pick_squares(im, top, bottom):
    w = im.size[0]
    sq = (bottom - top) / 8.0
    cands = {0: [], 1: []}
    for row in range(8):
        for col in range(8):
            x1 = int(col * w / 8.0 + w / 8.0 * 0.3)
            x2 = int(col * w / 8.0 + w / 8.0 * 0.7)
            y1 = int(top + row * sq + sq * 0.3)
            y2 = int(top + row * sq + sq * 0.7)
            inner = im.crop((x1, y1, x2, y2))
            px = list(inner.getdata())
            bad = sum(1 for p in px if piece_like(p)) / float(len(px))
            if bad > 0.06:
                continue
            cands[(row + col) % 2].append((mean_of(inner), row, col, bad))
    chosen = {}
    for parity in (0, 1):
        group = cands[parity]
        if not group:
            return None
        chans = sorted(c[0][i] for c in group for i in (0,)) if False else None
        med = []
        for i in range(3):
            vals = sorted(c[0][i] for c in group)
            med.append(vals[len(vals) // 2])
        med = tuple(med)
        best = min(group, key=lambda c: dist(c[0], med))
        x1 = int(best[2] * w / 8.0 + w / 8.0 * 0.12)
        x2 = int(best[2] * w / 8.0 + w / 8.0 * 0.88)
        y1 = int(top + best[1] * sq + sq * 0.12)
        y2 = int(top + best[1] * sq + sq * 0.88)
        chosen[parity] = (im.crop((x1, y1, x2, y2)).resize((128, 128), Image.LANCZOS),
                          best[0], (best[1], best[2]))
    return chosen


def main(frames_dir, out_dir):
    for p in sorted(glob.glob(os.path.join(frames_dir, 'pick_*.png'))):
        name = os.path.basename(p)[5:-4]
        if name == 'background_image':
            continue
        im = Image.open(p).convert('RGB')
        top, bottom = board_rows(im)
        if bottom - top < 400:
            print('%-14s board not found (top=%d bottom=%d)' % (name, top, bottom))
            continue
        squares = pick_squares(im, top, bottom)
        if squares is None:
            print('%-14s no clean square of one kind' % name)
            continue
        crops = {0: squares[0][0], 1: squares[1][0]}
        bright = {k: sum(c.convert('L').getdata()) for k, c in crops.items()}
        light_key = 0 if bright[0] >= bright[1] else 1
        dark_key = 1 - light_key
        light, dark = crops[light_key], crops[dark_key]
        light.save(os.path.join(out_dir, '%s_light.png' % name))
        dark.save(os.path.join(out_dir, '%s_dark.png' % name))
        lm = mean_of(light)
        dm = mean_of(dark)
        print('%-14s rows %d..%d  light #%02X%02X%02X (r%dc%d)  dark #%02X%02X%02X (r%dc%d)' % (
            name, top, bottom, int(lm[0]), int(lm[1]), int(lm[2]), squares[light_key][2][0],
            squares[light_key][2][1], int(dm[0]), int(dm[1]), int(dm[2]),
            squares[dark_key][2][0], squares[dark_key][2][1]))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
