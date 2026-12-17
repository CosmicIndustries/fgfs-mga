"""FlightGear XML instrument artwork renderer.

Renders the static design-time appearance of FlightGear 2D panel instruments:
- panel background textures
- instrument texture layers with atlas cropping and alpha
- static text layers
- switch layers using their first branch when no property snapshot is present
- static transformations and zero-value preview for property-driven transforms

Dynamic property animation, interactive actions, and built-in compass rendering are
reported rather than falsely represented as live simulation behavior.
"""
from __future__ import annotations

import base64
import hashlib
import json
import math
import os
import struct
import zlib
from pathlib import Path
import xml.etree.ElementTree as ET

from .panel_importer import _resolve_reference, _child_text, _tag, _float_text


class Raster:
    def __init__(self, width: int, height: int, pixels: bytes | bytearray | None = None):
        self.width = max(1, int(width))
        self.height = max(1, int(height))
        expected = self.width * self.height * 4
        self.pixels = bytearray(pixels if pixels is not None else b"\x00" * expected)
        if len(self.pixels) != expected:
            raise ValueError("RGBA raster buffer has incorrect size")

    def crop(self, left, top, width, height):
        left = max(0, min(self.width - 1, int(left)))
        top = max(0, min(self.height - 1, int(top)))
        width = max(1, min(int(width), self.width - left))
        height = max(1, min(int(height), self.height - top))
        result = Raster(width, height)
        for y in range(height):
            a = (top + y) * self.width * 4 + left * 4
            b = y * width * 4
            result.pixels[b:b + width * 4] = self.pixels[a:a + width * 4]
        return result

    def resize(self, width, height):
        width = max(1, int(round(width)))
        height = max(1, int(round(height)))
        if width == self.width and height == self.height:
            return self
        try:
            from PIL import Image
            image = Image.frombytes("RGBA", (self.width, self.height), bytes(self.pixels))
            resampling = getattr(Image, "Resampling", Image).LANCZOS
            image = image.resize((width, height), resampling)
            return Raster(width, height, image.tobytes())
        except Exception:
            result = Raster(width, height)
            for y in range(height):
                sy = min(self.height - 1, int((y + 0.5) * self.height / height))
                for x in range(width):
                    sx = min(self.width - 1, int((x + 0.5) * self.width / width))
                    si = (sy * self.width + sx) * 4
                    di = (y * width + x) * 4
                    result.pixels[di:di + 4] = self.pixels[si:si + 4]
            return result

    def composite(self, source: "Raster", left: int, top: int):
        # Source-over alpha blend, preserving antialiased/translucent instrument artwork.
        x0 = max(0, int(left))
        y0 = max(0, int(top))
        x1 = min(self.width, int(left) + source.width)
        y1 = min(self.height, int(top) + source.height)
        if x1 <= x0 or y1 <= y0:
            return
        for y in range(y0, y1):
            for x in range(x0, x1):
                si = ((y - top) * source.width + (x - left)) * 4
                di = (y * self.width + x) * 4
                sr, sg, sb, sa = source.pixels[si:si + 4]
                if sa == 0:
                    continue
                dr, dg, db, da = self.pixels[di:di + 4]
                if sa == 255 or da == 0:
                    self.pixels[di:di + 4] = bytes((sr, sg, sb, sa))
                    continue
                out_a = sa + (da * (255 - sa) + 127) // 255
                if out_a == 0:
                    continue
                dst_factor = (da * (255 - sa) + 127) // 255
                rr = (sr * sa + dr * dst_factor + out_a // 2) // out_a
                gg = (sg * sa + dg * dst_factor + out_a // 2) // out_a
                bb = (sb * sa + db * dst_factor + out_a // 2) // out_a
                self.pixels[di:di + 4] = bytes((rr, gg, bb, out_a))

    def draw_transformed(self, source: "Raster", center_x: float, center_y: float,
                         angle_degrees: float = 0.0):
        """Draw source centered at position, rotating around its own center."""
        angle = math.radians(angle_degrees)
        cosine = math.cos(angle)
        sine = math.sin(angle)
        half_w = source.width / 2.0
        half_h = source.height / 2.0
        # Bounding box of the rotated source.
        radius_x = abs(cosine) * half_w + abs(sine) * half_h
        radius_y = abs(sine) * half_w + abs(cosine) * half_h
        left = max(0, int(math.floor(center_x - radius_x)))
        right = min(self.width, int(math.ceil(center_x + radius_x)))
        top = max(0, int(math.floor(center_y - radius_y)))
        bottom = min(self.height, int(math.ceil(center_y + radius_y)))
        for dy in range(top, bottom):
            for dx in range(left, right):
                rx = dx + 0.5 - center_x
                ry = dy + 0.5 - center_y
                # Inverse rotation.
                sx = cosine * rx + sine * ry + half_w
                sy = -sine * rx + cosine * ry + half_h
                ix, iy = int(sx), int(sy)
                if 0 <= ix < source.width and 0 <= iy < source.height:
                    si = (iy * source.width + ix) * 4
                    di = (dy * self.width + dx) * 4
                    sr, sg, sb, sa = source.pixels[si:si + 4]
                    if sa == 0:
                        continue
                    dr, dg, db, da = self.pixels[di:di + 4]
                    if sa == 255 or da == 0:
                        self.pixels[di:di + 4] = bytes((sr, sg, sb, sa))
                    else:
                        out_a = sa + (da * (255 - sa) + 127) // 255
                        df = (da * (255 - sa) + 127) // 255
                        self.pixels[di:di + 4] = bytes((
                            (sr * sa + dr * df + out_a // 2) // out_a,
                            (sg * sa + dg * df + out_a // 2) // out_a,
                            (sb * sa + db * df + out_a // 2) // out_a,
                            out_a,
                        ))


    def draw_about_pivot(self, source: "Raster", pivot_x: float, pivot_y: float,
                         shift_x: float = 0.0, shift_y: float = 0.0,
                         angle_degrees: float = 0.0):
        """Composite a layer after offsets/rotation around the instrument centre."""
        angle = math.radians(angle_degrees)
        cosine, sine = math.cos(angle), math.sin(angle)
        src_left = pivot_x + shift_x - source.width / 2.0
        src_top = pivot_y - shift_y - source.height / 2.0
        corners = [
            (src_left, src_top),
            (src_left + source.width, src_top),
            (src_left, src_top + source.height),
            (src_left + source.width, src_top + source.height),
        ]
        rotated = []
        for x, y in corners:
            rx, ry = x - pivot_x, y - pivot_y
            rotated.append((pivot_x + cosine * rx - sine * ry,
                            pivot_y + sine * rx + cosine * ry))
        left = max(0, int(math.floor(min(p[0] for p in rotated))))
        right = min(self.width, int(math.ceil(max(p[0] for p in rotated))))
        top = max(0, int(math.floor(min(p[1] for p in rotated))))
        bottom = min(self.height, int(math.ceil(max(p[1] for p in rotated))))
        for dy in range(top, bottom):
            for dx in range(left, right):
                rx, ry = dx + 0.5 - pivot_x, dy + 0.5 - pivot_y
                ux = cosine * rx + sine * ry + pivot_x
                uy = -sine * rx + cosine * ry + pivot_y
                sx, sy = int(ux - src_left), int(uy - src_top)
                if not (0 <= sx < source.width and 0 <= sy < source.height):
                    continue
                si = (sy * source.width + sx) * 4
                di = (dy * self.width + dx) * 4
                sr, sg, sb, sa = source.pixels[si:si + 4]
                if sa == 0:
                    continue
                dr, dg, db, da = self.pixels[di:di + 4]
                if sa == 255 or da == 0:
                    self.pixels[di:di + 4] = bytes((sr, sg, sb, sa))
                else:
                    out_a = sa + (da * (255 - sa) + 127) // 255
                    dst_factor = (da * (255 - sa) + 127) // 255
                    self.pixels[di:di + 4] = bytes((
                        (sr * sa + dr * dst_factor + out_a // 2) // out_a,
                        (sg * sa + dg * dst_factor + out_a // 2) // out_a,
                        (sb * sa + db * dst_factor + out_a // 2) // out_a,
                        out_a,
                    ))

    def png_bytes(self) -> bytes:
        raw = bytearray()
        stride = self.width * 4
        for y in range(self.height):
            raw.append(0)  # PNG filter: None
            start = y * stride
            raw.extend(self.pixels[start:start + stride])

        def chunk(kind, data):
            payload = kind + data
            return struct.pack(">I", len(data)) + payload + struct.pack(">I", zlib.crc32(payload) & 0xffffffff)

        return (
            b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", self.width, self.height, 8, 6, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(bytes(raw), 6))
            + chunk(b"IEND", b"")
        )

    def save_png(self, path: Path):
        """Write an internal PNG payload (used for decoding/tests only)."""
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(self.png_bytes())

    def save_svg(self, path: Path):
        """Write an SVG canvas with the original raster pixels embedded as a data URI.

        FlightGear's source textures are frequently RGB/RGBA bitmaps. Wrapping those
        pixels in SVG preserves their exact image data and gives the editor an SVG
        document for composition/scaling; it does not claim to vector-trace the source.
        """
        path.parent.mkdir(parents=True, exist_ok=True)
        encoded = base64.b64encode(self.png_bytes()).decode("ascii")
        svg = (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            f'<svg xmlns="http://www.w3.org/2000/svg" width="{self.width}" height="{self.height}" '
            f'viewBox="0 0 {self.width} {self.height}">'
            f'<image x="0" y="0" width="{self.width}" height="{self.height}" '
            f'preserveAspectRatio="none" href="data:image/png;base64,{encoded}"/>'
            '</svg>\n'
        )
        path.write_text(svg, encoding="utf-8")



def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    if pb <= pc:
        return b
    return c


def decode_png(path: Path) -> Raster:
    data = path.read_bytes()
    if not data.startswith(b"\x89PNG\r\n\x1a\n"):
        raise ValueError("Not a PNG image")
    pos = 8
    width = height = bit_depth = color_type = interlace = None
    compressed = bytearray()
    while pos + 12 <= len(data):
        length = struct.unpack(">I", data[pos:pos + 4])[0]
        kind = data[pos + 4:pos + 8]
        chunk = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b"IHDR":
            width, height, bit_depth, color_type, comp, filt, interlace = struct.unpack(">IIBBBBB", chunk)
        elif kind == b"IDAT":
            compressed.extend(chunk)
        elif kind == b"IEND":
            break
    if bit_depth != 8 or interlace != 0 or color_type not in (0, 2, 4, 6):
        raise ValueError("PNG must be non-interlaced 8-bit grayscale/RGB/RGBA")
    channels = {0: 1, 2: 3, 4: 2, 6: 4}[color_type]
    bpp = channels
    stride = width * channels
    decoded = zlib.decompress(bytes(compressed))
    if len(decoded) < height * (stride + 1):
        raise ValueError("Truncated PNG image data")
    raw = bytearray(height * stride)
    cursor = 0
    for y in range(height):
        filter_type = decoded[cursor]
        cursor += 1
        row = bytearray(decoded[cursor:cursor + stride])
        cursor += stride
        prev = raw[(y - 1) * stride:y * stride] if y else bytearray(stride)
        for x in range(stride):
            left = row[x - bpp] if x >= bpp else 0
            up = prev[x]
            upper_left = prev[x - bpp] if x >= bpp else 0
            if filter_type == 1:
                row[x] = (row[x] + left) & 255
            elif filter_type == 2:
                row[x] = (row[x] + up) & 255
            elif filter_type == 3:
                row[x] = (row[x] + ((left + up) // 2)) & 255
            elif filter_type == 4:
                row[x] = (row[x] + _paeth(left, up, upper_left)) & 255
            elif filter_type != 0:
                raise ValueError(f"Unsupported PNG filter {filter_type}")
        raw[y * stride:(y + 1) * stride] = row

    rgba = bytearray(width * height * 4)
    for pixel in range(width * height):
        si = pixel * channels
        di = pixel * 4
        if color_type == 6:
            rgba[di:di + 4] = raw[si:si + 4]
        elif color_type == 2:
            rgba[di:di + 3] = raw[si:si + 3]
            rgba[di + 3] = 255
        elif color_type == 0:
            v = raw[si]
            rgba[di:di + 4] = bytes((v, v, v, 255))
        else:  # grayscale + alpha
            v, a = raw[si:si + 2]
            rgba[di:di + 4] = bytes((v, v, v, a))
    return Raster(width, height, rgba)


def decode_sgi(path: Path) -> Raster:
    """Decode 8/16-bit SGI RGB/RGBA, grayscale, verbatim and RLE images."""
    data = path.read_bytes()
    if len(data) < 512:
        raise ValueError("SGI image header is truncated")
    magic, storage, bpc, dimension, width, height, channels = struct.unpack(">HBBHHHH", data[:12])
    if magic != 474:
        raise ValueError("Not an SGI image")
    if storage not in (0, 1) or bpc not in (1, 2):
        raise ValueError("Unsupported SGI storage or channel depth")
    if width < 1 or height < 1 or channels < 1 or channels > 4:
        raise ValueError("Invalid SGI dimensions")
    colormap = struct.unpack(">I", data[104:108])[0]
    if colormap != 0:
        raise ValueError("Colormapped SGI images are not supported yet")

    rows = [[0] * width for _ in range(height * channels)]
    if storage == 0:
        offset = 512
        plane_bytes = width * height * bpc
        needed = offset + plane_bytes * channels
        if len(data) < needed:
            raise ValueError("SGI pixel data is truncated")
        for channel in range(channels):
            for y in range(height):
                row_offset = offset + (channel * height + y) * width * bpc
                for x in range(width):
                    if bpc == 1:
                        value = data[row_offset + x]
                    else:
                        value = int.from_bytes(data[row_offset + x * 2:row_offset + x * 2 + 2], "big") >> 8
                    rows[channel * height + y][x] = value
    else:
        count = height * channels
        table_a = 512
        table_b = table_a + count * 4
        starts = struct.unpack(f">{count}I", data[table_a:table_b])
        lengths = struct.unpack(f">{count}I", data[table_b:table_b + count * 4])
        for row_index, (start, length) in enumerate(zip(starts, lengths)):
            end = start + length
            cursor = start
            output = []
            while cursor < end and len(output) < width:
                if bpc == 1:
                    control = data[cursor]
                    cursor += 1
                else:
                    control = int.from_bytes(data[cursor:cursor + 2], "big")
                    cursor += 2
                count_run = control & 0x7f
                if count_run == 0:
                    break
                if control & 0x80:
                    for _ in range(count_run):
                        if bpc == 1:
                            value = data[cursor]
                            cursor += 1
                        else:
                            value = int.from_bytes(data[cursor:cursor + 2], "big") >> 8
                            cursor += 2
                        output.append(value)
                else:
                    if bpc == 1:
                        value = data[cursor]
                        cursor += 1
                    else:
                        value = int.from_bytes(data[cursor:cursor + 2], "big") >> 8
                        cursor += 2
                    output.extend([value] * count_run)
            if len(output) < width:
                output.extend([0] * (width - len(output)))
            rows[row_index] = output[:width]

    rgba = bytearray(width * height * 4)
    for y_bottom in range(height):
        y_top = height - 1 - y_bottom  # SGI scanlines use bottom-left origin
        for x in range(width):
            vals = [rows[ch * height + y_bottom][x] for ch in range(channels)]
            if channels == 1:
                r = g = b = vals[0]
                a = 255
            elif channels == 2:
                r = g = b = vals[0]
                a = vals[1]
            elif channels == 3:
                r, g, b = vals
                a = 255
            else:
                r, g, b, a = vals
            i = (y_top * width + x) * 4
            rgba[i:i + 4] = bytes((r, g, b, a))
    return Raster(width, height, rgba)


def load_raster(path: Path) -> Raster:
    # Pillow supports FlightGear's SGI .rgb/.rgba artwork as well as PNG, BMP,
    # JPEG, GIF and WebP. Keep in-house decoders as a no-Pillow fallback.
    try:
        from PIL import Image
        with Image.open(path) as image:
            image = image.convert("RGBA")
            return Raster(image.width, image.height, image.tobytes())
    except Exception:
        pass
    suffix = path.suffix.lower()
    if suffix in {".rgb", ".rgba", ".sgi", ".bw", ".a"}:
        return decode_sgi(path)
    if suffix == ".png":
        return decode_png(path)
    if suffix == ".bmp":
        return decode_bmp(path)
    try:
        from PySide6.QtGui import QImage
        image = QImage(str(path))
        if not image.isNull():
            image = image.convertToFormat(QImage.Format_RGBA8888)
            width, height = image.width(), image.height()
            bits = image.bits()
            bits.setsize(width * height * 4)
            return Raster(width, height, bytes(bits))
    except Exception:
        pass
    raise ValueError(f"Unsupported or unreadable image format: {path.suffix}")


def decode_bmp(path: Path) -> Raster:
    data = path.read_bytes()
    if data[:2] != b"BM":
        raise ValueError("Not a BMP image")
    pixel_offset = struct.unpack("<I", data[10:14])[0]
    header_size = struct.unpack("<I", data[14:18])[0]
    if header_size < 40:
        raise ValueError("Unsupported BMP header")
    width, signed_height, planes, bpp, compression = struct.unpack("<iiHHI", data[18:34])
    if planes != 1 or bpp not in (24, 32) or compression != 0:
        raise ValueError("Unsupported BMP encoding")
    height = abs(signed_height)
    stride = ((width * (bpp // 8) + 3) // 4) * 4
    rgba = bytearray(width * height * 4)
    for file_y in range(height):
        y = height - 1 - file_y if signed_height > 0 else file_y
        start = pixel_offset + file_y * stride
        for x in range(width):
            i = start + x * (bpp // 8)
            b, g, r = data[i:i + 3]
            a = data[i + 3] if bpp == 32 else 255
            d = (y * width + x) * 4
            rgba[d:d + 4] = bytes((r, g, b, a))
    return Raster(width, height, rgba)


# Minimal 5x7 font for static XML text labels and instrument digits.
_FONT = {
    "A":("01110","10001","10001","11111","10001","10001","10001"),
    "B":("11110","10001","10001","11110","10001","10001","11110"),
    "C":("01111","10000","10000","10000","10000","10000","01111"),
    "D":("11110","10001","10001","10001","10001","10001","11110"),
    "E":("11111","10000","10000","11110","10000","10000","11111"),
    "F":("11111","10000","10000","11110","10000","10000","10000"),
    "G":("01111","10000","10000","10111","10001","10001","01111"),
    "H":("10001","10001","10001","11111","10001","10001","10001"),
    "I":("11111","00100","00100","00100","00100","00100","11111"),
    "J":("00111","00010","00010","00010","10010","10010","01100"),
    "K":("10001","10010","10100","11000","10100","10010","10001"),
    "L":("10000","10000","10000","10000","10000","10000","11111"),
    "M":("10001","11011","10101","10101","10001","10001","10001"),
    "N":("10001","11001","10101","10011","10001","10001","10001"),
    "O":("01110","10001","10001","10001","10001","10001","01110"),
    "P":("11110","10001","10001","11110","10000","10000","10000"),
    "Q":("01110","10001","10001","10001","10101","10010","01101"),
    "R":("11110","10001","10001","11110","10100","10010","10001"),
    "S":("01111","10000","10000","01110","00001","00001","11110"),
    "T":("11111","00100","00100","00100","00100","00100","00100"),
    "U":("10001","10001","10001","10001","10001","10001","01110"),
    "V":("10001","10001","10001","10001","10001","01010","00100"),
    "W":("10001","10001","10001","10101","10101","10101","01010"),
    "X":("10001","10001","01010","00100","01010","10001","10001"),
    "Y":("10001","10001","01010","00100","00100","00100","00100"),
    "Z":("11111","00001","00010","00100","01000","10000","11111"),
    "0":("01110","10001","10011","10101","11001","10001","01110"),
    "1":("00100","01100","00100","00100","00100","00100","01110"),
    "2":("01110","10001","00001","00010","00100","01000","11111"),
    "3":("11110","00001","00001","01110","00001","00001","11110"),
    "4":("00010","00110","01010","10010","11111","00010","00010"),
    "5":("11111","10000","10000","11110","00001","00001","11110"),
    "6":("01110","10000","10000","11110","10001","10001","01110"),
    "7":("11111","00001","00010","00100","01000","01000","01000"),
    "8":("01110","10001","10001","01110","10001","10001","01110"),
    "9":("01110","10001","10001","01111","00001","00001","01110"),
    "-":("00000","00000","00000","11111","00000","00000","00000"),
    ".":("00000","00000","00000","00000","00000","00110","00110"),
    ":":("00000","00110","00110","00000","00110","00110","00000"),
    "/":("00001","00010","00010","00100","01000","01000","10000"),
    " ":("00000",)*7,
}



def draw_text(raster: Raster, text: str, color, point_size: int, y_cursor: int):
    try:
        from PIL import Image, ImageDraw, ImageFont
        image = Image.frombytes("RGBA", (raster.width, raster.height), bytes(raster.pixels))
        draw = ImageDraw.Draw(image)
        font_candidates = [
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/liberation2/LiberationSans-Regular.ttf",
        ]
        font = None
        for candidate in font_candidates:
            if Path(candidate).is_file():
                try:
                    font = ImageFont.truetype(candidate, max(6, int(point_size)))
                    break
                except Exception:
                    pass
        if font is None:
            font = ImageFont.load_default()
        bbox = draw.textbbox((0, 0), text, font=font)
        width = bbox[2] - bbox[0]
        x = max(0, (raster.width - width) // 2)
        draw.text((x, y_cursor), text, font=font, fill=tuple(color))
        raster.pixels[:] = image.tobytes()
        return
    except Exception:
        pass
    scale = max(1, int(round(point_size / 7)))
    char_w = 6 * scale
    total_w = max(0, len(text)) * char_w
    x0 = max(0, (raster.width - total_w) // 2)
    for ci, char in enumerate(text.upper()):
        glyph = _FONT.get(char, _FONT["-"])
        for gy, row in enumerate(glyph):
            for gx, bit in enumerate(row):
                if bit != "1":
                    continue
                for sy in range(scale):
                    for sx in range(scale):
                        x = x0 + ci * char_w + gx * scale + sx
                        y = y_cursor + gy * scale + sy
                        if 0 <= x < raster.width and 0 <= y < raster.height:
                            idx = (y * raster.width + x) * 4
                            raster.pixels[idx:idx + 4] = bytes(color)


def _read_number(node, name, default):
    value = _child_text(node, name, "")
    try:
        return float(value)
    except (TypeError, ValueError):
        return default


def _resolve_texture(reference: str, xml_path: Path, aircraft_dir: Path):
    if not reference:
        return None
    fg_candidates = []
    for item in (
        os.environ.get("FG_ROOT"),
        "/usr/share/games/flightgear",
        "/usr/share/flightgear",
        str(aircraft_dir.parent),
        str(aircraft_dir.parent.parent),
    ):
        if item and Path(item).is_dir():
            p = Path(item).resolve()
            if p not in fg_candidates:
                fg_candidates.append(p)

    path = Path(reference).expanduser()
    probes = []
    if path.is_absolute():
        probes.append(path)
    else:
        probes.append(xml_path.parent / path)
        probes.append(aircraft_dir / path)
        for base in fg_candidates:
            probes.append(base / path)
    for probe in probes:
        try:
            resolved = probe.resolve()
            if resolved.is_file():
                return resolved
        except (OSError, RuntimeError):
            pass
    return None


def _expand_layer(layer, source_xml, aircraft_dir, warnings, depth=0):
    if depth > 8:
        warnings.append("XML layer include depth exceeded")
        return []
    include = layer.attrib.get("include", "").strip()
    if include:
        include_path = _resolve_texture(include, source_xml, aircraft_dir)
        if include_path and include_path.suffix.lower() == ".xml":
            try:
                included_root = ET.parse(include_path).getroot()
                included_layers = [node for node in included_root.iter() if _tag(node) == "layer"]
                if included_layers:
                    return [
                        _render_layer_node(node, include_path, aircraft_dir, warnings, depth + 1)
                        for node in included_layers
                    ]
            except (OSError, ET.ParseError):
                warnings.append(f"Could not parse included layer XML: {include}")
        else:
            warnings.append(f"Layer include unresolved: {include}")
    return [_render_layer_node(layer, source_xml, aircraft_dir, warnings, depth + 1)]


def _render_layer_node(layer, source_xml: Path, aircraft_dir: Path, warnings, depth=0):
    if any(_tag(child) == "condition" for child in list(layer)):
        warnings.append("Conditional layer preview is not evaluated without a FlightGear property snapshot")
    layer_type = _child_text(layer, "type", "texture").lower() or "texture"
    if layer_type == "switch":
        branches = [child for child in list(layer) if _tag(child) in {"layer1", "layer2", "layer3", "layer4"}]
        chosen = branches[0] if branches else None
        if chosen is None:
            warnings.append("Switch layer has no layer1 branch")
            return {"kind": "unsupported", "label": "empty switch"}
        warnings.append("Switch layer preview uses first branch; live property condition is not evaluated")
        return _render_layer_node(chosen, source_xml, aircraft_dir, warnings, depth + 1)

    if layer_type == "built-in":
        class_name = layer.attrib.get("class", "") or _child_text(layer, "class", "unknown")
        warnings.append(f"Built-in layer is not rendered natively: {class_name}")
        return {"kind": "builtin", "label": class_name}

    if layer_type == "text":
        color_node = next((n for n in list(layer) if _tag(n) == "color"), None)
        if color_node is not None:
            rgb = [_read_number(color_node, c, 1.0) for c in ("red", "green", "blue")]
            color = tuple(max(0, min(255, int(v * 255))) for v in rgb) + (255,)
        else:
            color = (255, 255, 255, 255)
        point_size = int(_read_number(layer, "point-size", 10))
        chunks_node = next((n for n in list(layer) if _tag(n) == "chunks"), None)
        text_parts = []
        if chunks_node is not None:
            for chunk in list(chunks_node):
                ctype = _child_text(chunk, "type", "literal").lower()
                if ctype == "literal":
                    text_parts.append(_child_text(chunk, "text", ""))
                elif ctype == "number-value":
                    text_parts.append("----")
                    prop = _child_text(chunk, "property", "")
                    if prop:
                        warnings.append(f"Dynamic text property previewed as placeholder: {prop}")
                else:
                    text_parts.append(_child_text(chunk, "text", "----") or "----")
        else:
            text_parts.append(_child_text(layer, "text", ""))
        transforms = _read_transforms(layer, warnings)
        return {
            "kind": "text",
            "text": " ".join(part for part in text_parts if part),
            "color": color,
            "point_size": point_size,
            "transforms": transforms,
            "width": _read_number(layer, "w", None),
            "height": _read_number(layer, "h", None),
        }

    texture = next((child for child in list(layer) if _tag(child) == "texture"), None)
    if texture is None:
        # Some older files put <path> directly under the layer.
        texture = layer
    texture_path = _child_text(texture, "path", "")
    if not texture_path:
        warnings.append("Texture layer has no path element")
        return {"kind": "missing", "label": _child_text(layer, "name", "Texture")}
    resolved = _resolve_texture(texture_path, source_xml, aircraft_dir)
    if resolved is None:
        warnings.append(f"Texture not found: {texture_path}")
        return {"kind": "missing", "label": texture_path}

    try:
        image = load_raster(resolved)
    except Exception as exc:
        warnings.append(f"Texture decode failed ({texture_path}): {exc}")
        return {"kind": "missing", "label": texture_path}

    x1 = _read_number(texture, "x1", 0.0)
    y1 = _read_number(texture, "y1", 0.0)
    x2 = _read_number(texture, "x2", 1.0)
    y2 = _read_number(texture, "y2", 1.0)
    x1, x2 = sorted((max(0.0, min(1.0, x1)), max(0.0, min(1.0, x2))))
    y1, y2 = sorted((max(0.0, min(1.0, y1)), max(0.0, min(1.0, y2))))
    crop_left = int(round(x1 * image.width))
    crop_top = int(round((1.0 - y2) * image.height))
    crop_w = max(1, int(round((x2 - x1) * image.width)))
    crop_h = max(1, int(round((y2 - y1) * image.height)))
    image = image.crop(crop_left, crop_top, crop_w, crop_h)

    width = _read_number(layer, "w", image.width)
    height = _read_number(layer, "h", image.height)
    image = image.resize(width, height)
    return {
        "kind": "texture",
        "image": image,
        "name": _child_text(layer, "name", ""),
        "transforms": _read_transforms(layer, warnings),
        "emissive": _child_text(layer, "emissive", "false").lower() in {"1", "true", "yes"},
        "source_texture": str(resolved),
        "crop": [x1, y1, x2, y2],
    }


def _read_transforms(layer, warnings):
    container = next((n for n in list(layer) if _tag(n) == "transformations"), None)
    transforms = []
    if container is None:
        return transforms
    for node in list(container):
        if _tag(node) != "transformation":
            continue
        kind = _child_text(node, "type", "x-shift").lower()
        prop = _child_text(node, "property", "")
        offset = _read_number(node, "offset", 0.0)
        scale = _read_number(node, "scale", 1.0)
        if prop:
            warnings.append(f"Property-driven {kind} held at neutral property value: {prop}")
        # Design-time preview has no live property data; render property input as zero.
        value = offset
        if kind in {"rotation", "rotate"}:
            transforms.append(("rotate", value))
        elif kind in {"x-shift", "y-shift"}:
            transforms.append((kind, value))
    return transforms


def _draw_missing(canvas: Raster, label: str):
    # Visibly mark unresolved XML artwork; don't replace it with a generic fake gauge.
    border = (210, 90, 70, 255)
    for x in range(canvas.width):
        for y in (0, canvas.height - 1):
            i = (y * canvas.width + x) * 4
            canvas.pixels[i:i + 4] = bytes(border)
    for y in range(canvas.height):
        for x in (0, canvas.width - 1):
            i = (y * canvas.width + x) * 4
            canvas.pixels[i:i + 4] = bytes(border)
    draw_text(canvas, "MISSING", (255, 145, 120, 255), 10, max(2, canvas.height // 2 - 8))


def _paint_layers(definition_path: Path, aircraft_dir: Path, width: int, height: int,
                  warnings):
    root = ET.parse(definition_path).getroot()
    actions = next((node for node in list(root) if _tag(node) == "actions"), None)
    if actions is not None:
        action_count = len([node for node in list(actions) if _tag(node) == "action"])
        if action_count:
            warnings.append(f"{action_count} interactive action hotspot(s) are catalogued but not drawn in the static preview")
    base_w = _read_number(root, "w-base", width)
    base_h = _read_number(root, "h-base", height)
    base_w = max(1, int(round(base_w)))
    base_h = max(1, int(round(base_h)))
    canvas = Raster(base_w, base_h)
    layers_node = next((node for node in list(root) if _tag(node) == "layers"), None)
    if layers_node is None:
        warnings.append(f"No <layers> block in {definition_path.name}")
        return canvas, 0

    layer_count = 0
    for layer in list(layers_node):
        if _tag(layer) != "layer":
            continue
        expanded = _expand_layer(layer, definition_path, aircraft_dir, warnings)
        for descriptor in expanded:
            layer_count += 1
            kind = descriptor.get("kind")
            if kind == "texture":
                source = descriptor["image"]
                x_shift = 0.0
                y_shift = 0.0
                rotation = 0.0
                for tkind, value in descriptor.get("transforms", []):
                    if tkind == "x-shift":
                        x_shift += value
                    elif tkind == "y-shift":
                        y_shift += value
                    elif tkind == "rotate":
                        rotation += value
                canvas.draw_about_pivot(
                    source, base_w / 2.0, base_h / 2.0,
                    shift_x=x_shift, shift_y=y_shift, angle_degrees=rotation,
                )
            elif kind == "text":
                text_layer = Raster(base_w, base_h)
                text = descriptor.get("text", "")
                font_size = max(7, min(42, descriptor.get("point_size", 10)))
                draw_text(text_layer, text, descriptor.get("color", (255,255,255,255)),
                          font_size, max(0, (base_h - font_size) // 2))
                x_shift = sum(v for k, v in descriptor.get("transforms", []) if k == "x-shift")
                y_shift = sum(v for k, v in descriptor.get("transforms", []) if k == "y-shift")
                canvas.composite(text_layer, int(x_shift), int(-y_shift))
            elif kind in {"missing", "builtin", "unsupported"}:
                # A marker is rendered as its own transparent region so known layers remain visible.
                warnings.append(f"Non-texture layer placeholder: {descriptor.get('label', kind)}")

    return canvas, layer_count


def _convert_image_to_svg(source: Path, output: Path):
    raster = load_raster(source)
    raster.save_svg(output)
    return output


def render_panel_assets(panel_path: str, aircraft_dir: str, components: list[dict]):
    """Render background + instrument preview SVGs to the user's cache.

    Returns {background_url, width, height, component_updates, warnings, layers}.
    """
    panel = Path(panel_path).expanduser().resolve()
    aircraft = Path(aircraft_dir).expanduser().resolve()
    panel_root = ET.parse(panel).getroot()
    panel_w = int(_read_number(panel_root, "w", 1024))
    panel_h = int(_read_number(panel_root, "h", 768))
    panel_w = max(1, min(8192, panel_w))
    panel_h = max(1, min(8192, panel_h))

    signature_parts = [f"panel:{panel}:{panel.stat().st_mtime_ns}:{panel.stat().st_size}"]
    for component in components:
        source = component.get("source", {})
        definition = Path(source.get("definition_file", "")) if source.get("definition_file") else None
        if definition and definition.is_file():
            stat = definition.stat()
            signature_parts.append(
                f"instrument:{definition}:{stat.st_mtime_ns}:{stat.st_size}:"
                f"{component.get('width', 128)}x{component.get('height', 128)}"
            )
        else:
            signature_parts.append(f"missing:{source.get('definition_file', '')}")
    # Include referenced bitmap textures and nested XML layer includes in the
    # signature as well. Replacing a PNG/SGI must invalidate cached instrument art.
    xml_queue = [panel]
    xml_queue.extend(
        Path(item.get("source", {}).get("definition_file", ""))
        for item in components if item.get("source", {}).get("definition_file")
    )
    scanned_xml = set()
    scanned_assets = set()
    while xml_queue:
        xml_file = xml_queue.pop()
        try:
            xml_file = xml_file.expanduser().resolve()
            if xml_file in scanned_xml or not xml_file.is_file():
                continue
            scanned_xml.add(xml_file)
            xml_root = ET.parse(xml_file).getroot()
        except (OSError, ET.ParseError):
            continue
        for node in xml_root.iter():
            if _tag(node) not in {"path", "include"}:
                continue
            reference = (node.text or "").strip()
            if not reference:
                continue
            resolved = _resolve_texture(reference, xml_file, aircraft)
            if not resolved or resolved in scanned_assets:
                continue
            scanned_assets.add(resolved)
            try:
                stat = resolved.stat()
                signature_parts.append(f"asset:{resolved}:{stat.st_mtime_ns}:{stat.st_size}")
            except OSError:
                continue
            if resolved.suffix.lower() == ".xml":
                xml_queue.append(resolved)

    cache_signature = hashlib.sha256("|".join(signature_parts).encode()).hexdigest()
    cache_key = cache_signature[:20]
    cache_dir = Path.home() / ".cache" / "panel-studio" / "rendered" / cache_key
    cache_dir.mkdir(parents=True, exist_ok=True)
    manifest_path = cache_dir / "render-manifest.json"
    if manifest_path.is_file():
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            required = [Path(item["path"]) for item in manifest.get("updates", [])]
            background_file = Path(manifest["background_path"]) if manifest.get("background_path") else None
            if (manifest.get("signature") == cache_signature
                    and all(path.is_file() for path in required)
                    and (background_file is None or background_file.is_file())):
                cached_updates = {
                    int(item["index"]): {
                        "preview_image": Path(item["path"]).resolve().as_uri(),
                        "render_status": "Loaded from render cache",
                        "layer_count": int(item.get("layer_count", 0)),
                    }
                    for item in manifest.get("updates", [])
                }
                return {
                    "background_url": background_file.resolve().as_uri() if background_file else "",
                    "width": int(manifest.get("width", panel_w)),
                    "height": int(manifest.get("height", panel_h)),
                    "component_updates": cached_updates,
                    "warnings": manifest.get("warnings", []),
                    "rendered_instruments": len(cached_updates),
                    "total_layers": int(manifest.get("total_layers", 0)),
                    "cache_dir": str(cache_dir),
                    "cache_hit": True,
                }
        except (OSError, ValueError, TypeError, KeyError, json.JSONDecodeError):
            pass

    warnings = []
    background_ref = _child_text(panel_root, "background", "")
    if not background_ref:
        bg_node = next((node for node in list(panel_root) if _tag(node) == "background"), None)
        if bg_node is not None:
            background_ref = _child_text(bg_node, "path", "")
    background_url = ""
    if background_ref:
        bg_path = _resolve_texture(background_ref, panel, aircraft)
        if bg_path:
            try:
                bg_output = cache_dir / "panel-background.svg"
                _convert_image_to_svg(bg_path, bg_output)
                background_url = bg_output.resolve().as_uri()
            except Exception as exc:
                warnings.append(f"Panel background decode failed: {exc}")
        else:
            warnings.append(f"Panel background not found: {background_ref}")

    updates = {}
    total_layers = 0
    rendered = 0
    for index, component in enumerate(components):
        source = component.get("source", {})
        definition_name = source.get("definition_file", "")
        if not definition_name:
            continue
        definition = Path(definition_name)
        if not definition.is_file():
            warnings.append(f"Instrument definition missing: {definition_name}")
            continue
        try:
            image, count = _paint_layers(
                definition, aircraft,
                int(round(component.get("width", 128))),
                int(round(component.get("height", 128))),
                warnings,
            )
            image_path = cache_dir / f"instrument-{index:04d}.svg"
            image.save_svg(image_path)
            updates[index] = {
                "preview_image": image_path.resolve().as_uri(),
                "render_status": "Rendered XML texture/text layer stack",
                "layer_count": count,
            }
            total_layers += count
            rendered += 1
        except Exception as exc:
            warnings.append(f"Could not render {component.get('name', 'instrument')}: {exc}")

    manifest = {
        "signature": cache_signature,
        "width": panel_w,
        "height": panel_h,
        "background_path": str(cache_dir / "panel-background.svg") if background_url else "",
        "updates": [
            {
                "index": index,
                "path": (Path(update["preview_image"].removeprefix("file://")).resolve()),
                "layer_count": update.get("layer_count", 0),
            }
            for index, update in updates.items()
        ],
        "warnings": list(dict.fromkeys(warnings)),
        "total_layers": total_layers,
    }
    manifest["updates"] = [
        {**item, "path": str(item["path"])} for item in manifest["updates"]
    ]
    tmp_manifest = manifest_path.with_suffix(".tmp")
    tmp_manifest.write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    tmp_manifest.replace(manifest_path)

    return {
        "background_url": background_url,
        "width": panel_w,
        "height": panel_h,
        "component_updates": updates,
        "warnings": list(dict.fromkeys(warnings)),
        "rendered_instruments": rendered,
        "total_layers": total_layers,
        "cache_dir": str(cache_dir),
        "cache_hit": False,
    }


def render_instrument_definition(definition_path: str, asset_context_dir: str,
                                 preview_size: int = 180):
    """Render one XML instrument definition for the instrument catalogue."""
    definition = Path(definition_path).expanduser().resolve()
    context = Path(asset_context_dir).expanduser().resolve()
    if not definition.is_file():
        raise FileNotFoundError(definition)
    fingerprint = f"{definition}:{definition.stat().st_mtime_ns}:{definition.stat().st_size}:{preview_size}"
    cache_key = hashlib.sha256(fingerprint.encode()).hexdigest()[:18]
    out = Path.home() / ".cache" / "panel-studio" / "catalog" / f"{cache_key}.svg"
    metadata_path = out.with_suffix(".json")
    if out.is_file() and metadata_path.is_file():
        try:
            cached = json.loads(metadata_path.read_text(encoding="utf-8"))
            if cached.get("fingerprint") == fingerprint:
                return {
                    "preview_url": out.resolve().as_uri(),
                    "width": int(cached["width"]),
                    "height": int(cached["height"]),
                    "layer_count": int(cached["layer_count"]),
                    "warnings": list(cached.get("warnings", [])),
                    "render_status": "Loaded from artwork cache",
                    "cache_hit": True,
                }
        except (OSError, ValueError, TypeError, KeyError, json.JSONDecodeError):
            pass

    root = ET.parse(definition).getroot()
    base_w = int(_read_number(root, "w-base", 128))
    base_h = int(_read_number(root, "h-base", 128))
    warnings = []
    image, layer_count = _paint_layers(
        definition, context, max(1, min(base_w, 2048)), max(1, min(base_h, 2048)), warnings
    )
    scale = min(1.0, preview_size / max(image.width, image.height))
    preview = image.resize(max(1, int(image.width * scale)), max(1, int(image.height * scale)))
    out.parent.mkdir(parents=True, exist_ok=True)
    preview.save_svg(out)
    metadata = {
        "fingerprint": fingerprint, "width": base_w, "height": base_h,
        "layer_count": layer_count, "warnings": list(dict.fromkeys(warnings)),
    }
    tmp = metadata_path.with_suffix(".tmp")
    tmp.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    tmp.replace(metadata_path)
    return {
        "preview_url": out.resolve().as_uri(),
        "width": base_w,
        "height": base_h,
        "layer_count": layer_count,
        "warnings": list(dict.fromkeys(warnings)),
        "render_status": "Rendered" if layer_count else "No supported layers",
        "cache_hit": False,
    }
