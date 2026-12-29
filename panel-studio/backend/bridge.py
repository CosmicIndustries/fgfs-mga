"""Qt-facing application services. Aircraft source access is strictly read-only."""
from copy import deepcopy
from pathlib import Path
import os
import json
import re
import hashlib
import math
import xml.etree.ElementTree as ET

from PySide6.QtCore import QObject, Signal, Slot, Property, QUrl, QRunnable, QThreadPool, QTimer
from PySide6.QtGui import QDesktopServices

from .scanner import discover_roots, scan_aircraft
from .panel_importer import discover_panels, import_panel, find_3d_cockpit_sources
from .fg_renderer import render_panel_assets, render_instrument_definition
from .catalog import build_instrument_catalog
from .market_catalog import build_market_catalogue
from .avionics_core import merge_g1000_pfd_live_snapshot, merge_g5_live_snapshot
from .garmin_trainer import (
    DEFAULT_G5_STATE, DEFAULT_GNS530_STATE, DEFAULT_G1000_PFD_STATE, discover_garmin_trainer_assets,
    build_gma1347_scene, render_g5_data_url, render_gns530_data_url,
    render_g1000_pfd_data_url, render_g1000_eis_strip_data_url,
)
from .psir import AircraftProject, Component
from .foundry_integration import (
    foundry_available, scan_foundry_libraries, default_export_root,
    vectorize_instrument_definition, launch_foundry,
)
from .system_graph import build_system_graph
from .trainer import build_trainer_instruments, build_trainer_courses, build_oem_trainer_courses
from .telemetry import FlightGearTelemetry
from .system_integrations import red_griffin_config_status
from .cockpit_3d import discover_model_profiles, build_cockpit_model_graph, render_cockpit_preview
from .cockpit_profiles import load_styles, check_style, build_profile, display_profile_layout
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


class _CatalogThumbnailSignals(QObject):
    finished = Signal(str, object)
    failed = Signal(str, str)


class _CatalogThumbnailTask(QRunnable):
    """Render a single catalogue thumbnail without blocking the UI thread."""
    def __init__(self, item_id: str, path: str, context: str):
        super().__init__()
        self.item_id, self.path, self.context = item_id, path, context
        self.signals = _CatalogThumbnailSignals()

    def run(self):
        try:
            result = render_instrument_definition(self.path, self.context, preview_size=220)
            self.signals.finished.emit(self.item_id, result)
        except Exception as exc:
            self.signals.failed.emit(self.item_id, str(exc))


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


class _SystemGraphSignals(QObject):
    finished = Signal(int, object)
    failed = Signal(int, str)


class _SystemGraphTask(QRunnable):
    """Extract property dependencies away from the QML/UI thread."""

    def __init__(self, generation: int, components: list, aircraft_root: str):
        super().__init__()
        self.generation = generation
        self.components = components
        self.aircraft_root = aircraft_root
        self.signals = _SystemGraphSignals()

    def run(self):
        try:
            result = build_system_graph(self.components, self.aircraft_root)
            self.signals.finished.emit(self.generation, result)
        except Exception as exc:
            self.signals.failed.emit(self.generation, str(exc))


class _TrainerLoadSignals(QObject):
    finished = Signal(int, object)
    failed = Signal(int, str)


class _TrainerLoadTask(QRunnable):
    """Load/cached-render trainer artwork away from the GUI thread."""

    def __init__(self, generation: int, aircraft_root: str, fg_root: str):
        super().__init__()
        self.generation = generation
        self.aircraft_root = aircraft_root
        self.fg_root = fg_root
        self.signals = _TrainerLoadSignals()

    def run(self):
        try:
            records = build_trainer_instruments(self.aircraft_root, self.fg_root)
            self.signals.finished.emit(self.generation, records)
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
    systemsChanged = Signal()
    liveryChanged = Signal()
    panelLoadingChanged = Signal()
    modelProfilesChanged = Signal()
    displayStylesChanged = Signal()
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
        self._project_file_path = ""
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
        self._market_catalog_items = build_market_catalogue()
        self._market_catalog_selection = {}
        self._display_styles = load_styles()
        self._selected_display_style_id = "g1000-nxi-style" if "g1000-nxi-style" in self._display_styles else next(iter(self._display_styles), "")
        self._garmin_trainer_assets = discover_garmin_trainer_assets(
            self._configured_root, os.environ.get("FG_ROOT", "")
        )
        self._garmin_trainer_device = "g5"
        curriculum_path = Path(__file__).resolve().parent.parent / "data" / "garmin_courses.json"
        curriculum_data = json.loads(curriculum_path.read_text(encoding="utf-8"))
        self._garmin_curriculum = list(curriculum_data.get("courses", []))
        self._selected_garmin_course_id = next(
            (course["id"] for course in self._garmin_curriculum if course.get("device") == self._garmin_trainer_device),
            "",
        )
        self._selected_garmin_lesson_index = 0
        self._garmin_trainer_state = dict(DEFAULT_G5_STATE)
        self._garmin_g5_live_sync_status = "Trainer data only · import a fresh FlightGear snapshot to update sourced fields."
        self._garmin_g5_image_url = ""
        self._garmin_gns_state = dict(DEFAULT_GNS530_STATE)
        self._garmin_gns_image_url = render_gns530_data_url(self._garmin_gns_state)
        self._garmin_g1000_pfd_state = dict(DEFAULT_G1000_PFD_STATE)
        self._garmin_g1000_pfd_image_url = ""
        self._garmin_g1000_pfd_live_sync_status = "Trainer data only · import a fresh FlightGear snapshot to update sourced fields."
        self._garmin_g1000_eis_strip_url = ""
        self._garmin_g1000_state = {
            "mfd_page": "MAP", "pfd_page": "PFD", "baro_inhg": 29.92,
            "heading_bug": 274, "altitude_bug": 4500, "cdi_source": "GPS",
            "nav_source": "NAV1", "com_active": "124.850", "com_standby": "121.500",
            "softkey_last": 0, "message": "NORMAL OPERATION",
        }
        self._garmin_gma_state = {
            "com1mic": True, "com2mic": False, "com3mic": False,
            "com1": True, "com2": False, "com3": False, "com12": False,
            "tel": False, "pa": False, "speaker": False, "marker_mute": False,
            "dme": False, "adf": False, "aux": False, "mansq": False,
            "pilot": True, "copilot": False, "play": False, "high_sens": False,
        }
        self._panel_background_url = ""
        self._panel_width = 1024
        self._panel_height = 768
        self._render_summary = "No artwork rendered yet."
        self._panel_loading = False
        self._panel_generation = 0
        self._panel_pool = QThreadPool(self)
        self._panel_pool.setMaxThreadCount(1)
        self._panel_tasks = {}
        self._catalog_thumbnail_pool = QThreadPool(self)
        self._catalog_thumbnail_pool.setMaxThreadCount(2)
        self._catalog_thumbnail_pending = set()
        self._model_profiles = []
        self._selected_model_profile_id = ""
        self._selected_model_profile = {}
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = ""
        self._cockpit3d_status = "No 3D cockpit model imported."
        self._cockpit3d_inventory = []
        self._cockpit3d_editable_model_ids = set()
        self._cockpit3d_drag_snapshot = None
        self._cockpit3d_drag_model_id = ""
        self._cockpit3d_mesh_summary = ""
        self._cockpit3d_tasks = {}
        self._trainer_instruments = []
        self._trainer_courses = build_trainer_courses()
        self._selected_trainer_course_id = self._trainer_courses[0]["id"] if self._trainer_courses else ""
        self._oem_trainer_courses = build_oem_trainer_courses()
        self._selected_oem_trainer_course_id = self._oem_trainer_courses[0]["id"] if self._oem_trainer_courses else ""
        self._selected_oem_trainer_lesson_index = 0
        self._trainer_status = "Trainer course library loading…"
        self._trainer_generation = 0
        self._trainer_pool = QThreadPool(self)
        self._trainer_pool.setMaxThreadCount(1)
        self._trainer_tasks = {}
        self._trainer_loading = False
        self._system_graph = {"nodes": [], "edges": [], "summary": "Select an aircraft and import cockpit instruments to build the graph.", "unresolved": 0, "files_scanned": 0}
        self._system_graph_generation = 0
        self._system_graph_pending = False
        self._system_graph_running = False
        self._system_graph_pool = QThreadPool(self)
        self._system_graph_pool.setMaxThreadCount(1)
        self._system_graph_tasks = {}
        self._system_graph_timer = QTimer(self)
        self._system_graph_timer.setSingleShot(True)
        self._system_graph_timer.setInterval(180)
        self._system_graph_timer.timeout.connect(self._start_system_graph_task)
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
        self._red_griffin_status = red_griffin_config_status()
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

    @Property("QVariantList", notify=catalogChanged)
    def marketCatalogItems(self):
        return self._market_catalog_items

    @Property("QVariantMap", notify=catalogSelectionChanged)
    def marketCatalogSelection(self):
        return self._market_catalog_selection

    @Property("QVariantList", notify=displayStylesChanged)
    def displayStyleOptions(self):
        return [
            {
                "id": style_id,
                "name": style.get("name", style_id),
                "family": style.get("family", ""),
                "implementation_status": style.get("implementation_status", "reference-profile"),
                "display_count": len(style.get("displays", [])),
                "roles": list(style.get("roles", [])),
            }
            for style_id, style in self._display_styles.items()
        ]

    def _display_style_fit(self, style):
        set_file = str((self._selected_model_profile or {}).get("setFile", ""))
        if not set_file or not Path(set_file).is_file():
            return {
                "fits": None,
                "label": "Select a FlightGear aircraft to check class / engine fit.",
                "reasons": [],
            }
        try:
            aircraft_profile = build_profile(set_file, os.environ.get("FG_ROOT", ""))
            result = check_style(aircraft_profile, style)
            return {
                "fits": bool(result["fits"]),
                "label": "Compatible with selected aircraft profile" if result["fits"] else "Configuration mismatch · see reasons",
                "reasons": list(result.get("reasons", [])),
                "aircraft": aircraft_profile.get("name", ""),
                "role": aircraft_profile.get("role", "unknown"),
                "engine_count": int(aircraft_profile.get("engineCount", 0)),
            }
        except Exception as exc:
            return {"fits": None, "label": f"Fit check unavailable · {exc}", "reasons": []}

    @Property("QVariantMap", notify=displayStylesChanged)
    def selectedDisplayStyle(self):
        style = deepcopy(self._display_styles.get(self._selected_display_style_id, {}))
        if not style:
            return {}
        style["id"] = self._selected_display_style_id
        style["display_count"] = len(style.get("displays", []))
        style["fit"] = self._display_style_fit(style)
        matching_course = next(
            (course for course in self._oem_trainer_courses
             if course.get("display_style_id") == self._selected_display_style_id),
            None,
        )
        style["trainer_course_id"] = matching_course.get("id", "") if matching_course else ""
        style["has_trainer_course"] = matching_course is not None
        return style

    @Property("QVariantMap", notify=trainerChanged)
    def garminTrainerAssets(self):
        return self._garmin_trainer_assets

    @Property(str, notify=trainerChanged)
    def garminTrainerDevice(self):
        return self._garmin_trainer_device

    @Property("QVariantList", notify=trainerChanged)
    def garminTrainerCourses(self):
        return [
            dict(course) for course in self._garmin_curriculum
            if course.get("device") == self._garmin_trainer_device
        ]

    @Property("QVariantMap", notify=trainerChanged)
    def selectedGarminTrainerCourse(self):
        course = next(
            (item for item in self._garmin_curriculum if item["id"] == self._selected_garmin_course_id),
            {},
        )
        return dict(course)

    @Property("QVariantMap", notify=trainerChanged)
    def selectedGarminTrainerLesson(self):
        course = self.selectedGarminTrainerCourse
        lessons = course.get("lessons", [])
        if not lessons:
            return {}
        index = max(0, min(len(lessons) - 1, self._selected_garmin_lesson_index))
        return dict(lessons[index])

    @Property(int, notify=trainerChanged)
    def garminTrainerLessonIndex(self):
        return self._selected_garmin_lesson_index

    @Property(int, notify=trainerChanged)
    def garminTrainerLessonCount(self):
        return len(self.selectedGarminTrainerCourse.get("lessons", []))

    @Property("QVariantMap", notify=trainerChanged)
    def garminTrainerState(self):
        return dict(self._garmin_trainer_state)

    @Property(str, notify=trainerChanged)
    def garminG5LiveSyncStatus(self):
        return self._garmin_g5_live_sync_status

    @Property(str, notify=trainerChanged)
    def g5TrainerImageUrl(self):
        return self._garmin_g5_image_url

    @Property("QVariantMap", notify=trainerChanged)
    def garminGnsState(self):
        return dict(self._garmin_gns_state)

    @Property(str, notify=trainerChanged)
    def garminGnsImageUrl(self):
        return self._garmin_gns_image_url

    @Property("QVariantMap", notify=trainerChanged)
    def garminG1000State(self):
        return dict(self._garmin_g1000_state)

    @Property(str, notify=trainerChanged)
    def garminG1000PfdImageUrl(self):
        return self._garmin_g1000_pfd_image_url

    @Property("QVariantMap", notify=trainerChanged)
    def garminG1000PfdState(self):
        return dict(self._garmin_g1000_pfd_state)

    @Property(str, notify=trainerChanged)
    def garminG1000PfdLiveSyncStatus(self):
        return self._garmin_g1000_pfd_live_sync_status

    @Property(str, notify=trainerChanged)
    def garminG1000EisStripUrl(self):
        return self._garmin_g1000_eis_strip_url

    @Property("QVariantMap", notify=trainerChanged)
    def garminGmaState(self):
        return dict(self._garmin_gma_state)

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

    @Property("QVariantMap", notify=cockpit3dChanged)
    def cockpit3dCameraFrame(self):
        return dict(getattr(self, "_cockpit3d_camera_frame", {}) or {})

    @Property(str, notify=cockpit3dChanged)
    def cockpit3dStatus(self):
        return self._cockpit3d_status

    @Property("QVariantList", notify=cockpit3dChanged)
    def cockpit3dInventory(self):
        return self._cockpit3d_inventory

    @Property("QVariantMap", notify=cockpit3dChanged)
    def cockpit3dTransformOverrides(self):
        cockpit = self._project.metadata.get("cockpit_3d", {})
        return deepcopy(cockpit.get("transform_overrides", {}))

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
            "rotation": float(props.get("rotation_deg", 0.0) or 0.0),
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
        course = next((c for c in self._trainer_courses if c["id"] == self._selected_trainer_course_id), None)
        if not course:
            return self._trainer_instruments
        allowed = set(course.get("lesson_ids", []))
        return [item for item in self._trainer_instruments if item.get("key") in allowed]

    @Property("QVariantList", notify=trainerChanged)
    def trainerCourses(self):
        return self._trainer_courses

    @Property(str, notify=trainerChanged)
    def selectedTrainerCourseId(self):
        return self._selected_trainer_course_id

    @Property(str, notify=trainerChanged)
    def trainerStatus(self):
        return self._trainer_status

    @Property("QVariantList", notify=trainerChanged)
    def oemTrainerCourses(self):
        return [
            {
                "id": course["id"],
                "title": course["title"],
                "manufacturer": course.get("manufacturer", ""),
                "family": course.get("family", ""),
                "level": course.get("level", ""),
                "lesson_count": len(course.get("lessons", [])),
                "display_style_id": course.get("display_style_id", ""),
            }
            for course in self._oem_trainer_courses
        ]

    @Property("QVariantMap", notify=trainerChanged)
    def selectedOemTrainerCourse(self):
        course = next(
            (item for item in self._oem_trainer_courses if item["id"] == self._selected_oem_trainer_course_id),
            {},
        )
        result = deepcopy(course)
        style_id = result.get("display_style_id", "")
        result["display_style"] = deepcopy(self._display_styles.get(style_id, {})) if style_id else {}
        return result

    @Property("QVariantMap", notify=trainerChanged)
    def selectedOemTrainerLesson(self):
        lessons = self.selectedOemTrainerCourse.get("lessons", [])
        if not lessons:
            return {}
        index = max(0, min(len(lessons) - 1, self._selected_oem_trainer_lesson_index))
        return dict(lessons[index])

    @Property(int, notify=trainerChanged)
    def oemTrainerLessonIndex(self):
        return self._selected_oem_trainer_lesson_index

    @Property(int, notify=trainerChanged)
    def oemTrainerLessonCount(self):
        return len(self.selectedOemTrainerCourse.get("lessons", []))

    @Property(str, notify=trainerChanged)
    def trainerCourseLevel(self):
        course = next((c for c in self._trainer_courses if c["id"] == self._selected_trainer_course_id), {})
        return str(course.get("level", ""))

    @Property(str, notify=trainerChanged)
    def trainerCourseDescription(self):
        course = next((c for c in self._trainer_courses if c["id"] == self._selected_trainer_course_id), {})
        return str(course.get("description", ""))

    @Property(str, notify=trainerChanged)
    def trainerCourseObjective(self):
        course = next((c for c in self._trainer_courses if c["id"] == self._selected_trainer_course_id), {})
        return str(course.get("objective", ""))

    @Property("QVariantList", notify=systemGraphChanged)
    def systemGraphNodes(self):
        return self._system_graph.get("nodes", [])

    @Property("QVariantList", notify=systemGraphChanged)
    def systemGraphEdges(self):
        return self._system_graph.get("edges", [])

    @Property(str, notify=systemGraphChanged)
    def systemGraphSummary(self):
        return self._system_graph.get("summary", "No graph built")

    @Property(bool, notify=systemGraphChanged)
    def systemGraphLoading(self):
        return self._system_graph_pending or self._system_graph_running

    @Property(int, notify=systemGraphChanged)
    def systemGraphHeight(self):
        nodes = self._system_graph.get("nodes", [])
        return max((int(n.get("y", 0) + n.get("height", 0)) for n in nodes), default=0) + 28

    @Property(int, notify=systemGraphChanged)
    def systemGraphUnresolved(self):
        return int(self._system_graph.get("unresolved", 0))

    def _active_foundry_root(self) -> Path:
        if self._project_file_path:
            project_folder = Path(self._project_file_path).expanduser().resolve().parent
        elif self._project.aircraft_root and Path(self._project.aircraft_root).is_dir():
            project_folder = Path(self._project.aircraft_root)
        elif self._selected_aircraft and Path(self._selected_aircraft["path"]).is_dir():
            project_folder = Path(self._selected_aircraft["path"])
        else:
            project_folder = None
        return default_export_root(project_folder)

    @Property(str, notify=foundryChanged)
    def foundryExportFolder(self):
        return str(self._active_foundry_root())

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

    @Property(int, notify=liveChanged)
    def liveChannelCount(self):
        return len(self._telemetry.fields)

    @Property("QVariantMap", notify=systemsChanged)
    def redGriffinStatus(self):
        return dict(self._red_griffin_status)

    @Slot()
    def refreshRedGriffinStatus(self):
        self._red_griffin_status = red_griffin_config_status()
        self.systemsChanged.emit()

    @Slot(result=bool)
    def openRedGriffinConfig(self):
        status = red_griffin_config_status()
        self._red_griffin_status = status
        self.systemsChanged.emit()
        if not status.get("found"):
            self._set_status("Red Griffin ATC configuration is not present.")
            return False
        opened = QDesktopServices.openUrl(QUrl.fromLocalFile(status["path"]))
        self._set_status("Opened Red Griffin ATC configuration." if opened else "Could not open Red Griffin ATC configuration.")
        return bool(opened)

    @Slot(result=bool)
    def openFdlasRecordings(self):
        folder = Path.home() / ".fgfs" / "Export" / "fdlas"
        if not folder.is_dir():
            self._set_status("No FDLAS recordings folder exists yet · start a recording in FlightGear first.")
            return False
        opened = QDesktopServices.openUrl(QUrl.fromLocalFile(str(folder)))
        self._set_status("Opened FDLAS recordings folder." if opened else "Could not open FDLAS recordings folder.")
        return bool(opened)

    @Slot(str, result=bool)
    def openModDocumentation(self, mod_id: str):
        docs = {
            "fdlas": Path(__file__).resolve().parents[2] / "launcher" / "addons" / "mga-fdlas" / "README.md",
            "weather-radar": Path(__file__).resolve().parents[2] / "launcher" / "addons" / "mga-wxradar" / "README.md",
        }
        target = docs.get(str(mod_id).strip().lower())
        if target is None or not target.is_file():
            self._set_status(f"Documentation for {mod_id!r} is not available in this checkout.")
            return False
        opened = QDesktopServices.openUrl(QUrl.fromLocalFile(str(target)))
        self._set_status(f"Opened {mod_id} documentation." if opened else f"Could not open {mod_id} documentation.")
        return bool(opened)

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

    @Property("QVariantMap", notify=liveChanged)
    def liveAvionicsState(self):
        """Normalized, read-only state shared by Panel Studio and trainer consumers."""
        return self._telemetry.avionicsState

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
        self._cockpit3d_editable_model_ids = {
            part.get("model_id", "") for part in graph.get("parts", []) if part.get("model_id")
        }
        self._cockpit3d_preview_url = ""
        self._cockpit3d_scene_url = preview.get("sceneUrl", "")
        self._cockpit3d_camera_frame = dict(preview.get("cameraFrame", {}) or {})
        self._cockpit3d_inventory = graph.get("inventory", [])
        self._cockpit3d_mesh_summary = (
            f"{graph.get('model_count', 0)} model references · {preview.get('meshPartCount', 0)} mesh parts · "
            f"{preview.get('faceCount', 0):,} faces · {preview.get('textureCount', 0)} textures"
        )
        self._cockpit3d_status = (
            f"3D cockpit ready · {self._selected_model_profile.get('name', 'FlightGear model profile')} · "
            f"{self._cockpit3d_mesh_summary}"
        )
        existing_cockpit_metadata = self._project.metadata.get("cockpit_3d", {})
        transform_overrides = deepcopy(existing_cockpit_metadata.get("transform_overrides", {}))
        self._project.metadata["cockpit_3d"] = {
            "transform_overrides": transform_overrides,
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
        self.displayStylesChanged.emit()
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
        if self._trainer_loading or self._trainer_instruments:
            return
        self._trainer_generation += 1
        generation = self._trainer_generation
        self._trainer_loading = True
        self._trainer_status = "Loading course artwork in background…"
        self.trainerChanged.emit()
        fg_root = os.environ.get("FG_ROOT", "")
        aircraft_root = self._selected_aircraft["path"] if self._selected_aircraft else self._configured_root
        task = _TrainerLoadTask(generation, aircraft_root, fg_root)
        task.signals.finished.connect(self._on_trainer_loaded)
        task.signals.failed.connect(self._on_trainer_load_failed)
        self._trainer_tasks[generation] = task
        self._trainer_pool.start(task)

    @Slot(int, object)
    def _on_trainer_loaded(self, generation: int, records):
        self._trainer_tasks.pop(generation, None)
        if generation != self._trainer_generation:
            return
        self._trainer_instruments = list(records or [])
        self._trainer_loading = False
        self._trainer_status = f"{len(self.trainerInstruments)} lessons ready" if self._trainer_instruments else "No matching instrument lesson artwork found"
        self.trainerChanged.emit()

    @Slot(int, str)
    def _on_trainer_load_failed(self, generation: int, message: str):
        self._trainer_tasks.pop(generation, None)
        if generation != self._trainer_generation:
            return
        self._trainer_instruments = []
        self._trainer_loading = False
        self._trainer_status = f"Trainer artwork unavailable · {message}"
        self.trainerChanged.emit()
        self._set_status(self._trainer_status)

    @Slot(str)
    def selectGarminTrainerDevice(self, device_id: str):
        supported = {"g5", "gns530", "g1000-pfd", "g1000-mfd", "gma1347"}
        if device_id not in supported:
            self._set_status(f"Unknown Garmin trainer device · {device_id}")
            return
        availability = {
            "g5": self._garmin_trainer_assets.get("g5Available", False),
            "gns530": self._garmin_trainer_assets.get("gns530Available", False),
            "g1000-pfd": self._garmin_trainer_assets.get("g1000Available", False),
            "g1000-mfd": self._garmin_trainer_assets.get("g1000Available", False),
            "gma1347": self._garmin_trainer_assets.get("gma1347Available", False),
        }
        if not availability.get(device_id, False):
            self._set_status(f"Required source artwork/model files not found · {device_id}")
            return
        # Defer artwork rendering and AC3D conversion until the trainer is opened.
        if device_id == "g5" and not self._garmin_g5_image_url:
            self._render_g5_trainer()
        elif device_id == "g1000-pfd" and not self._garmin_g1000_pfd_image_url:
            self._render_g1000_pfd()
        elif device_id == "g1000-mfd" and not self._garmin_g1000_eis_strip_url:
            source = self._garmin_trainer_assets.get("g1000EisStrip", "")
            self._garmin_g1000_eis_strip_url = render_g1000_eis_strip_data_url(
                source.replace("file://", "")
            ) if source else ""
        elif device_id == "gma1347" and not self._garmin_trainer_assets.get("gma1347SceneUrl"):
            source = self._garmin_trainer_assets.get("gma1347Ac", "")
            scene = build_gma1347_scene(source.replace("file://", "")) if source else None
            if scene:
                from PySide6.QtCore import QUrl
                scene_path = str(scene["scene_path"])
                self._garmin_trainer_assets.update({
                    "gma1347SceneUrl": QUrl.fromLocalFile(scene_path).toString(),
                    "gma1347ScenePath": scene_path,
                    "gma1347MeshObjects": scene["mesh_objects"],
                    "gma1347FaceCount": scene["face_count"],
                })
            else:
                self._set_status("GMA 1347 3D model conversion failed")
        self._garmin_trainer_device = device_id
        matching_courses = [
            course for course in self._garmin_curriculum
            if course.get("device") == device_id
        ]
        if not any(course["id"] == self._selected_garmin_course_id for course in matching_courses):
            self._selected_garmin_course_id = matching_courses[0]["id"] if matching_courses else ""
            self._selected_garmin_lesson_index = 0
        self.trainerChanged.emit()
        self._set_status(f"Garmin trainer selected · {device_id}")

    @Slot(str)
    def selectGarminTrainerCourse(self, course_id: str):
        course = next(
            (item for item in self._garmin_curriculum
             if item["id"] == str(course_id) and item.get("device") == self._garmin_trainer_device),
            None,
        )
        if course is None:
            self._set_status("Course is not assigned to the selected Garmin device")
            return
        self._selected_garmin_course_id = course["id"]
        self._selected_garmin_lesson_index = 0
        self.trainerChanged.emit()
        self._set_status(f"Garmin course selected · {course['title']}")

    @Slot(int)
    def selectGarminTrainerLesson(self, index: int):
        count = self.garminTrainerLessonCount
        if count <= 0:
            self._selected_garmin_lesson_index = 0
            return
        self._selected_garmin_lesson_index = max(0, min(count - 1, int(index)))
        self.trainerChanged.emit()

    @Slot(int)
    def stepGarminTrainerLesson(self, direction: int):
        count = self.garminTrainerLessonCount
        if count <= 0:
            return
        self._selected_garmin_lesson_index = max(
            0, min(count - 1, self._selected_garmin_lesson_index + (1 if direction > 0 else -1))
        )
        self.trainerChanged.emit()

    def _render_g5_trainer(self):
        svg_url = self._garmin_trainer_assets.get("g5Svg", "")
        if not svg_url:
            self._garmin_g5_image_url = ""
        else:
            self._garmin_g5_image_url = render_g5_data_url(
                svg_url.replace("file://", ""), self._garmin_trainer_state
            )
        self.trainerChanged.emit()

    def _prepare_live_trainer_snapshot(self, base_state, merge_function, device_name):
        """Build a one-shot trainer snapshot and a truthful import summary."""
        if not self._telemetry.connected:
            return None, "No fresh FlightGear packet · start the read-only telemetry feed first."

        merged, applied, skipped = merge_function(self._telemetry.avionicsState, base_state)
        if not applied:
            return None, f"No valid live {device_name} indications were available; existing trainer values were kept."

        skipped_text = ", ".join(skipped) if skipped else "none"
        status = (
            "Imported live: " + ", ".join(applied) +
            " · skipped unavailable/stale/invalid: " + skipped_text +
            " · one-shot snapshot; remaining fields are trainer data."
        )
        return merged, status

    @Slot(result=bool)
    def syncG5FromLive(self):
        """Import one fresh FlightGear snapshot into the local G5 trainer."""
        merged, status = self._prepare_live_trainer_snapshot(
            self._garmin_trainer_state,
            merge_g5_live_snapshot,
            "G5",
        )
        self._garmin_g5_live_sync_status = status
        if merged is None:
            self.trainerChanged.emit()
            return False
        self._garmin_trainer_state = merged
        self._render_g5_trainer()
        return True

    @Slot(float, float, float, float, float, float, float, float, float)
    def updateG5TrainerState(self, pitch: float, roll: float, airspeed: float,
                             altitude: float, baro: float, heading: float,
                             groundspeed: float, slip: float, selected_altitude: float):
        values = (pitch, roll, airspeed, altitude, baro, heading, groundspeed, slip, selected_altitude)
        if not all(math.isfinite(float(value)) for value in values):
            self._set_status("G5 trainer inputs must be finite numbers")
            return
        self._garmin_trainer_state.update({
            "pitch": max(-30.0, min(30.0, float(pitch))),
            "roll": max(-60.0, min(60.0, float(roll))),
            "airspeed": max(0.0, min(220.0, float(airspeed))),
            "altitude": max(-1000.0, min(25000.0, float(altitude))),
            "baro": max(26.0, min(33.0, float(baro))),
            "heading": float(heading) % 360.0,
            "groundspeed": max(0.0, min(250.0, float(groundspeed))),
            "slip": max(-1.0, min(1.0, float(slip))),
            "selectedAltitude": max(-1000.0, min(25000.0, float(selected_altitude))),
        })
        self._render_g5_trainer()

    @Slot()
    def toggleG5TrainerPower(self):
        self._garmin_trainer_state["powered"] = not self._garmin_trainer_state.get("powered", True)
        if not self._garmin_trainer_state["powered"]:
            self._garmin_g5_image_url = ""
            self.trainerChanged.emit()
        else:
            self._render_g5_trainer()

    @Slot()
    def resetG5Trainer(self):
        self._garmin_trainer_state = dict(DEFAULT_G5_STATE)
        self._garmin_g5_image_url = render_g5_data_url(
            self._garmin_trainer_assets.get("g5Svg", "").replace("file://", ""),
            self._garmin_trainer_state,
        ) if self._garmin_trainer_assets.get("g5Svg") else ""
        self.trainerChanged.emit()

    def _render_gns530_trainer(self):
        self._garmin_gns_image_url = render_gns530_data_url(self._garmin_gns_state)
        self.trainerChanged.emit()

    @Slot()
    def toggleGns530Power(self):
        state = self._garmin_gns_state
        state["powered"] = not bool(state.get("powered", True))
        state["message"] = "GPS NAV" if state["powered"] else "POWER OFF"
        self._render_gns530_trainer()

    @Slot()
    def resetGns530Trainer(self):
        self._garmin_gns_state = dict(DEFAULT_GNS530_STATE)
        self._render_gns530_trainer()

    @Slot(str)
    def setGns530Waypoint(self, identifier: str):
        value = re.sub(r"[^A-Z0-9]", "", str(identifier).upper())[:5]
        state = self._garmin_gns_state
        state["waypoint"] = value
        state["cursor_digit"] = min(int(state.get("cursor_digit", 0)), max(0, len(value)-1))
        state["message"] = "WAYPOINT EDITED"
        self._render_gns530_trainer()

    def _activate_gns530_direct_to(self):
        state = self._garmin_gns_state
        destination = str(state.get("waypoint", "")).upper().strip()
        if not re.fullmatch(r"[A-Z0-9]{3,5}", destination):
            state["message"] = "ENTER 3-5 CHARACTER IDENT"
            self._render_gns530_trainer()
            return
        # Compact local training waypoint database. It is not a navigation database.
        points = {
            "KSSI": (31.1518, -81.3913),
            "KJAX": (30.4941, -81.6879),
            "KCRG": (30.3363, -81.5144),
            "KSGJ": (29.9592, -81.3398),
            "KGNV": (29.6901, -82.2718),
            "KSAV": (32.1276, -81.2021),
            "KAGS": (33.3699, -81.9645),
        }
        origin = points["KSSI"]
        target = points.get(destination)
        if target:
            lat1, lon1 = map(math.radians, origin)
            lat2, lon2 = map(math.radians, target)
            dlat, dlon = lat2-lat1, lon2-lon1
            h = math.sin(dlat/2)**2 + math.cos(lat1)*math.cos(lat2)*math.sin(dlon/2)**2
            distance = 3440.065 * 2 * math.asin(min(1.0, math.sqrt(h)))
            bearing = (math.degrees(math.atan2(
                math.sin(dlon)*math.cos(lat2),
                math.cos(lat1)*math.sin(lat2)-math.sin(lat1)*math.cos(lat2)*math.cos(dlon)
            )) + 360) % 360
            state["distance_nm"] = round(distance, 1)
            state["bearing_deg"] = int(round(bearing)) % 360
            state["desired_track_deg"] = int(round(bearing)) % 360
            state["ete_min"] = int(round(distance / 120.0 * 60.0))
            state["flight_plan"] = ["KSSI", destination]
            state["active_destination"] = destination
            state["gps_status"] = "3D NAV"
            state["gps_satellites"] = 8
        else:
            state["active_destination"] = destination
            state["distance_nm"] = 24.6
            state["bearing_deg"] = 182
            state["desired_track_deg"] = 180
            state["ete_min"] = 18
            state["flight_plan"] = ["KSSI", destination]
            state["gps_status"] = "TRAINING"
        state["direct_to_active"] = False
        state["page"] = "NAV"
        state["message"] = f"DTO {destination} ACTIVE"

    @Slot(str)
    def pressGns530Button(self, button: str):
        button = str(button).lower()
        allowed = {"direct", "menu", "clr", "ent", "cdi", "obs", "msg", "fpl", "vnav", "proc", "c", "v", "rng"}
        if button not in allowed:
            return
        state = self._garmin_gns_state
        if not state.get("powered", True):
            if button == "c":
                self.toggleGns530Power()
            return
        if button == "direct":
            state["direct_to_active"] = True
            state["page"] = "DIRECT TO"
            state["selected_field"] = "waypoint"
            state["cursor_digit"] = 0
            state["message"] = "ENTER WAYPOINT IDENT"
        elif button == "menu":
            state["page"] = "MENU" if state["page"] != "MENU" else "NAV"
            state["message"] = "MAIN MENU" if state["page"] == "MENU" else "GPS NAV"
        elif button == "clr":
            if state["page"] == "DIRECT TO":
                state["direct_to_active"] = False
                state["page"] = "NAV"
                state["message"] = "DIRECT TO CANCELLED"
            elif state["page"] != "NAV":
                state["page"] = "NAV"
                state["message"] = "GPS NAV"
            else:
                state["waypoint"] = ""
                state["message"] = "CLEAR"
        elif button == "ent":
            if state["page"] == "DIRECT TO" or state.get("direct_to_active"):
                self._activate_gns530_direct_to()
                return
            if state["page"] == "MENU":
                pages = ["NAV", "FLIGHT PLAN", "DIRECT TO", "PROCEDURES", "VNAV", "MESSAGES"]
                index = int(state.get("menu_cursor",0)) % len(pages)
                state["page"] = pages[index]
                state["message"] = state["page"]
            elif state["page"] == "FLIGHT PLAN":
                state["message"] = "LEG SELECTED"
            else:
                state["message"] = "ENTRY ACCEPTED"
        elif button == "c":
            state["com_active"], state["com_standby"] = state["com_standby"], state["com_active"]
            state["message"] = "COM FREQUENCIES SWAPPED"
        elif button == "v":
            state["nav_active"], state["nav_standby"] = state["nav_standby"], state["nav_active"]
            state["message"] = "VLOC FREQUENCIES SWAPPED"
        elif button == "cdi":
            state["cdi_source"] = "VLOC" if state["cdi_source"] == "GPS" else "GPS"
            state["message"] = "CDI SOURCE " + state["cdi_source"]
        elif button == "obs":
            state["obs_mode"] = not bool(state.get("obs_mode", False))
            state["page"] = "OBS" if state["obs_mode"] else "NAV"
            state["message"] = "OBS MODE " + ("ON" if state["obs_mode"] else "OFF")
        elif button == "msg":
            state["page"] = "MSG"
            state["message"] = "MESSAGES"
        elif button == "fpl":
            state["page"] = "FLIGHT PLAN"
            state["cursor"] = 0
            state["message"] = "ACTIVE FLIGHT PLAN"
        elif button == "vnav":
            state["page"] = "VNAV"
            state["message"] = "VERTICAL NAVIGATION"
        elif button == "proc":
            state["page"] = "PROCEDURES"
            state["procedure_cursor"] = 0
            state["message"] = "PROCEDURE SELECT"
        elif button == "rng":
            self.turnGns530Knob("range", 1)
            return
        self._render_gns530_trainer()

    @Slot(str, int)
    def turnGns530Knob(self, knob: str, direction: int):
        direction = 1 if int(direction) >= 0 else -1
        state = self._garmin_gns_state
        if not state.get("powered", True):
            return
        ranges = [0.5, 1, 2, 5, 10, 20, 40, 80, 200, 300]
        if knob == "range":
            i = max(0, min(len(ranges)-1, int(state["range_index"]) + direction))
            state["range_index"], state["range_nm"] = i, ranges[i]
        elif knob in {"com", "com-inner"}:
            field = "com_active" if state.get("selected_frequency") == "COM ACTIVE" else "com_standby"
            try: value = float(state[field]) + direction*0.025
            except (TypeError,ValueError): value = 121.5
            state[field] = f"{max(118.0,min(136.975,value)):07.3f}"
        elif knob == "com-outer":
            state["selected_frequency"] = "COM ACTIVE" if state.get("selected_frequency") == "COM STANDBY" else "COM STANDBY"
        elif knob in {"nav", "nav-inner"}:
            field = "nav_active" if state.get("selected_frequency") == "VLOC ACTIVE" else "nav_standby"
            try: value = float(state[field]) + direction*0.05
            except (TypeError,ValueError): value = 108.0
            state[field] = f"{max(108.0,min(117.95,value)):06.2f}"
        elif knob == "nav-outer":
            state["selected_frequency"] = "VLOC ACTIVE" if state.get("selected_frequency") == "VLOC STANDBY" else "VLOC STANDBY"
        elif knob == "gps-outer":
            if state.get("page") == "DIRECT TO":
                state["cursor_digit"] = max(0,min(4,int(state.get("cursor_digit",0))+direction))
            elif state.get("page") == "MENU":
                state["menu_cursor"] = (int(state.get("menu_cursor",0))+direction) % 6
            elif state.get("page") == "FLIGHT PLAN":
                state["cursor"] = max(0,min(len(state.get("flight_plan",[]))-1,int(state.get("cursor",0))+direction))
            elif state.get("page") == "PROCEDURES":
                state["procedure_cursor"] = max(0,min(len(state.get("procedures",[]))-1,int(state.get("procedure_cursor",0))+direction))
        elif knob == "gps-inner":
            if state.get("page") == "DIRECT TO":
                ident = list((str(state.get("waypoint","KJAX")).upper()+"     ")[:5])
                digit = int(state.get("cursor_digit",0))%5
                alphabet = " ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789"
                current = ident[digit]
                index = alphabet.find(current)
                ident[digit] = alphabet[(max(0,index)+direction)%len(alphabet)]
                state["waypoint"] = "".join(ident).strip() or "K"
            elif state.get("page") == "OBS":
                state["obs_course"] = (int(state.get("obs_course",270))+direction) % 360
            elif state.get("page") == "NAV":
                state["range_index"] = max(0,min(len(ranges)-1,int(state["range_index"])+direction))
                state["range_nm"] = ranges[state["range_index"]]
        state["message"] = {
            "range":"RANGE "+str(state["range_nm"])+" NM",
            "com":"COM FREQUENCY",
            "com-inner":"COM FREQUENCY",
            "com-outer":str(state.get("selected_frequency","COM STANDBY")),
            "nav":"VLOC FREQUENCY",
            "nav-inner":"VLOC FREQUENCY",
            "nav-outer":str(state.get("selected_frequency","VLOC STANDBY")),
            "gps-outer":"GPS CURSOR",
            "gps-inner":"GPS ENTRY",
        }.get(knob,state.get("message","GPS NAV"))
        self._render_gns530_trainer()

    @Slot(str)
    def setGns530Waypoint(self, identifier: str):
        value = re.sub(r"[^A-Z0-9]", "", str(identifier).upper())[:5]
        state = self._garmin_gns_state
        state["waypoint"] = value
        state["cursor_digit"] = min(int(state.get("cursor_digit",0)),max(0,len(value)-1))
        state["message"] = "WAYPOINT EDITED"
        self._render_gns530_trainer()

    def _render_g1000_pfd(self):
        source = self._garmin_trainer_assets.get("g1000Pfd", "")
        self._garmin_g1000_pfd_image_url = (
            render_g1000_pfd_data_url(source.replace("file://", ""), self._garmin_g1000_pfd_state)
            if source else ""
        )
        self.trainerChanged.emit()

    @Slot(result=bool)
    def syncG1000PfdFromLive(self):
        """Import one fresh FlightGear snapshot into the local G1000 PFD trainer."""
        merged, status = self._prepare_live_trainer_snapshot(
            self._garmin_g1000_pfd_state,
            merge_g1000_pfd_live_snapshot,
            "G1000 PFD",
        )
        self._garmin_g1000_pfd_live_sync_status = status
        if merged is None:
            self.trainerChanged.emit()
            return False

        # Keep selected bugs and navigation-source selection under trainer control.
        merged["headingBug"] = self._garmin_g1000_state.get("heading_bug", 274)
        merged["cdiSource"] = self._garmin_g1000_state.get("cdi_source", "GPS")
        self._garmin_g1000_pfd_state = merged
        self._render_g1000_pfd()
        return True

    @Slot(float, float, float, float, float, float, float, float, float)
    def updateG1000PfdState(self, pitch: float, roll: float, slip: float,
                            airspeed: float, altitude: float, vsi: float,
                            baro: float, heading: float, selected_altitude: float):
        values = (pitch, roll, slip, airspeed, altitude, vsi, baro, heading, selected_altitude)
        if not all(math.isfinite(float(value)) for value in values):
            self._set_status("G1000 PFD trainer inputs must be finite numbers")
            return
        state = self._garmin_g1000_pfd_state
        state.update({
            "pitch": max(-80.0, min(80.0, float(pitch))),
            "roll": max(-180.0, min(180.0, float(roll))),
            "slip": max(-1.0, min(1.0, float(slip))),
            "airspeed": max(0.0, min(300.0, float(airspeed))),
            "altitude": max(-1000.0, min(60000.0, float(altitude))),
            "vsi": max(-4500.0, min(4500.0, float(vsi))),
            "baro": max(26.0, min(33.0, float(baro))),
            "heading": float(heading) % 360.0,
            "selectedAltitude": max(-1000.0, min(60000.0, float(selected_altitude))),
            "headingBug": self._garmin_g1000_state.get("heading_bug", 274),
            "cdiSource": self._garmin_g1000_state.get("cdi_source", "GPS"),
            "tas": float(airspeed) + 5.0,
            "groundspeed": max(0.0, min(400.0, float(airspeed) - 4.0)),
        })
        self._render_g1000_pfd()

    @Slot(str)
    def selectG1000MfdPage(self, page: str):
        supported = {"MAP", "FLIGHT PLAN", "DIRECT TO", "EIS", "NEAREST", "CHECKLIST", "TRAFFIC"}
        page = str(page).upper()
        if page not in supported:
            return
        self._garmin_g1000_state["mfd_page"] = page
        self._garmin_g1000_state["message"] = page
        self.trainerChanged.emit()

    @Slot(str)
    def pressG1000Control(self, control: str):
        state = self._garmin_g1000_state
        control = str(control).upper()
        if control == "DIRECT TO":
            self.selectG1000MfdPage("DIRECT TO")
        elif control in {"FPL", "PROC", "MENU"}:
            self.selectG1000MfdPage({"FPL":"FLIGHT PLAN", "PROC":"NEAREST", "MENU":"CHECKLIST"}[control])
        elif control == "CDI":
            sources = ["GPS", "NAV1", "NAV2"]
            current = state.get("cdi_source", "GPS")
            state["cdi_source"] = sources[(sources.index(current) + 1) % len(sources)] if current in sources else "GPS"
            state["message"] = "CDI " + state["cdi_source"]
        elif control == "BARO+":
            state["baro_inhg"] = min(33.0, round(state["baro_inhg"] + 0.01, 2))
            self._garmin_g1000_pfd_state["baro"] = state["baro_inhg"]
        elif control == "BARO-":
            state["baro_inhg"] = max(26.0, round(state["baro_inhg"] - 0.01, 2))
            self._garmin_g1000_pfd_state["baro"] = state["baro_inhg"]
        elif control == "HDG+":
            state["heading_bug"] = (state["heading_bug"] + 1) % 360
        elif control == "HDG-":
            state["heading_bug"] = (state["heading_bug"] - 1) % 360
        elif control.startswith("SOFTKEY"):
            state["softkey_last"] = int(control.replace("SOFTKEY", "") or 0)
            state["message"] = f"SOFTKEY {state['softkey_last'] + 1:02d}"
        self._garmin_g1000_pfd_state["headingBug"] = state["heading_bug"]
        self._garmin_g1000_pfd_state["cdiSource"] = state["cdi_source"]
        if control in {"CDI", "HDG+", "HDG-", "BARO+", "BARO-"}:
            self._render_g1000_pfd()
        self.trainerChanged.emit()

    @Slot(str)
    def activateGma1347Mesh(self, mesh_object_name: str):
        name = str(mesh_object_name).upper()
        # Longest keys first so COM1MIC is not mistaken for COM1.
        object_to_control = [
            ("COM1MIC", "com1mic"), ("COM2MIC", "com2mic"), ("COM3MIC", "com3mic"),
            ("MKRMUTE", "marker_mute"), ("HISENS", "high_sens"),
            ("COM12", "com12"), ("COM1", "com1"), ("COM2", "com2"),
            ("COM3", "com3"), ("TEL", "tel"), ("PA", "pa"),
            ("SPKR", "speaker"), ("DME", "dme"), ("ADF", "adf"),
            ("AUX", "aux"), ("MANSQ", "mansq"), ("PILOT", "pilot"),
            ("COPLT", "copilot"), ("PLAY", "play"),
        ]
        for token, control in object_to_control:
            if token in name:
                self.toggleGma1347Control(control)
                return
        self._set_status(f"GMA mesh hit · {mesh_object_name} (no mapped control)")

    @Slot(str)
    def toggleGma1347Control(self, control: str):
        key = str(control).lower()
        if key in self._garmin_gma_state:
            self._garmin_gma_state[key] = not bool(self._garmin_gma_state[key])
            self.trainerChanged.emit()

    @Slot(str)
    def selectTrainerCourse(self, course_id: str):
        if not any(c["id"] == course_id for c in self._trainer_courses):
            return
        if self._selected_trainer_course_id == course_id:
            return
        self._selected_trainer_course_id = course_id
        self._trainer_status = f"{len(self.trainerInstruments)} lessons in selected course" if self._trainer_instruments else self._trainer_status
        self.trainerChanged.emit()

    @Slot(str)
    def selectDisplayStyle(self, style_id: str):
        style_id = str(style_id)
        if style_id not in self._display_styles:
            self._set_status(f"Unknown cockpit display profile · {style_id}")
            return
        self._selected_display_style_id = style_id
        self.displayStylesChanged.emit()
        style = self._display_styles[style_id]
        self._set_status(f"Display architecture profile selected · {style.get('name', style_id)}")

    @Slot()
    def addSelectedDisplayStyleToCanvas(self):
        style = self._display_styles.get(self._selected_display_style_id)
        if not style:
            self._set_status("Select an OEM display architecture profile first.")
            return
        layout = display_profile_layout(style, self._panel_width, self._panel_height)
        if not layout:
            self._set_status(
                "This profile has no published fixed display count. No screen placeholders were invented; "
                "use its architecture notes and trainer course instead."
            )
            return
        self._snapshot()
        source_urls = list(style.get("sources", []))
        for slot in layout:
            optional = bool(slot.get("optional", False))
            component = Component(
                kind="display",
                family=f"OEM reference · {style.get('family', 'display')}",
                name=f"{style.get('name', 'OEM profile')} · {slot['role']}",
                x=slot["x"], y=slot["y"],
                width=slot["width"], height=slot["height"],
                properties={
                    "unit": slot.get("size_label", ""),
                    "property_path": "",
                    "source_file": "",
                    "description": (
                        "Editable PSIR reference placeholder for the " + slot["role"] +
                        ". This is not OEM software, a live FlightGear display, certified artwork, "
                        "or proof this equipment is installed." +
                        (" Optional equipment; verify the specific aircraft fit." if optional else "")
                    ),
                    "display_style_id": self._selected_display_style_id,
                    "display_role": slot["role"],
                    "display_aspect": slot.get("aspect", ""),
                    "display_optional": optional,
                    "implementation_status": style.get("implementation_status", "layout-profile-only"),
                    "reference_source_urls": source_urls,
                },
                source={
                    "source_type": "oem-display-profile",
                    "display_style_id": self._selected_display_style_id,
                    "source_urls": source_urls,
                },
            )
            self._project.components.append(component)
        self._project.metadata["oem_display_profile"] = {
            "id": self._selected_display_style_id,
            "name": style.get("name", ""),
            "implementation_status": style.get("implementation_status", "layout-profile-only"),
            "source_urls": source_urls,
            "placeholder_count": len(layout),
        }
        self._selected_component_id = self._project.components[-1].id
        self.projectChanged.emit()
        self.selectedComponentChanged.emit()
        self._mark_dirty()
        self._refresh_system_graph()
        self._set_status(
            f"Added {len(layout)} editable reference display placeholder(s) · {style.get('name', '')}. "
            "No OEM software or aircraft source files were changed."
        )

    @Slot(str, result=bool)
    def selectOemTrainerCourseForDisplayStyle(self, style_id: str):
        course = next(
            (item for item in self._oem_trainer_courses if item.get("display_style_id") == str(style_id)),
            None,
        )
        if course is None:
            self._set_status("No OEM trainer course is linked to this display profile.")
            return False
        self._selected_oem_trainer_course_id = course["id"]
        self._selected_oem_trainer_lesson_index = 0
        self.trainerChanged.emit()
        self._set_status(f"OEM familiarization course selected · {course['title']}")
        return True

    @Slot(str)
    def selectOemTrainerCourse(self, course_id: str):
        course = next((item for item in self._oem_trainer_courses if item["id"] == str(course_id)), None)
        if course is None:
            self._set_status(f"Unknown OEM trainer course · {course_id}")
            return
        self._selected_oem_trainer_course_id = course["id"]
        self._selected_oem_trainer_lesson_index = 0
        self.trainerChanged.emit()
        self._set_status(f"OEM familiarization course selected · {course['title']}")

    @Slot(int)
    def selectOemTrainerLesson(self, index: int):
        count = self.oemTrainerLessonCount
        if count <= 0:
            self._selected_oem_trainer_lesson_index = 0
            return
        self._selected_oem_trainer_lesson_index = max(0, min(count - 1, int(index)))
        self.trainerChanged.emit()

    @Slot(int)
    def stepOemTrainerLesson(self, direction: int):
        count = self.oemTrainerLessonCount
        if count <= 0:
            return
        self._selected_oem_trainer_lesson_index = max(
            0, min(count - 1, self._selected_oem_trainer_lesson_index + (1 if direction > 0 else -1))
        )
        self.trainerChanged.emit()

    def _refresh_system_graph(self):
        """Debounce graph rebuilds (especially drag edits) and keep parsing off the UI thread."""
        self._system_graph_generation += 1
        self._system_graph_pending = True
        self._system_graph_timer.start()
        self.systemGraphChanged.emit()

    @Slot()
    def _start_system_graph_task(self):
        if self._system_graph_running or not self._system_graph_pending:
            return
        self._system_graph_pending = False
        self._system_graph_running = True
        generation = self._system_graph_generation
        root = self._selected_aircraft["path"] if self._selected_aircraft else self._project.aircraft_root
        task = _SystemGraphTask(generation, deepcopy(self._project.components), root)
        task.signals.finished.connect(self._on_system_graph_finished)
        task.signals.failed.connect(self._on_system_graph_failed)
        self._system_graph_tasks[generation] = task
        self._system_graph_pool.start(task)
        self.systemGraphChanged.emit()

    @Slot(int, object)
    def _on_system_graph_finished(self, generation: int, graph):
        self._system_graph_tasks.pop(generation, None)
        self._system_graph_running = False
        if generation == self._system_graph_generation:
            self._system_graph = graph
        if self._system_graph_pending:
            self._system_graph_timer.start(0)
        else:
            self.systemGraphChanged.emit()

    @Slot(int, str)
    def _on_system_graph_failed(self, generation: int, message: str):
        self._system_graph_tasks.pop(generation, None)
        self._system_graph_running = False
        if generation == self._system_graph_generation:
            self._system_graph = {
                "nodes": [], "edges": [], "summary": f"Systems graph failed · {message}",
                "unresolved": 0, "files_scanned": 0,
            }
        if self._system_graph_pending:
            self._system_graph_timer.start(0)
        else:
            self.systemGraphChanged.emit()

    def _refresh_foundry_assets(self):
        try:
            roots = [self._active_foundry_root(), default_export_root()]
            self._foundry_assets = scan_foundry_libraries(roots)
            self._foundry_status = (
                f"Foundry ready · {len(self._foundry_assets)} editable vector master(s) · "
                f"project export: {self._active_foundry_root()}"
            )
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
            if launch_foundry(self._active_foundry_root()):
                self._set_status(f"Flight Asset Foundry launched · output folder: {self._active_foundry_root()}")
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
            result = vectorize_instrument_definition(definition, context, component.name, str(self._active_foundry_root()))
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
        self._active_foundry_root().mkdir(parents=True, exist_ok=True)
        processed = process_asset(
            asset, self._active_foundry_root(), profile_name="decals_logos",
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
    def requestCatalogThumbnail(self, item_id: str):
        item = next((entry for entry in self._catalog_items if entry["id"] == item_id), None)
        if item is None or item.get("previewUrl") or item_id in self._catalog_thumbnail_pending:
            return
        self._catalog_thumbnail_pending.add(item_id)
        context = self._selected_aircraft["path"] if self._selected_aircraft else str(Path(item["path"]).parent.parent)
        task = _CatalogThumbnailTask(item_id, item["path"], context)
        task.signals.finished.connect(self._catalog_thumbnail_ready)
        task.signals.failed.connect(self._catalog_thumbnail_failed)
        self._catalog_thumbnail_pool.start(task)

    def _catalog_thumbnail_ready(self, item_id: str, rendered: dict):
        self._catalog_thumbnail_pending.discard(item_id)
        item = next((entry for entry in self._catalog_items if entry["id"] == item_id), None)
        if item is None:
            return
        item["previewUrl"] = rendered.get("preview_url", "")
        item["renderStatus"] = rendered.get("render_status", "Rendered")
        item["previewWarnings"] = rendered.get("warnings", [])
        item["layerCount"] = rendered.get("layer_count", item.get("layerCount", 0))
        if self._catalog_selection.get("id") == item_id:
            self._catalog_selection = dict(item)
            self.catalogSelectionChanged.emit()
        self.catalogChanged.emit()

    def _catalog_thumbnail_failed(self, item_id: str, error: str):
        self._catalog_thumbnail_pending.discard(item_id)
        item = next((entry for entry in self._catalog_items if entry["id"] == item_id), None)
        if item is not None:
            item["renderStatus"] = f"Preview failed: {error}"
            self.catalogChanged.emit()

    @Slot(str)
    def selectMarketCatalogItem(self, item_id: str):
        item = next((entry for entry in self._market_catalog_items if entry["id"] == item_id), None)
        self._market_catalog_selection = dict(item) if item else {}
        self.catalogSelectionChanged.emit()
        if item:
            self._set_status(f"Selected market database record · {item['name']}")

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
        drop = getattr(self, "_catalog_drop_position", None)
        if drop is not None:
            # Dropped from the cockpit palette: centre the instrument on the drop point.
            pos_x = max(0.0, float(drop[0]) - width / 2)
            pos_y = max(0.0, float(drop[1]) - height / 2)
        else:
            pos_x = 36 + (len(self._project.components) % 4) * (width + 20)
            pos_y = 36 + (len(self._project.components) // 4) * (height + 20)
        component = Component(
            kind="instrument",
            family="FlightGear XML instrument",
            name=item["name"],
            x=pos_x,
            y=pos_y,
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

    @Slot(str, float, float)
    def addCatalogItemAt(self, item_id: str, x: float, y: float):
        """Add a catalogue instrument centred where it was dropped on the 2D panel."""
        self._catalog_drop_position = (x, y)
        try:
            self.addCatalogItem(item_id)
        finally:
            self._catalog_drop_position = None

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
        self.displayStylesChanged.emit()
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

    @Slot(str, float, float, float)
    def updateCockpitModelTranslation(self, model_id: str, dx: float, dy: float, dz: float):
        """Store a project-only 3D translation delta in FlightGear X/Y/Z axes (metres)."""
        if model_id not in self._cockpit3d_editable_model_ids:
            self._set_status("Selected model has no editable mesh geometry")
            return
        values = (float(dx), float(dy), float(dz))
        if not all(math.isfinite(value) for value in values):
            self._set_status("3D translation must contain finite numbers")
            return
        values = tuple(max(-5.0, min(5.0, value)) for value in values)
        self._snapshot()
        cockpit = self._project.metadata.setdefault("cockpit_3d", {})
        overrides = cockpit.setdefault("transform_overrides", {})
        current = dict(overrides.get(model_id, {}))
        if all(abs(value) < 1e-9 for value in values):
            current.pop("translationFg", None)
        else:
            current["translationFg"] = list(values)
        if current.get("rotationSceneDeg") or current.get("scaleScene"):
            overrides[model_id] = current
        elif current:
            overrides[model_id] = current
        else:
            overrides.pop(model_id, None)
        self.projectChanged.emit()
        self._mark_dirty()
        self.cockpit3dChanged.emit()
        self._set_status(
            f"Project 3D offset · {model_id} · X {values[0]:+.3f} m, "
            f"Y {values[1]:+.3f} m, Z {values[2]:+.3f} m"
        )

    @Slot(str, float, float, float, float, float, float, float, float, float)
    def updateCockpitModelTransform(self, model_id: str, dx: float, dy: float, dz: float,
                                    rx: float, ry: float, rz: float,
                                    sx: float, sy: float, sz: float):
        """Persist project-only scene-space rotation and scale with FG-metre translation."""
        if model_id not in self._cockpit3d_editable_model_ids:
            self._set_status("Selected model has no editable mesh geometry")
            return
        values = tuple(float(v) for v in (dx, dy, dz, rx, ry, rz, sx, sy, sz))
        if not all(math.isfinite(v) for v in values):
            self._set_status("3D transform values must be finite numbers")
            return
        dx, dy, dz = (max(-5.0, min(5.0, v)) for v in values[:3])
        rx, ry, rz = (max(-360.0, min(360.0, v)) for v in values[3:6])
        sx, sy, sz = (max(0.05, min(20.0, v)) for v in values[6:9])
        self._snapshot()
        cockpit = self._project.metadata.setdefault("cockpit_3d", {})
        overrides = cockpit.setdefault("transform_overrides", {})
        identity = (abs(dx) < 1e-9 and abs(dy) < 1e-9 and abs(dz) < 1e-9
                    and abs(rx) < 1e-9 and abs(ry) < 1e-9 and abs(rz) < 1e-9
                    and abs(sx - 1.0) < 1e-9 and abs(sy - 1.0) < 1e-9 and abs(sz - 1.0) < 1e-9)
        if identity:
            overrides.pop(model_id, None)
        else:
            overrides[model_id] = {
                "translationFg": [dx, dy, dz],
                "rotationSceneDeg": [rx, ry, rz],
                "scaleScene": [sx, sy, sz],
            }
        self.projectChanged.emit()
        self._mark_dirty()
        self.cockpit3dChanged.emit()
        self._set_status(f"3D transform applied · {model_id} · rotation {rx:.1f}, {ry:.1f}, {rz:.1f}° · scale {sx:.3f}, {sy:.3f}, {sz:.3f}")

    @Slot(str)
    def beginCockpitModelDrag(self, model_id: str):
        if model_id not in self._cockpit3d_editable_model_ids:
            self._set_status("Selected model has no editable mesh geometry")
            return
        self._cockpit3d_drag_snapshot = deepcopy(self._project.to_dict())
        self._cockpit3d_drag_model_id = model_id

    @Slot(str, float, float, float)
    def previewCockpitModelTranslation(self, model_id: str, dx: float, dy: float, dz: float):
        if model_id != self._cockpit3d_drag_model_id or self._cockpit3d_drag_snapshot is None:
            return
        values = (float(dx), float(dy), float(dz))
        if not all(math.isfinite(value) for value in values):
            return
        values = tuple(max(-5.0, min(5.0, value)) for value in values)
        overrides = self._project.metadata.setdefault("cockpit_3d", {}).setdefault("transform_overrides", {})
        current = dict(overrides.get(model_id, {}))
        if all(abs(value) < 1e-9 for value in values):
            current.pop("translationFg", None)
        else:
            current["translationFg"] = list(values)
        if current:
            overrides[model_id] = current
        else:
            overrides.pop(model_id, None)
        self.cockpit3dChanged.emit()

    @Slot()
    def finishCockpitModelDrag(self):
        if self._cockpit3d_drag_snapshot is None:
            return
        snapshot = self._cockpit3d_drag_snapshot
        model_id = self._cockpit3d_drag_model_id
        self._cockpit3d_drag_snapshot = None
        self._cockpit3d_drag_model_id = ""
        if self._project.to_dict() != snapshot:
            self._undo_stack.append(snapshot)
            if len(self._undo_stack) > 60:
                self._undo_stack.pop(0)
            self._redo_stack.clear()
            self.projectChanged.emit()
            self._mark_dirty()
            delta = self._project.metadata.get("cockpit_3d", {}).get("transform_overrides", {}).get(model_id, {}).get("translationFg", [0, 0, 0])
            self._set_status(f"Moved {model_id} · X {delta[0]:+.3f} m, Y {delta[1]:+.3f} m, Z {delta[2]:+.3f} m")

    @Slot()
    def cancelCockpitModelDrag(self):
        if self._cockpit3d_drag_snapshot is None:
            return
        snapshot = self._cockpit3d_drag_snapshot
        self._cockpit3d_drag_snapshot = None
        self._cockpit3d_drag_model_id = ""
        self._restore(snapshot)
        self.cockpit3dChanged.emit()
        self._set_status("3D move cancelled")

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
        allowed_numeric = {"x", "y", "width", "height", "rotation"}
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
                setattr(component, field, numeric)
            elif field == "rotation":
                component.properties["rotation_deg"] = ((numeric + 180.0) % 360.0) - 180.0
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
            self._project_file_path = str(Path(path).expanduser().resolve())
            self._dirty = False
            self.dirtyChanged.emit()
            self.projectChanged.emit()
            self._refresh_foundry_assets()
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
            self._project_file_path = str(Path(path).expanduser().resolve())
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
            self._refresh_foundry_assets()
        except Exception as exc:
            self._set_status(f"Project load failed · {exc}")

    @Slot()
    def newProject(self):
        self._panel_generation += 1
        if self._panel_loading:
            self._panel_loading = False
            self.panelLoadingChanged.emit()
        self._project = AircraftProject()
        self._project_file_path = ""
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
        self._refresh_foundry_assets()
