"""Makes assets/fonts/ZeroLinkMono-*.ttf: IBM Plex Mono with the Thai letters of IBM Plex Sans Thai
fitted to its cells, because Plex Mono has no Thai and a fallback font sits on another baseline.

Usage: mono_font.py <IBMPlexMono-X.ttf> <IBMPlexSansThai-X.ttf> <out.ttf> (needs fonttools)
"""

import sys
import tempfile

from fontTools import merge, subset
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.ttLib import TTFont

CELL = 600
SCALE = 0.93  # Room for two marks above and one below without much taller lines.
ASCENT, DESCENT = 1030, -350
BEFORE = {0x0E40, 0x0E41, 0x0E42, 0x0E43, 0x0E44}  # Vowels that lean on the next letter.
AFTER = {0x0E30, 0x0E32, 0x0E33, 0x0E45}  # And on the one before.


def thai_cells(path):
    font = TTFont(path)
    options = subset.Options(layout_features=["ccmp", "mark", "mkmk", "liga", "calt"], hinting=False)
    options.glyph_names = True
    cutter = subset.Subsetter(options)
    cutter.populate(unicodes=range(0x0E00, 0x0E80))
    cutter.subset(font)

    letters = {name: code for code, name in font.getBestCmap().items()}
    fits = {}
    for name, (advance, _) in font["hmtx"].metrics.items():
        width = advance * SCALE
        if not advance:
            fits[name] = (SCALE, 0)
        elif width >= CELL:
            fits[name] = (CELL / advance, 0)
        else:
            free = CELL - width
            code = letters.get(name)
            fits[name] = (SCALE, free * (0.65 if code in BEFORE else 0.25 if code in AFTER else 0.5))

    glyphs = font.getGlyphSet()
    drawn = {}
    for name, (across, shift) in fits.items():
        recording = DecomposingRecordingPen(glyphs)
        glyphs[name].draw(recording)
        pen = TTGlyphPen(None)
        recording.replay(TransformPen(pen, (across, 0, 0, SCALE, shift, 0)))
        drawn[name] = pen.glyph()
    for name, glyph in drawn.items():
        font["glyf"][name] = glyph
        glyph.recalcBounds(font["glyf"])
        advance = font["hmtx"][name][0]
        font["hmtx"][name] = (CELL if advance else 0, getattr(glyph, "xMin", 0))

    def move(anchor, name):
        across, shift = fits[name]
        anchor.XCoordinate = round(anchor.XCoordinate * across + shift)
        anchor.YCoordinate = round(anchor.YCoordinate * SCALE)

    for lookup in font["GPOS"].table.LookupList.Lookup:
        for table in lookup.SubTable:
            if table.LookupType == 9:
                table = table.ExtSubTable
            if table.LookupType == 4:
                sets = (
                    (table.MarkCoverage, [[r.MarkAnchor] for r in table.MarkArray.MarkRecord]),
                    (table.BaseCoverage, [r.BaseAnchor for r in table.BaseArray.BaseRecord]),
                )
            elif table.LookupType == 6:
                sets = (
                    (table.Mark1Coverage, [[r.MarkAnchor] for r in table.Mark1Array.MarkRecord]),
                    (table.Mark2Coverage, [r.Mark2Anchor for r in table.Mark2Array.Mark2Record]),
                )
            else:
                continue
            for coverage, rows in sets:
                for name, anchors in zip(coverage.glyphs, rows, strict=True):
                    for anchor in filter(None, anchors):
                        move(anchor, name)
    return font


def main(mono_path, thai_path, out):
    with tempfile.TemporaryDirectory() as folder:
        mono = TTFont(mono_path)
        options = subset.Options(layout_features=["ccmp", "mark", "mkmk"], hinting=False)
        cutter = subset.Subsetter(options)
        cutter.populate(unicodes=mono.getBestCmap())
        cutter.subset(mono)
        mono.save(f"{folder}/mono.ttf")
        thai_cells(thai_path).save(f"{folder}/thai.ttf")
        font = merge.Merger().merge([f"{folder}/mono.ttf", f"{folder}/thai.ttf"])
    # The licence reserves the name Plex for the originals.
    weight = font["name"].getDebugName(17) or font["name"].getDebugName(2)
    names = {1: "Zero Link Mono", 2: weight, 4: f"Zero Link Mono {weight}", 6: f"ZeroLinkMono-{weight.replace(' ', '')}"}
    font["name"].names = [n for n in font["name"].names if n.nameID in (0, 13, 14)]
    for number, text in names.items():
        font["name"].setName(text, number, 3, 1, 0x409)
    font["hhea"].ascent, font["hhea"].descent = ASCENT, DESCENT
    os2 = font["OS/2"]
    os2.usWinAscent, os2.usWinDescent = ASCENT, -DESCENT
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = ASCENT, DESCENT, 0
    font.save(out)


if __name__ == "__main__":
    main(*sys.argv[1:])
