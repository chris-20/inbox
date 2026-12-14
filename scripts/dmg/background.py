"""The DMG window's background: a mail flying from Inbox into Applications, once.
Usage: python3 scripts/dmg/background.py   (needs Pillow; writes background.png, which is committed)

An animated PNG at 144 dpi: Finder plays it and draws it at 660x420 pt, sharp on Retina.
A Finder that doesn't animate shows the first frame: the path and the arrow."""
import math, os
from PIL import Image, ImageDraw, ImageFont

S = 2                      # Retina pixels per point
SS = 4                     # supersampling on top, for clean edges
W, H = 660, 420            # points; the window in scripts/dmg.sh
APP, FOLDER = (165, 190), (495, 190)  # icon centres, in sync with scripts/dmg.sh
BG = (246, 246, 248)
INK = (28, 30, 36)
FONT = "/System/Library/Fonts/SFNS.ttf"
FPS, TRAVEL = 20, 1.8                 # Finder plays about 17-20 frames a second, no more

# the path: a shallow arc between the icons, in points
P0, P2 = (APP[0] + 72, APP[1] - 10), (FOLDER[0] - 76, FOLDER[1] - 10)
P1 = ((P0[0] + P2[0]) / 2, APP[1] - 105)
def bez(t):
    u = 1 - t
    return (u * u * P0[0] + 2 * u * t * P1[0] + t * t * P2[0],
            u * u * P0[1] + 2 * u * t * P1[1] + t * t * P2[1])
def tangent(t):
    (xa, ya), (xb, yb) = bez(max(0, t - 0.01)), bez(min(1, t + 0.01))
    return math.atan2(yb - ya, xb - xa)
def ease(t):  # cubic in-out: a soft start, a soft landing
    return 4 * t ** 3 if t < 0.5 else 1 - (-2 * t + 2) ** 3 / 2

def font(pt, weight):
    f = ImageFont.truetype(FONT, pt * S)
    f.set_variation_by_axes([100, min(96, max(17, pt)), 400, weight])
    return f

# the still part: plain background and one line of text
base = Image.new("RGB", (W * S, H * S), BG)
d = ImageDraw.Draw(base)
f = font(15, 590)
text = "Drag Inbox to Applications"
d.text(((W * S - d.textlength(text, font=f)) / 2, 330 * S), text, font=f, fill=(70, 72, 80))

def envelope(scale, angle, alpha):
    """The envelope, drawn big and scaled down, rotated along the path."""
    k = S * SS
    ew, eh = 30 * scale * k, 21 * scale * k
    pad = int(8 * k)
    im = Image.new("RGBA", (int(ew) + 2 * pad, int(eh) + 2 * pad), (0, 0, 0, 0))
    e = ImageDraw.Draw(im)
    e.rounded_rectangle((pad, pad, pad + ew, pad + eh), radius=4.2 * scale * k, fill=INK + (alpha,))
    w = max(1, round(2.1 * scale * k))
    m = 3.4 * scale * k
    e.line([(pad + m, pad + m), (pad + ew / 2, pad + eh * 0.56), (pad + ew - m, pad + m)],
           fill=(255, 255, 255, alpha), width=w, joint="curve")
    for x in (pad + m, pad + ew - m):  # round caps on the flap
        e.ellipse((x - w / 2, pad + m - w / 2, x + w / 2, pad + m + w / 2), fill=(255, 255, 255, alpha))
    return im.rotate(-math.degrees(angle), expand=True, resample=Image.BICUBIC)

N_DOTS = 23
def frame(t):
    """t in [0, 1] along the path."""
    k = S * SS
    layer = Image.new("RGBA", (W * k, H * k), (0, 0, 0, 0))
    g = ImageDraw.Draw(layer)
    ex, ey = bez(t)
    for i in range(N_DOTS - 1):  # the last dot would sit inside the arrowhead
        s = i / (N_DOTS - 1)
        x, y = bez(s)
        gap = math.hypot(x - ex, y - ey)
        if gap < 22:  # the envelope covers its stretch
            continue
        a = 150 if s < t else 55
        a = int(a * min(1, (gap - 22) / 6))  # dots fade in at the envelope's edge, no popping
        r = 1.6 * k
        g.ellipse((x * k - r, y * k - r, x * k + r, y * k + r), fill=INK + (a,))
    # arrowhead: an open chevron along the tangent at the end, darkening as the mail arrives
    ang = tangent(1)
    tx, ty = bez(1)
    tx, ty = tx + 6 * math.cos(ang), ty + 6 * math.sin(ang)
    L, spread = 8, 0.62
    lit = max(0, (t - 0.7) / 0.3)
    g.line([((tx - L * math.cos(ang - spread)) * k, (ty - L * math.sin(ang - spread)) * k),
            (tx * k, ty * k),
            ((tx - L * math.cos(ang + spread)) * k, (ty - L * math.sin(ang + spread)) * k)],
           fill=INK + (int(110 + 80 * lit),), width=int(1.8 * k), joint="curve")
    # grows out of the app, shrinks into the folder; fully gone at both ends
    scale = 0.55 + 0.45 * ease(min(1, t / 0.2, (1 - t) / 0.22))
    alpha = int(255 * ease(min(1, t / 0.1, (1 - t) / 0.14)))
    env = envelope(scale, tangent(t) * 0.6, alpha)
    layer.alpha_composite(env, (int(ex * k - env.width / 2), int(ey * k - env.height / 2)))
    out = base.copy()
    small = layer.resize((W * S, H * S), Image.LANCZOS)
    out.paste(small, (0, 0), small)
    return out

# Once: the flight from the first frame on (Finder doesn't start an APNG whose first frame
# lingers), then the arrived frame holds. Finder ignores "play once" and very long delays, so
# the last frame is repeated, each copy 30 s and one pixel off by one shade, or Pillow would
# merge them: an hour of stillness, then it flies again.
n = int(TRAVEL * FPS)
frames = [frame(ease(i / (n - 1))) for i in range(n)]
for i in range(120):
    still = frames[n - 1].copy()
    still.putpixel((0, 0), tuple(c - i % 2 for c in BG))
    frames.append(still)
out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "background.png")
frames[0].save(out, save_all=True, append_images=frames[1:], loop=0, dpi=(72 * S, 72 * S),
               duration=[round(1000 / FPS)] * (n - 1) + [30_000] * 121)
assert frames[0].size == (W * S, H * S)
print(f"{out}: {len(frames)} frames, {os.path.getsize(out) // 1024} KB")
