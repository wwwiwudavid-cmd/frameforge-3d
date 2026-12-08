import math, zlib, struct, base64, os

# Draws the FrameForge 3D launcher icon (256x256) with analytic anti-aliasing
# and writes it to icon.png next to this project.

S = 256
px = [[(0.0, 0.0, 0.0, 0.0) for _ in range(S)] for _ in range(S)]

def sdf_round_rect(x, y, cx, cy, hw, hh, r):
    qx = abs(x - cx) - (hw - r)
    qy = abs(y - cy) - (hh - r)
    ox = max(qx, 0.0)
    oy = max(qy, 0.0)
    return math.hypot(ox, oy) + min(max(qx, qy), 0.0) - r

def over(dst, src, a):
    sr, sg, sb, sa = src[0], src[1], src[2], a
    dr, dg, db, da = dst
    na = sa + da * (1 - sa)
    if na <= 0:
        return (0.0, 0.0, 0.0, 0.0)
    nr = (sr * sa + dr * da * (1 - sa)) / na
    ng = (sg * sa + dg * da * (1 - sa)) / na
    nb = (sb * sa + db * da * (1 - sa)) / na
    return (nr, ng, nb, na)

def cov(d, aa=1.0):
    return min(1.0, max(0.0, 0.5 - d / aa))

C_GREEN = (0.29, 0.87, 0.50)
C_BLUE = (0.38, 0.65, 0.98)
C_SKIN = (0.96, 0.80, 0.19)
C_DARK = (0.07, 0.08, 0.12)
C_WHITE = (1.0, 1.0, 1.0)
C_PINK = (0.96, 0.45, 0.71)

for y in range(S):
    for x in range(S):
        fx, fy = x + 0.5, y + 0.5
        d = sdf_round_rect(fx, fy, S / 2, S / 2, S / 2 - 4, S / 2 - 4, 58)
        if d > 1.5:
            px[y][x] = (0.0, 0.0, 0.0, 0.0)
            continue
        t = (fx / S * 0.55 + (1 - fy / S) * 0.45)
        t = min(1.0, max(0.0, t))
        base = (
            C_GREEN[0] * (1 - t) + C_BLUE[0] * t,
            C_GREEN[1] * (1 - t) + C_BLUE[1] * t,
            C_GREEN[2] * (1 - t) + C_BLUE[2] * t,
        )
        col = (base[0], base[1], base[2], cov(d))
        hd = math.hypot(fx - 60, fy - 54) - 78
        col = over(col, (1.0, 1.0, 1.0), 0.16 * cov(hd))
        head_c = (S / 2, S / 2 + 6)
        hd2 = math.hypot(fx - head_c[0], fy - head_c[1]) - 74
        col = over(col, C_SKIN, cov(hd2))
        hd3 = math.hypot(fx - head_c[0], fy - (head_c[1] - 16)) - 76
        if hd3 < 0 and fy < head_c[1] - 26:
            col = over(col, (0.35, 0.20, 0.10), 1.0)
        for ex in (-24, 24):
            ed = math.hypot(fx - (head_c[0] + ex), fy - (head_c[1] - 6)) - 9
            col = over(col, C_DARK, cov(ed))
        sr = 30
        sd = abs(math.hypot(fx - head_c[0], fy - (head_c[1] + 4)) - sr) - 4.5
        if fy > head_c[1] + 12:
            col = over(col, C_DARK, cov(sd))
        for ex in (-44, 44):
            bd = math.hypot((fx - (head_c[0] + ex)) * 1.0, (fy - (head_c[1] + 20)) * 1.4) - 10
            col = over(col, C_PINK, 0.85 * cov(bd))
        for (sx, sy, sr2, cc) in ((196, 70, 16, C_PINK), (210, 104, 10, C_WHITE), (62, 196, 12, C_PINK)):
            pd = math.hypot(fx - sx, fy - sy) - sr2
            col = over(col, cc, cov(pd))
        px[y][x] = col

raw = bytearray()
for y in range(S):
    raw.append(0)
    for x in range(S):
        r, g, b, a = px[y][x]
        raw.append(int(round(r * 255)))
        raw.append(int(round(g * 255)))
        raw.append(int(round(b * 255)))
        raw.append(int(round(a * 255)))

def chunk(tag, data):
    return struct.pack(">I", len(data)) + tag + data + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF)

png = b"\x89PNG\r\n\x1a\n"
png += chunk(b"IHDR", struct.pack(">IIBBBBB", S, S, 8, 6, 0, 0, 0))
png += chunk(b"IDAT", zlib.compress(bytes(raw), 9))
png += chunk(b"IEND", b"")

os.makedirs("art", exist_ok=True)
with open("icon.png", "wb") as f:
    f.write(png)
# the repository keeps the icon as text; the workflow decodes it to icon.png
with open("art/icon.png.b64", "w") as f:
    f.write(base64.b64encode(png).decode("ascii"))
print("wrote icon.png and art/icon.png.b64,", len(png), "bytes")
