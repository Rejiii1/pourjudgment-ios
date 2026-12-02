"""Draws the app icon (a Glencairn glass of bourbon on dark oak) at 1024 px.
Run: python3 tools/make_icon.py"""
import math, pathlib
from PIL import Image, ImageDraw, ImageFilter

S = 4096  # draw big, downsample for smooth edges
img = Image.new("RGB", (S, S))
px = img.load()
# Radial gradient: warm center to near-black edges.
cx, cy = S * 0.5, S * 0.42
for y in range(0, S, 4):
    for x in range(0, S, 4):
        d = math.hypot(x - cx, y - cy) / (S * 0.75)
        t = min(1, d)
        r = int(78 * (1 - t) + 16 * t); g = int(42 * (1 - t) + 10 * t); b = int(16 * (1 - t) + 6 * t)
        for dy in range(4):
            for dx in range(4):
                px[x + dx, y + dy] = (r, g, b)

def bez(p0, p1, p2, p3, n=80):
    out = []
    for i in range(n + 1):
        t = i / n
        a = (1 - t) ** 3; b = 3 * (1 - t) ** 2 * t; c = 3 * (1 - t) * t * t; d = t ** 3
        out.append((a * p0[0] + b * p1[0] + c * p2[0] + d * p3[0], a * p0[1] + b * p1[1] + c * p2[1] + d * p3[1]))
    return out

W = H = S
def P(x, y): return (x * W, y * H)
# Glass outline (same shape as GlassMark, scaled into the icon).
ox, oy, sc = 0.16, 0.1, 0.68
def G(x, y): return P(ox + x * sc, oy + y * sc)
right = bez(G(0.64, 0.06), G(0.62, 0.3), G(0.9, 0.55), G(0.6, 0.72))
left = bez(G(0.4, 0.72), G(0.1, 0.55), G(0.38, 0.3), G(0.36, 0.06))
bowl = [G(0.36, 0.06)] + right + [G(0.56, 0.86), G(0.72, 0.9), G(0.72, 0.96), G(0.28, 0.96), G(0.28, 0.9), G(0.44, 0.86)] + left

# Liquid: clip the bowl below the fill line.
liquid_mask = Image.new("L", (S, S), 0)
ImageDraw.Draw(liquid_mask).polygon(bowl, fill=255)
fill_top = G(0, 0.47)[1]
fill_bottom = G(0, 0.72)[1]
cut = Image.new("L", (S, S), 0)
ImageDraw.Draw(cut).rectangle([0, fill_top, S, fill_bottom], fill=255)
from PIL import ImageChops
liquid_mask = ImageChops.multiply(liquid_mask, cut)
amber = Image.new("RGB", (S, S))
ad = ImageDraw.Draw(amber)
for y in range(int(fill_top), int(fill_bottom) + 1):
    t = (y - fill_top) / max(1, fill_bottom - fill_top)
    ad.line([(0, y), (S, y)], fill=(int(246 - 90 * t), int(170 - 95 * t), int(80 - 60 * t)))
img.paste(amber, (0, 0), liquid_mask)

# Glow under the glass.
glow = Image.new("L", (S, S), 0)
ImageDraw.Draw(glow).ellipse([S * 0.3, S * 0.74, S * 0.7, S * 0.86], fill=90)
glow = glow.filter(ImageFilter.GaussianBlur(S * 0.03))
img.paste(Image.new("RGB", (S, S), (232, 154, 69)), (0, 0), glow)

d = ImageDraw.Draw(img)
cream = (243, 232, 216)
wid = int(S * 0.026)
pts = bowl + [bowl[0]]
d.line(pts, fill=cream, width=wid)
for (x, y) in pts:
    d.ellipse([x - wid / 2, y - wid / 2, x + wid / 2, y + wid / 2], fill=cream)
# Highlight on the bowl.
hl = bez(G(0.36, 0.42), G(0.31, 0.5), G(0.33, 0.58), G(0.39, 0.64), 30)
d.line(hl, fill=(255, 245, 230), width=int(S * 0.012))
for (x, y) in (hl[0], hl[-1]):
    r = S * 0.006
    d.ellipse([x - r, y - r, x + r, y + r], fill=(255, 245, 230))
out = img.resize((1024, 1024), Image.LANCZOS)
root = pathlib.Path(__file__).resolve().parent.parent
out.save(root / "PourJudgment/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png")
out.resize((256, 256), Image.LANCZOS).save(root / "docs/icon.png")
print("ok")
