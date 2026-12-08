#!/usr/bin/env python3
"""Measure a board-picker preview: the mean colour of its light squares and of its dark squares."""
import glob, os, re, sys
from PIL import Image

TEX = '/tmp/tex/res/drawable-nodpi-v4'
PAIRS = {
    'wood': ('light_wood_def.png', 'dark_wood_default.png'),
    'wood_dark': ('light_wood_def.png', 'dark_wood_test.png'),
    'oak': ('oak_light.webp', 'oak_dark.webp'),
    'wood_light': ('wood_brown_light.png', 'wood_brown_dark.png'),
    'cadet_blue': ('navy_blue_light.png', 'navy_blue_dark.png'),
    'stone': ('light_grey_light.png', 'light_grey_dark.png'),
    'brown_tile': ('brown_light_tile.png', 'brown_dark_tile.png'),
    'grass_tile': ('grass_light_tile.png', 'grass_dark_tile.png'),
    'light_blue': ('light_blue_light.png', 'dark_blue_light.png'),
    'chess24': ('wood_light_chess24.png', 'wood_chess24.png'),
}

def img_mean(path):
    im = Image.open(path).convert('RGBA')
    px = [p for p in list(im.getdata()) if p[3] > 128]
    n = len(px)
    return tuple(sum(p[i] for p in px) // n for i in range(3))

def board_rect(frame):
    xml = frame + '.xml'
    if not os.path.exists(xml):
        return (0, 210, 1080, 1245)
    text = open(xml, encoding='utf-8', errors='replace').read()
    xs, ys, xe, ye = [], [], [], []
    for m in re.finditer(r'(?:text|content-desc)="[a-h][1-8][^"]*"[^>]*bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', text):
        x1, y1, x2, y2 = (int(m.group(i)) for i in (1, 2, 3, 4))
        xs.append(x1); ys.append(y1); xe.append(x2); ye.append(y2)
    if not xs:
        return (0, 210, 1080, 1245)
    return (min(xs), min(ys), max(xe), max(ye))

def measure(frame):
    im = Image.open(frame + '.png').convert('RGB')
    x1, y1, x2, y2 = board_rect(frame)
    w = (x2 - x1) / 8.0
    h = (y2 - y1) / 8.0
    light, dark = [], []
    for row in range(8):
        for col in range(8):
            cx1 = int(x1 + col * w + w * 0.25); cx2 = int(x1 + col * w + w * 0.75)
            cy1 = int(y1 + row * h + h * 0.25); cy2 = int(y1 + row * h + h * 0.75)
            box = im.crop((cx1, cy1, cx2, cy2))
            px = list(box.getdata())
            m = tuple(sum(p[i] for p in px) // len(px) for i in range(3))
            (light if (row + col) % 2 == 0 else dark).append(m)
    def avg(ms):
        return tuple(sum(m[i] for m in ms) // len(ms) for i in range(3))
    return avg(light), avg(dark), (x1, y1, x2, y2)

def dist(a, b):
    return sum(abs(a[i] - b[i]) for i in range(3))

def main(frames_dir):
    tex = {}
    for slug, (l, d) in PAIRS.items():
        lp, dp = os.path.join(TEX, l), os.path.join(TEX, d)
        if os.path.exists(lp) and os.path.exists(dp):
            tex[slug] = (img_mean(lp), img_mean(dp))
    for p in sorted(glob.glob(os.path.join(frames_dir, 'pick_*.png'))):
        frame = p[:-4]
        name = os.path.basename(frame)[5:]
        try:
            lo, hi, rect = measure(frame)
        except Exception as e:
            print('%-14s failed: %s' % (name, e)); continue
        best = sorted(tex.items(), key=lambda kv: dist(lo, kv[1][0]) + dist(hi, kv[1][1]))[:2]
        print('%-14s #%02X%02X%02X / #%02X%02X%02X rect=%s -> %s' % (
            name, *lo, *hi, rect,
            ', '.join('%s(%d)' % (k, dist(lo, v[0]) + dist(hi, v[1])) for k, v in best)))

if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else '.')
