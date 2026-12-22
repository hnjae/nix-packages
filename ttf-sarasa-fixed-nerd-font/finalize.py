#!/usr/bin/env python3

# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileCopyrightText: 2026 KIM Hyunjae

"""Restore the Sarasa metadata that font-patcher changes, then check the font.

usage: finalize.py ORIGINAL_TTF PATCHED_DIR OUTPUT_DIR NERD_FONTS_VERSION
"""

import math
import re
import sys
from pathlib import Path
from typing import Any

from fontTools.ttLib import TTFont, newTable

FAMILY = re.compile(r"Sarasa([ -])Fixed\1([JK])\b")
VERSION_NAME_ID = 5
INSTRUCTIONS_MAY_ALTER_ADVANCE_WIDTH = 1 << 4

# One icon from each set the package asks for.
ICONS = {
    "codicons": 0xEA60,
    "fontawesome": 0xF015,
    "fontawesomeext": 0xE200,
    "fontlogos": 0xF313,
    "octicons": 0xF408,
    "pomicons": 0xE000,
    "powerline": 0xE0B0,
    "powerlineextra": 0xE0B4,
    "powersymbols": 0x23FB,
    "weather": 0xE300,
}


def best_cmap(font: TTFont) -> dict[int, str]:
    """Read the Unicode character map, or exit when the font has none.

    Returns:
        The glyph name of each code point.

    """
    cmap = font.getBestCmap()
    if cmap is None:
        sys.exit(f"{font['name'].getDebugName(4)}: no Unicode character map")
    return cmap


def rename(original: TTFont, patched: TTFont, nerd_fonts_version: str) -> None:
    """Name the font after the original, with "Nerd Font" appended."""
    names = original["name"]
    for record in names.names:
        text = record.toUnicode()
        if record.nameID == VERSION_NAME_ID:
            text = f"{text}; Nerd Fonts {nerd_fonts_version}"
        else:
            text = FAMILY.sub(r"\g<0>\1Nerd\1Font", text)
        record.string = text
    patched["name"] = names


def fix_widths(original: TTFont, patched: TTFont) -> None:
    """Keep half- and full-width text aligned at a 1:2 ratio."""
    # The icons skew the average, and terminals derive the cell width from it.
    patched["OS/2"].xAvgCharWidth = original["OS/2"].xAvgCharWidth

    # At odd sizes half of a full-width glyph is not a whole pixel, so rounding
    # each advance separately misaligns half- and full-width text.
    # <https://github.com/be5invis/Sarasa-Gothic/issues/108#issuecomment-517240248>
    # Any: fontTools creates the fields of these tables at run time.
    head: Any = patched["head"]
    half_em = head.unitsPerEm / 2
    hdmx: Any = newTable("hdmx")
    hdmx.hdmx = {
        ppem: {
            glyph: math.ceil(advance / half_em) * math.ceil(ppem / 2)
            for glyph, (advance, _) in patched["hmtx"].metrics.items()
        }
        for ppem in range(11, 49, 2)
    }
    patched["hdmx"] = hdmx
    head.flags |= INSTRUCTIONS_MAY_ALTER_ADVANCE_WIDTH


def check(original: TTFont, path: Path) -> None:
    """Exit with an error when the font at path is not fit to install."""
    font = TTFont(path)
    cmap = best_cmap(font)
    head: Any = font["head"]
    family = font["name"].getBestFamilyName()
    problems = []

    if not re.fullmatch(r"Sarasa Fixed [JK] Nerd Font", family):
        problems.append(f"unexpected family name: {family}")

    half_em = head.unitsPerEm // 2
    for char, expected in {
        "A": half_em,
        "한": 2 * half_em,
        "漢": 2 * half_em,
    }.items():
        advance = font["hmtx"][cmap[ord(char)]][0]
        if advance != expected:
            problems.append(
                f"{char} is {advance} units wide, expected {expected}"
            )

    lost = best_cmap(original).keys() - cmap.keys()
    if lost:
        problems.append(f"{len(lost)} characters of the original are missing")

    problems += [
        f"no {name} icon at U+{codepoint:04X}"
        for name, codepoint in ICONS.items()
        if codepoint not in cmap
    ]

    if problems:
        sys.exit("\n".join(f"{path.name}: {problem}" for problem in problems))


def main() -> None:
    """Finalize the one font that PATCHED_DIR holds."""
    original_path, patched_dir, output_dir = map(Path, sys.argv[1:4])
    [patched_path] = patched_dir.glob("*.ttf")
    output = output_dir / original_path.name.replace("-", "NerdFont-", 1)

    original = TTFont(original_path)
    patched = TTFont(patched_path, recalcBBoxes=False, recalcTimestamp=False)
    rename(original, patched, sys.argv[4])
    fix_widths(original, patched)
    patched.save(output)
    check(original, output)


if __name__ == "__main__":
    main()
