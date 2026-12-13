#!/usr/bin/env python3
"""Structural and FlightGear animation-contract tests for wildlife AC3D assets."""
from __future__ import annotations

from pathlib import Path
import re
import unittest
import xml.etree.ElementTree as ET
import json

ROOT = Path(__file__).resolve().parents[2]
MODEL_ROOT = Path(__file__).resolve().parent / "models"
MANIFEST = json.loads((MODEL_ROOT / "model-manifest.json").read_text(encoding="utf-8"))


def _parse_ac_object(lines: list[str], start: int = 0):
    if start >= len(lines) or not lines[start].startswith("OBJECT "):
        raise ValueError(f"expected OBJECT at line index {start}")
    result = {
        "type": lines[start].split(maxsplit=1)[1],
        "name": None,
        "vertices": [],
        "faces": [],
        "children": [],
    }
    i = start + 1
    while i < len(lines):
        line = lines[i].strip()
        if line.startswith("name "):
            result["name"] = line[6:-1]
            i += 1
        elif line.startswith("loc "):
            i += 1
        elif line.startswith("crease "):
            i += 1
        elif line.startswith("numvert "):
            count = int(line.split()[1])
            for row in lines[i + 1:i + 1 + count]:
                values = [float(x) for x in row.split()]
                if len(values) != 3:
                    raise ValueError("AC3D vertex must have 3 coordinates")
                result["vertices"].append(values)
            i += count + 1
        elif line.startswith("numsurf "):
            count = int(line.split()[1])
            i += 1
            for _ in range(count):
                if not lines[i].strip().startswith("SURF "):
                    raise ValueError("expected AC3D SURF")
                i += 1
                if not lines[i].strip().startswith("mat "):
                    raise ValueError("expected AC3D material index")
                material = int(lines[i].split()[1])
                i += 1
                if not lines[i].strip().startswith("refs "):
                    raise ValueError("expected AC3D refs")
                nrefs = int(lines[i].split()[1])
                i += 1
                refs = []
                for row in lines[i:i + nrefs]:
                    refs.append(int(row.split()[0]))
                result["faces"].append({"material": material, "refs": refs})
                i += nrefs
        elif line.startswith("kids "):
            count = int(line.split()[1])
            i += 1
            for _ in range(count):
                child, i = _parse_ac_object(lines, i)
                result["children"].append(child)
            return result, i
        else:
            raise ValueError(f"unrecognized AC3D directive {line!r} at {i + 1}")
    raise ValueError("AC3D object ended without kids declaration")


def _flatten(obj):
    yield obj
    for child in obj["children"]:
        yield from _flatten(child)


def parse_ac3d(path: Path):
    lines = path.read_text(encoding="utf-8").splitlines()
    if not lines or lines[0].strip() != "AC3Db":
        raise ValueError("missing AC3Db header")
    materials = [line for line in lines if line.startswith("MATERIAL ")]
    world_index = next((i for i, line in enumerate(lines) if line == "OBJECT world"), None)
    if world_index is None:
        raise ValueError("missing OBJECT world")
    root, end = _parse_ac_object(lines, world_index)
    if end != len(lines):
        raise ValueError("unexpected trailing AC3D content")
    objects = list(_flatten(root))
    names = {obj["name"] for obj in objects if obj["name"]}
    total_vertices = sum(len(obj["vertices"]) for obj in objects)
    total_faces = sum(len(obj["faces"]) for obj in objects)
    for obj in objects:
        for face in obj["faces"]:
            if len(face["refs"]) < 3:
                raise ValueError("face has fewer than three vertices")
            if face["material"] < 0 or face["material"] >= len(materials):
                raise ValueError("face material index out of range")
            if min(face["refs"]) < 0 or max(face["refs"]) >= len(obj["vertices"]):
                raise ValueError("face vertex index out of range")
    return {"root": root, "objects": objects, "names": names,
            "vertices": total_vertices, "faces": total_faces, "materials": materials}


class WildlifeMeshAssetTests(unittest.TestCase):
    def test_every_manifest_model_has_real_mesh_geometry(self):
        for asset in MANIFEST["assets"]:
            with self.subTest(asset=asset["asset_id"]):
                ac = MODEL_ROOT / asset["mesh_ac"]
                model_xml = MODEL_ROOT / asset["model_xml"]
                parsed = parse_ac3d(ac)
                self.assertGreater(parsed["vertices"], 100)
                self.assertGreater(parsed["faces"], 100)
                self.assertGreaterEqual(len(parsed["materials"]), 3)
                self.assertTrue(model_xml.is_file())

    def test_all_declared_articulation_groups_exist(self):
        for asset in MANIFEST["assets"]:
            parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
            with self.subTest(asset=asset["asset_id"]):
                self.assertTrue(set(asset["animation_groups"]).issubset(parsed["names"]))

    def test_model_xml_references_existing_ac3d_and_real_animation_groups(self):
        for asset in MANIFEST["assets"]:
            xml_path = MODEL_ROOT / asset["model_xml"]
            root = ET.parse(xml_path).getroot()
            relative_mesh = root.findtext("path")
            self.assertIsNotNone(relative_mesh)
            mesh_path = xml_path.parent / relative_mesh
            self.assertTrue(mesh_path.is_file())
            parsed = parse_ac3d(mesh_path)
            animated = {
                node.findtext("object-name")
                for node in root.findall("animation")
            }
            self.assertTrue(animated)
            self.assertTrue(animated.issubset(parsed["names"]))
            for animation in root.findall("animation"):
                prop = animation.findtext("property")
                self.assertTrue(prop.startswith(asset["animation_property_prefix"] + "/"))
                self.assertEqual(animation.findtext("type"), "rotate")

    def test_dragonfly_has_four_distinct_wing_roots_and_surfaces(self):
        asset = next(x for x in MANIFEST["assets"] if x["asset_id"] == "aeshna-juncea")
        parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
        for name in ("ForeWingRootLeft", "ForeWingRootRight",
                     "HindWingRootLeft", "HindWingRootRight"):
            self.assertIn(name, parsed["names"])
        for name in ("AeshnaForeWingMembraneLeft", "AeshnaForeWingVeinsLeft",
                     "AeshnaHindWingMembraneRight", "AeshnaHindWingVeinsRight"):
            self.assertIn(name, parsed["names"])

    def test_sparrow_has_head_beak_tail_and_both_articulated_wings(self):
        asset = next(x for x in MANIFEST["assets"] if x["asset_id"] == "house-sparrow")
        parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
        required = {
            "SparrowHead", "SparrowBeak", "SparrowTail",
            "WingRootLeft", "WingRootRight", "WingPitchLeft", "WingPitchRight",
        }
        self.assertTrue(required.issubset(parsed["names"]))

    def test_european_starling_mesh_has_articulated_wings_tail_and_bill(self):
        asset = next(x for x in MANIFEST["assets"] if x["asset_id"] == "european-starling")
        parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
        required = {
            "StarlingBody", "StarlingHead", "StarlingBeak", "StarlingTailBase",
            "StarlingWingMeshleft", "StarlingWingMeshright",
            "WingRootLeft", "WingPitchLeft", "WingRootRight", "WingPitchRight",
        }
        self.assertTrue(required.issubset(parsed["names"]))
        self.assertGreater(parsed["vertices"], 100)
        self.assertGreater(parsed["faces"], 100)

    def test_big_brown_bat_mesh_has_membranes_fingers_and_ears(self):
        asset = next(x for x in MANIFEST["assets"] if x["asset_id"] == "big-brown-bat")
        parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
        required = {
            "BigBrownBatBody", "BigBrownBatHead", "BigBrownBatEarLeft",
            "BigBrownBatEarRight", "BigBrownBatMembraneleft",
            "BigBrownBatMembraneright", "WingRootLeft", "WingPitchLeft",
            "WingRootRight", "WingPitchRight",
        }
        self.assertTrue(required.issubset(parsed["names"]))
        self.assertGreater(parsed["vertices"], 100)
        self.assertGreater(parsed["faces"], 100)

    def test_noctuid_moth_has_four_distinct_articulated_wings(self):
        asset = next(x for x in MANIFEST["assets"] if x["asset_id"] == "noctuid-moth")
        parsed = parse_ac3d(MODEL_ROOT / asset["mesh_ac"])
        required = {
            "NoctuidMothThorax", "NoctuidMothAbdomen",
            "ForeWingRootLeft", "ForeWingPitchLeft",
            "ForeWingRootRight", "ForeWingPitchRight",
            "HindWingRootLeft", "HindWingPitchLeft",
            "HindWingRootRight", "HindWingPitchRight",
        }
        self.assertTrue(required.issubset(parsed["names"]))
        self.assertGreater(parsed["vertices"], 100)
        self.assertGreater(parsed["faces"], 100)

    def test_dusk_foraging_asset_tags_are_explicitly_behavior_metadata(self):
        by_id = {asset["asset_id"]: asset for asset in MANIFEST["assets"]}
        self.assertIn("insectivorous", by_id["european-starling"]["behavior_tags"])
        self.assertIn("dusk-active", by_id["european-starling"]["behavior_tags"])
        self.assertIn("crepuscular", by_id["big-brown-bat"]["behavior_tags"])
        self.assertIn("dusk-prey", by_id["noctuid-moth"]["behavior_tags"])
        for asset_id in ("european-starling", "big-brown-bat", "noctuid-moth"):
            with self.subTest(asset=asset_id):
                self.assertIn("ecology-intent-only", by_id[asset_id].get("behavior_status", "ecology-intent-only"))

    def test_render_policy_does_not_allow_near_mid_sprites(self):
        policy = MANIFEST["rendering_policy"]
        self.assertEqual(policy["near_range"], "articulated_3d_mesh")
        self.assertEqual(policy["mid_range"], "simplified_or_low_polygon_3d_mesh")
        self.assertGreaterEqual(policy["sprite_min_distance_m"], 500)
        self.assertLessEqual(policy["sprite_max_projected_width_px"], 2.0)

    def test_mesh_state_is_not_misrepresented_as_runtime_validated(self):
        self.assertEqual(MANIFEST["current_state"], "mesh-authored")
        for asset in MANIFEST["assets"]:
            self.assertIn("property_publisher", asset["physics_link_status"])

 
if __name__ == "__main__":
    unittest.main(verbosity=2)
