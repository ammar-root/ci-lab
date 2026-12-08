#!/usr/bin/env python3
"""Print the square-by-square measurements of one board preview frame."""
import sys
sys.path.insert(0, '/downloads/ci/tool')
from PIL import Image
import cut_boards as cb

frame = sys.argv[1]
im = Image.open(frame).convert('RGB')
top, bottom = cb.board_rows(im)
w = im.size[0]
sq = (bottom - top) / 8.0
print('rows', top, bottom)
for parity in (0, 1):
    print('parity', parity)
    rows = []
    for row in range(8):
        for col in range(8):
            if (row + col) % 2 != parity:
                continue
            x1 = int(col * w / 8.0 + w / 8.0 * 0.3)
            x2 = int(col * w / 8.0 + w / 8.0 * 0.7)
            y1 = int(top + row * sq + sq * 0.3)
            y2 = int(top + row * sq + sq * 0.7)
            inner = im.crop((x1, y1, x2, y2))
            px = list(inner.getdata())
            bad = sum(1 for p in px if cb.piece_like(p)) / float(len(px))
            m = cb.mean_of(inner)
            rows.append((bad, row, col, '#%02X%02X%02X' % tuple(int(v) for v in m)))
    rows.sort()
    for r in rows[:12]:
        print('   bad=%.2f r%dc%d %s' % r)
