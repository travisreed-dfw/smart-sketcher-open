#!/usr/bin/env python3
"""Installs the rendered icons into App/Assets.xcassets.

    python3 Design/AppIcons/generate.py && swift Design/AppIcons/render.swift
    python3 Design/AppIcons/install.py        # needs ImageMagick (`magick`)

Writes, for the default icon and each alternate:
  - an app icon set with light, dark and tinted iOS appearances
    (the default one also gets the macOS sizes, drawn in the Mac icon shape);
  - an `IconPreview-<Name>` image set, because app icon sets cannot be loaded as
    images and the in-app icon picker needs something to show.
"""
import json
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PNG = HERE / "png"
CATALOG = HERE.parent.parent / "App/Assets.xcassets"
sys.path.insert(0, str(HERE))
from generate import ICONS  # noqa: E402

DEFAULT = "AppIcon"
MAC_SIZES = [16, 32, 128, 256, 512]
INFO = {"author": "xcode", "version": 1}


def magick(*args: str) -> None:
    subprocess.run(["magick", *args], check=True)


def write_json(path: Path, value: dict) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n")


def ios_images() -> list[dict]:
    def entry(filename: str, appearance: str | None) -> dict:
        item = {"filename": filename, "idiom": "universal", "platform": "ios", "size": "1024x1024"}
        if appearance:
            item["appearances"] = [{"appearance": "luminosity", "value": appearance}]
        return item
    return [entry("icon-1024.png", None), entry("icon-1024-dark.png", "dark"),
            entry("icon-1024-tinted.png", "tinted")]


def install_icon_set(name: str) -> None:
    set_name = DEFAULT if name == DEFAULT else f"AppIcon-{name}"
    folder = CATALOG / f"{set_name}.appiconset"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    # App Store icons must not carry an alpha channel.
    for suffix, filename in (("", "icon-1024.png"), ("-Dark", "icon-1024-dark.png"),
                             ("-Tinted", "icon-1024-tinted.png")):
        magick(str(PNG / f"{name}{suffix}.png"), "-alpha", "off", str(folder / filename))
    images = ios_images()
    if name == DEFAULT:
        # macOS shape: an 824 px rounded square centred on a transparent 1024 canvas.
        master = folder / "mac-master.png"
        mask = folder / "mac-mask.png"
        magick("-size", "824x824", "xc:black", "-fill", "white",
               "-draw", "roundrectangle 0,0 823,823 185,185", str(mask))
        # PNG32 keeps colour and transparency whatever ImageMagick infers. Compositing
        # goes back to Over after the mask, or -extent would blank the colour.
        magick(str(PNG / f"{name}.png"), "-resize", "824x824", str(mask), "-alpha", "off",
               "-compose", "CopyOpacity", "-composite", "-compose", "Over",
               "-background", "none", "-gravity", "center", "-extent", "1024x1024", f"PNG32:{master}")
        mask.unlink()
        for size in MAC_SIZES:
            for scale in (1, 2):
                filename = f"mac-{size}@{scale}x.png"
                magick(str(master), "-resize", f"{size * scale}x{size * scale}", f"PNG32:{folder / filename}")
                images.append({"filename": filename, "idiom": "mac", "scale": f"{scale}x",
                               "size": f"{size}x{size}"})
        master.unlink()
    write_json(folder / "Contents.json", {"images": images, "info": INFO})


def install_preview(name: str) -> None:
    label = "Default" if name == DEFAULT else name
    folder = CATALOG / f"IconPreview-{label}.imageset"
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    magick(str(PNG / f"{name}.png"), "-resize", "360x360", "-alpha", "off", str(folder / "preview.png"))
    write_json(folder / "Contents.json", {
        "images": [{"filename": "preview.png", "idiom": "universal"}], "info": INFO,
    })


def main() -> None:
    for stale in list(CATALOG.glob("AppIcon*.appiconset")) + list(CATALOG.glob("IconPreview-*.imageset")):
        shutil.rmtree(stale)
    for name in ICONS:
        install_icon_set(name)
        install_preview(name)
    alternates = " ".join(f"AppIcon-{name}" for name in ICONS if name != DEFAULT)
    print("installed", len(ICONS), "icons")
    print("ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES:", alternates)


if __name__ == "__main__":
    main()
