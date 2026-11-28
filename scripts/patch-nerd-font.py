#!/usr/bin/env python3
"""Build the DWM shell icon font from an official Nerd Font release.

Takes patched Nerd Font TTFs (e.g. IosevkaTerm Nerd Font v3.5.1), renames the
family with a " DWM" suffix so the file can only be selected explicitly by the
shell (never grabbed by generic font fallback), and injects a brand glyph
(LibreWolf) that upstream Nerd Fonts does not ship, sized to the mdi
brand-icon convention. Output filenames carry the DWM suffix so installing
them never overwrites the official plain-family fonts on disk.

Usage:
    patch_nerd_font.py --svg librewolf.svg --out OUTDIR IN1.ttf IN2.ttf ...

Style (Regular/Bold/...) is derived from each input filename.
"""

import argparse
import re
import sys
from pathlib import Path

try:
    from fontTools.svgLib.path import parse_path
except ImportError:  # older fontTools layout
    from fontTools.svgLib.path.parser import parse_path
from fontTools.misc.transform import Transform
from fontTools.pens.boundsPen import BoundsPen
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

GLYPH_NAME = "librewolf"
FAMILY_SUFFIX = " DWM"
# First free private-use codepoint after the nf-md range (F0001-F1AF0 in
# Nerd Fonts v3.5.1). Re-verify against the target font on regeneration.
CODEPOINT = 0xF1AF1
# Brand-icon metrics measured from mdi glyphs (md-github) in IosevkaTerm
# Nerd Font v3.5.1 at UPM 1000: icons sit between y -66 and 746 in a 500
# unit advance, left-aligned at x=0 and overflowing the cell to the right.
REF_UPM = 1000
REF_YMIN = -66
REF_YMAX = 746
REF_ADVANCE = 500
ICON_SIZE = 256  # the SVG viewBox is a 256x256 square


def svg_path_data(svg_file):
    text = Path(svg_file).read_text(encoding="utf-8")
    for match in re.finditer(r"<path[^>]*\bd=\"([^\"]+)\"", text):
        return match.group(1)
    raise SystemExit(f"no <path d=\"...\"> element found in {svg_file}")


def rename_family(font, style, out_name):
    name_table = font["name"]
    family = None
    for rec in name_table.names:
        if rec.nameID == 16 and family is None:
            family = rec.toUnicode()
    if family is None:
        for rec in name_table.names:
            if rec.nameID == 1:
                family = rec.toUnicode()
                break
    if family is None:
        raise SystemExit("input font has no family name record")
    if family.endswith(FAMILY_SUFFIX):
        raise SystemExit(f"{out_name}: family already carries the {FAMILY_SUFFIX!r} suffix")
    family += FAMILY_SUFFIX
    postscript = None
    for rec in name_table.names:
        if rec.nameID == 6:
            postscript = rec.toUnicode()
            break
    postscript = (postscript or family.replace(" ", "")) + "DWM-" + style
    for rec in name_table.names:
        if rec.nameID in (1, 4, 16):
            rec.string = family
        elif rec.nameID == 6:
            rec.string = postscript
    return family


def inject_glyph(font, path_data, upm):
    cmap_codepoints = set()
    format12 = []
    for table in font["cmap"].tables:
        if table.isUnicode():
            cmap_codepoints |= set(table.cmap.keys())
            if table.format in (10, 12):
                format12.append(table)
    if CODEPOINT in cmap_codepoints:
        raise SystemExit(f"codepoint U+{CODEPOINT:05X} is already mapped; pick another")
    if not format12:
        raise SystemExit("font has no format 10/12 cmap subtable for astral codepoints")

    height = (REF_YMAX - REF_YMIN) * upm / REF_UPM
    scale = height / ICON_SIZE
    top = REF_YMAX * upm / REF_UPM
    advance = round(REF_ADVANCE * upm / REF_UPM)
    # Center the ink on the advance: mdi brand glyphs sit left-aligned with
    # right overflow, which renders as a visible right shift wherever the
    # glyph is positioned by its advance (pills, terminal cells). The old
    # Meslo LibreWolf build had the same defect.
    ink_width = ICON_SIZE * scale
    left = round((advance - ink_width) / 2)
    transform = Transform(scale, 0, 0, -scale, left, top)  # y-down SVG -> y-up font

    # SVG paths are cubic Béziers; TrueType glyf is quadratic-only.
    quad_pen = TTGlyphPen(None)
    cubic_to_quadratic = Cu2QuPen(quad_pen, scale * 0.5, reverse_direction=True)
    parse_path(path_data, TransformPen(cubic_to_quadratic, transform))
    glyph = quad_pen.glyph()

    bounds = BoundsPen(None)
    parse_path(path_data, TransformPen(bounds, transform))
    if bounds.bounds is None:
        raise SystemExit("SVG produced an empty glyph")
    if abs((bounds.bounds[0] + bounds.bounds[2]) / 2 - advance / 2) > 2:
        raise SystemExit(f"glyph ink is not centered on the advance: {bounds.bounds}")

    glyf = font["glyf"]
    order = font.getGlyphOrder()
    if GLYPH_NAME not in order:
        order.append(GLYPH_NAME)
    font.setGlyphOrder(order)
    glyf.glyphs[GLYPH_NAME] = glyph
    font["hmtx"][GLYPH_NAME] = (advance, left)
    for table in format12:
        table.cmap[CODEPOINT] = GLYPH_NAME


def patch_font(in_path, out_dir, path_data):
    style_match = re.search(r"-([A-Za-z]+)\.ttf$", in_path.name)
    if not style_match:
        raise SystemExit(f"cannot derive style from filename: {in_path}")
    style = style_match.group(1)
    font = TTFont(in_path)
    family = rename_family(font, style, in_path.name)
    inject_glyph(font, path_data, font["head"].unitsPerEm)
    out_path = out_dir / (Path(in_path).stem.replace(
        style, "", 1).rstrip("-") + "DWM-" + style + ".ttf")
    font.save(out_path)
    return family, out_path


def verify(out_path):
    font = TTFont(out_path, lazy=True)
    families = {rec.toUnicode() for rec in font["name"].names
                if rec.nameID in (1, 4, 16)}
    assert all(f.endswith(FAMILY_SUFFIX) for f in families), families
    mapped = {cp: g for t in font["cmap"].tables if t.isUnicode()
              for cp, g in t.cmap.items() if cp == CODEPOINT}
    assert mapped, f"{out_path}: {CODEPOINT:#x} missing from cmap"
    glyph_name = set(mapped.values()).pop()
    glyph = font["glyf"][glyph_name]
    hmtx = font["hmtx"][glyph_name]
    assert hmtx[0] == 500, hmtx
    ink_center = (glyph.xMin + glyph.xMax) / 2
    assert abs(ink_center - hmtx[0] / 2) <= 2, (glyph.xMin, glyph.xMax, hmtx)
    font.close()
    return families, glyph_name


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--svg", required=True, help="SVG file with the brand glyph")
    parser.add_argument("--out", required=True, help="output directory")
    parser.add_argument("inputs", nargs="+", help="input Nerd Font TTFs")
    args = parser.parse_args()
    out_dir = Path(args.out)
    out_dir.mkdir(parents=True, exist_ok=True)
    path_data = svg_path_data(args.svg)
    for in_path in args.inputs:
        in_path = Path(in_path)
        family, out_path = patch_font(in_path, out_dir, path_data)
        families, glyph_name = verify(out_path)
        print(f"{in_path.name} -> {out_path.name}: family={sorted(families)} "
              f"glyph={glyph_name} at U+{CODEPOINT:05X}")


if __name__ == "__main__":
    sys.exit(main())
