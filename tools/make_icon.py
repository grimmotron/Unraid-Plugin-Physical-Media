#!/usr/bin/env python3
# Generates the Physical Media plugin icon (a compact disc) as a PNG.
# Pure stdlib (struct + zlib) so it works anywhere Python runs.
import struct, zlib, math, os

W = H = 128
CX = CY = 63.5
ROUT = 60.0      # outer edge of disc
RHUB = 22.0      # inner hub ring outer edge
RHOLE = 9.0      # center hole (transparent)

def lerp(a, b, t):
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))

SILVER1 = (214, 222, 231)
SILVER2 = (128, 142, 158)
HUBLET  = (96, 165, 220)   # bluish hub ring
DARK    = (52, 60, 70)

def sample(x, y):
    r = math.hypot(x - CX, y - CY)
    if r > ROUT or r < RHOLE:
        return (0, 0, 0, 0)
    # shiny radial gradient + a light "sheen" band
    ang = math.atan2(y - CY, x - CX)
    sheen = 0.5 + 0.5 * math.cos(3 * (ang + 0.6)) * min(1.0, max(0.0, (r - RHUB) / (ROUT - RHUB)))
    t = (r - RHUB) / (ROUT - RHUB) if r > RHUB else 0.0
    c = lerp(SILVER1, SILVER2, t)
    c = lerp(c, (255, 255, 255), 0.25 * sheen)
    if RHUB - 4.0 <= r <= RHUB:
        c = DARK                      # thin dark ring at hub edge
    elif r < RHUB:
        c = lerp(HUBLET, (170, 205, 240), r / RHUB)
    if ROUT - r < 1.0:
        c = lerp(c, DARK, (1.0 - (ROUT - r)))  # dark rim
    return (int(c[0]), int(c[1]), int(c[2]), 255)

rows = bytearray()
SS = 2  # 2x supersample for antialiased edges
for py in range(H):
    row = bytearray([0])  # filter type 0
    for px in range(W):
        acc = [0, 0, 0, 0]
        for sy in range(SS):
            for sx in range(SS):
                p = sample(px + (sx + 0.5) / SS, py + (sy + 0.5) / SS)
                for i in range(4):
                    acc[i] += p[i]
        n = SS * SS
        row += bytes(v // n for v in acc)
    rows += row

def chunk(tag, data):
    return struct.pack('>I', len(data)) + tag + data + struct.pack('>I', zlib.crc32(tag + data))

png  = b'\x89PNG\r\n\x1a\n'
png += chunk(b'IHDR', struct.pack('>IIBBBBB', W, H, 8, 6, 0, 0, 0))
png += chunk(b'IDAT', zlib.compress(bytes(rows), 9))
png += chunk(b'IEND', b'')

out = os.path.join(os.path.dirname(__file__), '..', 'source', 'physical.media', 'images', 'pm.png')
out = os.path.abspath(out)
os.makedirs(os.path.dirname(out), exist_ok=True)
with open(out, 'wb') as f:
    f.write(png)
print('wrote', out, len(png), 'bytes')
