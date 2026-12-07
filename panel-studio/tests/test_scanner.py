from pathlib import Path
from backend.scanner import scan_aircraft


def test_scanner_indexes_aircraft_and_cockpit_files(tmp_path):
    aircraft = tmp_path / "c172p"
    (aircraft / "Models" / "Interior").mkdir(parents=True)
    (aircraft / "Systems").mkdir()
    (aircraft / "Models" / "Interior" / "Panel.xml").write_text("<PropertyList/>", encoding="utf-8")
    (aircraft / "Systems" / "electrical.xml").write_text("<PropertyList/>", encoding="utf-8")
    (aircraft / "Systems" / "logic.nas").write_text("# test", encoding="utf-8")
    result = scan_aircraft(str(tmp_path))
    assert len(result) == 1
    assert result[0]["folderName"] == "c172p"
    assert result[0]["fileCount"] == 3
    assert any(item["path"].endswith("Panel.xml") for item in result[0]["cockpitFiles"])
    assert any(item["path"].endswith("electrical.xml") for item in result[0]["files"])
