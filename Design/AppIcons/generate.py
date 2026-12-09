#!/usr/bin/env python3
"""Generates the Open Sketcher app icons (SVG sources) from one template.

Run from anywhere:  python3 Design/AppIcons/generate.py
Then render PNGs:   swift Design/AppIcons/render.swift

One glyph, eight colourways: the default icon plus seven Pro alternates. Each
colourway comes in the three appearances iOS offers: light (plain name), dark
(`-Dark`) and tinted (`-Tinted`, greyscale; the system applies the user's tint).
Every icon is a full-bleed 1024 x 1024 square; the system applies its own mask.
"""
from pathlib import Path

# name: (background, projector body, lens, beam, paper, drawing stroke, pencil)
ICONS = {
    "AppIcon":   ("#2F6BFF", "#FFFFFF", "#12307A", "#FFFFFF", "#FFFFFF", "#2F6BFF", "#FFC531"),
    "Sunset":    ("#FF6B35", "#FFFFFF", "#7A2A0C", "#FFFFFF", "#FFFFFF", "#FF6B35", "#2B2D42"),
    "Mint":      ("#12A67E", "#FFFFFF", "#0A4E3C", "#FFFFFF", "#FFFFFF", "#12A67E", "#FFC531"),
    "Grape":     ("#7A54F0", "#FFFFFF", "#2E1A78", "#FFFFFF", "#FFFFFF", "#7A54F0", "#FFC531"),
    "Bubblegum": ("#F24E94", "#FFFFFF", "#7A1444", "#FFFFFF", "#FFFFFF", "#F24E94", "#2B2D42"),
    "Midnight":  ("#12141C", "#E9ECF5", "#12141C", "#FFE27A", "#FFF7DA", "#12141C", "#FFC531"),
    "Paper":     ("#F3EFE6", "#23262F", "#F3EFE6", "#23262F", "#FFFFFF", "#E5484D", "#23262F"),
    "Gold":      ("#1A1A1E", "#F2C14E", "#1A1A1E", "#F2C14E", "#FFF4D6", "#1A1A1E", "#F2C14E"),
}

# The one colour that identifies each colourway on a dark background.
ACCENTS = {
    "AppIcon": "#5B8CFF", "Sunset": "#FF7F4D", "Mint": "#2FCB9F", "Grape": "#9B7CFF",
    "Bubblegum": "#FF6FAB", "Midnight": "#FFE27A", "Paper": "#FF6166", "Gold": "#F2C14E",
}
DARK_GROUND = "#15171C"
DARK_PAPER = "#2A2E38"


def dark(name):
    accent = ACCENTS[name]
    return (DARK_GROUND, accent, DARK_GROUND, accent, DARK_PAPER, accent, "#F1F3F8")


# Greyscale only: the same for every colourway, because the system supplies the colour.
TINTED = ("#000000", "#FFFFFF", "#000000", "#FFFFFF", "#3C3C3C", "#FFFFFF", "#B8B8B8")

TEMPLATE = """<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">
  <rect width="1024" height="1024" fill="{bg}"/>
  <!-- light beam -->
  <path d="M452 318 L572 318 L836 640 L188 640 Z" fill="{beam}" fill-opacity="0.26"/>
  <!-- projector head -->
  <rect x="372" y="132" width="280" height="150" rx="52" fill="{body}"/>
  <rect x="452" y="262" width="120" height="64" rx="22" fill="{body}"/>
  <circle cx="512" cy="207" r="40" fill="{lens}"/>
  <!-- paper -->
  <rect x="164" y="560" width="696" height="332" rx="56" fill="{paper}"/>
  <!-- the drawing being traced: a star, last stroke still to do -->
  <path d="M512 618 L548 698 L636 708 L570 766 L590 852 L512 806 L434 852 L454 766 L388 708 L476 698 Z"
        fill="none" stroke="{ink}" stroke-width="26" stroke-linejoin="round" stroke-linecap="round"/>
  <!-- pencil -->
  <g transform="translate(688 742) rotate(38)">
    <rect x="-22" y="-150" width="44" height="118" rx="10" fill="{pencil}"/>
    <path d="M-22 -36 L22 -36 L0 8 Z" fill="{pencil}"/>
  </g>
</svg>
"""


def main() -> None:
    out = Path(__file__).parent / "svg"
    out.mkdir(exist_ok=True)
    for name, light in ICONS.items():
        for suffix, colours in (("", light), ("-Dark", dark(name)), ("-Tinted", TINTED)):
            bg, body, lens, beam, paper, ink, pencil = colours
            svg = TEMPLATE.format(bg=bg, body=body, lens=lens, beam=beam, paper=paper, ink=ink, pencil=pencil)
            (out / f"{name}{suffix}.svg").write_text(svg)
        print("wrote", name)


if __name__ == "__main__":
    main()
