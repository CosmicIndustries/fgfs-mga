"""Non-destructive PA28 MGA livery editor and vector decal exporter."""
from __future__ import annotations

import json
import os
import re
import shutil
import tempfile
from datetime import datetime
from pathlib import Path

from PIL import Image
from PySide6.QtCore import QRect, QSize, Qt
from PySide6.QtGui import QColor, QFont, QImage, QPainter, QPainterPath, QPen
from PySide6.QtSvg import QSvgGenerator


DEFAULT_LIVERY_RELATIVE = Path("PA28/Models/Liveries/MGA-N0MGA.png")
DEFAULT_CALL_SIGN = "N0MGA"
DEFAULT_Y_OFFSET = -16
TEXT_COLOR = "#42337e"

# The original two decal positions in the 2048 x 2048 PA28 UV layout.
# The aircraft has mirrored left/right fuselage projections.
CALL_SIGN_SLOTS = (
    {"name": "upper side", "center_x": 1238.0, "baseline_y": 613.0},
    {"name": "lower side", "center_x": 778.0, "baseline_y": 1211.0},
)


def find_mga_livery(aircraft_root: str | Path) -> Path:
    root = Path(aircraft_root).expanduser().resolve()
    candidates = [
        root / DEFAULT_LIVERY_RELATIVE,
        root / "Models/Liveries/MGA-N0MGA.png",
    ]
    for path in candidates:
        if path.is_file():
            return path
    raise FileNotFoundError(f"MGA PA28 livery not found under {root}")


def _purple_text_mask(rgb: Image.Image, box: tuple[int, int, int, int]) -> list[list[bool]]:
    x1, y1, x2, y2 = box
    px = rgb.load()
    mask = []
    for y in range(y1, y2):
        row = []
        for x in range(x1, x2):
            r, g, b = px[x, y]
            # Target the indigo text but not the grey fuselage or violet paint stripe.
            is_text = (
                b - r >= 24
                and b - g >= 20
                and r <= 175
                and g <= 160
                and b <= 210
                and max(r, g, b) - min(r, g, b) >= 28
            )
            row.append(is_text)
        mask.append(row)
    return mask


def _runs(values: list[bool]):
    start = None
    for i, value in enumerate(values + [False]):
        if value and start is None:
            start = i
        elif not value and start is not None:
            yield start, i
            start = None


def _remove_original_call_signs(image: Image.Image) -> Image.Image:
    """Erase registration glyph components in the two livery side zones.

    The algorithm detects compact indigo glyphs while explicitly ignoring the
    long, connected purple fuselage stripe. It can therefore re-render a decal
    repeatedly after a position or text change without progressively damaging
    the source texture.
    """
    from collections import deque

    rgba = image.convert("RGBA")
    rgb = rgba.convert("RGB")
    pixels = rgb.load()
    boxes = (
        (1125, 540, 1355, 660),
        (660, 1120, 900, 1265),
    )

    for x1, y1, x2, y2 in boxes:
        raw = _purple_text_mask(rgb, (x1, y1, x2, y2))
        height = len(raw)
        width = len(raw[0]) if height else 0
        visited = [[False] * width for _ in range(height)]
        erase = [[False] * width for _ in range(height)]
        for y in range(height):
            for x in range(width):
                if not raw[y][x] or visited[y][x]:
                    continue
                queue = deque([(x, y)])
                visited[y][x] = True
                component = []
                min_x = max_x = x
                min_y = max_y = y
                while queue:
                    px, py = queue.popleft()
                    component.append((px, py))
                    min_x, max_x = min(min_x, px), max(max_x, px)
                    min_y, max_y = min(min_y, py), max(max_y, py)
                    for dy in (-1, 0, 1):
                        for dx in (-1, 0, 1):
                            if dx == 0 and dy == 0:
                                continue
                            nx, ny = px + dx, py + dy
                            if 0 <= nx < width and 0 <= ny < height and raw[ny][nx] and not visited[ny][nx]:
                                visited[ny][nx] = True
                                queue.append((nx, ny))
                component_width = max_x - min_x + 1
                component_height = max_y - min_y + 1
                area = len(component)
                # A letter is compact; the fuselage stripe is long and gets skipped.
                if not (6 <= component_width <= 72 and 8 <= component_height <= 58 and 18 <= area <= 2200):
                    continue
                for px, py in component:
                    for dy in range(-2, 3):
                        for dx in range(-2, 3):
                            nx, ny = px + dx, py + dy
                            if 0 <= nx < width and 0 <= ny < height:
                                erase[ny][nx] = True

        # Inpaint each horizontal run by interpolating adjacent fuselage pixels.
        for ry, row in enumerate(erase):
            for left, right in _runs(row):
                ax1, ax2 = x1 + left, x1 + right - 1
                absolute_y = y1 + ry
                left_sample = max(x1, ax1 - 1)
                right_sample = min(x2 - 1, ax2 + 1)
                c0 = pixels[left_sample, absolute_y]
                c1 = pixels[right_sample, absolute_y]
                span = max(1, ax2 - ax1 + 2)
                for x in range(ax1, ax2 + 1):
                    t = (x - left_sample) / span
                    pixels[x, absolute_y] = tuple(
                        round(c0[k] * (1 - t) + c1[k] * t) for k in range(3)
                    )

    red, green, blue = rgb.split()
    return Image.merge("RGBA", (red, green, blue, rgba.getchannel("A")))


def _make_text_paths(
    call_sign: str,
    width: int,
    height: int,
    font_size: int,
    color: str,
    y_offset: int,
    x_offset: int = 0,
):
    font = QFont("Liberation Sans", int(font_size))
    font.setBold(True)
    font.setItalic(True)
    font.setStyleStrategy(QFont.PreferAntialias)

    paths = []
    for slot in CALL_SIGN_SLOTS:
        path = QPainterPath()
        path.addText(0, 0, font, call_sign)
        bounds = path.boundingRect()
        x = slot["center_x"] + int(x_offset) - bounds.width() / 2
        baseline = slot["baseline_y"] + int(y_offset)
        path.translate(x, baseline)
        paths.append(path)
    return paths


def render_livery(
    source_path: str | Path,
    output_png: str | Path,
    output_svg: str | Path,
    call_sign: str = DEFAULT_CALL_SIGN,
    y_offset: int = DEFAULT_Y_OFFSET,
    font_size: int = 32,
    color: str = TEXT_COLOR,
    x_offset: int = 0,
) -> dict:
    source = Path(source_path).expanduser().resolve()
    if not source.is_file():
        raise FileNotFoundError(source)
    call_sign = str(call_sign).strip().upper()
    if not re.fullmatch(r"[A-Z0-9-]{2,10}", call_sign):
        raise ValueError("Call sign must be 2–10 letters, digits, or hyphens.")
    y_offset = max(-24, min(24, int(y_offset)))
    x_offset = max(-40, min(40, int(x_offset)))
    font_size = max(18, min(64, int(font_size)))
    rgba = Image.open(source).convert("RGBA")
    base = _remove_original_call_signs(rgba)
    width, height = base.size

    cache_png = Path(output_png).expanduser().resolve()
    cache_svg = Path(output_svg).expanduser().resolve()
    cache_png.parent.mkdir(parents=True, exist_ok=True)
    cache_svg.parent.mkdir(parents=True, exist_ok=True)

    # The text is generated as actual QPainterPath outlines, not SVG <text>.
    # Thus the decal stays vector-native and does not depend on installed fonts
    # when viewed or converted on another machine.
    paths = _make_text_paths(call_sign, width, height, font_size, color, y_offset, x_offset)
    qimage = QImage(width, height, QImage.Format_RGBA8888)
    qimage.fill(QtTransparent)
    raw = base.tobytes("raw", "RGBA")
    qimage = QImage(raw, width, height, width * 4, QImage.Format_RGBA8888).copy()

    painter = QPainter(qimage)
    painter.setRenderHint(QPainter.Antialiasing, True)
    painter.setPen(QPen(Qt.NoPen))
    painter.setBrush(QColor(color))
    for path in paths:
        painter.drawPath(path)
    painter.end()

    if not qimage.save(str(cache_png), "PNG"):
        raise OSError(f"Could not write preview PNG: {cache_png}")

    generator = QSvgGenerator()
    generator.setFileName(str(cache_svg))
    generator.setSize(QSize(width, height))
    generator.setViewBox(QRect(0, 0, width, height))
    generator.setTitle(f"FlightGear MGA call sign {call_sign}")
    generator.setDescription("Editable vector glyph outlines for the MGA PA-28 livery")
    svg_painter = QPainter(generator)
    svg_painter.setRenderHint(QPainter.Antialiasing, True)
    svg_painter.setPen(QPen(Qt.NoPen))
    svg_painter.setBrush(QColor(color))
    for path in paths:
        svg_painter.drawPath(path)
    svg_painter.end()

    with Image.open(cache_png) as check:
        check.verify()
    return {
        "preview_path": str(cache_png),
        "preview_url": cache_png.as_uri(),
        "svg_path": str(cache_svg),
        "svg_url": cache_svg.as_uri(),
        "source_path": str(source),
        "width": width,
        "height": height,
        "call_sign": call_sign,
        "y_offset": y_offset,
        "x_offset": x_offset,
        "font_size": font_size,
        "color": color,
        "vector_layers": len(paths),
    }


QtTransparent = 0


def export_livery(
    source_path: str | Path,
    destination_path: str | Path,
    call_sign: str = DEFAULT_CALL_SIGN,
    y_offset: int = DEFAULT_Y_OFFSET,
    font_size: int = 32,
    color: str = TEXT_COLOR,
    x_offset: int = 0,
) -> dict:
    destination = Path(destination_path).expanduser().resolve()
    destination.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="panel-studio-livery-") as td:
        png = Path(td) / destination.name
        svg = Path(td) / f"{destination.stem}-call-sign.svg"
        result = render_livery(source_path, png, svg, call_sign, y_offset, font_size, color, x_offset)
        tmp = destination.with_name(destination.name + ".tmp")
        shutil.copy2(png, tmp)
        os.replace(tmp, destination)
    result["output_path"] = str(destination)
    return result


def backup_and_apply_to_aircraft(
    source_path: str | Path,
    call_sign: str = DEFAULT_CALL_SIGN,
    y_offset: int = DEFAULT_Y_OFFSET,
    font_size: int = 32,
    color: str = TEXT_COLOR,
    x_offset: int = 0,
) -> dict:
    source = Path(source_path).expanduser().resolve()
    if not source.is_file():
        raise FileNotFoundError(source)
    stamp = datetime.now().strftime("%Y%m%d-%H%M%S")
    backup = source.with_name(f"{source.name}.pre-livery-editor-{stamp}")
    shutil.copy2(source, backup)
    try:
        result = export_livery(source, source, call_sign, y_offset, font_size, color, x_offset)
    except Exception:
        shutil.copy2(backup, source)
        raise
    result["backup_path"] = str(backup)
    return result
