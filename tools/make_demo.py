#!/usr/bin/env python3
"""Writes docs/images/demo.svg, the animation at the top of the README.

One 11 second loop: select, shutter, mark up, hide, backdrop. Without motion it shows the finished picture.
"""
import math, pathlib, random

LOOP = 11.0
EMBER, INK = "#FF4F1F", "#16181D"
css, random_ = [], random.Random(4)
FONT = "-apple-system,BlinkMacSystemFont,'SF Pro Text','Segoe UI',Helvetica,Arial,sans-serif"


def anim(name, *steps, ease="cubic-bezier(.3,.9,.3,1)"):
    """steps: (second, css). The last state holds until the loop starts again."""
    frames = "".join(f"{t / LOOP * 100:.2f}%{{{rule}}}" for t, rule in steps)
    css.append(f"@keyframes {name}{{{frames}}}.{name}{{animation:{name} {LOOP}s {ease} infinite}}")


def pop(name, at, out=9.7):
    anim(name, (0, "opacity:0;transform:scale(.4)"), (at, "opacity:0;transform:scale(.4)"), (at + .18, "opacity:1;transform:scale(1.12)"),
         (at + .34, "opacity:1;transform:scale(1)"), (out, "opacity:1;transform:scale(1)"), (out + .3, "opacity:0;transform:scale(1)"), (LOOP, "opacity:0;transform:scale(.4)"))


def draw(name, at, seconds, length, out=9.7):
    css.append(f".{name}{{stroke-dasharray:{length}}}")
    anim(name, (0, f"stroke-dashoffset:{length};opacity:0"), (at, f"stroke-dashoffset:{length};opacity:0"), (at + .02, f"stroke-dashoffset:{length};opacity:1"),
         (at + seconds, "stroke-dashoffset:0;opacity:1"), (out, "stroke-dashoffset:0;opacity:1"), (out + .3, "stroke-dashoffset:0;opacity:0"),
         (LOOP, f"stroke-dashoffset:{length};opacity:0"))


def text(x, y, size, value, fill="#23262d", weight=400, anchor="start"):
    return f'<text x="{x}" y="{y}" font-size="{size}" font-weight="{weight}" fill="{fill}" text-anchor="{anchor}">{value}</text>'


W, H = 1200, 720
X, Y, CW, CH = 270, 128, 660, 440  # the window, which becomes the picture

# Selection, shutter, card
anim("grow", (0, "transform:scale(0)"), (1.1, "transform:scale(0)"), (2.5, "transform:scale(1)"), (LOOP, "transform:scale(1)"), ease="cubic-bezier(.45,.05,.25,1)")
anim("cursor", (0, "transform:translate(-420px,120px);opacity:0"), (.3, "opacity:1"), (1.1, "transform:translate(0,0);opacity:1"),
     (2.5, f"transform:translate({CW}px,{CH}px);opacity:1"), (2.85, f"transform:translate({CW}px,{CH}px);opacity:1"),
     (3.0, f"transform:translate({CW}px,{CH}px);opacity:0"), (LOOP, f"transform:translate({CW}px,{CH}px);opacity:0"), ease="cubic-bezier(.45,.05,.25,1)")
anim("select", (0, "opacity:0"), (1.05, "opacity:0"), (1.1, "opacity:1"), (2.9, "opacity:1"), (3.0, "opacity:0"), (LOOP, "opacity:0"), ease="linear")
anim("size", (0, "opacity:0"), (2.2, "opacity:0"), (2.45, "opacity:1"), (2.9, "opacity:1"), (3.0, "opacity:0"), (LOOP, "opacity:0"), ease="linear")
anim("flash", (0, "opacity:0"), (2.88, "opacity:0"), (2.93, "opacity:.9"), (3.35, "opacity:0"), (LOOP, "opacity:0"), ease="ease-out")
still, lifted = "transform:none", "transform:translateY(-6px) rotate(-1.6deg) scale(1.03)"
anim("card", (0, still), (2.93, still), (3.4, lifted), (9.9, lifted), (10.5, still), (LOOP, still), ease="cubic-bezier(.3,1.4,.4,1)")
anim("paper", (0, "opacity:0"), (2.93, "opacity:0"), (3.2, "opacity:1"), (9.9, "opacity:1"), (10.4, "opacity:0"), (LOOP, "opacity:0"), ease="linear")
anim("backdrop", (0, "opacity:0"), (6.9, "opacity:0"), (7.6, "opacity:1"), (9.7, "opacity:1"), (10.3, "opacity:0"), (LOOP, "opacity:0"), ease="linear")
anim("bar", (0, "opacity:0;transform:translateY(24px)"), (3.3, "opacity:0;transform:translateY(24px)"), (3.7, "opacity:1;transform:none"),
     (9.7, "opacity:1;transform:none"), (10.1, "opacity:0;transform:translateY(24px)"), (LOOP, "opacity:0;transform:translateY(24px)"))
TOOLS = {"arrow": 3.8, "number": 5.0, "hide": 5.7, "backdrop": 6.7}
stops = [(0, 0), *[(t, i) for i, t in enumerate(TOOLS.values())]]
rules = [(0, "transform:translateX(0)")]
for (t0, a), (t1, b) in zip(stops[1:], stops[2:]):
    rules += [(t1, f"transform:translateX({a * 52}px)"), (t1 + .25, f"transform:translateX({b * 52}px)")]
anim("pill", *rules, (LOOP - .4, f"transform:translateX({3 * 52}px)"), (LOOP, "transform:translateX(0)"))
draw("shaft", 4.0, .5, 230)
draw("head", 4.42, .2, 70)
pop("label", 4.6)
pop("one", 5.15)
pop("two", 5.4)
anim("mosaic", (0, "opacity:0"), (5.95, "opacity:0"), (6.15, "opacity:1"), (9.7, "opacity:1"), (10, "opacity:0"), (LOOP, "opacity:0"), ease="linear")

# The window: a made-up orchard dashboard
bars = [46, 62, 54, 78, 70, 92, 84, 128, 98, 82, 90, 66]
window = [f'<rect width="{CW}" height="{CH}" rx="12" fill="#fff"/>', f'<path d="M0 12a12 12 0 0 1 12-12h{CW - 24}a12 12 0 0 1 12 12v24H0z" fill="#f1efec"/>']
window += [f'<circle cx="{20 + i * 18}" cy="18" r="5.5" fill="{c}"/>' for i, c in enumerate(("#ff5f57", "#febc2e", "#28c840"))]
window += [text(32, 82, 24, "Good morning, Melisa", weight=700), text(32, 104, 13, "Apricots are three days ahead of last year.", "#767b86")]
for i, (label, value) in enumerate((("Picked today", "1,284 kg"), ("Open orders", "37"), ("Revenue", "₺ 86,400"))):
    x = 32 + i * 202
    window += [f'<rect x="{x}" y="122" width="190" height="62" rx="9" fill="none" stroke="#e8e5e1" stroke-width="1.5"/>',
               text(x + 14, 144, 12, label, "#767b86"), text(x + 14, 170, 19, value, weight=700)]
for i, h in enumerate(bars):
    window.append(f'<rect x="{34 + i * 50}" y="{346 - h}" width="38" height="{h}" rx="5" fill="{"#F59A4A" if i == 7 else "#c3d5cc"}"/>')
window += [f'<path d="M32 362h{CW - 64}" stroke="#e8e5e1" stroke-width="1.5"/>', text(32, 394, 14, "Selin Aydın", weight=600), text(190, 394, 14, "selin@orchard.example"),
           text(400, 394, 14, "4242 4242 4242 4242"), text(CW - 32, 394, 14, "₺ 2,150", weight=600, anchor="end"),
           text(32, 422, 14, "Mert Kaya", weight=600), text(190, 422, 14, "mert@orchard.example"), text(CW - 32, 422, 14, "₺ 980", weight=600, anchor="end")]

mosaic = []
for x0, columns in ((186, 16), (396, 16)):
    for i in range(columns):
        for j in range(2):
            v = random_.randint(196, 232)
            mosaic.append(f'<rect x="{x0 + i * 10}" y="{378 + j * 11}" width="10.4" height="11.4" fill="rgb({v},{v},{v + 5})"/>')


def badge(cls, x, y, n):
    return f'<g transform="translate({x} {y})"><g class="{cls}"><circle r="14" fill="{EMBER}" stroke="#fff" stroke-width="2.5"/>{text(0, 5, 14, n, "#fff", 700, "middle")}</g></g>'


marks = f'''<g class="mosaic">{"".join(mosaic)}</g>
<path class="shaft" d="M214 226C292 196 352 210 396 238" fill="none" stroke="{EMBER}" stroke-width="7" stroke-linecap="round"/>
<path class="head" d="M372 243L398 239L388 214" fill="none" stroke="{EMBER}" stroke-width="7" stroke-linecap="round" stroke-linejoin="round"/>
<g transform="translate(136 230)"><g class="label"><rect x="-80" y="-19" width="160" height="38" rx="9" fill="{EMBER}"/>{text(0, 6, 17, "Best week so far", "#fff", 700, "middle")}</g></g>
{badge("one", 32, 124, 1)}{badge("two", 234, 124, 2)}'''


def hill(base, wave, phase, fill):
    points = " ".join(f"L{x} {base + wave * math.sin(x / 170 + phase):.1f}" for x in range(0, W + 1, 40))
    return f'<path d="M0 {H}{points}L{W} {H}z" fill="{fill}"/>'


scene = [f'<rect width="{W}" height="{H}" fill="url(#sky)"/>', '<circle cx="1010" cy="170" r="58" fill="#FFF3DC"/>',
         hill(430, 34, .3, "#8FBDBC"), hill(500, 26, 2.2, "#5E9A9F"), hill(590, 14, 4, "#2F6C78")]
icons = ['<path d="M-7 7L7-7M-3-7H7V3" />', '<circle r="8"/><path d="M-1.5-2.5L.8-4V4"/>', '<path d="M-7-7h5v5h-5zM2-7h5v5H2zM-2.500-2.500h5v5h-5zM-7 2h5v5h-5zM2 2h5v5H2z" fill="currentColor" stroke="none"/>',
         '<rect x="-8" y="-7" width="16" height="14" rx="3"/><path d="M-8 4L-2-2L3 3L5 1L8 4"/>']
bar = f'<g transform="translate({W / 2} 652)"><g class="bar"><rect x="-112" y="-26" width="224" height="52" rx="16" fill="#fff" filter="url(#soft)"/>'
bar += f'<g transform="translate(-78 0)"><rect class="pill" x="-20" y="-20" width="40" height="40" rx="11" fill="{EMBER}"/></g>'
bar += "".join(f'<g transform="translate({-78 + i * 52} 0)" color="{INK}" stroke="{INK}" fill="none" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">{d}</g>' for i, d in enumerate(icons)) + "</g></g>"

corner = f"M0 26V10A10 10 0 0 1 10 0H26M{CW - 26} 0H{CW - 10}A10 10 0 0 1 {CW} 10V26M{CW} {CH - 26}V{CH - 10}A10 10 0 0 1 {CW - 10} {CH}H{CW - 26}M26 {CH}H10A10 10 0 0 1 0 {CH - 10}V{CH - 26}"
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {W} {H}" font-family="{FONT}" role="img" aria-label="Karecik selects a window, marks it up, hides private details, and puts a backdrop behind it">
<style>.card{{transform-origin:{CW / 2}px {CH / 2}px;{lifted}}}.select,.size,.cursor,.flash{{opacity:0}}.pill{{transform:translateX(156px)}}{"".join(css)}@media (prefers-reduced-motion:reduce){{*{{animation:none!important}}}}</style>
<defs><linearGradient id="sky" x2="0" y2="1"><stop stop-color="#BFE3E0"/><stop offset=".62" stop-color="#FBEBCB"/></linearGradient>
<linearGradient id="warm" x2="1" y2="1"><stop stop-color="#FFB066"/><stop offset=".5" stop-color="{EMBER}"/><stop offset="1" stop-color="#B3123F"/></linearGradient>
<filter id="soft" x="-20%" y="-40%" width="140%" height="200%"><feDropShadow dy="8" stdDeviation="12" flood-color="#0b1a22" flood-opacity=".28"/></filter>
<filter id="deep" x="-20%" y="-20%" width="140%" height="150%"><feDropShadow dy="18" stdDeviation="22" flood-color="#0b1a22" flood-opacity=".4"/></filter>
<clipPath id="round"><rect width="{W}" height="{H}" rx="28"/></clipPath>
<mask id="hole"><rect width="{W}" height="{H}" fill="#fff"/><g transform="translate({X} {Y})"><rect class="grow" width="{CW}" height="{CH}" fill="#000"/></g></mask></defs>
<g clip-path="url(#round)">{"".join(scene)}<rect class="backdrop" width="{W}" height="{H}" fill="url(#warm)"/>
<g transform="translate({X} {Y})"><g class="card"><rect class="paper" x="-7" y="-7" width="{CW + 14}" height="{CH + 14}" rx="18" fill="#fff" filter="url(#deep)"/><g>{"".join(window)}</g>{marks}</g></g>
<g class="select"><rect width="{W}" height="{H}" fill="#0b0d12" opacity=".5" mask="url(#hole)"/></g>
<g class="select" transform="translate({X} {Y})"><path class="grow" d="{corner}" fill="none" stroke="{EMBER}" stroke-width="4" stroke-linecap="round" vector-effect="non-scaling-stroke"/></g>
<g class="size" transform="translate({X + CW / 2} {Y - 26})"><rect x="-52" y="-15" width="104" height="30" rx="8" fill="{INK}"/>{text(0, 5, 14, f"{CW} × {CH}", "#fff", 600, "middle")}</g>
<g transform="translate({X} {Y})"><g class="cursor"><path d="M-16 0H16M0-16V16" stroke="#fff" stroke-width="5" stroke-linecap="round"/><path d="M-16 0H16M0-16V16" stroke="{INK}" stroke-width="2" stroke-linecap="round"/></g></g>
{bar}<rect class="flash" width="{W}" height="{H}" fill="#fff"/></g></svg>
'''
pathlib.Path(__file__).resolve().parent.parent.joinpath("docs/images/demo.svg").write_text(svg)
