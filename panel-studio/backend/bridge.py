"""Qt-facing application services. Aircraft source access is strictly read-only."""
from copy import deepcopy
from pathlib import Path
import os
import re
import hashlib
import xml.etree.ElementTree as ET

from PySide6.QtCore import QObject, Signal, Slot, Property, QUrl, QRunnable, QThreadPool

from .scanner import discover_roots, scan_aircraft
from .panel_importer import discover_panels, import_panel, find_3d_cockpit_sources
from .fg_renderer import render_panel_assets, render_instrument_definition
from .catalog import build_instrument_catalog
from .psir import AircraftProject, Component
from .foundry_integration import (
    foundry_available, scan_foundry_library, vectorize_instrument_definition, launch_foundry,
)
from .system_graph import build_system_graph
from .trainer import build_trainer_instruments
from .telemetry import FlightGearTelemetry
from .cockpit_3d import discover_model_profiles, build_cockpit_model_graph, render_cockpit_preview
from .livery import (
    find_mga_livery, render_livery, export_livery, backup_and_apply_to_aircraft,
    DEFAULT_CALL_SIGN, TEXT_COLOR,
)


class _PanelRenderSignals(QObject):
    finished = Signal(int, object)
    failed = Signal(int, str)


class _PanelRenderTask(QRunnable):
    """Render FlightGear panel artwork away from the GUI thread."""

    def __init__(self, generation: int, panel_path: str, aircraft_path: str, components: list):
        super().__init__()
        self.generation = generation
        self.panel_path = panel_path
        self.aircraft_path = aircraft_path
        self.components = components
        self.signals = _PanelRenderSignals()

    def run(self):
        try:
            result = render_panel_assets(self.panel_path, self.aircraft_path, self.components)
            self.signals.finished.emit(self.generation, result)
        except Exception as exc:
            self.signals.failed.emit(self.generation, str(exc))


class _Cockpit3DSignals(QObject):
    finished = Signal(int, object)
    failed = Signal(int, str)


class _Cockpit3DTask(QRunnable):
    """Resolve FlightGear model XML and render the cockpit away from the UI thread."""

    def __init__(self, generation: int, profile: dict, aircraft_path: str, fg_root: str):
        super().__init__()
        self.generation = generation
        self.profile = deepcopy(profile)
        self.aircraft_path = aircraft_path
        self.fg_root = fg_root
        self.signals = _Cockpit3DSignals()

    def run(self):
        try:
            graph = build_cockpit_model_graph(self.profile, self.aircraft_path, self.fg_root)
            preview = render_cockpit_preview(graph)
            self.signals.finished.emit(self.generation, {"graph": graph, "preview": preview})
        except Exception as exc:
            self.signals.failed.emit(self.generation, str(exc))


class AppBridge(QObject):
    aircraftChanged = Signal()
    projectChanged = Signal()
    statusChanged = Signal()
    sourceFilesChanged = Signal()
    sourcePreviewChanged = Signal()
    selectedComponentChanged = Signal()
    dirtyChanged = Signal()
    panelOptionsChanged = Signal()
    importSummaryChanged = Signal()
    catalogChanged = Signal()
    catalogSelectionChanged = Signal()
    renderSummaryChanged = Signal()
    trainerChanged = Signal()
    systemGraphChanged = Signal()
    foundryChanged = Signal()
    liveChanged = Signal()
    liveryChanged = Signal()
    panelLoadingChanged = Signal()
    modelProfilesChanged = Signal()
    cockpit3dChanged = Signal()

    def __init__(self, aircraft_root: str):
        super().__init__()
        self._configured_root = aircraft_root
        self._roots = discover_roots(aircraft_root)
        self._aircraft = []
        self._selected_aircraft = None
        self._source_files = []
        self._source_preview_name = "No source selected"
        self._source_preview = "Select a source file to inspect it."
        self._source_summary = "Read-only source inspection"
        self._status = "Ready"
        self._project = AircraftProject()
        self._selected_component_id = ""
        self._undo_stack = []
        self._redo_stack = []
        self._dirty = False
        self._panel_options = []
        self._selected_panel_path = ""
        self._import_summary = "No aircraft cockpit imported."
        self._three_d_sources = []
        self._catalog_items = []
        self._catalog_selection = {}
        self._panel_background_url = ""
        self._panel_width = 1024
        self._panel_height = 768
        self._render_summary = "No artwork rendered yet."
        self._panel_loading = False
        self._panel_generation = 0
        self._panel_pool = QThreadPool(self)
        self._panel_pool.setMaxThreadCount(1)
        self._panel_tasks = {}
        self._model_profiles = []
        self._selected_model_profile_id = ""
        self._selected_model_profile = {}
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = ""
        self._cockpit3d_status = "No 3D cockpit model imported."
        self._cockpit3d_inventory = []
        self._cockpit3d_mesh_summary = ""
        self._cockpit3d_tasks = {}
        self._trainer_instruments = []
        self._system_graph = {"nodes": [], "edges": [], "summary": "Select an aircraft and import cockpit instruments to build the graph.", "unresolved": 0, "files_scanned": 0}
        self._foundry_assets = []
        self._foundry_status = "Flight Asset Foundry unavailable"
        self._vectorization_status = "Select an imported instrument to create an editable SVG master."
        self._live_protocol_path = ""
        self._livery_source_path = ""
        self._livery_preview_url = ""
        self._livery_svg_url = ""
        self._livery_svg_path = ""
        self._livery_call_sign = DEFAULT_CALL_SIGN
        self._livery_y_offset = -16
        self._livery_x_offset = 0
        self._livery_font_size = 32
        self._livery_color = TEXT_COLOR
        self._livery_width = 0
        self._livery_height = 0
        self._livery_status = "Loading MGA PA-28 livery…"
        self._livery_foundry_path = ""
        self._telemetry = FlightGearTelemetry(self, port=5621)
        self._telemetry.changed.connect(self.liveChanged.emit)
        self._refresh_foundry_assets()
        self._refresh_trainer_instruments()
        self.refreshAircraft()
        try:
            self.loadDefaultLivery()
        except Exception as exc:
            self._livery_status = f"MGA livery not loaded · {exc}"
            self.liveryChanged.emit()

    def _set_status(self, message: str):
        self._status = message
        self.statusChanged.emit()

    def _mark_dirty(self):
        if not self._dirty:
            self._dirty = True
            self.dirtyChanged.emit()

    def _snapshot(self):
        self._undo_stack.append(deepcopy(self._project.to_dict()))
        if len(self._undo_stack) > 60:
            self._undo_stack.pop(0)
        self._redo_stack.clear()

    def _restore(self, data: dict):
        self._project = AircraftProject.from_dict(data)
        ids = {component.id for component in self._project.components}
        if self._selected_component_id not in ids:
            self._selected_component_id = ""
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()

    def _components_from_import(self, records):
        components = []
        for record in records:
            components.append(Component(
                kind=record["kind"],
                family=record["family"],
                name=record["name"],
                x=record["x"], y=record["y"],
                width=record["width"], height=record["height"],
                properties=record.get("properties", {}),
                source=record.get("source", {}),
            ))
        return components

    def _load_panel_options(self):
        self._panel_options = []
        self._selected_panel_path = ""
        self._three_d_sources = []
        if not self._selected_aircraft:
            self.panelOptionsChanged.emit()
            self.importSummaryChanged.emit()
            return
        aircraft_path = self._selected_aircraft["path"]
        self._panel_options = discover_panels(aircraft_path)
        self._three_d_sources = find_3d_cockpit_sources(aircraft_path)
        self.panelOptionsChanged.emit()

    @Property("QVariantList", notify=aircraftChanged)
    def aircraft(self):
        return self._aircraft

    @Property("QVariantList", notify=sourceFilesChanged)
    def sourceFiles(self):
        return self._source_files

    @Property("QVariantList", notify=panelOptionsChanged)
    def panelOptions(self):
        return self._panel_options

    @Property("QVariantList", notify=catalogChanged)
    def catalogItems(self):
        return self._catalog_items

    @Property("QVariantMap", notify=catalogSelectionChanged)
    def catalogSelection(self):
        return self._catalog_selection

    @Property(str, notify=renderSummaryChanged)
    def renderSummary(self):
        return self._render_summary

    @Property(bool, notify=panelLoadingChanged)
    def panelLoading(self):
        return self._panel_loading

    @Property("QVariantList", notify=modelProfilesChanged)
    def modelProfiles(self):
        return self._model_profiles

    @Property(str, notify=modelProfilesChanged)
    def selectedModelProfileId(self):
        return self._selected_model_profile_id

    @Property(str, notify=cockpit3dChanged)
    def cockpit3dPreviewUrl(self):
        return self._cockpit3d_preview_url

    @Property(str, notify=cockpit3dChanged)
    def cockpit3dSceneUrl(self):
        return self._cockpit3d_scene_url

    @Property(str, notify=cockpit3dChanged)
    def cockpit3dStatus(self):
        return self._cockpit3d_status

    @Property("QVariantList", notify=cockpit3dChanged)
    def cockpit3dInventory(self):
        return self._cockpit3d_inventory

    @Property(str, notify=cockpit3dChanged)
    def cockpit3dMeshSummary(self):
        return self._cockpit3d_mesh_summary

    @Property(str, notify=renderSummaryChanged)
    def panelBackgroundUrl(self):
        return self._panel_background_url

    @Property(int, notify=renderSummaryChanged)
    def panelWidth(self):
        return self._panel_width

    @Property(int, notify=renderSummaryChanged)
    def panelHeight(self):
        return self._panel_height

    @Property(str, notify=panelOptionsChanged)
    def selectedPanelPath(self):
        return self._selected_panel_path

    @Property(str, notify=importSummaryChanged)
    def importSummary(self):
        return self._import_summary

    @Property(str, notify=importSummaryChanged)
    def cockpitSourceSummary(self):
        if self._three_d_sources:
            return f"3D cockpit-related sources: {len(self._three_d_sources)}"
        return "No 3D cockpit source filenames recognized"

    @Property(str, notify=statusChanged)
    def status(self):
        return self._status

    @Property(str, notify=projectChanged)
    def projectName(self):
        return self._project.name

    @Property(str, notify=projectChanged)
    def selectedAircraftName(self):
        return self._selected_aircraft["name"] if self._selected_aircraft else (
            self._project.aircraft_id or "No aircraft selected"
        )

    @Property(str, notify=projectChanged)
    def selectedAircraftPath(self):
        return self._selected_aircraft["path"] if self._selected_aircraft else self._project.aircraft_root

    @Property(int, notify=projectChanged)
    def componentCount(self):
        return len(self._project.components)

    @Property("QVariantList", notify=projectChanged)
    def components(self):
        result = []
        for component in self._project.components:
            props = component.properties or {}
            result.append({
                "id": component.id, "name": component.name, "family": component.family,
                "kind": component.kind, "x": component.x, "y": component.y,
                "width": component.width, "height": component.height,
                "unit": str(props.get("unit", "")),
                "propertyPath": str(props.get("property_path", "")),
                "sourceFile": str(props.get("source_file", "")),
                "description": str(props.get("description", "")),
                "imported": bool(props.get("imported", False)),
                "previewImage": str(props.get("preview_image", "")),
                "vectorPreviewImage": str(props.get("vector_preview_image", "")),
                "vectorPathCount": int(props.get("vector_path_count", 0) or 0),
                "renderStatus": str(props.get("render_status", "")),
                "definitionFile": str(component.source.get("definition_file", "")),
            })
        return result

    @Property("QVariantMap", notify=selectedComponentChanged)
    def selectedComponent(self):
        component = next((c for c in self._project.components
                          if c.id == self._selected_component_id), None)
        if component is None:
            return {}
        props = component.properties or {}
        return {
            "id": component.id, "name": component.name, "family": component.family,
            "kind": component.kind, "x": component.x, "y": component.y,
            "width": component.width, "height": component.height,
            "unit": str(props.get("unit", "")),
            "propertyPath": str(props.get("property_path", "")),
            "sourceFile": str(props.get("source_file", "")),
            "description": str(props.get("description", "")),
            "previewImage": str(props.get("preview_image", "")),
            "vectorPreviewImage": str(props.get("vector_preview_image", "")),
            "vectorPathCount": int(props.get("vector_path_count", 0) or 0),
            "renderStatus": str(props.get("render_status", "")),
            "definitionFile": str(component.source.get("definition_file", "")),
        }

    @Property("QVariantList", notify=trainerChanged)
    def trainerInstruments(self):
        return self._trainer_instruments

    @Property("QVariantList", notify=systemGraphChanged)
    def systemGraphNodes(self):
        return self._system_graph.get("nodes", [])

    @Property("QVariantList", notify=systemGraphChanged)
    def systemGraphEdges(self):
        return self._system_graph.get("edges", [])

    @Property(str, notify=systemGraphChanged)
    def systemGraphSummary(self):
        return self._system_graph.get("summary", "No graph built")

    @Property(int, notify=systemGraphChanged)
    def systemGraphUnresolved(self):
        return int(self._system_graph.get("unresolved", 0))

    @Property(bool, notify=foundryChanged)
    def foundryAvailable(self):
        return foundry_available()

    @Property("QVariantList", notify=foundryChanged)
    def foundryAssets(self):
        return self._foundry_assets

    @Property(str, notify=foundryChanged)
    def foundryStatus(self):
        return self._foundry_status

    @Property(str, notify=foundryChanged)
    def vectorizationStatus(self):
        return self._vectorization_status

    @Property(bool, notify=liveChanged)
    def liveConnected(self):
        return self._telemetry.isConnected

    @Property(str, notify=liveChanged)
    def liveStatus(self):
        return self._telemetry.statusText

    @Property(int, notify=liveChanged)
    def livePacketCount(self):
        return self._telemetry.packetsReceived

    @Property("QVariantList", notify=liveChanged)
    def liveTelemetry(self):
        return self._telemetry.telemetry

    @Property(str, notify=liveChanged)
    def liveLaunchArg(self):
        return self._telemetry.launchArgument

    @Property(str, notify=liveChanged)
    def liveProtocolPath(self):
        return self._live_protocol_path

    @Property(str, notify=liveryChanged)
    def liveryPreviewUrl(self):
        return self._livery_preview_url

    @Property(str, notify=liveryChanged)
    def liverySourcePath(self):
        return self._livery_source_path

    @Property(str, notify=liveryChanged)
    def liveryCallSign(self):
        return self._livery_call_sign

    @Property(int, notify=liveryChanged)
    def liveryYOffset(self):
        return self._livery_y_offset

    @Property(int, notify=liveryChanged)
    def liveryXOffset(self):
        return self._livery_x_offset

    @Property(int, notify=liveryChanged)
    def liveryFontSize(self):
        return self._livery_font_size

    @Property(str, notify=liveryChanged)
    def liveryColor(self):
        return self._livery_color

    @Property(int, notify=liveryChanged)
    def liveryWidth(self):
        return self._livery_width

    @Property(int, notify=liveryChanged)
    def liveryHeight(self):
        return self._livery_height

    @Property(str, notify=liveryChanged)
    def liveryStatus(self):
        return self._livery_status

    @Property(str, notify=liveryChanged)
    def liveryVectorPath(self):
        return self._livery_svg_path

    @Property(str, notify=liveryChanged)
    def liveryFoundryPath(self):
        return self._livery_foundry_path

    @Property(bool, notify=dirtyChanged)
    def dirty(self):
        return self._dirty

    @Property(str, notify=sourcePreviewChanged)
    def sourcePreviewName(self):
        return self._source_preview_name

    @Property(str, notify=sourcePreviewChanged)
    def sourcePreview(self):
        return self._source_preview

    @Property(str, notify=sourcePreviewChanged)
    def sourceSummary(self):
        return self._source_summary

    @Property(bool, notify=projectChanged)
    def canUndo(self):
        return bool(self._undo_stack)

    @Property(bool, notify=projectChanged)
    def canRedo(self):
        return bool(self._redo_stack)


    @Slot(int, object)
    def _on_panel_render_finished(self, generation: int, render_result: object):
        self._panel_tasks.pop(generation, None)
        if generation != self._panel_generation:
            return
        for index, component in enumerate(self._project.components):
            update = render_result.get("component_updates", {}).get(index, {})
            component.properties["preview_image"] = update.get("preview_image", "")
            component.properties["render_status"] = update.get("render_status", "")
            component.properties["render_layer_count"] = update.get("layer_count", 0)
        self._panel_background_url = render_result.get("background_url", "")
        self._panel_width = int(render_result.get("width", 1024))
        self._panel_height = int(render_result.get("height", 768))
        self._project.metadata["cockpit_render"] = {
            "rendered_instruments": render_result.get("rendered_instruments", 0),
            "total_layers": render_result.get("total_layers", 0),
            "warnings": render_result.get("warnings", []),
            "cache_dir": render_result.get("cache_dir", ""),
        }
        cache_label = " · cached" if render_result.get("cache_hit") else ""
        self._render_summary = (
            f"Artwork: {render_result.get('rendered_instruments', 0)}/{len(self._project.components)} instruments "
            f"rendered · {render_result.get('total_layers', 0)} XML layers{cache_label}"
        )
        if render_result.get("warnings"):
            self._render_summary += f" · {len(render_result['warnings'])} warning(s)"
        self._panel_loading = False
        self.renderSummaryChanged.emit()
        self.projectChanged.emit()
        self.panelLoadingChanged.emit()
        self._set_status(f"Cockpit artwork ready · {self._render_summary}")
        self._refresh_system_graph()

    @Slot(int, str)
    def _on_panel_render_failed(self, generation: int, error: str):
        self._panel_tasks.pop(generation, None)
        if generation != self._panel_generation:
            return
        self._panel_loading = False
        self._render_summary = f"Cockpit XML imported; artwork rendering failed: {error}"
        self.renderSummaryChanged.emit()
        self.panelLoadingChanged.emit()
        self._set_status(self._render_summary)

    def _start_panel_render(self, panel_path: str, aircraft_path: str, components: list):
        self._panel_generation += 1
        generation = self._panel_generation
        self._panel_loading = True
        self._render_summary = f"Rendering {len(components)} cockpit instruments in background…"
        self.renderSummaryChanged.emit()
        self.panelLoadingChanged.emit()
        task = _PanelRenderTask(generation, panel_path, aircraft_path, deepcopy(components))
        task.signals.finished.connect(self._on_panel_render_finished)
        task.signals.failed.connect(self._on_panel_render_failed)
        self._panel_tasks[generation] = task
        self._panel_pool.start(task)

    @Slot(int, object)
    def _on_cockpit3d_finished(self, generation: int, result: object):
        self._cockpit3d_tasks.pop(generation, None)
        if generation != self._panel_generation:
            return
        graph = result["graph"]
        preview = result["preview"]
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = preview.get("sceneUrl", "")
        self._cockpit3d_inventory = graph.get("inventory", [])
        self._cockpit3d_mesh_summary = (
            f"{graph.get('model_count', 0)} model references · {preview.get('meshPartCount', 0)} mesh parts · "
            f"{preview.get('faceCount', 0):,} faces · {preview.get('textureCount', 0)} textures"
        )
        self._cockpit3d_status = (
            f"3D cockpit ready · {self._selected_model_profile.get('name', 'FlightGear model profile')} · "
            f"{self._cockpit3d_mesh_summary}"
        )
        self._project.metadata["cockpit_3d"] = {
            "set_file": self._selected_model_profile.get("setFile", ""),
            "model_file": self._selected_model_profile.get("modelFile", ""),
            "model_count": graph.get("model_count", 0),
            "mesh_part_count": preview.get("meshPartCount", 0),
            "face_count": preview.get("faceCount", 0),
            "texture_count": preview.get("textureCount", 0),
            "preview_path": preview.get("previewPath", ""),
            "obj_path": preview.get("objPath", ""),
            "signature": graph.get("signature", ""),
            "warnings": graph.get("warnings", []),
        }
        self._panel_width = 1120
        self._panel_height = 720
        self._panel_background_url = ""
        self._panel_loading = False
        self._import_summary = (
            f"Imported 3D cockpit · {self._selected_model_profile.get('name', 'selected model profile')}"
        )
        self._render_summary = f"3D preview rendered · {self._cockpit3d_mesh_summary}"
        self.importSummaryChanged.emit()
        self.renderSummaryChanged.emit()
        self.panelLoadingChanged.emit()
        self.cockpit3dChanged.emit()
        self.projectChanged.emit()
        self._set_status(self._cockpit3d_status)

    @Slot(int, str)
    def _on_cockpit3d_failed(self, generation: int, error: str):
        self._cockpit3d_tasks.pop(generation, None)
        if generation != self._panel_generation:
            return
        self._panel_loading = False
        self._cockpit3d_status = f"3D cockpit import failed · {error}"
        self._render_summary = self._cockpit3d_status
        self.renderSummaryChanged.emit()
        self.panelLoadingChanged.emit()
        self.cockpit3dChanged.emit()
        self._set_status(self._cockpit3d_status)

    @Slot(str)
    def import3DCockpit(self, profile_id: str):
        profile = next((p for p in self._model_profiles if p.get("id") == profile_id), None)
        if profile is None:
            self._set_status("Select a valid FlightGear 3D model profile")
            return
        self._panel_generation += 1
        generation = self._panel_generation
        self._selected_model_profile = profile
        self._selected_model_profile_id = profile_id
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = ""
        self._cockpit3d_inventory = []
        self._cockpit3d_status = f"Resolving 3D cockpit model · {profile['name']}"
        self._panel_loading = True
        self._panel_background_url = ""
        self._panel_width = 1120
        self._panel_height = 720
        self._import_summary = f"Loading 3D model profile · {profile['name']}"
        self._render_summary = "Building AC3D mesh assembly and rendering cockpit preview in background…"
        self.modelProfilesChanged.emit()
        self.cockpit3dChanged.emit()
        self.importSummaryChanged.emit()
        self.renderSummaryChanged.emit()
        self.panelLoadingChanged.emit()
        self._set_status(self._render_summary)
        task = _Cockpit3DTask(
            generation, profile,
            self._selected_aircraft["path"] if self._selected_aircraft else self._configured_root,
            os.environ.get("FG_ROOT", ""),
        )
        task.signals.finished.connect(self._on_cockpit3d_finished)
        task.signals.failed.connect(self._on_cockpit3d_failed)
        self._cockpit3d_tasks[generation] = task
        self._panel_pool.start(task)

    def _refresh_trainer_instruments(self):
        if self._trainer_instruments:
            return
        try:
            fg_root = os.environ.get("FG_ROOT", "")
            aircraft_root = self._selected_aircraft["path"] if self._selected_aircraft else self._configured_root
            self._trainer_instruments = build_trainer_instruments(aircraft_root, fg_root)
        except Exception as exc:
            self._trainer_instruments = []
            self._set_status(f"Trainer artwork unavailable · {exc}")
        self.trainerChanged.emit()

    def _refresh_system_graph(self):
        try:
            root = self._selected_aircraft["path"] if self._selected_aircraft else self._project.aircraft_root
            self._system_graph = build_system_graph(self._project.components, root)
        except Exception as exc:
            self._system_graph = {"nodes": [], "edges": [], "summary": f"Systems graph failed · {exc}", "unresolved": 0, "files_scanned": 0}
        self.systemGraphChanged.emit()

    def _refresh_foundry_assets(self):
        try:
            self._foundry_assets = scan_foundry_library()
            self._foundry_status = f"Foundry ready · {len(self._foundry_assets)} editable vector master(s)"
        except Exception as exc:
            self._foundry_assets = []
            self._foundry_status = f"Foundry library unavailable · {exc}"
        self.foundryChanged.emit()

    @Slot()
    def refreshFoundryAssets(self):
        self._refresh_foundry_assets()

    @Slot()
    def launchAssetFoundry(self):
        try:
            if launch_foundry():
                self._set_status("Flight Asset Foundry launched · source files remain unchanged")
            else:
                self._set_status("Flight Asset Foundry is not installed in this environment")
        except Exception as exc:
            self._set_status(f"Could not launch Flight Asset Foundry · {exc}")

    @Slot()
    def vectorizeSelectedInstrument(self):
        component = next((c for c in self._project.components if c.id == self._selected_component_id), None)
        if component is None:
            self._vectorization_status = "Select an imported FlightGear instrument component first."
            self.foundryChanged.emit()
            return
        definition = str((component.source or {}).get("definition_file", ""))
        if not definition:
            self._vectorization_status = "Selected component has no FlightGear instrument XML definition."
            self.foundryChanged.emit()
            return
        context = self._selected_aircraft["path"] if self._selected_aircraft else str(Path(definition).parent.parent)
        try:
            self._vectorization_status = f"Vectorizing {component.name} with Flight Asset Foundry…"
            self.foundryChanged.emit()
            result = vectorize_instrument_definition(definition, context, component.name)
            component.properties["vector_preview_image"] = result["svg_url"]
            component.properties["vector_master_path"] = result["svg_path"]
            component.properties["vector_manifest"] = result["manifest_path"]
            component.properties["vector_path_count"] = result["path_count"]
            component.properties["vector_method"] = result["method"]
            component.properties["vector_status"] = f"Editable SVG · {result['path_count']} paths"
            component.properties["vector_source_hash"] = result["source_sha256"]
            component.properties["vector_output_hash"] = result["output_sha256"]
            self._vectorization_status = (
                f"Foundry master created · {result['path_count']} paths · {result['width']}×{result['height']} source canvas"
            )
            self._refresh_foundry_assets()
            self.projectChanged.emit()
            self.selectedComponentChanged.emit()
            self._mark_dirty()
            self._set_status(f"Vector master created for {component.name} · original XML and textures preserved")
        except Exception as exc:
            self._vectorization_status = f"Vectorization failed · {exc}"
            self.foundryChanged.emit()
            self._set_status(self._vectorization_status)

    @Slot(str)
    def applyFoundryAsset(self, asset_id: str):
        component = next((c for c in self._project.components if c.id == self._selected_component_id), None)
        asset = next((a for a in self._foundry_assets if a.get("id") == asset_id), None)
        if component is None or asset is None:
            self._set_status("Select a cockpit component and a Foundry vector master")
            return
        component.properties["vector_preview_image"] = asset["url"]
        component.properties["vector_master_path"] = asset["path"]
        component.properties["vector_path_count"] = int(asset.get("pathCount", 0))
        component.properties["vector_method"] = asset.get("method", "Foundry SVG")
        component.properties["vector_status"] = f"Foundry master applied · {asset.get('pathCount', 0)} paths"
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Applied Foundry vector master · {asset.get('name', 'asset')}")

    @Slot()
    def prepareLiveProtocol(self):
        fg_root = os.environ.get("FG_ROOT", "")
        try:
            self._live_protocol_path = self._telemetry.prepareProtocol(fg_root)
            self.liveChanged.emit()
            self._set_status(f"Read-only FlightGear telemetry protocol prepared · {self._live_protocol_path}")
        except Exception as exc:
            self._live_protocol_path = ""
            self.liveChanged.emit()
            self._set_status(f"Could not prepare telemetry protocol · {exc}")

    def _render_livery_preview(self):
        if not self._livery_source_path:
            self._livery_status = "Choose a FlightGear livery texture to begin."
            self.liveryChanged.emit()
            return
        try:
            source = Path(self._livery_source_path).expanduser().resolve()
            stamp = source.stat().st_mtime_ns
            cache = Path.home() / ".cache" / "panel-studio" / "livery"
            cache.mkdir(parents=True, exist_ok=True)
            key = hashlib.sha256(
                f"{source}:{stamp}:{self._livery_call_sign}:{self._livery_y_offset}:"
                f"{self._livery_x_offset}:{self._livery_font_size}:{self._livery_color}".encode()
            ).hexdigest()[:16]
            png = cache / f"preview-{key}.png"
            svg = cache / f"call-sign-{key}.svg"
            result = render_livery(
                source, png, svg, self._livery_call_sign,
                self._livery_y_offset, self._livery_font_size, self._livery_color,
                self._livery_x_offset,
            )
            self._livery_preview_url = result["preview_url"]
            self._livery_svg_path = result["svg_path"]
            self._livery_svg_url = result["svg_url"]
            self._livery_width = result["width"]
            self._livery_height = result["height"]
            self._livery_status = (
                f"Preview rendered · {self._livery_width}×{self._livery_height} · "
                f"{result['vector_layers']} editable vector decal layers"
            )
        except Exception as exc:
            self._livery_status = f"Livery preview failed · {exc}"
        self.liveryChanged.emit()

    @Slot()
    def loadDefaultLivery(self):
        roots = [self._configured_root]
        if self._selected_aircraft:
            roots.insert(0, self._selected_aircraft["path"])
        error = None
        for root in roots:
            try:
                path = find_mga_livery(root)
                self._livery_source_path = str(path)
                self._livery_call_sign = DEFAULT_CALL_SIGN
                self._livery_y_offset = -16
                self._livery_x_offset = 0
                self._livery_font_size = 32
                self._livery_color = TEXT_COLOR
                self._render_livery_preview()
                return
            except Exception as exc:
                error = exc
        self._livery_status = f"Could not locate the MGA PA-28 livery · {error}"
        self.liveryChanged.emit()

    @Slot(str)
    def loadLivery(self, path: str):
        local = QUrl(path).toLocalFile() if path.startswith("file:") else path
        source = Path(local).expanduser().resolve()
        if not source.is_file():
            self._livery_status = f"Texture not found · {source}"
            self.liveryChanged.emit()
            return
        self._livery_source_path = str(source)
        self._render_livery_preview()

    @Slot(str)
    def updateLiveryCallSign(self, value: str):
        value = str(value).strip().upper()
        if not re.fullmatch(r"[A-Z0-9-]{2,10}", value):
            self._livery_status = "Call sign must be 2–10 letters, digits, or hyphens."
            self.liveryChanged.emit()
            return
        self._livery_call_sign = value
        self._render_livery_preview()

    @Slot(int)
    def updateLiveryYOffset(self, value: int):
        self._livery_y_offset = max(-24, min(24, int(value)))
        self._render_livery_preview()

    @Slot(int)
    def updateLiveryXOffset(self, value: int):
        self._livery_x_offset = max(-40, min(40, int(value)))
        self._render_livery_preview()

    @Slot(int)
    def updateLiveryFontSize(self, value: int):
        self._livery_font_size = max(18, min(64, int(value)))
        self._render_livery_preview()

    @Slot(str)
    def updateLiveryColor(self, value: str):
        if not re.fullmatch(r"#[0-9A-Fa-f]{6}", str(value)):
            self._livery_status = "Color must be a six-digit hexadecimal value such as #42337E."
            self.liveryChanged.emit()
            return
        self._livery_color = value.upper()
        self._render_livery_preview()

    def _register_livery_vector_with_foundry(self):
        if not self._livery_svg_path or not Path(self._livery_svg_path).is_file():
            raise FileNotFoundError("The livery vector decal has not been rendered.")
        from asset_foundry.classify import inspect_file
        from asset_foundry.processor import process_asset, validate_svg
        from .foundry_integration import default_export_root
        svg_path = Path(self._livery_svg_path)
        qa = validate_svg(svg_path)
        if int(qa.get("path_count", 0)) < 1:
            raise ValueError("Call-sign SVG does not contain vector paths.")
        asset = inspect_file(svg_path)
        asset.kind = "typography_placard"
        processed = process_asset(
            asset, default_export_root(), profile_name="decals_logos",
            vector_mode="auto", resize=False,
        )
        self._livery_foundry_path = processed.output
        self._refresh_foundry_assets()
        return processed.output

    @Slot(str)
    def exportLivery(self, destination: str):
        local = QUrl(destination).toLocalFile() if destination.startswith("file:") else destination
        if not local:
            return
        try:
            result = export_livery(
                self._livery_source_path, local, self._livery_call_sign,
                self._livery_y_offset, self._livery_font_size, self._livery_color,
                self._livery_x_offset,
            )
            try:
                foundry_path = self._register_livery_vector_with_foundry()
                self._livery_status = f"Exported {result['output_path']} · vector master filed in Flight Asset Foundry"
                self._livery_foundry_path = foundry_path
            except Exception as exc:
                self._livery_status = f"PNG exported · Foundry vector filing failed: {exc}"
            self.liveryChanged.emit()
            self._set_status(f"MGA livery exported · {result['output_path']}")
        except Exception as exc:
            self._livery_status = f"Livery export failed · {exc}"
            self.liveryChanged.emit()

    @Slot()
    def applyLiveryToAircraft(self):
        try:
            result = backup_and_apply_to_aircraft(
                self._livery_source_path, self._livery_call_sign,
                self._livery_y_offset, self._livery_font_size, self._livery_color,
                self._livery_x_offset,
            )
            try:
                foundry_path = self._register_livery_vector_with_foundry()
                self._livery_foundry_path = foundry_path
            except Exception as exc:
                self._livery_status = f"Applied to aircraft · Foundry filing failed: {exc}"
            else:
                self._livery_status = (
                    f"Applied to PA-28 · backup: {result['backup_path']} · "
                    f"Foundry master: {foundry_path}"
                )
            self._render_livery_preview()
            self._livery_status = (
                f"Applied to PA-28 · backup: {result['backup_path']} · "
                f"Foundry master: {self._livery_foundry_path or 'not filed'}"
            )
            self.liveryChanged.emit()
            self._set_status("MGA PA-28 livery applied · original texture backed up")
        except Exception as exc:
            self._livery_status = f"Apply failed · {exc}"
            self.liveryChanged.emit()

    @Slot()
    def resetLiveryAdjustments(self):
        self._livery_call_sign = DEFAULT_CALL_SIGN
        self._livery_y_offset = -16
        self._livery_x_offset = 0
        self._livery_font_size = 32
        self._livery_color = TEXT_COLOR
        self._render_livery_preview()

    @Slot()
    def refreshCatalog(self):
        search_roots = list(self._roots)
        fg_root = os.environ.get("FG_ROOT")
        if fg_root:
            search_roots.append(fg_root)
        self._catalog_items = build_instrument_catalog(
            search_roots,
            self._selected_aircraft["path"] if self._selected_aircraft else None,
        )
        self.catalogChanged.emit()
        self._set_status(f"Instrument catalogue indexed · {len(self._catalog_items)} XML definitions")

    @Slot(str)
    def selectCatalogItem(self, item_id: str):
        item = next((entry for entry in self._catalog_items if entry["id"] == item_id), None)
        if item is None:
            self._catalog_selection = {}
            self.catalogSelectionChanged.emit()
            return
        self._catalog_selection = dict(item)
        if not item.get("previewUrl"):
            context = (
                self._selected_aircraft["path"] if self._selected_aircraft
                else str(Path(item["path"]).parent.parent)
            )
            try:
                rendered = render_instrument_definition(item["path"], context, preview_size=220)
                item["previewUrl"] = rendered["preview_url"]
                item["renderStatus"] = rendered["render_status"]
                item["previewWarnings"] = rendered["warnings"]
                item["layerCount"] = rendered["layer_count"]
                self._catalog_selection = dict(item)
            except Exception as exc:
                item["renderStatus"] = f"Preview failed: {exc}"
                self._catalog_selection = dict(item)
        self.catalogChanged.emit()
        self.catalogSelectionChanged.emit()
        self._set_status(f"Selected catalogue instrument · {item['name']}")

    @Slot(str)
    def addCatalogItem(self, item_id: str):
        item = next((entry for entry in self._catalog_items if entry["id"] == item_id), None)
        if item is None:
            self._set_status("Catalogue item not found")
            return
        if not item.get("previewUrl"):
            self.selectCatalogItem(item_id)
            item = next((entry for entry in self._catalog_items if entry["id"] == item_id), item)

        self._snapshot()
        width = float(item.get("width", 128))
        height = float(item.get("height", 128))
        properties = {
            "unit": "",
            "property_path": item.get("propertyPaths", [""])[0] if item.get("propertyPaths") else "",
            "property_paths": item.get("propertyPaths", []),
            "description": f"Added from FlightGear instrument catalogue · {item['path']}",
            "imported": True,
            "preview_image": item.get("previewUrl", ""),
            "render_status": item.get("renderStatus", ""),
            "catalog_source": item["path"],
        }
        component = Component(
            kind="instrument",
            family="FlightGear XML instrument",
            name=item["name"],
            x=36 + (len(self._project.components) % 4) * (width + 20),
            y=36 + (len(self._project.components) // 4) * (height + 20),
            width=width,
            height=height,
            properties=properties,
            source={
                "parser": "flightgear-instrument-catalog",
                "definition_file": item["path"],
                "definition_reference": item["path"],
                "catalog_scope": item.get("scope", ""),
            },
        )
        self._project.components.append(component)
        self._selected_component_id = component.id
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Added actual FlightGear instrument · {item['name']}")
        self._refresh_system_graph()

    @Slot()
    def refreshAircraft(self):
        self._roots = discover_roots(self._configured_root)
        inventory = []
        for root in self._roots:
            inventory.extend(scan_aircraft(root))
        inventory.sort(key=lambda item: item["name"].lower())
        self._aircraft = inventory
        self.aircraftChanged.emit()
        self.refreshCatalog()
        self._set_status(f"Aircraft inventory refreshed · {len(inventory)} aircraft found · {len(self._roots)} roots")

    @Slot(str)
    def selectAircraft(self, aircraft_id: str):
        self._panel_generation += 1
        if self._panel_loading:
            self._panel_loading = False
            self.panelLoadingChanged.emit()
        found = next((item for item in self._aircraft if item["id"] == aircraft_id), None)
        if not found:
            self._set_status("Aircraft selection not found")
            return
        self._selected_aircraft = found
        self._project = AircraftProject(
            name=f"{found['name']} Cockpit Project",
            aircraft_id=found["folderName"],
            aircraft_root=found["path"],
            metadata={"import_mode": "FlightGear source import", "source_root": found["root"]},
        )
        self._selected_component_id = ""
        self._undo_stack.clear()
        self._redo_stack.clear()
        self._dirty = False
        self._source_files = found["files"]
        self._source_files.sort(key=lambda item: (not item["cockpit"], item["path"].lower()))
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self.sourceFilesChanged.emit()
        self.dirtyChanged.emit()
        self._source_preview_name = "No source selected"
        self._source_preview = "Choose a file from the aircraft source inventory."
        self._source_summary = f"{found['indexedCount']} indexed files · {found['cockpitCount']} cockpit-related matches"
        self.sourcePreviewChanged.emit()
        self._load_panel_options()
        try:
            self._model_profiles = discover_model_profiles(
                found["path"], os.environ.get("FG_ROOT", "")
            )
        except Exception:
            self._model_profiles = []
        primary_profile = next((p for p in self._model_profiles if p.get("primary")), None)
        default_profile = primary_profile or (self._model_profiles[0] if self._model_profiles else None)
        self._selected_model_profile = default_profile or {}
        self._selected_model_profile_id = default_profile.get("id", "") if default_profile else ""
        self.modelProfilesChanged.emit()
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = ""
        self._cockpit3d_inventory = []
        self._cockpit3d_status = "3D model profile available" if default_profile else "No 3D model profile found"
        self.cockpit3dChanged.emit()
        self._panel_background_url = ""
        self._panel_width = 1024
        self._panel_height = 768
        self._render_summary = "Waiting for XML artwork import."
        self.renderSummaryChanged.emit()
        self.refreshCatalog()
        self._refresh_system_graph()

        if self._panel_options:
            best = self._panel_options[0]
            self.importPanel(best["path"], automatic=True)
        else:
            if default_profile:
                self.import3DCockpit(default_profile["id"])
            else:
                self._import_summary = (
                    "No 2D panel XML or FlightGear 3D model profile was detected. "
                    "Source inventory is loaded; no cockpit geometry was fabricated."
                )
                self.importSummaryChanged.emit()
                self._set_status(self._import_summary)

    @Slot(str)
    def importPanel(self, panel_path: str, automatic: bool = False):
        if not self._selected_aircraft:
            self._set_status("Select an aircraft before importing its cockpit")
            return
        valid = next((p for p in self._panel_options if p["path"] == panel_path), None)
        if valid is None:
            self._set_status("Panel definition is not part of the selected aircraft")
            return

        records, metadata, diagnostics = import_panel(
            panel_path, self._selected_aircraft["path"]
        )
        if not records:
            self._import_summary = f"Panel found ({valid['relativePath']}) but no importable instruments were parsed."
            self.importSummaryChanged.emit()
            self._set_status(self._import_summary)
            return

        self._project.components = self._components_from_import(records)
        self._project.metadata["cockpit_import"] = metadata
        self._project.metadata["import_diagnostics"] = diagnostics
        self._panel_background_url = ""
        self._panel_width = int(round(metadata.get("panel_width", 1024)))
        self._panel_height = int(round(metadata.get("panel_height", 768)))
        self._render_summary = "Cockpit XML parsed; preparing artwork renderer…"
        self.renderSummaryChanged.emit()
        self._selected_component_id = ""
        self._selected_panel_path = panel_path
        self._undo_stack.clear()
        self._redo_stack.clear()
        self._dirty = False
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self.dirtyChanged.emit()
        self.panelOptionsChanged.emit()

        self._import_summary = (
            f"Imported {len(records)} instrument(s) from {metadata['panel_file']} "
            f"· panel {metadata['panel_width']:.0f} × {metadata['panel_height']:.0f}"
        )
        if diagnostics:
            self._import_summary += " · " + " ".join(diagnostics)
        self.importSummaryChanged.emit()
        prefix = "Auto-imported" if automatic else "Imported"
        self._set_status(f"{prefix} {len(records)} cockpit instruments · artwork rendering in background")
        self._refresh_system_graph()
        self._start_panel_render(panel_path, self._selected_aircraft["path"], records)

    @Slot(str)
    def inspectSource(self, relative_path: str):
        if not self._selected_aircraft:
            self._set_status("Select an aircraft before inspecting source")
            return
        root = Path(self._selected_aircraft["path"]).resolve()
        target = (root / relative_path).resolve()
        try:
            target.relative_to(root)
        except ValueError:
            self._set_status("Blocked source path outside selected aircraft")
            return
        if not target.is_file():
            self._set_status("Source file no longer exists")
            return

        self._source_preview_name = relative_path
        self._source_summary = f"{target.stat().st_size:,} bytes · {target.suffix.lower() or 'file'} · read-only"
        try:
            raw = target.read_bytes()[:262144]
            if b"\x00" in raw[:4096]:
                preview = "[Binary asset]\n\nThis file is indexed but is not displayed as text."
            else:
                preview = raw.decode("utf-8", errors="replace")
                if target.stat().st_size > len(raw):
                    preview += "\n\n[Preview truncated at 256 KiB]"
                if target.suffix.lower() == ".xml":
                    try:
                        document = ET.fromstring(preview)
                        child_names = list(dict.fromkeys(
                            child.tag.split("}")[-1] for child in list(document)
                        ))
                        self._source_summary += (
                            f" · XML root: {document.tag.split('}')[-1]}"
                            f" · direct children: {', '.join(child_names[:12]) or 'none'}"
                        )
                    except ET.ParseError as exc:
                        self._source_summary += f" · XML parse warning: {exc}"
            self._source_preview = preview
            self.sourcePreviewChanged.emit()
            self._set_status(f"Inspecting {relative_path} · read-only")
        except (OSError, PermissionError):
            self._source_preview = "Could not read source file."
            self.sourcePreviewChanged.emit()
            self._set_status("Source inspection failed")

    @Slot(str)
    def addComponent(self, component_kind: str):
        presets = {
            "instrument": ("Instrument", "flight instrument", 174, 142),
            "display": ("Display", "avionics display", 260, 180),
            "control": ("Control", "cockpit control", 150, 82),
            "annunciator": ("Annunciator", "warning / annunciator", 190, 72),
            "custom": ("Custom Component", "custom", 180, 120),
        }
        name, family, width, height = presets.get(
            component_kind, ("New Component", "custom", 180, 120)
        )
        self._snapshot()
        component = Component(
            kind=component_kind, family=family, name=name,
            x=40 + (len(self._project.components) % 4) * 34,
            y=40 + (len(self._project.components) % 4) * 30,
            width=width, height=height,
            properties={
                "unit": "", "property_path": "", "source_file": "",
                "description": "Panel Studio project component",
            },
        )
        self._project.components.append(component)
        self._selected_component_id = component.id
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Added {component.name} to the PSIR canvas")
        self._refresh_system_graph()

    @Slot(str)
    def selectComponent(self, component_id: str):
        if component_id != self._selected_component_id:
            self._selected_component_id = component_id
            self.selectedComponentChanged.emit()

    @Slot()
    def clearComponentSelection(self):
        if self._selected_component_id:
            self._selected_component_id = ""
            self.selectedComponentChanged.emit()

    @Slot(str, str)
    def updateSelectedComponent(self, field: str, value: str):
        component = next((c for c in self._project.components
                          if c.id == self._selected_component_id), None)
        if component is None:
            return
        allowed_numeric = {"x", "y", "width", "height"}
        allowed_text = {"name", "family", "unit", "propertyPath", "sourceFile", "description"}
        if field not in allowed_numeric | allowed_text:
            return
        self._snapshot()
        if field in allowed_numeric:
            try:
                numeric = float(value)
            except (TypeError, ValueError):
                return
            if field in {"width", "height"}:
                numeric = max(24.0, min(1200.0, numeric))
            else:
                numeric = max(0.0, min(10000.0, numeric))
            setattr(component, field, numeric)
        elif field == "name":
            component.name = value.strip() or "Unnamed Component"
        elif field == "family":
            component.family = value.strip() or "custom"
        else:
            property_key = {
                "propertyPath": "property_path",
                "sourceFile": "source_file",
                "unit": "unit",
                "description": "description",
            }[field]
            component.properties[property_key] = value
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Updated {field} on {component.name}")
        if field in {"propertyPath", "sourceFile", "description", "family", "name"}:
            self._refresh_system_graph()

    @Slot(str, float, float)
    def moveComponent(self, component_id: str, x: float, y: float):
        component = next((c for c in self._project.components if c.id == component_id), None)
        if component is None:
            return
        new_x, new_y = max(0.0, x), max(0.0, y)
        if abs(component.x - new_x) < 1 and abs(component.y - new_y) < 1:
            return
        self._snapshot()
        component.x, component.y = new_x, new_y
        self.projectChanged.emit()
        if component.id == self._selected_component_id:
            self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Moved {component.name} to {new_x:.0f}, {new_y:.0f}")
        self._refresh_system_graph()

    @Slot()
    def duplicateSelectedComponent(self):
        source = next((c for c in self._project.components
                       if c.id == self._selected_component_id), None)
        if source is None:
            return
        self._snapshot()
        clone = Component(
            kind=source.kind, family=source.family, name=f"{source.name} Copy",
            x=source.x + 24, y=source.y + 24,
            width=source.width, height=source.height,
            properties=deepcopy(source.properties), source=deepcopy(source.source),
        )
        self._project.components.append(clone)
        self._selected_component_id = clone.id
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status(f"Duplicated {source.name}")
        self._refresh_system_graph()

    @Slot()
    def deleteSelectedComponent(self):
        if not self._selected_component_id:
            return
        existing = len(self._project.components)
        self._snapshot()
        self._project.components = [
            c for c in self._project.components if c.id != self._selected_component_id
        ]
        if len(self._project.components) == existing:
            return
        self._selected_component_id = ""
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._set_status("Deleted selected project component")
        self._refresh_system_graph()

    @Slot()
    def undo(self):
        if not self._undo_stack:
            return
        current = deepcopy(self._project.to_dict())
        previous = self._undo_stack.pop()
        self._redo_stack.append(current)
        self._restore(previous)
        self._set_status("Undo")

    @Slot()
    def redo(self):
        if not self._redo_stack:
            return
        current = deepcopy(self._project.to_dict())
        following = self._redo_stack.pop()
        self._undo_stack.append(current)
        self._restore(following)
        self._set_status("Redo")

    @Slot(str)
    def renameProject(self, name: str):
        cleaned = name.strip()
        if not cleaned or cleaned == self._project.name:
            return
        self._snapshot()
        self._project.name = cleaned
        self.projectChanged.emit()
        self._mark_dirty()
        self._set_status(f"Project renamed: {cleaned}")

    @Slot(str)
    def saveProject(self, path: str):
        if not path:
            return
        try:
            self._project.save(path)
            self._dirty = False
            self.dirtyChanged.emit()
            self._set_status(f"Project saved · {path}")
        except Exception as exc:
            self._set_status(f"Save failed · {exc}")

    @Slot(str)
    def loadProject(self, path: str):
        if not path:
            return
        self._panel_generation += 1
        if self._panel_loading:
            self._panel_loading = False
            self.panelLoadingChanged.emit()
        try:
            self._project = AircraftProject.load(path)
            self._selected_component_id = ""
            self._selected_aircraft = next(
                (a for a in self._aircraft
                 if a["path"] == self._project.aircraft_root),
                None
            )
            self._source_files = self._selected_aircraft["files"] if self._selected_aircraft else []
            self._panel_options = discover_panels(self._selected_aircraft["path"]) if self._selected_aircraft else []
            self._selected_panel_path = self._project.metadata.get("cockpit_import", {}).get("panel_file", "")
            self._panel_background_url = ""
            self._panel_width = 1024
            self._panel_height = 768
            if self._selected_aircraft and self._selected_panel_path:
                panel_abs = str(Path(self._selected_aircraft["path"]) / self._selected_panel_path)
                try:
                    records = []
                    for component in self._project.components:
                        records.append({
                            "name": component.name, "width": component.width,
                            "height": component.height, "source": component.source,
                        })
                    render_result = render_panel_assets(panel_abs, self._selected_aircraft["path"], records)
                    for index, component in enumerate(self._project.components):
                        update = render_result["component_updates"].get(index, {})
                        component.properties["preview_image"] = update.get("preview_image", "")
                        component.properties["render_status"] = update.get("render_status", "")
                        component.properties["render_layer_count"] = update.get("layer_count", 0)
                    self._panel_background_url = render_result["background_url"]
                    self._panel_width = render_result["width"]
                    self._panel_height = render_result["height"]
                    self._render_summary = f"Artwork: {render_result['rendered_instruments']} instruments rendered"
                except Exception as exc:
                    self._render_summary = f"Project loaded; artwork re-render failed: {exc}"
            self.renderSummaryChanged.emit()
            self._catalog_selection = {}
            self.refreshCatalog()
            self.catalogSelectionChanged.emit()
            self._undo_stack.clear()
            self._redo_stack.clear()
            self._dirty = False
            self.projectChanged.emit()
            self.selectedComponentChanged.emit()
            self.sourceFilesChanged.emit()
            self.dirtyChanged.emit()
            self.panelOptionsChanged.emit()
            self.importSummaryChanged.emit()
            self._set_status(f"Project loaded · {path}")
            self._refresh_system_graph()
            self._refresh_trainer_instruments()
        except Exception as exc:
            self._set_status(f"Project load failed · {exc}")

    @Slot()
    def newProject(self):
        self._panel_generation += 1
        if self._panel_loading:
            self._panel_loading = False
            self.panelLoadingChanged.emit()
        self._project = AircraftProject()
        self._selected_aircraft = None
        self._source_files = []
        self._selected_component_id = ""
        self._panel_options = []
        self._selected_panel_path = ""
        self._undo_stack.clear()
        self._redo_stack.clear()
        self._dirty = False
        self._import_summary = "No aircraft cockpit imported."
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self.sourceFilesChanged.emit()
        self.panelOptionsChanged.emit()
        self.importSummaryChanged.emit()
        self.dirtyChanged.emit()
        self._set_status("New empty project")
        self._refresh_system_graph()
