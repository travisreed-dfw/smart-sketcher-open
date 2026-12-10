#!/usr/bin/env python3
"""Rebuilds the UI String Catalog from the source code.

Every user-visible string in OpenSketcherUI goes through `tr("…")`. This script
collects those literals and writes Localizable.xcstrings, filling in translations
from Scripts/translations/<language>.json (English text -> translation).

    python3 Scripts/update_strings.py           # rewrite the catalog
    python3 Scripts/update_strings.py --check   # exit 1 if anything is untranslated

The non-English translations are AI-drafted and need native review (see README).
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SOURCES = ROOT / "Packages/OpenSketcherUI/Sources/OpenSketcherUI"
CATALOG = SOURCES / "Resources/Localizable.xcstrings"
TRANSLATIONS = ROOT / "Scripts/translations"
LANGUAGES = ["es", "fr", "de"]

# tr("…") or tr("… %@ …", value): a plain string literal first (escaped quotes
# allowed, no interpolation); inserted values are %@ placeholders.
PATTERN = re.compile(r'\btr\(\s*"((?:[^"\\]|\\.)*)"\s*[,)]')


def unescape(literal: str) -> str:
    return literal.replace('\\"', '"').replace("\\n", "\n").replace("\\\\", "\\")


def collect() -> list[str]:
    keys = set()
    for path in SOURCES.rglob("*.swift"):
        for match in PATTERN.finditer(path.read_text()):
            literal = match.group(1)
            if "\\(" in literal:
                sys.exit(f"{path.name}: tr() must not use interpolation: {literal!r}")
            keys.add(unescape(literal))
    return sorted(keys)


def main() -> None:
    keys = collect()
    tables = {}
    for language in LANGUAGES:
        file = TRANSLATIONS / f"{language}.json"
        tables[language] = json.loads(file.read_text()) if file.exists() else {}

    missing = {lang: [k for k in keys if k not in tables[lang]] for lang in LANGUAGES}
    if "--check" in sys.argv:
        problems = {lang: items for lang, items in missing.items() if items}
        for lang, items in problems.items():
            print(f"{lang}: {len(items)} untranslated")
            for item in items:
                print("   ", json.dumps(item, ensure_ascii=False))
        sys.exit(1 if problems else 0)

    strings = {}
    for key in keys:
        localizations = {
            lang: {"stringUnit": {"state": "needs_review", "value": tables[lang][key]}}
            for lang in LANGUAGES if key in tables[lang]
        }
        strings[key] = {"localizations": localizations} if localizations else {}
    catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    CATALOG.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n")
    print(f"{len(keys)} strings;", ", ".join(f"{lang}: {len(missing[lang])} missing" for lang in LANGUAGES))


if __name__ == "__main__":
    main()
