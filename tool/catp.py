#!/usr/bin/env python3
"""Build a Live piece-template pack (CATP) from a raw RGB screenshot of the app's own board.

Reimplements BoboTemplateRecognizer.learn(): 24x24 RGBA templates per piece, grouped by
square colour, built from the start position of the board that is on screen.

    catp.py board.rgb W H out.catp [--name NAME] [--preview out.png]

board.rgb is the screenshot already downscaled the way ScreenCapture does it (max edge 1440),
produced with:  convert shot.png -resize '1440x1440>' -depth 8 rgb:board.rgb
"""
import sys, struct, zlib

T = 24
PIECES = "PNBRQKpnbrqk"
START = "rnbqkbnrpppppppp................................PPPPPPPPRNBQKBNR"


class Img:
    def __init__(self, raw, w, h):
        self.d = raw
        self.w = w
        self.h = h

    def px(self, x, y):
        i = (y * self.w + x) * 3
        d = self.d
        return d[i], d[i + 1], d[i + 2]


def read_png(path):
    """Minimal PNG reader for screencap output: 8-bit RGB or RGBA, non-interlaced."""
    d = open(path, 'rb').read()
    if d[:8] != b'\x89PNG\r\n\x1a\n':
        raise SystemExit('not a png: %s' % path)
    o = 8
    idat = b''
    w = h = ct = None
    while o + 8 <= len(d):
        ln = struct.unpack('>I', d[o:o + 4])[0]
        typ = d[o + 4:o + 8]
        data = d[o + 8:o + 8 + ln]
        o += 12 + ln
        if typ == b'IHDR':
            w, h, bd, ct, comp, filt, inter = struct.unpack('>IIBBBBB', data)
            if bd != 8 or ct not in (2, 6) or inter:
                raise SystemExit('unsupported png: bd=%d ct=%d inter=%d' % (bd, ct, inter))
        elif typ == b'IDAT':
            idat += data
        elif typ == b'IEND':
            break
    raw = zlib.decompress(idat)
    bpp = 4 if ct == 6 else 3
    stride = w * bpp
    out = bytearray(h * stride)
    prev = bytearray(stride)
    pos = 0
    for y in range(h):
        f = raw[pos]
        pos += 1
        line = bytearray(raw[pos:pos + stride])
        pos += stride
        if f == 1:
            for i in range(bpp, stride):
                line[i] = (line[i] + line[i - bpp]) & 255
        elif f == 2:
            for i in range(stride):
                line[i] = (line[i] + prev[i]) & 255
        elif f == 3:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                line[i] = (line[i] + ((a + prev[i]) >> 1)) & 255
        elif f == 4:
            for i in range(stride):
                a = line[i - bpp] if i >= bpp else 0
                b = prev[i]
                c = prev[i - bpp] if i >= bpp else 0
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                pr = a if (pa <= pb and pa <= pc) else (b if pb <= pc else c)
                line[i] = (line[i] + pr) & 255
        out[y * stride:(y + 1) * stride] = line
        prev = line
    if bpp == 4:
        rgb = bytearray(w * h * 3)
        for i in range(w * h):
            j = i * 4
            rgb[i * 3] = out[j]
            rgb[i * 3 + 1] = out[j + 1]
            rgb[i * 3 + 2] = out[j + 2]
        return bytes(rgb), w, h
    return bytes(out), w, h


def shrink(rgb, w, h, max_edge=1440):
    """Box-downscale to the capture's own frame size, the way ScreenCapture does it."""
    s = min(1.0, max_edge / float(max(w, h)))
    if s >= 1.0:
        return rgb, w, h
    nw = max(64, int(round(w * s)))
    nh = max(64, int(round(h * s)))
    out = bytearray(nw * nh * 3)
    for y in range(nh):
        y0 = int(y * h / nh)
        y1 = max(y0 + 1, int((y + 1) * h / nh))
        for x in range(nw):
            x0 = int(x * w / nw)
            x1 = max(x0 + 1, int((x + 1) * w / nw))
            r = g = b = n = 0
            for yy in range(y0, y1):
                base = yy * w * 3
                for xx in range(x0, x1):
                    i = base + xx * 3
                    r += rgb[i]
                    g += rgb[i + 1]
                    b += rgb[i + 2]
                    n += 1
            i = (y * nw + x) * 3
            out[i] = r // n
            out[i + 1] = g // n
            out[i + 2] = b // n
    return bytes(out), nw, nh


def board_colours(im):
    hist = {}
    for y in range(0, im.h, 4):
        for x in range(0, im.w, 4):
            p = im.px(x, y)
            q = (p[0] >> 2 << 2, p[1] >> 2 << 2, p[2] >> 2 << 2)
            hist[q] = hist.get(q, 0) + 1
    top = sorted(hist.items(), key=lambda kv: -kv[1])[:40]
    top = [(c, n) for c, n in top if n > 40]
    best = None
    for i in range(len(top)):
        for j in range(i + 1, len(top)):
            a, na = top[i]
            b, nb = top[j]
            d = abs(a[0] - b[0]) + abs(a[1] - b[1]) + abs(a[2] - b[2])
            if d < 60:
                continue
            if min(sum(a), sum(b)) < 200 or max(sum(a), sum(b)) > 700:
                continue
            if best is None or na + nb > best[0]:
                best = (na + nb, a, b)
    if best is None:
        raise SystemExit("no board colours found")
    return best[1], best[2]


def near(p, c, tol=30):
    return abs(p[0] - c[0]) + abs(p[1] - c[1]) + abs(p[2] - c[2]) < tol


def detect_board(im, ca, cb):
    rows = []
    for y in range(im.h):
        n = 0
        tot = 0
        for x in range(0, im.w, 3):
            p = im.px(x, y)
            tot += 1
            if near(p, ca) or near(p, cb):
                n += 1
        rows.append(n / tot)
    ys = [y for y, f in enumerate(rows) if f > 0.55]
    if not ys:
        raise SystemExit("no board rows")
    y0, y1 = ys[0], ys[-1] + 1
    cols = []
    for x in range(im.w):
        n = 0
        tot = 0
        for y in range(y0, y1, 3):
            p = im.px(x, y)
            tot += 1
            if near(p, ca) or near(p, cb):
                n += 1
        cols.append(n / max(1, tot))
    xs = [x for x, f in enumerate(cols) if f > 0.55]
    if not xs:
        raise SystemExit("no board columns")
    x0, x1 = xs[0], xs[-1] + 1
    if abs((x1 - x0) - (y1 - y0)) > 10:
        if (y1 - y0) > (x1 - x0):
            cx = (x0 + x1) // 2
            x0, x1 = cx - (y1 - y0) // 2, cx + (y1 - y0) // 2
        else:
            cy = (y0 + y1) // 2
            y0, y1 = cy - (x1 - x0) // 2, cy + (x1 - x0) // 2
    return x0, y0, x1 - x0


def cell_tile(im, x0, y0, sz):
    """Box-downsample one square to T x T, like BoboTemplateRecognizer.cell()."""
    out = []
    for j in range(T):
        ya = int(y0 + j * sz / T)
        yb = max(ya + 1, int(y0 + (j + 1) * sz / T))
        row = []
        for i in range(T):
            xa = int(x0 + i * sz / T)
            xb = max(xa + 1, int(x0 + (i + 1) * sz / T))
            r = g = b = n = 0
            for y in range(ya, yb):
                if y < 0 or y >= im.h:
                    continue
                for x in range(xa, xb):
                    if x < 0 or x >= im.w:
                        continue
                    p = im.px(x, y)
                    r += p[0]
                    g += p[1]
                    b += p[2]
                    n += 1
            if n == 0:
                n = 1
            row.append((r / n, g / n, b / n))
        out.extend(row)
    return out


def bg_of(c):
    ring = 2
    vals = [[], [], []]
    for j in range(T):
        for i in range(T):
            if i < ring or j < ring or i >= T - ring or j >= T - ring:
                p = c[j * T + i]
                for k in range(3):
                    vals[k].append(p[k])
    return [sorted(vals[k])[len(vals[k]) // 2] for k in range(3)]


def bg_mask(c, b):
    m = [False] * (T * T)
    stack = []
    for j in range(T * T):
        x, y = j % T, j // T
        if x == 0 or y == 0 or x == T - 1 or y == T - 1:
            p = c[j]
            if abs(p[0] - b[0]) + abs(p[1] - b[1]) + abs(p[2] - b[2]) < 26 and not m[j]:
                m[j] = True
                stack.append(j)
    while stack:
        j = stack.pop()
        x, y = j % T, j // T
        for q in (j - 1 if x > 0 else -1, j + 1 if x < T - 1 else -1,
                  j - T if y > 0 else -1, j + T if y < T - 1 else -1):
            if q >= 0 and not m[q]:
                p = c[q]
                if abs(p[0] - b[0]) + abs(p[1] - b[1]) + abs(p[2] - b[2]) < 26:
                    m[q] = True
                    stack.append(q)
    return m


def learn(im, rect, white_bottom=True):
    x0, y0, size = rect
    cs = size / 8.0
    cells = [[0] * 12 for _ in range(3)]
    cnt = [[[0] * (T * T) for _ in range(12)] for _ in range(3)]
    acc = [[[0.0] * (T * T * 3) for _ in range(12)] for _ in range(3)]
    for i in range(64):
        pc = START[i if white_bottom else 63 - i]
        k = PIECES.find(pc)
        if k < 0:
            continue
        par = ((i % 8) + (i // 8)) & 1
        c = cell_tile(im, x0 + (i % 8) * cs, y0 + (i // 8) * cs, cs)
        b = bg_of(c)
        m = bg_mask(c, b)
        for g in (0, 1):
            gi = 0 if g == 0 else 1 + par
            cells[gi][k] += 1
            for j in range(T * T):
                if not m[j]:
                    cnt[gi][k][j] += 1
                    for ch in range(3):
                        acc[gi][k][j * 3 + ch] += c[j][ch]
    out = [[[0] * (T * T * 4) for _ in range(12)] for _ in range(3)]
    for g in range(3):
        for k in range(12):
            if cells[g][k] == 0:
                continue
            for j in range(T * T):
                a = 0 if cnt[g][k][j] == 0 else (255 if cnt[g][k][j] == cells[g][k] else 100)
                if cnt[g][k][j] > 0:
                    for ch in range(3):
                        out[g][k][j * 4 + ch] = int(round(acc[g][k][j * 3 + ch] / cnt[g][k][j]))
                out[g][k][j * 4 + 3] = a
    p1 = [bytes(out[1][k] if cells[1][k] > 0 else out[0][k]) for k in range(12)]
    p2 = [bytes(out[2][k] if cells[2][k] > 0 else out[0][k]) for k in range(12)]
    # The app draws rank and file letters in the corner of the edge squares. cost() ignores the
    # outer two pixels, so clear the corners: a coordinate label must never become a piece template.
    for pieces in (p1, p2):
        for k in range(len(pieces)):
            b = bytearray(pieces[k])
            for j in range(T * T):
                x, y = j % T, j // T
                if (x < 4 or x >= T - 4) and (y < 4 or y >= T - 4):
                    b[j * 4 + 3] = 0
            pieces[k] = bytes(b)
    return p1, p2, cells


def write_catp(path, sets):
    n = 0
    for _, p1, p2 in sets:
        n += 1 + (1 if p2 else 0)
    buf = bytearray(b"CATP")
    buf += struct.pack(">i", n)
    for name, p1, p2 in sets:
        for nm, pieces in (((name, p1), (name + "~alt", p2)) if p2 else ((name, p1),)):
            e = nm.encode("utf-8")
            buf += struct.pack(">H", len(e)) + e
            for p in pieces:
                assert len(p) == T * T * 4
                buf += p
    open(path, "wb").write(bytes(buf))
    return len(buf)


def read_catp(path):
    d = open(path, "rb").read()
    assert d[:4] == b"CATP"
    n = struct.unpack(">i", d[4:8])[0]
    o = 8
    sets = []
    for _ in range(n):
        ln = struct.unpack(">H", d[o:o + 2])[0]
        o += 2
        name = d[o:o + ln].decode()
        o += ln
        pieces = []
        for _k in range(12):
            pieces.append(d[o:o + T * T * 4])
            o += T * T * 4
        if name.endswith("~alt") and sets:
            sets[-1] = (sets[-1][0], sets[-1][1], pieces)
        else:
            sets.append((name, pieces, None))
    return sets


def preview(sets, path, bg=(240, 218, 182), scale=6):
    try:
        from PIL import Image
    except ImportError:
        return False
    cols = len(sets) * 12
    im = Image.new("RGB", (cols * T, T), bg)
    for si, (_name, p1, _p2) in enumerate(sets):
        for k, tpl in enumerate(p1):
            for j in range(T * T):
                a = tpl[j * 4 + 3] / 255.0
                if a <= 0:
                    continue
                x = (si * 12 + k) * T + (j % T)
                y = j // T
                im.putpixel((x, y), tuple(int(a * tpl[j * 4 + ch] + (1 - a) * bg[ch]) for ch in range(3)))
    im.resize((cols * T * scale, T * scale), Image.NEAREST).save(path)
    return True


if __name__ == "__main__":
    png, out = sys.argv[1], sys.argv[2]
    name = "lichess_cburnett"
    prev = None
    rest = sys.argv[3:]
    for i, a in enumerate(rest):
        if a == "--name":
            name = rest[i + 1]
        if a == "--preview":
            prev = rest[i + 1]
    raw, w, h = read_png(png)
    raw, w, h = shrink(raw, w, h)
    print("frame %dx%d" % (w, h))
    im = Img(raw, w, h)
    ca, cb = board_colours(im)
    rect = detect_board(im, ca, cb)
    print("board colours %s %s rect %s" % (ca, cb, rect))
    if rect[2] < 120:
        raise SystemExit("board is too small to learn from: %s" % (rect,))
    p1, p2, cells = learn(im, rect, True)
    print("pieces seen on dark squares: %s" % (cells[1],))
    print("pieces seen on light squares: %s" % (cells[2],))
    n = write_catp(out, [(name, p1, p2)])
    back = read_catp(out)
    print("wrote %s %d bytes, parsed back %s" % (out, n, [(s[0], s[2] is not None) for s in back]))
    if prev and preview(back, prev):
        print("preview %s" % prev)
