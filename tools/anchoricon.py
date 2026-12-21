# Anchor 4.2: App-Icon wie der Splash: Nachtblau, weisser 2D-Anker, oranger Lichtpunkt als Ring. Selbst gezeichnet.
from PIL import Image, ImageDraw, ImageFilter
S = 4096
img = Image.new("RGB", (S, S), (11, 15, 28))
# weiches oranges Licht hinter dem Ring
glow = Image.new("L", (S, S), 0)
gd = ImageDraw.Draw(glow)
k = S / 120 * 0.52; ox = S / 2 - 60 * k; oy = S / 2 - 75 * k + S * 0.02
def P(x, y): return (ox + x * k, oy + y * k)
gd.ellipse([*P(60 - 30, 22 - 30), *P(60 + 30, 22 + 30)], fill=255)
glow = glow.filter(ImageFilter.GaussianBlur(S * 0.06))
orange = Image.new("RGB", (S, S), (255, 122, 42))
img = Image.composite(orange, img, glow.point(lambda v: int(v * 0.45)))
d = ImageDraw.Draw(img)
w = int(9 * k)
def line(pts):
    d.line([P(*p) for p in pts], fill=(245, 246, 248), width=w, joint="curve")
    for p in (pts[0], pts[-1]):
        x, y = P(*p); d.ellipse([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=(245, 246, 248))
def bez(a, c1, c2, b, n=60):
    out = []
    for i in range(n + 1):
        t = i / n; u = 1 - t
        out.append((u**3 * a[0] + 3 * u * u * t * c1[0] + 3 * u * t * t * c2[0] + t**3 * b[0],
                    u**3 * a[1] + 3 * u * u * t * c1[1] + 3 * u * t * t * c2[1] + t**3 * b[1]))
    return out
line([(60, 40), (60, 140)])
line([(36, 60), (84, 60)])
line(bez((16, 104), (20, 140), (48, 146), (60, 146)) + bez((60, 146), (72, 146), (100, 140), (104, 104))[1:])
line([(6, 114), (16, 100), (30, 110)])
line([(114, 114), (104, 100), (90, 110)])
# Lichtpunkt
cx, cy = P(60, 22); r = 15 * k
orb = Image.new("RGB", (S, S)); od = ImageDraw.Draw(orb)
for i in range(120, 0, -1):
    f = i / 120
    col = (255, int(122 + (243 - 122) * (1 - f) ** 1.6), int(42 + (230 - 42) * (1 - f) ** 2))
    rr = r * f
    od.ellipse([cx - rr - r * 0.18 * (1 - f), cy - rr - r * 0.2 * (1 - f), cx + rr - r * 0.18 * (1 - f), cy + rr - r * 0.2 * (1 - f)], fill=col)
mask = Image.new("L", (S, S), 0); ImageDraw.Draw(mask).ellipse([cx - r, cy - r, cx + r, cy + r], fill=255)
img.paste(orb, (0, 0), mask)
img.resize((1024, 1024), Image.LANCZOS).save("KOMPASS/Assets.xcassets/AppIcon.appiconset/icon.png")
img.resize((256, 256), Image.LANCZOS).save("/tmp/icon_preview.png")
print("ok")
