"""Flight Asset Foundry integration for Panel Studio.

The Foundry remains the canonical asset processor. This adapter sends a rendered,
static FlightGear instrument composition to its public pipeline, then discovers
and validates editable SVG masters from the Foundry export library.
"""
from __future__ import annotations

import hashlib
import json
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
from pathlib import Path


def foundry_available() -> bool:
    try:
        from asset_foundry.processor import process_asset  # noqa: F401
        from asset_foundry.models import Asset  # noqa: F401
        return True
    except Exception:
        return False


def default_export_root(project_folder: str | Path | None = None) -> Path:
    """Project-local export root, falling back to the user's global Foundry library."""
    if project_folder:
        folder = Path(project_folder).expanduser().resolve()
        return folder / "AssetFoundry" / "exports"
    return Path.home() / ".local" / "share" / "FlightGear" / "AssetFoundry" / "exports"


def scan_foundry_libraries(output_roots) -> list[dict]:
    """Merge validated project-local and global Foundry masters without duplicates."""
    records = []
    seen = set()
    for root in output_roots:
        if not root:
            continue
        for item in scan_foundry_library(str(root)):
            key = str(Path(item["path"]).resolve())
            if key not in seen:
                seen.add(key)
                records.append(item)
    records.sort(key=lambda item: (item.get("name", "").casefold(), item.get("path", "")))
    return records


def _slug(value: str) -> str:
    value = re.sub(r"[^A-Za-z0-9._-]+", "-", str(value)).strip("-._")
    return value[:72] or "instrument"


def _xml_dimension(root, tag: str, default: int) -> int:
    node = next((n for n in list(root) if n.tag.rsplit("}", 1)[-1].lower() == tag), None)
    try:
        return max(1, min(2048, int(float((node.text or "").strip())))) if node is not None else default
    except (TypeError, ValueError):
        return default


def vectorize_instrument_definition(
    definition_path: str,
    aircraft_dir: str,
    instrument_name: str,
    output_root: str | None = None,
) -> dict:
    """Render a FlightGear XML instrument and create a Foundry VTracer SVG master.

    This is an explicit, user-invoked approximation. The source XML and original
    aircraft textures are read-only and are never overwritten.
    """
    if not foundry_available():
        raise RuntimeError("FlightGear Asset Foundry is not installed in this Python environment.")

    from asset_foundry.classify import inspect_file
    from asset_foundry.processor import process_asset, validate_svg
    from .fg_renderer import _paint_layers

    definition = Path(definition_path).expanduser().resolve()
    aircraft = Path(aircraft_dir).expanduser().resolve()
    if not definition.is_file():
        raise FileNotFoundError(definition)
    try:
        definition.relative_to(aircraft)
    except ValueError:
        # Shared FlightGear instruments may live under FG_ROOT; those are still
        # legitimate definitions. Path traversal is not used for asset resolution.
        pass

    root = ET.parse(definition).getroot()
    width = _xml_dimension(root, "w-base", 256)
    height = _xml_dimension(root, "h-base", 256)
    warnings: list[str] = []
    raster, layer_count = _paint_layers(definition, aircraft, width, height, warnings)

    fingerprint = hashlib.sha256(
        f"{definition}:{definition.stat().st_mtime_ns}:{definition.stat().st_size}".encode()
    ).hexdigest()[:16]
    input_dir = Path.home() / ".cache" / "panel-studio" / "foundry-input"
    input_dir.mkdir(parents=True, exist_ok=True)
    input_png = input_dir / f"{_slug(instrument_name)}-{fingerprint}.png"
    raster.save_png(input_png)

    asset = inspect_file(input_png)
    # The Foundry's conservative auto-classifier keeps gauges raster. This is a
    # deliberate VTracer override initiated by the user from the selected gauge.
    asset.kind = "cockpit_instrument"
    asset.name = f"{_slug(instrument_name)}.png"
    destination_root = Path(output_root).expanduser().resolve() if output_root else default_export_root()
    destination_root.mkdir(parents=True, exist_ok=True)
    result = process_asset(
        asset,
        destination_root,
        profile_name="cockpit_instrument",
        vector_mode="vtracer",
        resize=False,
    )

    svg_path = Path(result.output).resolve()
    qa = validate_svg(svg_path)
    if not qa.get("valid") or qa.get("path_count", 0) < 1:
        raise RuntimeError("Foundry output did not contain editable SVG vector paths.")

    manifest_path = Path(str(svg_path) + ".manifest.json")
    manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.is_file() else {}
    return {
        "svg_path": str(svg_path),
        "svg_url": svg_path.as_uri(),
        "manifest_path": str(manifest_path),
        "input_raster": str(input_png),
        "path_count": int(qa["path_count"]),
        "element_count": int(qa["element_count"]),
        "layer_count": int(layer_count),
        "width": width,
        "height": height,
        "method": str(result.message or manifest.get("method", "vtracer")),
        "source_sha256": manifest.get("source_sha256", ""),
        "output_sha256": manifest.get("output_sha256", ""),
        "warnings": list(dict.fromkeys(warnings)),
        "vectorized": bool(manifest.get("qa", {}).get("vectorized", False)),
    }


def scan_foundry_library(output_root: str | None = None) -> list[dict]:
    """Return validated true-vector SVGs created by Foundry, not embedded-raster SVGs."""
    from asset_foundry.processor import validate_svg

    root = Path(output_root).expanduser().resolve() if output_root else default_export_root()
    if not root.is_dir():
        return []
    records = []
    for manifest_path in sorted(root.rglob("*.svg.manifest.json")):
        try:
            manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
            svg_path = Path(manifest.get("output", "")).expanduser().resolve()
            if not svg_path.is_file() or svg_path.suffix.lower() != ".svg":
                continue
            qa = validate_svg(svg_path)
            has_vector_paths = int(qa.get("path_count", 0)) > 0
            native_master = manifest.get("method") == "validated-copy" and has_vector_paths
            if not manifest.get("qa", {}).get("vectorized", False) and not native_master:
                continue
            if not qa.get("valid") or not has_vector_paths:
                continue
            records.append({
                "id": str(svg_path),
                "name": svg_path.stem,
                "kind": manifest.get("kind", "vector"),
                "method": manifest.get("method", "unknown"),
                "source": manifest.get("source", ""),
                "path": str(svg_path),
                "url": svg_path.as_uri(),
                "pathCount": int(qa.get("path_count", 0)),
                "outputHash": manifest.get("output_sha256", ""),
                "manifest": str(manifest_path),
            })
        except (OSError, ValueError, TypeError, json.JSONDecodeError):
            continue
    return records


def launch_foundry(output_root: str | Path | None = None) -> bool:
    if not foundry_available():
        return False
    env = os.environ.copy()
    if output_root:
        target = Path(output_root).expanduser().resolve()
        target.mkdir(parents=True, exist_ok=True)
        env["FLIGHT_ASSET_FOUNDRY_OUTPUT"] = str(target)
    subprocess.Popen(
        [sys.executable, "-m", "asset_foundry"],
        stdin=subprocess.DEVNULL,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        env=env,
        start_new_session=True,
    )
    return True
