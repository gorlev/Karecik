#!/usr/bin/env python3
"""Writes the brand mark: icon layers and the README logos. Geometry lives here once."""
import pathlib

root = pathlib.Path(__file__).resolve().parent.parent


def bracket(x0, y0, t, r, length):
    """Top-left corner bracket: outer radius r, thickness t, round caps."""
    i, c = r - t, t / 2
    return (f"M{x0} {y0 + length}V{y0 + r}A{r} {r} 0 0 1 {x0 + r} {y0}H{x0 + length}"
            f"A{c} {c} 0 0 1 {x0 + length} {y0 + t}H{x0 + r}A{i} {i} 0 0 0 {x0 + t} {y0 + r}V{y0 + length}"
            f"A{c} {c} 0 0 1 {x0} {y0 + length}Z")


def mark(size, span, t, r, length, gap, little):
    """Bracket path, its three mirrored transforms, and the little square nested bottom right."""
    a = (size - span) / 2
    b = a + span
    side = b - t - gap - little
    transforms = ["", f"translate({size} 0) scale(-1 1)", f"translate(0 {size}) scale(1 -1)",
                  f"translate({size} {size}) scale(-1 -1)"]
    return bracket(a, a, t, r, length), transforms, (side, little, max(r - t - gap, 4))


HEAD = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">'


def icon_layers():
    d, ts, (p, s, q) = mark(1024, 600, 78, 148, 212, 40, 240)
    out = root / "Icon/AppIcon.icon/Assets"
    out.mkdir(parents=True, exist_ok=True)
    (out / "frame.svg").write_text(HEAD + "".join(f'<path d="{d}" fill="#fff" transform="{t}"/>' for t in ts) + "</svg>\n")
    (out / "little.svg").write_text(HEAD + f'<rect x="{p}" y="{p}" width="{s}" height="{s}" rx="{q}" fill="#fff"/></svg>\n')


def logo(path, ink):
    """Animated mark: the brackets snap shut like a shutter while the little square finds its corner."""
    d, ts, (p, s, q) = mark(240, 200, 26, 50, 71, 13, 80)
    corners = ""
    for n, t in enumerate(ts):
        sx, sy = (1, -1)[n % 2], (1, -1)[n // 2]
        corners += f'<g class="c" style="--x:{26 * sx}px;--y:{26 * sy}px"><path d="{d}" transform="{t}"/></g>'
    start = 240 - p - s - p
    path.write_text(f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 240 240" width="240" height="240" role="img" aria-label="Karecik">
<style>
.c{{fill:{ink};animation:snap 6s cubic-bezier(.3,1.5,.5,1) infinite}}
.s{{fill:#FF4F1F;animation:find 6s cubic-bezier(.5,0,.2,1) infinite}}
@keyframes snap{{0%,44%,62%,100%{{transform:none}}50%{{transform:translate(var(--x),var(--y))}}}}
@keyframes find{{0%,8%{{transform:translate({start}px,{start}px)}}18%,22%{{transform:translate(0,{start}px)}}32%,88%{{transform:none}}98%,100%{{transform:translate({start}px,{start}px)}}}}
@media (prefers-reduced-motion:reduce){{.c,.s{{animation:none}}}}
</style>
{corners}
<rect class="s" x="{p}" y="{p}" width="{s}" height="{s}" rx="{q}"/>
</svg>
''')


icon_layers()
(root / "docs/images").mkdir(parents=True, exist_ok=True)
logo(root / "docs/images/logo-light.svg", "#16181D")
logo(root / "docs/images/logo-dark.svg", "#F4F5F7")
