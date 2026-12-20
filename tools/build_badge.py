"""Build the original 128px paw medallion in WoW's uncompressed BGRA format."""
from math import hypot
from pathlib import Path
from struct import pack

def color(x, y):
    r = hypot(x, y)
    if r > 61:
        return None
    if r > 59 or 53 < r <= 55:
        return (13, 25, 29)
    if r > 55 or 50 < r <= 51:
        return (255, 216, 137) if x+y < 0 else (194, 134, 66)

    # Two pairs of tapered toe pads and a three-lobed metacarpal pad.
    u = abs(x)
    toes = ((u-11+.15*(y+23))/8)**2 + ((y+23)/12)**2 < 1
    toes |= ((u-29+.38*(y+7))/7.5)**2 + ((y+7)/10.5)**2 < 1
    pad = ((u-13)/13)**2 + ((y-18)/12)**2 < 1 or (u/15)**2 + ((y-9)/15)**2 < 1
    pad |= 0 < y < 24 and u < 12+.68*y
    if toes or pad:
        return (255, int(218-y*.6), int(137-y*.96))
    return (15, int(57-y*.32), int(57-y*.21))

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
