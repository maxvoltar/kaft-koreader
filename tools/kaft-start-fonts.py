#!/usr/bin/env python3
"""Makes the fonts of the start, install and crash screens, and of the Kobo's USB screens, in resources/kaft/start.

Those screens are drawn by fbink, before Kaft runs. It knows no variable fonts and our build of it
draws no pictures, so every weight is a small font of its own, and the icons are characters.

fbink doesn't join letters or kern them either, so the word Kaft, with its joined f and t, is one character
in the title, label and text fonts: "@".

Needs fontTools and uharfbuzz. Run it from the top directory after changing Allo or one of the icons.
"""

import io
import re

import uharfbuzz
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.subset import Options, Subsetter
from fontTools.svgLib.path import parse_path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont

SOURCE = "resources/kaft/fonts/book/AlloVariable.ttf"
ICONS = "resources/kaft/icons/"
OUT = "resources/kaft/start/"

ASCII = range(0x20, 0x7F)
LATIN = [*ASCII, *range(0xA0, 0x180), *range(0x2010, 0x2027)]
WEIGHTS = {"title": (700, ASCII), "label": (600, ASCII), "heading": (500, ASCII), "body": (400, LATIN), "text": (400, ASCII)}
# Room between lines, in em: the reason of a crash is 15 with lines 22 apart, the text of a USB screen 14 with lines 18 apart.
LINE_GAPS = {"body": 7 / 15, "text": 4 / 14}


def kaft_glyph(font):
    """The word as a text engine sets it: its outline and its width."""
    file = io.BytesIO()
    font.save(file)
    buffer = uharfbuzz.Buffer()
    buffer.add_str("Kaft")
    buffer.guess_segment_properties()
    uharfbuzz.shape(uharfbuzz.Font(uharfbuzz.Face(file.getvalue())), buffer)
    glyphs, names = font.getGlyphSet(), font.getGlyphOrder()
    pen, x = TTGlyphPen(None), 0
    for info, position in zip(buffer.glyph_infos, buffer.glyph_positions):
        outline = DecomposingRecordingPen(glyphs)
        glyphs[names[info.codepoint]].draw(outline)
        outline.replay(TransformPen(pen, (1, 0, 0, 1, x + position.x_offset, position.y_offset)))
        x += position.x_advance
    return pen.glyph(), x


def text_font(name, weight, characters):
    font = instantiateVariableFont(TTFont(SOURCE), {"wght": weight, "ROND": 100, "opsz": 14})
    word, width = kaft_glyph(font)
    options = Options()
    options.layout_features = ["kern"]
    options.legacy_kern = True
    options.hinting = False
    subsetter = Subsetter(options)
    subsetter.populate(unicodes=characters)
    subsetter.subset(font)
    if name in ("title", "label", "text"):
        at = font.getBestCmap()[ord("@")]
        word.recalcBounds(font["glyf"])
        font["glyf"][at] = word
        font["hmtx"][at] = (width, word.xMin)
    # fbink sizes a font by its ascent plus descent: make that one em, so a size in the design is a size here.
    em, hhea = font["head"].unitsPerEm, font["hhea"]
    spare = hhea.ascent - hhea.descent - em
    hhea.ascent -= round(spare / 2)
    hhea.descent = hhea.ascent - em
    hhea.lineGap = round(em * LINE_GAPS.get(name, 0))
    os2 = font["OS/2"]
    os2.sTypoAscender, os2.sTypoDescender, os2.sTypoLineGap = hhea.ascent, hhea.descent, hhea.lineGap
    font.save(OUT + name + ".ttf")


def icon_font():
    """The icons fill the em, like their pictures. The round ends of the progress bar are half a circle, as high as the em."""
    glyphs, widths = {".notdef": TTGlyphPen(None).glyph()}, {".notdef": 960}
    for name, svg, mirrored in (("logo", "empty-logo", False), ("install", "empty-install", False), ("failed", "error", False),
                                ("usb", "empty-usb", False), ("clear", "clear", False)):
        with open(ICONS + svg + ".svg", encoding="utf-8") as file:
            picture = file.read()
        box = float(re.search(r'viewBox="0 0 (\d+) \1"', picture)[1])
        own = float((re.search(r'transform="scale\((\d+)\)"', picture) or [0, 1])[1])
        scale = 960 / box * own
        pen = TTGlyphPen(None)
        to_quadratic = Cu2QuPen(pen, 0.5)
        for path in re.findall(r' d="([^"]+)"', picture):
            parse_path(path, TransformPen(to_quadratic, (-scale if mirrored else scale, 0, 0, -scale, 960 if mirrored else 0, 960)))
        glyphs[name], widths[name] = pen.glyph(), 960
    for name, path in {
        "left": "M480 0A480 480 0 0 0 480 960Z",
        "right": "M0 0A480 480 0 0 1 0 960Z",
    }.items():
        pen = TTGlyphPen(None)
        parse_path(path, Cu2QuPen(pen, 0.5))
        glyphs[name], widths[name] = pen.glyph(), 480
    builder = FontBuilder(960, isTTF=True)
    builder.setupGlyphOrder(list(glyphs))
    builder.setupCharacterMap({ord("L"): "logo", ord("I"): "install", ord("F"): "failed", ord("("): "left", ord(")"): "right",
                               ord("U"): "usb", ord("X"): "clear"})
    builder.setupGlyf(glyphs)
    builder.setupHorizontalMetrics({name: (width, builder.font["glyf"][name].xMin if name != ".notdef" else 0)
                                    for name, width in widths.items()})
    builder.setupHorizontalHeader(ascent=960, descent=0)
    builder.setupNameTable({"familyName": "Kaft start icons", "styleName": "Regular"})
    builder.setupOS2(sTypoAscender=960, sTypoDescender=0, sTypoLineGap=0, usWinAscent=960, usWinDescent=0)
    builder.setupPost()
    builder.save(OUT + "icons.ttf")


for style, (wght, chars) in WEIGHTS.items():
    text_font(style, wght, chars)
icon_font()
