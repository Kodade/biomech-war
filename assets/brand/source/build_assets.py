"""Export every raster/web/desktop/social asset from the SVG masters."""
import os, subprocess, json, sys
from PIL import Image
sys.argv = [sys.argv[0], "out"]
exec(open("build_logo.py").read())  # reuses C, emblem(), micro(), text_path(), svg()

ROOT = "dist/assets/brand"
D = {k: os.path.join(ROOT, k) for k in ("svg", "web", "desktop", "social", "png")}
for p in D.values():
    os.makedirs(p, exist_ok=True)

def render(svg_path, png_path, w, h=None):
    cmd = ["rsvg-convert", "-w", str(w)]
    if h: cmd += ["-h", str(h)]
    subprocess.run(cmd + [svg_path, "-o", png_path], check=True)

# 1. SVG masters
import shutil
for f in os.listdir("out"):
    shutil.copy(os.path.join("out", f), os.path.join(D["svg"], f))

# 2. Logo PNGs (transparent)
for name, w in [("emblem", 1024), ("emblem", 512), ("emblem", 256), ("logo-horizontal-dark", 2000),
                ("logo-horizontal-light", 2000), ("logo-stacked-dark", 1200), ("logo-stacked-light", 1200),
                ("wordmark-dark", 1600), ("wordmark-light", 1600), ("emblem-mono-light", 512), ("emblem-mono-dark", 512)]:
    render(f"out/{name}.svg", f"{D['png']}/{name}-{w}.png", w)

# 3. Web: favicons, touch icons, manifest
render("out/favicon.svg", f"{D['web']}/favicon-16x16.png", 16)
render("out/favicon.svg", f"{D['web']}/favicon-32x32.png", 32)
render("out/favicon.svg", f"{D['web']}/favicon-48x48.png", 48)
shutil.copy("out/favicon.svg", f"{D['web']}/favicon.svg")
ims = [Image.open(f"{D['web']}/favicon-{s}x{s}.png") for s in (16, 32, 48)]
ims[2].save(f"{D['web']}/favicon.ico", sizes=[(16, 16), (32, 32), (48, 48)], append_images=ims[:2])
render("out/app-icon-square.svg", f"{D['web']}/apple-touch-icon.png", 180)
render("out/app-icon-square.svg", f"{D['web']}/android-chrome-192x192.png", 192)
render("out/app-icon-square.svg", f"{D['web']}/android-chrome-512x512.png", 512)
# maskable: emblem inside 80% safe circle
mask = svg(1024, 1024, f'''<rect width="1024" height="1024" fill="{C['night']}"/>
<g transform="translate({(1024-600)/2},{(1024-600)/2}) scale({600/512})">{emblem('full')}</g>''')
open("out/_maskable.svg", "w").write(mask)
render("out/_maskable.svg", f"{D['web']}/maskable-512x512.png", 512)
json.dump({
    "name": "BioMech War", "short_name": "BioMech War",
    "icons": [
        {"src": "/android-chrome-192x192.png", "sizes": "192x192", "type": "image/png"},
        {"src": "/android-chrome-512x512.png", "sizes": "512x512", "type": "image/png"},
        {"src": "/maskable-512x512.png", "sizes": "512x512", "type": "image/png", "purpose": "maskable"},
    ],
    "theme_color": C["night"], "background_color": C["void"], "display": "standalone",
}, open(f"{D['web']}/site.webmanifest", "w"), indent=2)

# 4. Desktop app icons
render("out/app-icon-macos.svg", f"{D['desktop']}/icon-macos-1024.png", 1024)
render("out/app-icon-square.svg", f"{D['desktop']}/icon-1024.png", 1024)
render("out/app-icon-square.svg", f"{D['desktop']}/icon-linux-512.png", 512)
shutil.copy("out/app-icon-square.svg", f"{D['desktop']}/icon.svg")  # Godot res://icon.svg
mac = Image.open(f"{D['desktop']}/icon-macos-1024.png")
mac.save(f"{D['desktop']}/icon.icns")
# Windows .ico: small sizes use the micro mark so they stay readable
win = {}
for s in (16, 24, 32, 48):
    render("out/favicon.svg", f"/tmp/w{s}.png", s); win[s] = Image.open(f"/tmp/w{s}.png")
for s in (64, 128, 256):
    render("out/app-icon-rounded.svg", f"/tmp/w{s}.png", s); win[s] = Image.open(f"/tmp/w{s}.png")
win[256].save(f"{D['desktop']}/icon.ico", sizes=[(s, s) for s in win], append_images=[win[s] for s in win if s != 256])

# 5. Social / store art
INTER = f"{FONTS}/inter/files/inter-latin-500-normal.woff"

def scene(W, H, layout):
    """Night ruins backdrop: fog gradient, moon wash, searchlights, ruins, red horizon."""
    gy = H * 0.80
    # ruins skyline (broken blocks + overpass), proportional to W
    import random
    random.seed(7)
    pts = [(0, H), (0, gy)]
    x = 0
    while x < W:
        bw = W * random.uniform(0.03, 0.07); bh = H * random.uniform(0.03, 0.16)
        top = gy - bh
        if random.random() < 0.5:  # broken top
            pts += [(x, top), (x + bw * 0.4, top - H * 0.02), (x + bw * 0.6, top + H * 0.015), (x + bw, top)]
        else:
            pts += [(x, top), (x + bw, top)]
        pts += [(x + bw, gy)]
        x += bw + W * random.uniform(0, 0.02)
        pts += [(x, gy)]
    pts += [(W, gy), (W, H)]
    ruins = "M" + " L".join(f"{a:.1f} {b:.1f}" for a, b in pts) + " Z"
    ov_y = gy - H * 0.11
    overpass = (f'<rect x="{W*0.52}" y="{ov_y}" width="{W*0.48}" height="{H*0.025}" fill="{C["void"]}"/>'
                + "".join(f'<rect x="{W*(0.56+i*0.12)}" y="{ov_y}" width="{W*0.012}" height="{H*0.12}" fill="{C["void"]}"/>' for i in range(4))
                + f'<path d="M{W*0.52} {ov_y} l{-W*0.02} {H*0.04} h{W*0.02} Z" fill="{C["void"]}"/>')
    beams = "".join(
        f'<path d="M{W*bx} {gy} L{W*bx + W*dx - W*0.05} {-H*0.1} L{W*bx + W*dx + W*0.05} {-H*0.1} Z" fill="url(#beam)" opacity="{op}"/>'
        for bx, dx, op in [(0.62, 0.18, 0.55), (0.84, -0.12, 0.4), (0.30, -0.15, 0.25)])
    return f'''<defs>
  <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{C['void']}"/><stop offset="0.6" stop-color="{C['fog']}"/><stop offset="0.82" stop-color="#1A2340"/><stop offset="1" stop-color="{C['void']}"/></linearGradient>
  <radialGradient id="moon" cx="0.85" cy="0.1" r="0.6"><stop offset="0" stop-color="{C['moon']}" stop-opacity="0.25"/><stop offset="1" stop-color="{C['moon']}" stop-opacity="0"/></radialGradient>
  <radialGradient id="fire" cx="0.5" cy="1" r="0.6"><stop offset="0" stop-color="{C['optic']}" stop-opacity="0.5"/><stop offset="1" stop-color="{C['optic']}" stop-opacity="0"/></radialGradient>
  <linearGradient id="beam" x1="0" y1="1" x2="0" y2="0"><stop offset="0" stop-color="{C['frost']}" stop-opacity="0.35"/><stop offset="1" stop-color="{C['moon']}" stop-opacity="0"/></linearGradient>
</defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>
<rect width="{W}" height="{H}" fill="url(#moon)"/>
{beams}
<ellipse cx="{W*0.7}" cy="{gy}" rx="{W*0.45}" ry="{H*0.18}" fill="url(#fire)"/>
<path d="{ruins}" fill="{C['void']}"/>
{overpass}
<rect y="{gy}" width="{W}" height="{H-gy}" fill="{C['void']}"/>
{layout}'''

def card(W, H, emb_h, x_em, y_em, title_size, x_t, y_t, tag=True, url=True, tag_size=None):
    dA, wA, cap = text_path("BIOMECH", CP, title_size, tracking=0.03)
    dB, wB, _ = text_path("WAR", CP, title_size, tracking=0.03)
    gap = title_size * 0.28
    parts = [f'<g transform="translate({x_em},{y_em}) scale({emb_h/512})">{emblem("full")}</g>',
             f'<path fill="{C["frost"]}" transform="translate({x_t},{y_t})" d="{dA}"/>',
             f'<path fill="{C["optic"]}" transform="translate({x_t+wA+gap},{y_t})" d="{dB}"/>']
    ts = tag_size or title_size * 0.22
    if tag:
        d, w, c = text_path("2–8 PLAYER ARENA FPS  ·  SECTOR 7 RUINS  ·  2029", CP6, ts, tracking=0.12)
        parts.append(f'<path fill="{C["moon"]}" transform="translate({x_t+4},{y_t + ts*2.0})" d="{d}"/>')
    if url:
        d, w, c = text_path("biomechwar.kodade.com", INTER, ts * 0.9)
        parts.append(f'<path fill="{C["chrome"]}" transform="translate({x_t+4},{y_t + ts*3.9})" d="{d}"/>')
    return "".join(parts)

socials = {
    "og-image-1200x630": (1200, 630, card(1200, 630, 300, 70, 120, 104, 410, 300)),
    "github-social-1280x640": (1280, 640, card(1280, 640, 300, 90, 120, 110, 440, 305)),
    "x-header-1500x500": (1500, 500, card(1500, 500, 240, 380, 80, 92, 660, 215, tag_size=21)),
    "itch-cover-630x500": (630, 500, card(630, 500, 190, 220, 28, 66, 70, 282, url=False, tag_size=13.5)),
    "youtube-banner-2560x1440": (2560, 1440, card(2560, 1440, 300, 720, 570, 118, 1060, 760, tag_size=26)),
}
for name, (W, H, layout) in socials.items():
    p = f"out/_{name}.svg"
    open(p, "w").write(svg(W, H, scene(W, H, layout)))
    render(p, f"{D['social']}/{name}.png", W, H)
    shutil.copy(p, f"{D['social']}/{name}.svg")
print("done")
