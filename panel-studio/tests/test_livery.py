from __future__ import annotations

import hashlib
from pathlib import Path

import pytest
from PIL import Image
from PySide6.QtGui import QGuiApplication

from backend.livery import render_livery, DEFAULT_Y_OFFSET


@pytest.fixture(scope="module", autouse=True)
def qt_app():
    app = QGuiApplication.instance()
    if app is None:
        app = QGuiApplication([])
    return app


def test_livery_render_writes_png_and_two_path_svg_without_mutating_source(tmp_path):
    source = tmp_path / "source-livery.png"
    image = Image.new("RGBA", (2048, 2048), (226, 226, 226, 255))
    # Two wide purple stripe zones; the renderer must not erase these as lettering.
    from PIL import ImageDraw
    draw = ImageDraw.Draw(image)
    draw.rectangle((1100, 540, 1370, 568), fill=(80, 56, 135, 255))
    draw.rectangle((640, 1120, 910, 1170), fill=(80, 56, 135, 255))
    image.save(source)
    original_hash = hashlib.sha256(source.read_bytes()).hexdigest()

    preview = tmp_path / "preview.png"
    svg = tmp_path / "call-sign.svg"
    result = render_livery(
        source, preview, svg,
        call_sign="N0MGA",
        y_offset=-8,
        font_size=32,
        color="#42337E",
    )

    assert preview.is_file()
    assert svg.is_file()
    with Image.open(preview) as rendered:
        assert rendered.size == (2048, 2048)
        assert rendered.mode == "RGBA"
        rendered.verify()
    svg_text = svg.read_text(encoding="utf-8")
    assert "<path" in svg_text
    assert result["vector_layers"] == 2
    assert result["y_offset"] == -8  # Explicit per-call override must be preserved.
    assert result["call_sign"] == "N0MGA"
    assert hashlib.sha256(source.read_bytes()).hexdigest() == original_hash


def test_livery_rejects_invalid_call_sign(tmp_path):
    source = tmp_path / "source.png"
    Image.new("RGBA", (2048, 2048), "white").save(source)
    with pytest.raises(ValueError):
        render_livery(source, tmp_path / "out.png", tmp_path / "out.svg", "BAD REG!")


def test_default_livery_offset_raises_registration_eight_pixels(tmp_path):
    assert DEFAULT_Y_OFFSET == -16
    source = tmp_path / "clean-texture.png"
    Image.new("RGBA", (2048, 2048), (245, 245, 245, 255)).save(source)

    outputs = {}
    for offset in (-8, DEFAULT_Y_OFFSET):
        png = tmp_path / f"offset-{offset}.png"
        svg = tmp_path / f"offset-{offset}.svg"
        render_livery(source, png, svg, y_offset=offset)
        with Image.open(png) as rendered:
            rgb = rendered.convert("RGB")
            purple_y = []
            for y in range(540, 670):
                for x in range(1120, 1360):
                    red, green, blue = rgb.getpixel((x, y))
                    if blue - red > 24 and blue - green > 20 and red < 175 and green < 160:
                        purple_y.append(y)
            outputs[offset] = min(purple_y)

    assert outputs[-16] == outputs[-8] - 8
