"""Exports UI pieces drawn in the field (UI/*.img): chat balloon styles with the text they show."""
from __future__ import annotations

import numpy as np
from PIL import Image

from ..godot.tres import Color, Rect2i, TresDocument
from ..wz import NodeKind, WzFileSystem
from .common import ExportContext, sprite_resource

BALLOON_STYLE_SCRIPT = "res://ui/data/chat_balloon_style_data.gd"
CHAT_BALLOON_IMAGE = "UI/ChatBalloon.img"
# Balloon pieces (v83 0x4890C4): corners, edges, the fill, the arrow under the middle and the piece over it.
BALLOON_PARTS = ("nw", "n", "ne", "w", "c", "e", "sw", "s", "se", "arrow", "head")
# The client's balloon font (0x4890C4 → IWzFont: "Arial", the height of the "w" piece minus 2).
BALLOON_FONT_FACE = "Arial"
BALLOON_FONT_MARGIN = 2
# Characters baked for balloon text (Latin-1).
GLYPH_RANGE = range(32, 256)
GLYPH_PAD = 8
# The client's glyph cache keeps a cell 2 px wider than the character's advance.
CELL_MARGIN = 2
ATLAS_WIDTH = 512


def _argb(value: int) -> tuple[int, int, int, int]:
    value &= 0xFFFFFFFF
    return (value >> 16) & 0xFF, (value >> 8) & 0xFF, value & 0xFF, value >> 24


def chat_balloon_styles(wz: WzFileSystem) -> tuple[str, ...]:
    """Returns the special and numeric character chat balloon styles."""
    if not wz.has_image(CHAT_BALLOON_IMAGE):
        return ()

    root = wz.image(CHAT_BALLOON_IMAGE)
    numeric_styles = sorted(
        (name for name in root.children
         if name.isascii() and name.isdecimal()),
        key=int,
    )
    return ("npc", "dead", "pet/0") + tuple(numeric_styles)


def export_chat_balloon(context: ExportContext, style: str, font_quality: str) -> str | None:
    """Converts chat balloon ``style`` (e.g. "npc") into ``assets/ui/chat_balloon/<style>.tres``: its pieces,
    text color and the coverage of its font's glyphs. The glyphs come from Windows GDI the way the client's
    Canvas.dll makes them (0x5000485A): each character drawn alone, black on white, the blue channel read as
    coverage and kept to 4 bits (the canvas is A4R4G4B4). ``font_quality`` is the GDI quality ("default"
    follows the system's ClearType setting, as the client does)."""
    if not context.wz.has_image(CHAT_BALLOON_IMAGE):
        return None
    node = context.wz.image(CHAT_BALLOON_IMAGE).child(style)
    if node is None:
        return None
    node = node.resolve()
    document = TresDocument(BALLOON_STYLE_SCRIPT, "ChatBalloonStyleData")
    image_dir = f"ui/chat_balloon/{style}"
    # An animated style (21) keeps its pieces in numbered frames; only the first is converted for now.
    pieces = node.child("0").resolve() if node.child("w") is None and node.child("0") is not None else node
    parts = {}
    for name in BALLOON_PARTS:
        part = pieces.child(name)
        if part is not None and part.resolve().kind is NodeKind.CANVAS:
            parts[name] = sprite_resource(context, document, CHAT_BALLOON_IMAGE, part, image_dir)
    if "w" not in parts or "c" not in parts:
        return None
    color = _argb(node.get_int("clr", 0xFF000000))
    row_height = context.wz.decode(CHAT_BALLOON_IMAGE, pieces.child("w").resolve()).height
    font_size = row_height - BALLOON_FONT_MARGIN
    atlas, rects, offsets, advances = _bake_glyphs(font_size, font_quality)
    atlas_path = f"{image_dir}/glyphs.png"
    target = context.file_path(atlas_path)
    target.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(target)
    context.written.append(target)
    document.properties.update({
        "parts": parts,
        "text_color": Color(*color),
        "frame_delay": pieces.get_int("delay", 120),
        "font_height": font_size,
        "glyph_atlas": document.ext("Texture2D", context.res_path(atlas_path)),
        "glyph_rects": rects,
        "glyph_offsets": offsets,
        "glyph_advances": advances,
    })
    return context.write(document, f"ui/chat_balloon/{style}.tres")


def _bake_glyphs(size: int, quality: str):
    """Draws every character of ``GLYPH_RANGE`` alone with GDI (Arial, character height ``size``: the client's
    IWzFont passes a negative LOGFONT height) and keeps its coverage, 0-15 stored as alpha x 17 on white. Like
    the client's glyph cache only the cell from the pen to the advance + 2 is kept. Returns the atlas with each
    character's atlas rect, x offset from the pen and advance (GetTextExtentPoint32)."""
    from ..gdi_font import GdiFont

    font = GdiFont(BALLOON_FONT_FACE, -size, font_quality_or_default(quality), canvas_width=96)
    rects, offsets, advances, glyphs = {}, {}, {}, []
    try:
        for code in GLYPH_RANGE:
            char = chr(code)
            # A glyph with a negative A width is drawn from the pen and advances that much further (ui-drawing.md
            # "Glyph advance (negative A width)").
            overhang = font.overhang(char)
            advance = font.text_width(char) + overhang
            advances[code] = advance
            pixels = font.draw(char, (0, 0, 0), (255, 255, 255), GLYPH_PAD + overhang)
            coverage = np.round((255 - pixels[:, :, 2].astype(float)) / 255 * 15).astype(np.uint8)
            coverage[:, :GLYPH_PAD] = 0
            coverage[:, GLYPH_PAD + advance + CELL_MARGIN:] = 0
            columns = np.nonzero(coverage.any(axis=0))[0]
            if columns.size == 0:
                continue
            left, right = int(columns[0]), int(columns[-1]) + 1
            rgba = np.full((coverage.shape[0], right - left, 4), 255, dtype=np.uint8)
            rgba[:, :, 3] = coverage[:, left:right] * 17
            offsets[code] = left - GLYPH_PAD
            glyphs.append((code, rgba))
    finally:
        font.close()
    row_height = glyphs[0][1].shape[0] if glyphs else size
    x = y = 0
    placed = []
    for code, rgba in glyphs:
        if x + rgba.shape[1] > ATLAS_WIDTH:
            x, y = 0, y + row_height + 1
        placed.append((code, rgba, x, y))
        x += rgba.shape[1] + 1
    atlas = np.zeros((y + row_height, ATLAS_WIDTH, 4), dtype=np.uint8)
    for code, rgba, gx, gy in placed:
        atlas[gy:gy + rgba.shape[0], gx:gx + rgba.shape[1]] = rgba
        rects[code] = Rect2i(gx, gy, rgba.shape[1], rgba.shape[0])
    return Image.fromarray(atlas, "RGBA"), rects, offsets, advances


def font_quality_or_default(quality: str) -> str:
    return quality if quality else "default"
