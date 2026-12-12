"""BioMech War brand mark generator.

Builds the emblem, wordmark and lockups as self-contained SVG (text outlined
to paths so no font is needed to display them).
"""
import os, sys
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

OUT = sys.argv[1] if len(sys.argv) > 1 else "out"
os.makedirs(OUT, exist_ok=True)
FONTS = "node_modules/@fontsource"

# ---- Palette (pulled from the game's own scripts) -------------------------
C = dict(
    void="#05080D",      # sector7 night sky floor  Color(0.02,0.03,0.05)
    night="#0A0F1A",     # menu bg                  Color(0.04,0.06,0.10)
    panel="#0D1424",     # HUD panel fill           Color(0.05,0.08,0.14)
    fog="#121C30",       # fog                       Color(0.07,0.11,0.19)
    steel_d="#1C222C",   # dark gunmetal
    steel="#2E3540",     # gunmetal
    steel_m="#4A5463",   # mid steel
    chrome="#9EA8B8",    # chrome               Color(0.62,0.66,0.72)
    chrome_l="#D9E0EB",  # chrome highlight     Color(0.85,0.88,0.92)
    moon="#8CB8FF",      # moonlight            Color(0.55,0.72,1.0)
    hud="#8CD9FF",       # HUD cyan             Color(0.55,0.85,1.0)
    frost="#E6F2FF",     # HUD text             Color(0.90,0.95,1.0)
    optic="#FF2A1F",     # biomech optic red    Color(1.0,0.14,0.10)
    optic_d="#8C0A06",   # deep optic
    amber="#FFC759",     # muzzle / toast       Color(1.0,0.78,0.35)
)


def text_path(text, font_file, size, tracking=0.0):
    """Return (svg_path_d, width, cap_height) for text at `size` px, baseline y=0."""
    f = TTFont(font_file)
    gs = f.getGlyphSet()
    cmap = f.getBestCmap()
    upm = f["head"].unitsPerEm
    s = size / upm
    hmtx = f["hmtx"]
    x = 0.0
    parts = []
    for ch in text:
        gname = cmap.get(ord(ch))
        if gname is None:
            continue
        pen = SVGPathPen(gs)
        tp = TransformPen(pen, (s, 0, 0, -s, x, 0))
        gs[gname].draw(tp)
        d = pen.getCommands()
        if d:
            parts.append(d)
        x += hmtx[gname][0] * s + tracking * size
    x -= tracking * size
    cap = f["OS/2"].sCapHeight * s if hasattr(f["OS/2"], "sCapHeight") else size * 0.7
    return " ".join(parts), x, cap


CP = f"{FONTS}/chakra-petch/files/chakra-petch-latin-700-normal.woff"
CP6 = f"{FONTS}/chakra-petch/files/chakra-petch-latin-600-normal.woff"


# ---- Emblem: the Split Helm -------------------------------------------------
# 512 x 512 artboard. Left half = Human Resistance (gunmetal, cold-blue visor).
# Right half = Biomech Infiltrator (chrome, exposed ribs, red optic).
def emblem(mode="full"):
    """mode: full | mono-light | mono-dark | simple (favicon-weight)"""
    if mode.startswith("mono"):
        ink = C["frost"] if mode == "mono-light" else C["void"]
        cut = "none"
        return f'''<g>
  <path fill="{ink}" fill-rule="evenodd" d="M168 44 H344 L436 124 L452 252 L404 368 L318 460 H194 L108 368 L60 252 L76 124 Z
    M246 44 L234 120 L250 176 L236 232 L252 290 L238 350 L248 460 H264 L274 350 L260 290 L276 232 L262 176 L278 120 L266 44 Z
    M104 206 L240 196 L234 258 L114 266 Z
    M284 236 a46 46 0 1 0 92 0 a46 46 0 1 0 -92 0 Z
    M302 236 a28 28 0 1 1 56 0 a28 28 0 1 1 -56 0 Z
    M136 316 H232 V334 H140 Z M150 350 H230 V368 H156 Z M166 384 H228 V402 H172 Z
    M288 306 h14 v92 h-14 Z M316 306 h14 v76 h-14 Z M344 306 h14 v58 h-14 Z"/>
</g>'''
    simple = mode == "simple"
    glow = "" if simple else f'''
  <defs>
    <radialGradient id="opticGlow" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="{C['optic']}" stop-opacity="0.85"/>
      <stop offset="0.45" stop-color="{C['optic']}" stop-opacity="0.35"/>
      <stop offset="1" stop-color="{C['optic']}" stop-opacity="0"/>
    </radialGradient>
    <linearGradient id="visorGlow" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="{C['moon']}" stop-opacity="0.15"/>
      <stop offset="1" stop-color="{C['hud']}" stop-opacity="0.55"/>
    </linearGradient>
  </defs>'''
    return f'''<g>{glow}
  <!-- LEFT: Human Resistance shell (two-tone gunmetal facets) -->
  <path fill="{C['steel']}" d="M168 44 H256 V460 H194 L108 368 L60 252 L76 124 Z"/>
  <path fill="{C['steel_d']}" d="M60 252 L76 124 L168 44 H200 L128 140 L112 252 L150 360 L210 460 H194 L108 368 Z"/>
  <path fill="{C['steel_m']}" d="M200 44 H256 V120 L200 140 L170 110 Z" opacity="0.55"/>
  <!-- RIGHT: Biomech shell (chrome facets) -->
  <path fill="{C['chrome']}" d="M256 44 H344 L436 124 L452 252 L404 368 L318 460 H256 Z"/>
  <path fill="{C['chrome_l']}" d="M256 44 H344 L380 76 L300 96 L256 120 Z"/>
  <path fill="{C['steel_m']}" d="M452 252 L404 368 L318 460 H300 L384 362 L424 252 L410 132 L436 124 Z"/>
  <!-- the split: a torn seam running top to bottom -->
  <path fill="{C['void']}" d="M246 44 L234 120 L250 176 L236 232 L252 290 L238 350 L248 460 H264 L274 350 L260 290 L276 232 L262 176 L278 120 L266 44 Z"/>
  <!-- visor band, human side: cold blue slit -->
  <path fill="{C['void']}" d="M104 206 L240 196 L234 258 L114 266 Z"/>
  <path fill="{C['moon'] if simple else 'url(#visorGlow)'}" d="M120 218 L228 210 L224 246 L128 252 Z"/>
  {'' if simple else f'<path fill="{C["hud"]}" d="M136 226 L222 220 L221 232 L138 237 Z"/>'}
  <!-- optic socket, biomech side -->
  {'' if simple else '<circle cx="330" cy="236" r="78" fill="url(#opticGlow)"/>'}
  <circle cx="330" cy="236" r="46" fill="{C['void']}"/>
  <circle cx="330" cy="236" r="{30 if not simple else 34}" fill="{C['optic']}"/>
  {'' if simple else f'<circle cx="330" cy="236" r="12" fill="#FFD2C8"/><circle cx="330" cy="236" r="30" fill="none" stroke="{C["optic_d"]}" stroke-width="4"/>'}
  <!-- jaw: respirator vents (human) and exposed ribs (biomech) -->
  <g fill="{C['void']}">
    <path d="M136 316 H232 V334 H140 Z"/><path d="M150 350 H230 V368 H156 Z"/><path d="M166 384 H228 V402 H172 Z"/>
    <rect x="288" y="306" width="14" height="92"/><rect x="316" y="306" width="14" height="76"/><rect x="344" y="306" width="14" height="58"/>
  </g>
  {'' if simple else f'<g stroke="{C["steel_m"]}" stroke-width="3" fill="none"><path d="M300 120 L392 140 L414 196"/><path d="M286 296 H384 L396 272"/></g>'}
  <path d="M236 46 H168 L76 124 L60 252 L108 368 L194 458 H236" fill="none" stroke="{C['moon']}" stroke-opacity="{0.9 if simple else 0.7}" stroke-width="{10 if simple else 5}" stroke-linejoin="miter"/>
</g>'''


def micro():
    """Favicon-weight mark: silhouette, seam, oversized visor + optic. No vents."""
    return f'''<g>
  <path fill="{C['steel']}" d="M168 44 H256 V460 H194 L108 368 L60 252 L76 124 Z"/>
  <path fill="{C['chrome']}" d="M256 44 H344 L436 124 L452 252 L404 368 L318 460 H256 Z"/>
  <path fill="{C['void']}" d="M238 44 L226 140 L246 250 L232 460 H280 L266 250 L286 140 L274 44 Z"/>
  <path fill="{C['void']}" d="M84 190 L236 180 L232 290 L96 300 Z"/>
  <path fill="{C['hud']}" d="M108 212 L214 205 L212 262 L116 268 Z"/>
  <circle cx="336" cy="240" r="72" fill="{C['void']}"/>
  <circle cx="336" cy="240" r="48" fill="{C['optic']}"/>
</g>'''


def svg(w, h, body, bg=None, vb=None):
    vb = vb or f"0 0 {w} {h}"
    bgr = f'<rect width="100%" height="100%" fill="{bg}"/>' if bg else ""
    return f'<svg xmlns="http://www.w3.org/2000/svg" width="{w}" height="{h}" viewBox="{vb}">{bgr}{body}</svg>\n'


def wordmark(color_a, color_b, size=120):
    """'BIOMECH' + 'WAR' stacked tight; returns (svg_group, w, h)."""
    d1, w1, cap1 = text_path("BIOMECH", CP, size, tracking=0.02)
    d2, w2, cap2 = text_path("WAR", CP, size, tracking=0.02)
    return d1, w1, d2, w2, cap1


def write(name, content):
    with open(os.path.join(OUT, name), "w") as fh:
        fh.write(content)


# Emblem variants
write("emblem.svg", svg(512, 512, emblem("full")))
write("emblem-simple.svg", svg(512, 512, emblem("simple")))
write("emblem-mono-light.svg", svg(512, 512, emblem("mono-light")))
write("emblem-mono-dark.svg", svg(512, 512, emblem("mono-dark")))

# Horizontal lockup: emblem + one-line wordmark "BIOMECH WAR"
size = 150
dA, wA, cap = text_path("BIOMECH", CP, size, tracking=0.03)
dB, wB, _ = text_path("WAR", CP, size, tracking=0.03)
gap = size * 0.28
tw = wA + gap + wB
em = 300  # emblem height in lockup
pad = 40
W = int(pad + em + 50 + tw + pad)
H = int(em + pad * 2)
base = pad + em / 2 + cap / 2
def lockup_h(col_a, col_b, emb_mode="full"):
    e = f'<g transform="translate({pad},{pad}) scale({em/512})">{emblem(emb_mode)}</g>'
    x0 = pad + em + 50
    t = (f'<path fill="{col_a}" transform="translate({x0},{base})" d="{dA}"/>'
         f'<path fill="{col_b}" transform="translate({x0 + wA + gap},{base})" d="{dB}"/>')
    return e + t
write("logo-horizontal-dark.svg", svg(W, H, lockup_h(C["frost"], C["optic"])))
write("logo-horizontal-light.svg", svg(W, H, lockup_h(C["void"], C["optic"])))
write("logo-horizontal-mono.svg", svg(W, H, lockup_h(C["frost"], C["frost"], "mono-light")))

# Stacked lockup: emblem over BIOMECH / WAR, tagline
s2 = 132
dA2, wA2, cap2 = text_path("BIOMECH", CP, s2, tracking=0.04)
dB2, wB2, _ = text_path("WAR", CP, s2 * 1.0, tracking=0.6)
dT, wT, capT = text_path("SECTOR 7 · 2029", CP6, 30, tracking=0.35)
SW = int(max(wA2, wB2) + 160)
emb2 = 340
y_e = 60
y1 = y_e + emb2 + 40 + cap2
y2 = y1 + 26 + cap2
y3 = y2 + 50 + capT
SH = int(y3 + 60)
def lockup_s(col_a, col_b, col_t, emb_mode="full"):
    e = f'<g transform="translate({(SW-emb2)/2},{y_e}) scale({emb2/512})">{emblem(emb_mode)}</g>'
    return (e + f'<path fill="{col_a}" transform="translate({(SW-wA2)/2},{y1})" d="{dA2}"/>'
            f'<path fill="{col_b}" transform="translate({(SW-wB2)/2},{y2})" d="{dB2}"/>'
            f'<path fill="{col_t}" transform="translate({(SW-wT)/2},{y3})" d="{dT}"/>')
write("logo-stacked-dark.svg", svg(SW, SH, lockup_s(C["frost"], C["optic"], C["moon"])))
write("logo-stacked-light.svg", svg(SW, SH, lockup_s(C["void"], C["optic"], C["steel"])))

# Wordmark alone
WW = int(tw + 2 * pad)
WH = int(cap + 2 * pad)
write("wordmark-dark.svg", svg(WW, WH,
      f'<path fill="{C["frost"]}" transform="translate({pad},{pad+cap})" d="{dA}"/>'
      f'<path fill="{C["optic"]}" transform="translate({pad+wA+gap},{pad+cap})" d="{dB}"/>'))
write("wordmark-light.svg", svg(WW, WH,
      f'<path fill="{C["void"]}" transform="translate({pad},{pad+cap})" d="{dA}"/>'
      f'<path fill="{C["optic"]}" transform="translate({pad+wA+gap},{pad+cap})" d="{dB}"/>'))

# App icon master (1024, macOS-style rounded square with margin; content on night bg)
def app_icon(radius_ratio=0.225, margin=100, simple=False, full_bleed=False):
    S = 1024
    m = 0 if full_bleed else margin
    r = 0 if full_bleed else (S - 2 * m) * radius_ratio
    inner = S - 2 * m
    es = inner * 0.86
    ex = (S - es) / 2
    ey = (S - es) / 2 + inner * 0.01
    body = f'''<defs>
  <linearGradient id="bg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="{C['fog']}"/><stop offset="1" stop-color="{C['void']}"/></linearGradient>
  <radialGradient id="moonwash" cx="0.25" cy="0.15" r="0.8"><stop offset="0" stop-color="{C['moon']}" stop-opacity="0.22"/><stop offset="1" stop-color="{C['moon']}" stop-opacity="0"/></radialGradient>
</defs>
<rect x="{m}" y="{m}" width="{inner}" height="{inner}" rx="{r}" fill="url(#bg)"/>
<rect x="{m}" y="{m}" width="{inner}" height="{inner}" rx="{r}" fill="url(#moonwash)"/>
<rect x="{m+3}" y="{m+3}" width="{inner-6}" height="{inner-6}" rx="{max(r-3,0)}" fill="none" stroke="{C['moon']}" stroke-opacity="0.18" stroke-width="6"/>
<g transform="translate({ex},{ey}) scale({es/512})">{emblem('simple' if simple else 'full')}</g>'''
    return svg(S, S, body)
write("app-icon-macos.svg", app_icon())
write("app-icon-square.svg", app_icon(full_bleed=True))
write("app-icon-simple.svg", app_icon(full_bleed=True, simple=True))
write("app-icon-rounded.svg", app_icon(radius_ratio=0.18, margin=0))

# Favicon: simplified mark on tight dark tile
fav = f'''<rect width="512" height="512" rx="96" fill="{C['night']}"/>
<g transform="translate(6,8) scale({500/512})">{micro()}</g>'''
write("favicon.svg", svg(512, 512, fav))

print("W,H", W, H, "SW,SH", SW, SH, "WW,WH", WW, WH)
