#!/usr/bin/env python3
"""Match each board name's preview frame to the pair of square images the app ships."""
import glob, os, sys
from PIL import Image

TEX = '/tmp/tex/res/drawable-nodpi-v4'
PAIRS = {
    'wood': ('light_wood_def.png', 'dark_wood_default.png'),
    'oak': ('oak_light.webp', 'oak_dark.webp'),
    'wood_light': ('wood_brown_light.png', 'wood_brown_dark.png'),
    'cadet_blue': ('navy_blue_light.png', 'navy_blue_dark.png'),
    'stone': ('light_grey_light.png', 'light_grey_dark.png'),
    'brown_tile': ('brown_light_tile.png', 'brown_dark_tile.png'),
    'grass_tile': ('grass_light_tile.png', 'grass_dark_tile.png'),
    'light_blue': ('light_blue_light.png', 'dark_blue_light.png'),
    'chess24': ('wood_light_chess24.png', 'wood_chess24.png'),
    'wood_dark_test': ('light_wood_def.png', 'dark_wood_test.png'),
    'wood_plain_dark': ('wood_light_chess24.png', 'wood_dark.png'),
}

def mean(path):
    im = Image.open(path).convert('RGBA')
    px = [p for p in list(im.getdata()) if p[3] > 128]
    n = len(px)
    return tuple(sum(p[i] for p in px) // n for i in range(3))

def preview_pair(path):
    im = Image.open(path).convert('RGB')
    px = [p for p in list(im.crop((20, 240, 1060, 1220)).getdata()) if sum(p) > 60]
    px.sort(key=lambda p: p[0] * 3 + p[1] * 6 + p[2])
    half = len(px) // 2
    lo, hi = px[:half], px[half:]
    return (tuple(sum(p[i] for p in lo) // len(lo) for i in range(3)),
            tuple(sum(p[i] for p in hi) // len(hi) for i in range(3)))

def dist(a, b):
    return sum(abs(a[i] - b[i]) for i in range(3))

def main(frames_dir):
    tex = {}
    for slug, (l, d) in PAIRS.items():
        lp, dp = os.path.join(TEX, l), os.path.join(TEX, d)
        if os.path.exists(lp) and os.path.exists(dp):
            tex[slug] = (mean(lp), mean(dp))
    print('image pairs:')
    for slug, (l, d) in sorted(tex.items()):
        print('  %-15s #%02X%02X%02X / #%02X%02X%02X' % (slug, *l, *d))
    print()
    for p in sorted(glob.glob(os.path.join(frames_dir, 'pick_*.png'))):
        name = os.path.basename(p)[5:-4]
        lo, hi = preview_pair(p)
        best = sorted(tex.items(), key=lambda kv: dist(lo, kv[1][0]) + dist(hi, kv[1][1]))[:2]
        print('%-16s preview #%02X%02X%02X / #%02X%02X%02X  ->  %s' % (
            name, *lo, *hi,
            ', '.join('%s (%d)' % (k, dist(lo, v[0]) + dist(hi, v[1])) for k, v in best)))

if __name__ == '__main__':
    main(sys.argv[1] if len(sys.argv) > 1 else '.')
