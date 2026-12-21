"""Build the Leash Violation paw pin as a 128px uncompressed BGRA texture."""
from math import hypot
from pathlib import Path
from struct import pack


def mix(a, b, t):
    t = min(1, max(0, t))
    return tuple(round(v + (w - v) * t) for v, w in zip(a, b))


def paw(x, y):
    """Approximate signed distance to the four toes and scalloped palm."""
    x = abs(x)
    return min(
        hypot(x - 11 + .14 * (y + 23), .68 * (y + 23)) - 8.5,
        hypot(x - 30 + .42 * (y + 8), .75 * (y + 8)) - 8,
        hypot(x - 14, 1.12 * (y - 18)) - 14,
        hypot(x, y - 9) - 16,
        max(x - 12 - .55 * y, -y, y - 26),
    )


def color(x, y):
    r = hypot(x, y)
    # A flash of reflected light across the upper-right edge.
    star = (abs(x - 40) / 17)**.55 + (abs(y + 39) / 23)**.55
    if star <= 1:
        return mix((255, 255, 242), (255, 195, 78), star**3)
    if r > 60:
        return None
    if r > 58 or 48 < r <= 51:
        return (43, 24, 25)
    if r > 51:
        # Opposing bevels catch the light at different angles.
        light = .5 - (x + y) / 154
        if r < 54:
            light = 1 - light
        metal = mix((152, 68, 23), (255, 214, 109), light * 1.5)
        return mix(metal, (255, 251, 216), light**4 + max(0, 1 - abs(x - y) / 18))
    d = paw(x, y)
    if d <= 0:
        gold = mix((255, 250, 204), (255, 172, 48), (y + 18) / 52)
        edge = (255, 255, 236) if paw(x - 1, y - 2) > d else (157, 68, 15)
        return mix(edge, gold, -d / 2.8)
    if paw(x - 1, y - 3) <= 1:
        return (6, 19, 35)
    enamel = mix((3, 19, 44), (19, 150, 148), 1 - hypot(x + 14, y + 22) / 58)
    enamel = mix(enamel, (68, 229, 203), max(0, 1 - abs(r - 44) / 8) * (y + 10) / 62)
    return mix(enamel, (255, 225, 113), .28 * max(0, 1 - d / 9) + max(0, 1 - star / 2))


size = 128
data = bytearray(pack('<BBB5x4xHHBB', 0, 0, 2, size, size, 32, 8))
for j in range(size):
    for i in range(size):
        samples = [color(i-64+(a+.5)/4, 64-j-(b+.5)/4) for a in range(4) for b in range(4)]
        rgb = [c for c in samples if c]
        if rgb:
            data.extend(round(sum(channel)/len(rgb)) for channel in reversed(list(zip(*rgb))))
            data.append(round(255*len(rgb)/16))
        else:
            data.extend(bytes(4))
(Path(__file__).resolve().parents[1]/'LeashViolation'/'Paw.tga').write_bytes(data)
