#!/usr/bin/env python3
"""Generates the Open Sketcher app icons (SVG sources) from one template.

Run from anywhere:  python3 Design/AppIcons/generate.py
Then render PNGs:   swift Design/AppIcons/render.swift
Then install:       python3 Design/AppIcons/install.py

The design is one bold object in the manner of the system icons: a star caught in
a projector's beam, being traced by a white pencil, on a soft gradient ground. The
pencil is white in every colourway and appearance. Eight colourways (the Aqua Splash default plus
seven Pro alternates), each in the three appearances iOS offers: light (plain
name), dark (`-Dark`) and tinted (`-Tinted`, greyscale; the system applies the
user's tint). Every icon is a full-bleed 1024 x 1024 square; the system applies
its own corner mask and edge highlights.
"""
import math
from pathlib import Path

# name: ground (top, bottom), star (top, bottom), beam colour, dark-mode accent (top, bottom)
ICONS = {
    # The default is Pantone 14-4812 "Aqua Splash" (about #85CED1), the ground a gradient
    # centred on it.
    "AppIcon":   (("#A3DEE0", "#5DB3B8"), ("#FFFFFF", "#E4F6F6"), "#FFFFFF", ("#A6E3E5", "#6CC3C7")),
    "Ocean":     (("#5AA2FF", "#1A56F0"), ("#FFFFFF", "#DDE9FF"), "#FFFFFF", ("#7DB4FF", "#2F6BFF")),
    "Sunset":    (("#FFA24D", "#F4511E"), ("#FFFFFF", "#FFE8D6"), "#FFFFFF", ("#FFB066", "#FF6A2B")),
    "Grape":     (("#A98BFF", "#6238E8"), ("#FFFFFF", "#E8E0FF"), "#FFFFFF", ("#B9A2FF", "#7A54F0")),
    "Bubblegum": (("#FF8DBD", "#EC3F86"), ("#FFFFFF", "#FFE0EC"), "#FFFFFF", ("#FF9CC6", "#F24E94")),
    # The default's dark appearance, offered as an icon of its own. The three dark
    # icons sit together at the end.
    "Lagoon":    (("#2A2B30", "#0D0D0F"), ("#A6E3E5", "#6CC3C7"), "#A6E3E5", ("#A6E3E5", "#6CC3C7")),
    "Midnight":  (("#2B3566", "#0C1030"), ("#FFE98A", "#FFC02E"), "#FFE27A", ("#FFE98A", "#FFC02E")),
    "Gold":      (("#2C2C30", "#0E0E10"), ("#FFE7A3", "#E0A526"), "#F2C14E", ("#FFE7A3", "#E0A526")),
}

DARK_GROUND = ("#2A2B30", "#0D0D0F")
TINTED = (("#1E1E1E", "#000000"), ("#FFFFFF", "#C9C9C9"), "#FFFFFF")


def star_path(cx: float, cy: float, outer: float, inner: float) -> str:
    points = []
    for index in range(10):
        radius = outer if index % 2 == 0 else inner
        angle = -math.pi / 2 + index * math.pi / 5
        points.append(f"{cx + radius * math.cos(angle):.1f} {cy + radius * math.sin(angle):.1f}")
    return "M" + " L".join(points) + " Z"


STAR = star_path(512, 602, 286, 132)

TEMPLATE = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <defs>
    <linearGradient id="ground" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{ground_top}"/><stop offset="1" stop-color="{ground_bottom}"/>
    </linearGradient>
    <linearGradient id="beam" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{beam}" stop-opacity="{beam_strength}"/>
      <stop offset="1" stop-color="{beam}" stop-opacity="0"/>
    </linearGradient>
    <linearGradient id="star" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="{star_top}"/><stop offset="1" stop-color="{star_bottom}"/>
    </linearGradient>
    <linearGradient id="pencil" x1="0" y1="0" x2="1" y2="0">
      <stop offset="0" stop-color="#FFFFFF"/><stop offset="0.55" stop-color="#FFFFFF"/>
      <stop offset="1" stop-color="#DADDE5"/>
    </linearGradient>
  </defs>
  <rect width="1024" height="1024" fill="url(#ground)"/>
  <!-- the projector's beam, widening from the lens -->
  <path d="M430 150 L594 150 L1010 1024 L14 1024 Z" fill="url(#beam)"/>
  <!-- the lens -->
  <rect x="402" y="92" width="220" height="64" rx="32" fill="url(#star)"/>
  <!-- the star: a soft glass fill inside a bold outline -->
  <path d="{star}" fill="{star_top}" fill-opacity="{glass}" stroke="url(#star)" stroke-width="58"
        stroke-linejoin="round"/>
  <!-- the pencil: always white, tip resting on the star's outline -->
  <g transform="translate(684 838) rotate(36)" stroke="#000000" stroke-opacity="0.14" stroke-width="5"
     stroke-linejoin="round">
    <path d="M-36 -92 L-36 -372 A36 36 0 0 1 36 -372 L36 -92 Z" fill="url(#pencil)"/>
    <path d="M-36 -92 L36 -92 L7 -6 A8 8 0 0 1 -7 -6 Z" fill="#F3F4F7"/>
  </g>
</svg>
"""


def light(name):
    ground, star, beam, _ = ICONS[name]
    return dict(ground_top=ground[0], ground_bottom=ground[1], star_top=star[0], star_bottom=star[1],
                beam=beam, beam_strength="0.46", glass="0.20")


def dark(name):
    accent = ICONS[name][3]
    return dict(ground_top=DARK_GROUND[0], ground_bottom=DARK_GROUND[1], star_top=accent[0],
                star_bottom=accent[1], beam=accent[0], beam_strength="0.34", glass="0.16")


def tinted(_name=None):
    ground, star, beam = TINTED
    return dict(ground_top=ground[0], ground_bottom=ground[1], star_top=star[0], star_bottom=star[1],
                beam=beam, beam_strength="0.30", glass="0.14")


APPEARANCES = (("", light), ("-Dark", dark), ("-Tinted", tinted))


def svg(name: str, appearance=light) -> str:
    return TEMPLATE.format(star=STAR, **appearance(name))


def main() -> None:
    out = Path(__file__).parent / "svg"
    out.mkdir(exist_ok=True)
    for name in ICONS:
        for suffix, appearance in APPEARANCES:
            (out / f"{name}{suffix}.svg").write_text(svg(name, appearance))
        print("wrote", name)


if __name__ == "__main__":
    main()
