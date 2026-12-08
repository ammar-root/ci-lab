#!/usr/bin/env python3
"""Build the board assets and the flat fallback table from the app's own preview frames.

For each name the picker offers: if a clean square of each kind exists in the frame, its picture
becomes the board's texture. Where every square of a kind carries something the app drew on top
(a piece, a move dot, a highlight), the name gets the middle colour of its squares instead.
"""
import glob, os, sys
from PIL import Image

sys.path.insert(0, '/downloads/ci/tool')
from cut_boards import board_rows, stats, dist  # noqa: E402

SOURCE_IMAGES = {'wood', 'oak', 'wood_light', 'cadet_blue', 'stone'}


def measure(im, top, bottom):
    w = im.size[0]
    sq = (bottom - top) / 8.0
    groups = {0: [], 1: []}
    for row in range(8):
        for col in range(8):
            x1 = int(col * w / 8.0 + w / 8.0 * 0.25)
            x2 = int(col * w / 8.0 + w / 8.0 * 0.75)
            y1 = int(top + row * sq + sq * 0.25)
            y2 = int(top + row * sq + sq * 0.75)
            inner = im.crop((x1, y1, x2, y2))
            mean, spread = stats(inner)
            groups[(row + col) % 2].append((mean, spread, row, col))
    out = {}
    for parity in (0, 1):
        group = groups[parity]
        med = []
        for i in range(3):
            vals = sorted(g[0][i] for g in group)
            med.append(vals[len(vals) // 2])
        med = tuple(med)
        near = [g for g in group if dist(g[0], med) <= 45] or group
        best = min(near, key=lambda g: g[1])
        out[parity] = {'median': med, 'best': best}
    return out, sq, w


def crop(im, top, sq, w, row, col):
    x1 = int(col * w / 8.0 + w / 8.0 * 0.12)
    x2 = int(col * w / 8.0 + w / 8.0 * 0.88)
    y1 = int(top + row * sq + sq * 0.12)
    y2 = int(top + row * sq + sq * 0.88)
    return im.crop((x1, y1, x2, y2)).resize((128, 128), Image.LANCZOS)


def main(frames_dir, assets_dir):
    table = []
    for p in sorted(glob.glob(os.path.join(frames_dir, 'pick_*.png'))):
        name = os.path.basename(p)[5:-4]
        if name == 'background_image':
            continue
        im = Image.open(p).convert('RGB')
        top, bottom = board_rows(im)
        if bottom - top < 400:
            print('%-13s no board' % name)
            continue
        data, sq, w = measure(im, top, bottom)
        bright = {}
        for parity in (0, 1):
            best = data[parity]['best']
            bright[parity] = sum(best[0])
        light_p = 0 if bright[0] >= bright[1] else 1
        dark_p = 1 - light_p
        light = data[light_p]
        dark = data[dark_p]
        clean = light['best'][1] < 8.0 and dark['best'][1] < 8.0
        if name in SOURCE_IMAGES:
            print('%-13s keeps the app\'s own image pair' % name)
            continue
        if clean:
            crop(im, top, sq, w, light['best'][2], light['best'][3]).save(
                os.path.join(assets_dir, '%s_light.png' % name))
            crop(im, top, sq, w, dark['best'][2], dark['best'][3]).save(
                os.path.join(assets_dir, '%s_dark.png' % name))
            kind = 'texture'
        else:
            for suffix in ('_light.png', '_dark.png'):
                path = os.path.join(assets_dir, name + suffix)
                if os.path.exists(path):
                    os.remove(path)
            kind = 'flat'
        lm = light['best'][0] if clean else light['median']
        dm = dark['best'][0] if clean else dark['median']
        table.append((name, kind, tuple(int(v) for v in lm), tuple(int(v) for v in dm)))
        print('%-13s %-8s light #%02X%02X%02X dark #%02X%02X%02X (spread %.1f/%.1f)' % (
            name, kind, int(lm[0]), int(lm[1]), int(lm[2]), int(dm[0]), int(dm[1]), int(dm[2]),
            light['best'][1], dark['best'][1]))
    print()
    print('table:')
    for name, kind, lm, dm in table:
        print('        {"%s", 0xFF%02X%02X%02X, 0xFF%02X%02X%02X},' % (name, *lm, *dm))


if __name__ == '__main__':
    main(sys.argv[1], sys.argv[2])
