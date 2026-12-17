import tempfile
from pathlib import Path
from backend.psir import AircraftProject, Component


def test_project_roundtrip_preserves_component_state():
    project = AircraftProject(name="Test Panel", aircraft_id="c172p", variant="Training")
    project.components.append(Component(
        name="Airspeed", family="flight instrument", x=123, y=87, width=190,
        properties={"unit": "kt", "property_path": "/instrumentation/airspeed-indicator/indicated-speed-kt"},
        source={"file": "Aircraft/c172p/Models/Interior/Panel.xml"},
    ))
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "project.json"
        project.save(str(path))
        loaded = AircraftProject.load(str(path))
    component = loaded.components[0]
    assert loaded.name == "Test Panel"
    assert loaded.variant == "Training"
    assert component.x == 123
    assert component.properties["unit"] == "kt"
    assert component.source["file"].endswith("Panel.xml")


def test_loads_v01_compatible_document():
    legacy = {
        "id": "legacy", "name": "v0.1 project", "aircraft_id": "test",
        "components": [{"id": "c1", "name": "Old component", "x": 15, "y": 25}]
    }
    loaded = AircraftProject.from_dict(legacy)
    assert loaded.components[0].name == "Old component"
    assert loaded.components[0].properties == {}
