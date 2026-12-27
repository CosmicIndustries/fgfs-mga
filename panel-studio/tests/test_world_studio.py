"""World Studio's local inventory and safe tool dispatch."""
import sys
from pathlib import Path

import pytest

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))

from backend.studios import world


def test_inventory_reads_existing_world_and_orthophoto_structure(tmp_path, monkeypatch):
    repo = tmp_path / "repo"
    for rel in (
        "launcher/src/fgfs-mga",
        "world/audio/world-acoustic-catalog.json",
        "world/scenery/forest_lod.py",
        "world/scenery/osm_forest_adapter.py",
        "launcher/addons/mga-wildlife/README.md",
        "launcher/addons/mga-ambient/README.md",
        "launcher/addons/mga-ambient/tools/build_sounds.py",
    ):
        p = repo / rel
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(
            '{"domains":[{"id":"weather"},{"id":"birds"}],'
            '"current_ambient":{"layers":12,"unique_freesound_ids":29},'
            '"candidate_register":{"total":207,"bed":60,"chorus":79,"event":68,'
            '"rights_status":"Discovery-only; recheck live item licences."},'
            '"acquisition_priorities":["Complete southeastern GA low-altitude audio."]}'
            if rel.endswith("world-acoustic-catalog.json") else "# fixture\\n"
        )
    ortho = tmp_path / "Orthophotos"
    ortho.mkdir()
    (ortho / "1001.png").write_bytes(b"png")
    (ortho / "1002.PNG").write_bytes(b"png2")
    (ortho / "1001.dds").write_bytes(b"dds")
    (ortho / "ignored.txt").write_text("not a tile")
    outside = tmp_path / "outside.png"
    outside.write_bytes(b"not followed")
    try:
        (ortho / "linked.png").symlink_to(outside)
    except OSError:
        pass

    monkeypatch.setattr(world, "_repo_root", lambda: repo)
    monkeypatch.setattr(world, "_fg_home", lambda: tmp_path / ".fgfs")
    monkeypatch.setattr(world, "_orthophotos", lambda: ortho)
    monkeypatch.setenv("PATH", "")

    result = world.inspect_world()
    assert result["repo"] == str(repo)
    assert result["tiles"] == {"exists": True, "png": 2, "dds": 1, "bytes": 10}
    assert "world/scenery/forest_lod.py" in result["world_components"]
    assert result["wildlife"]["status"] == "present"
    assert result["ambient"]["status"] == "present"
    assert result["osm2city"]["status"] == "native FlightGear/TerraSync integration"
    assert result["audio_catalog"]["domains"] == 2
    assert result["audio_catalog"]["layers"] == 12
    assert result["audio_catalog"]["unique_ids"] == 29
    assert result["audio_catalog"]["candidate_total"] == 207
    assert result["audio_catalog"]["candidate_bed"] == 60
    assert result["audio_catalog"]["candidate_chorus"] == 79
    assert result["audio_catalog"]["candidate_event"] == 68


def test_tool_dispatch_uses_an_explicit_allowlist(tmp_path, monkeypatch):
    tool = tmp_path / "photo-tool"
    tool.write_text("#!/bin/sh\necho staged-photo-data\n")
    tool.chmod(0o755)
    monkeypatch.setattr(world, "_repo_root", lambda: tmp_path)
    monkeypatch.setattr(world, "_tool_path", lambda _name, _root: tool)

    result = world.run_tool("dds-stage")
    assert result["ok"]
    assert result["exit_code"] == 0
    assert "staged-photo-data" in result["output"]
    with pytest.raises(ValueError, match="unknown World Studio action"):
        world.run_tool("rm-all")


def test_missing_tool_does_not_fall_back_to_shell(tmp_path, monkeypatch):
    monkeypatch.setattr(world, "_repo_root", lambda: tmp_path)
    monkeypatch.setattr(world, "_tool_path", lambda _name, _root: None)
    with pytest.raises(FileNotFoundError):
        world.run_tool("dds-stage")


def test_offline_mode_blocks_external_photoscenery_launcher(monkeypatch):
    def forbidden(*args, **kwargs):
        raise AssertionError("offline mode must not launch an external fetcher")
    monkeypatch.setattr(world.subprocess, "Popen", forbidden)
    result = world.launch_photoscenery_generator(offline=True)
    assert result["ok"] is False
    assert "Offline mode" in result["message"]


def test_executable_architecture_is_checked_before_launch(tmp_path):
    arm_binary = tmp_path / "native-arm64"
    x86_binary = tmp_path / "native-x86_64"

    def write_elf(path, machine_id):
        header = bytearray(64)
        header[:4] = bytes((127,)) + b"ELF"
        header[4] = 2
        header[5] = 1
        header[18:20] = machine_id.to_bytes(2, "little")
        path.write_bytes(header)
        path.chmod(0o755)

    write_elf(arm_binary, 183)
    write_elf(x86_binary, 62)
    assert world._native_executable(str(arm_binary), "aarch64")
    assert not world._native_executable(str(x86_binary), "aarch64")
    assert world._native_executable(str(x86_binary), "x86_64")
    assert not world._native_executable(str(arm_binary), "x86_64")
    shell_wrapper = tmp_path / "shell-wrapper"
    shell_wrapper.write_text("#!/bin/sh\\necho wrapper\\n")
    shell_wrapper.chmod(0o755)
    assert not world._native_executable(str(shell_wrapper), "x86_64")


def test_season_patch_receives_configured_fg_root(tmp_path, monkeypatch):
    tool = tmp_path / "season-fix"
    tool.write_text("#!/bin/sh\nprintf '%s\\n' \"$@\"\n")
    tool.chmod(0o755)
    monkeypatch.setattr(world, "_repo_root", lambda: tmp_path)
    monkeypatch.setattr(world, "_tool_path", lambda _name, _root: tool)

    fg_root = tmp_path / "custom-fgdata"
    result = world.run_tool("season-fix", str(fg_root))
    assert result["ok"]
    assert str(fg_root) in result["output"]

def test_photoscenery_source_requires_python_315_for_script_entrypoint(tmp_path, monkeypatch):
    script = tmp_path / "util-paisagem"
    script.write_text("#!/usr/bin/env python3\\n")
    script.chmod(0o755)
    monkeypatch.setattr(world, "_native_executable", lambda _path, _machine: True)
    monkeypatch.setattr(world, "_python_interpreter", lambda _path: "/usr/bin/python3")
    monkeypatch.setattr(world, "_python_version_at_least", lambda _python, required: required == (3, 15))
    assert world._photoscenery_compatible(str(script), "aarch64")
    monkeypatch.setattr(world, "_python_version_at_least", lambda _python, required: False)
    assert not world._photoscenery_compatible(str(script), "aarch64")


def test_python_version_parser_uses_interpreter_version_only(monkeypatch):
    from types import SimpleNamespace

    monkeypatch.setattr(world.subprocess, "run", lambda *args, **kwargs: SimpleNamespace(
        returncode=0, stdout="Python 3.15.0\\n"
    ))
    assert world._python_version_at_least("/usr/bin/python3", (3, 15))
    monkeypatch.setattr(world.subprocess, "run", lambda *args, **kwargs: SimpleNamespace(
        returncode=0, stdout="Python 3.14.9\\n"
    ))
    assert not world._python_version_at_least("/usr/bin/python3", (3, 15))

def test_inventory_detects_installed_addons_without_source_checkout(tmp_path, monkeypatch):
    home = tmp_path / "home" / ".fgfs"
    (home / "FlightGear-2024.1-Addons-MGA" / "mga-wildlife").mkdir(parents=True)
    (home / "FlightGear-2024.1-Addons-MGA" / "mga-ambient").mkdir(parents=True)
    monkeypatch.setattr(world, "_repo_root", lambda: None)
    monkeypatch.setattr(world, "_fg_home", lambda: home)
    monkeypatch.setattr(world, "_orthophotos", lambda: home / "Scenery-Addons" / "Orthophotos")
    monkeypatch.setenv("PATH", "")

    result = world.inspect_world()
    assert result["repo"] == ""
    assert result["wildlife"]["status"] == "present"
    assert result["ambient"]["status"] == "present"
    assert result["wildlife"]["location"].endswith("/mga-wildlife")
    assert result["ambient"]["location"].endswith("/mga-ambient")
