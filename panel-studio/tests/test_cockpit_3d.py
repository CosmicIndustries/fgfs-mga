import xml.etree.ElementTree as ET

from backend.cockpit_3d import (
    _evaluate_condition_node,
    _merge_model_tree,
    _model_condition_state,
    discover_model_profiles,
    _cockpit_mesh_exclusion,
)


def test_indexed_model_override_preserves_inherited_path_and_marks_inactive(tmp_path):
    base = tmp_path / "base.xml"
    variant = tmp_path / "variant.xml"
    base.write_text("""<PropertyList>
      <model><name>ASI</name><path>Instruments/ASI.xml</path></model>
      <model><name>G5</name><path>Instruments/G5.xml</path>
        <offsets><x-m>-1.7</x-m><y-m>0.2</y-m><z-m>0.3</z-m></offsets>
      </model>
    </PropertyList>""", encoding="utf-8")
    variant.write_text("""<PropertyList include="base.xml">
      <model n="0"><condition><false/></condition></model>
      <model n="1"><condition><false/></condition></model>
    </PropertyList>""", encoding="utf-8")

    merged = _merge_model_tree(variant)
    models = [node for node in list(merged) if node.tag == "model"]

    assert len(models) == 2
    assert models[0].findtext("name") == "ASI"
    assert models[0].findtext("path") == "Instruments/ASI.xml"
    assert models[1].findtext("name") == "G5"
    assert models[1].findtext("path") == "Instruments/G5.xml"
    assert _model_condition_state(models[0], {}) is False
    assert _model_condition_state(models[1], {}) is False


def test_indexed_model_override_merges_partial_offsets(tmp_path):
    base = tmp_path / "base.xml"
    variant = tmp_path / "variant.xml"
    base.write_text("""<PropertyList>
      <model><name>Panel</name><path>panel.ac</path>
        <offsets><x-m>1</x-m><y-m>2</y-m><z-m>3</z-m></offsets>
      </model>
    </PropertyList>""", encoding="utf-8")
    variant.write_text("""<PropertyList include="base.xml">
      <model n="0"><offsets><x-m>9</x-m></offsets></model>
    </PropertyList>""", encoding="utf-8")

    model = next(node for node in list(_merge_model_tree(variant)) if node.tag == "model")
    offsets = model.find("offsets")
    assert model.findtext("path") == "panel.ac"
    assert offsets.findtext("x-m") == "9"
    assert offsets.findtext("y-m") == "2"
    assert offsets.findtext("z-m") == "3"


def test_condition_evaluator_handles_equals_and_boolean_composition():
    root = ET.fromstring("""<condition>
      <and>
        <equals><property>options/panel</property><value>HSI Panel</value></equals>
        <not><property>options/garmin196</property></not>
      </and>
    </condition>""")
    assert _evaluate_condition_node(root, {
        "options/panel": "HSI Panel",
        "options/garmin196": "0",
    }) is True
    assert _evaluate_condition_node(root, {
        "options/panel": "Six Pack",
        "options/garmin196": "0",
    }) is False
    assert _evaluate_condition_node(root, {
        "options/panel": "HSI Panel",
    }) is None


def test_model_profile_discovery_skips_direct_ac3d_and_missing_paths(tmp_path):
    aircraft = tmp_path / "Aircraft"
    models = aircraft / "Models"
    models.mkdir(parents=True)
    (models / "valid.xml").write_text("<PropertyList />", encoding="utf-8")
    (models / "mesh.ac").write_text("AC3Db", encoding="utf-8")
    (aircraft / "valid-set.xml").write_text("""<PropertyList><sim>
      <description>Valid XML profile</description><model><path>Models/valid.xml</path></model>
    </sim></PropertyList>""", encoding="utf-8")
    (aircraft / "mesh-set.xml").write_text("""<PropertyList><sim>
      <description>Direct AC3D profile</description><model><path>Models/mesh.ac</path></model>
    </sim></PropertyList>""", encoding="utf-8")
    (aircraft / "missing-set.xml").write_text("""<PropertyList><sim>
      <description>Missing profile</description><model><path>Models/missing.xml</path></model>
    </sim></PropertyList>""", encoding="utf-8")

    profiles = discover_model_profiles(str(aircraft))
    assert [profile["name"] for profile in profiles] == ["Valid XML profile"]


def test_model_geometry_pivot_uses_combined_world_bounds_and_fg_axes(tmp_path, monkeypatch):
    import backend.cockpit_3d as cockpit

    bounds = {
        'one.ac': ([0.0, 0.0, 0.0], [2.0, 2.0, 2.0]),
        'two.ac': ([-1.0, -1.0, -1.0], [1.0, 1.0, 1.0]),
    }

    def fake_export(parts, output, cockpit_only_root=False, texture_overrides=None):
        low, high = bounds[parts[0]['path']]
        return {'bounds_min': low, 'bounds_max': high}

    monkeypatch.setattr(cockpit, 'export_obj', fake_export)
    parts = [
        {'id': 'part-1', 'model_id': 'model-1', 'path': 'one.ac', 'offset': [10, 20, 30]},
        {'id': 'part-2', 'model_id': 'model-1', 'path': 'two.ac', 'offset': [14, 22, 28]},
    ]
    pivot = cockpit._model_geometry_pivots(parts)['model-1']
    assert pivot == [12.5, -29.5, 21.5]


def test_discover_model_profiles_skips_null_geometry_variants(tmp_path):
    aircraft = tmp_path / "c182s"
    models = aircraft / "Models"
    geometry = models / "Geometry"
    geometry.mkdir(parents=True)
    (geometry / "null.ac").write_text("AC3Db", encoding="utf-8")
    (models / "copilot.xml").write_text(
        "<PropertyList><path>Models/Geometry/null.ac</path></PropertyList>",
        encoding="utf-8",
    )
    (models / "cockpit.xml").write_text(
        "<PropertyList><path>Models/Geometry/cockpit.ac</path></PropertyList>",
        encoding="utf-8",
    )
    (models / "Geometry" / "cockpit.ac").write_text("AC3Db", encoding="utf-8")
    (aircraft / "copilot-set.xml").write_text(
        "<PropertyList><sim><description>Copilot View</description><model><path>Models/copilot.xml</path></model></sim></PropertyList>",
        encoding="utf-8",
    )
    (aircraft / "c182s-set.xml").write_text(
        "<PropertyList><sim><description>Main Cockpit</description><model><path>Models/cockpit.xml</path></model></sim></PropertyList>",
        encoding="utf-8",
    )
    profiles = discover_model_profiles(str(aircraft))
    assert [profile["name"] for profile in profiles] == ["Main Cockpit"]


def test_cockpit_camera_frame_ignores_two_vertex_gizmo_axes(tmp_path):
    from backend.cockpit_3d import _cockpit_camera_frame

    obj = tmp_path / "cockpit.obj"
    obj.write_text(
        """g cockpit
v 1 0 -1
v 3 0 -1
v 2 1 1
g PS_model_1_part_1__yoke_axis
v 0 -5 0
v 0 5 0
""",
        encoding="utf-8",
    )
    frame = _cockpit_camera_frame(obj, {"parts": []})
    assert frame["boundsMin"] == [1.0, 0.0, -1.0]
    assert frame["boundsMax"] == [3.0, 1.0, 1.0]
    assert frame["position"][0] < frame["target"][0]
    assert frame["vertexCount"] == 3


def test_cockpit_camera_frame_ignores_unnamed_obj_geometry(tmp_path):
    from backend.cockpit_3d import _cockpit_camera_frame

    obj = tmp_path / "cockpit.obj"
    obj.write_text(
        """v 6 -1 0
v 7 -1 0
v 6 1 0
g PS_root-shell_part-1__panel
v 1 0 -1
v 3 0 -1
v 2 1 1
""",
        encoding="utf-8",
    )
    frame = _cockpit_camera_frame(obj, {"parts": []})
    assert frame["boundsMin"] == [1.0, 0.0, -1.0]
    assert frame["boundsMax"] == [3.0, 1.0, 1.0]


def test_editable_scene_wrappers_apply_model_offset_once_and_localize_pivot(tmp_path):
    from backend.cockpit_3d import _wrap_editable_cockpit_parts

    scene = tmp_path / "Cockpit.qml"
    scene.write_text(
        """import QtQuick3D
Node {
    // Nodes:
    Node {
        Model {
            objectName: "PS_model-1_part-001__Panel"
            source: "meshes/panel.mesh"
        }
    }
}
""",
        encoding="utf-8",
    )
    result = _wrap_editable_cockpit_parts(
        scene,
        {
            "parts": [{
                "id": "part-001", "model_id": "model-1",
                "offset": [-2.0, -0.31, 0.315],
            }],
            "inventory": [{
                "id": "model-1", "pivotPositionFg": [-1.7, 0.1, 0.3],
            }],
        },
    )
    generated = scene.read_text(encoding="utf-8")
    assert result["editablePartCount"] == 1
    assert "property real baseX: -2.000000000" in generated
    assert "property real baseY: -0.310000000" in generated
    assert "property real baseZ: 0.315000000" in generated
    assert "pivot: Qt.vector3d(0.300000000, 0.610000000, -0.415000000)" in generated
    assert "property var transformOverrides: ({})" in generated
    assert "var override = node.transformOverrides[sourceModelId]" in generated
    assert "appBridge.cockpit3dTransformOverrides" not in generated


def test_camera_frame_applies_model_offsets_and_flightgear_axis_mapping(tmp_path):
    from backend.cockpit_3d import _cockpit_camera_frame

    obj = tmp_path / "cockpit.obj"
    obj.write_text(
        """g PS_model-1_part-001__panel
v 1 0 -1
v 3 0 -1
v 2 1 1
""",
        encoding="utf-8",
    )
    graph = {"parts": [{"model_id": "model-1", "offset": [-2.0, -0.31, 0.315]}]}
    frame = _cockpit_camera_frame(obj, graph)
    assert frame["boundsMin"] == [-1.0, -0.31, -0.685]
    assert frame["boundsMax"] == [1.0, 0.69, 1.315]


def test_cockpit_mesh_filter_does_not_apply_pa28_coordinate_box_to_other_aircraft():
    # FlightGear offsets are aircraft-origin-relative; AN-2 cockpit references
    # can be several metres from the origin while still being inside the cabin.
    assert _cockpit_mesh_exclusion("Instrument Panel", "panel.ac", (3.4, 1.8, 2.2)) == ""
    assert _cockpit_mesh_exclusion("LandingLight", "landinglight.ac", (0.0, 0.0, 0.0))



def test_camera_frame_ignores_full_aircraft_root_when_cockpit_submodels_exist(tmp_path):
    from backend.cockpit_3d import _cockpit_camera_frame

    obj = tmp_path / "cockpit.obj"
    obj.write_text(
        """g PS_root-shell_part-001__fuselage
v -10 -2 -8
v 10 -2 -8
v 0 3 8
g PS_model-1_part-002__virtualcockpit
v 1 0 -1
v 3 0 -1
v 2 1 1
""",
        encoding="utf-8",
    )
    frame = _cockpit_camera_frame(obj, {"parts": []})
    assert frame["boundsMin"] == [1.0, 0.0, -1.0]
    assert frame["boundsMax"] == [3.0, 1.0, 1.0]
    assert frame["vertexCount"] == 3
