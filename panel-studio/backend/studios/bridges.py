"""Qt bridges for the studios: each studio's logic module behind a small QObject for QML.

Network and file work runs on a worker thread; results come back through a queued signal, so the window never
waits on the network. Every bridge has an offline switch: when it is on, nothing is fetched and the saved
answers are shown with their age.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import threading
import time
import traceback
from datetime import datetime, timezone
from pathlib import Path

from PySide6.QtCore import QObject, Property, Signal, Slot, QUrl

from . import store, weather, model, hangar, demos, world, taf

TABS = ("panel", "weather", "model", "hangar", "demo", "sound", "world")


def fgfs_mga_command() -> str | None:
    """The fgfs-mga launcher: the installed one, else this checkout's."""
    p = shutil.which("fgfs-mga") or str(Path.home() / ".local" / "bin" / "fgfs-mga")
    if p and os.path.isfile(p) and os.access(p, os.X_OK):
        return p
    root = store.repo_root()
    if root and (root / "launcher" / "src" / "fgfs-mga").is_file():
        return str(root / "launcher" / "src" / "fgfs-mga")
    return None


def start_detached(argv: list[str]) -> bool:
    try:
        subprocess.Popen(argv, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                         start_new_session=True)
        return True
    except OSError:
        return False


def last_loaded_aircraft() -> str:
    """The -set.xml FlightGear loaded last, from ~/.fgfs/fgfs.log (or its kept copies), or ''."""
    home = Path(os.environ.get("FG_HOME") or Path.home() / ".fgfs")
    for name in ("fgfs.log", "fgfs.log.1", "fgfs.log.2"):
        p = home / name
        try:
            text = p.read_text(errors="replace")[-2_000_000:]
        except OSError:
            continue
        hits = [ln for ln in text.splitlines() if "-set.xml" in ln and ("Loading aircraft" in ln or "aircraft-dir" in ln
                                                                        or "Reading aircraft" in ln)]
        for ln in reversed(hits):
            for tok in ln.replace("'", " ").replace('"', " ").split():
                if tok.endswith("-set.xml") and os.path.isfile(tok):
                    return tok
    return ""


class _Worker(QObject):
    done = Signal(str, object)

    def run(self, key, fn, *args):
        def go():
            try:
                res = fn(*args)
            except Exception as e:          # shown in the studio's status line, never a crash
                res = {"error": "%s: %s" % (e.__class__.__name__, e), "trace": traceback.format_exc(limit=3)}
            self.done.emit(key, res)
        threading.Thread(target=go, daemon=True).start()


class StudioBridge(QObject):
    """What every studio shares: the tab, offline mode, status line, fgfs-mga and the plane loaded last."""
    changed = Signal()

    def __init__(self, start_tab="panel", fg_root="", aircraft_root=""):
        super().__init__()
        prefs = store.read_json(store.config_dir() / "studio.json", {}) or {}
        self._tab = start_tab if start_tab in TABS else (prefs.get("tab") if prefs.get("tab") in TABS else "panel")
        self._offline = bool(prefs.get("offline", False))
        self.fg_root = fg_root
        self.aircraft_root = aircraft_root

    def _save(self):
        store.write_json(store.config_dir() / "studio.json", {"tab": self._tab, "offline": self._offline})

    @Property(str, notify=changed)
    def tab(self):
        return self._tab

    @Slot(str)
    def setTab(self, t):
        if t in TABS and t != self._tab:
            self._tab = t
            self._save()
            self.changed.emit()

    @Property(bool, notify=changed)
    def offline(self):
        return self._offline

    @Slot(bool)
    def setOffline(self, v):
        self._offline = bool(v)
        self._save()
        self.changed.emit()

    @Property(str, notify=changed)
    def fgfsMga(self):
        return fgfs_mga_command() or ""

    @Property(str, notify=changed)
    def lastLoaded(self):
        return last_loaded_aircraft()

    @Slot(str, result=bool)
    def openUrl(self, url):
        """Only the studio's own fixed links (the user's SKYNET WX page), in the desktop browser."""
        if url != weather.SKYNET_WX:
            return False
        from PySide6.QtGui import QDesktopServices
        return QDesktopServices.openUrl(QUrl(url))

    @Slot(str, result=str)
    def copyText(self, text):
        from PySide6.QtGui import QGuiApplication
        QGuiApplication.clipboard().setText(text)
        return "copied"


class WeatherBridge(QObject):
    changed = Signal()

    def __init__(self, studio: StudioBridge):
        super().__init__()
        self.studio = studio
        self._w = _Worker()
        self._w.done.connect(self._done)
        plan = weather.load_plan()
        self._station = (store.read_json(store.config_dir() / "studio.json", {}) or {}).get("station") or "KEZM"
        self._metar = {}
        self._taf = {}
        self._near = {}
        self._winds = {}
        self._sat = {}
        self._info = {}
        self._plan = plan
        self._busy = 0
        self._status = ""
        self._alt = 3000
        self._built = ""
        self._built_err = ""

    # -- properties
    @Property(str, notify=changed)
    def station(self):
        return self._station

    @Property("QVariantMap", notify=changed)
    def metar(self):
        return self._metar

    @Property("QVariantMap", notify=changed)
    def taf(self):
        return self._taf

    @Property("QVariantMap", notify=changed)
    def tafsNear(self):
        return self._near

    @Property("QVariantMap", notify=changed)
    def winds(self):
        return self._winds

    @Property("QVariantMap", notify=changed)
    def satellite(self):
        return self._sat

    @Property("QVariantMap", notify=changed)
    def info(self):
        return self._info

    @Property("QVariantMap", notify=changed)
    def plan(self):
        return self._plan

    @Property(bool, notify=changed)
    def busy(self):
        return self._busy > 0

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property("QVariantList", notify=changed)
    def presets(self):
        return weather.PRESETS

    @Property("QVariantList", notify=changed)
    def sectors(self):
        return [{"id": s["id"], "title": "%s (%s)" % (s["title"], s["sat"].replace("GOES", "GOES-"))} for s in weather.SECTORS]

    @Property(str, notify=changed)
    def builtMetar(self):
        return self._built

    @Property(str, notify=changed)
    def builtError(self):
        return self._built_err

    @Property("QVariantMap", notify=changed)
    def builtDecoded(self):
        return weather.decode_metar(self._built) if self._built else {}

    @Property(str, notify=changed)
    def skynetUrl(self):
        return weather.SKYNET_WX

    # -- actions
    @Slot(str)
    def setStation(self, s):
        try:
            self._station = weather.check_station(s)
        except ValueError as e:
            self._status = str(e)
            self.changed.emit()
            return
        prefs = store.read_json(store.config_dir() / "studio.json", {}) or {}
        prefs["station"] = self._station
        store.write_json(store.config_dir() / "studio.json", prefs)
        self.refresh()

    @Slot(int)
    def setAltitude(self, ft):
        self._alt = max(0, min(45000, int(ft)))
        self.refreshWinds()

    @Slot()
    def refresh(self):
        off = self.studio.offline
        st = self._station
        self._busy += 3
        self._status = "reading saved weather" if off else "fetching %s from the National Weather Service" % st
        self.changed.emit()
        self._w.run("metar", weather.fetch_metar, st, weather._ask, off)
        self._w.run("taf", weather.fetch_taf, st, weather._ask, off)
        self._w.run("info", weather.station_info, st, weather._ask, off, self.studio.fg_root)

    @Slot()
    def refreshWinds(self):
        lat, lon = self._info.get("lat"), self._info.get("lon")
        self._busy += 1
        self.changed.emit()
        self._w.run("winds", weather.winds_table, lat, lon, self._alt, self.studio.fg_root, self.studio.offline)

    @Slot(str)
    def refreshSatellite(self, sector):
        if not sector:
            sector = weather.sector_for(self._info.get("lat"), self._info.get("lon"))["id"]
        self._busy += 1
        self.changed.emit()
        self._w.run("sat", weather.fetch_satellite, sector, self.studio.offline)

    @Slot(str, object)
    def _done(self, key, res):
        self._busy = max(0, self._busy - 1)
        if isinstance(res, dict) and res.get("error"):
            self._status = "%s: %s" % (key, res["error"])
        elif key == "metar":
            res = dict(res)
            res["decoded"] = weather.decode_metar(res["raw"]) if res.get("raw") else {}
            res["ageText"] = store.age_text(res.get("age"))
            self._metar = res
            self._status = res.get("note", "")
        elif key == "taf":
            res = dict(res)
            res["ageText"] = store.age_text(res.get("age"))
            d = taf.decode_taf(res.get("raw") or "") if res.get("raw") else None
            res["military"] = bool(d and d["military"])
            res["extras"] = [x["extras"] for x in taf.segment_lines(d)] if d else []
            res["summary"] = taf.military_summary(d) if d and d["military"] else []
            res["problems"] = d["problems"] if d else []
            res["unknown"] = d["unknown"] if d else []
            res["turbulenceNow"] = [taf.layer_text(L) for L in taf.sim_turbulence(d, datetime.now(timezone.utc))] if d else []
            self._taf = res
        elif key == "near":
            res = dict(res)
            res["ageText"] = store.age_text(res.get("age"))
            self._near = res
        elif key == "info":
            self._info = res
            self._busy += 1
            self._w.run("near", weather.fetch_tafs_near, res.get("lat"), res.get("lon"), 150.0, weather._ask,
                        self.studio.offline)
            self.refreshWinds()
            self.refreshSatellite("")
        elif key == "winds":
            self._winds = res
        elif key == "sat":
            res = dict(res)
            res["url"] = QUrl.fromLocalFile(res["path"]).toString() + "?t=%d" % int(time.time()) if res.get("path") else ""
            self._sat = res
        self.changed.emit()

    @Slot("QVariantMap")
    def build(self, fields):
        f = dict(fields)
        f["station"] = f.get("station") or self._station
        try:
            if "clouds_text" in f:            # "BKN030 OVC050" as typed in the builder
                f["clouds"] = []
                for tok in str(f.pop("clouds_text")).upper().split():
                    m = weather.CLOUD_RE.match(tok)
                    if not m or m.group(2) == "///":
                        raise ValueError("cloud layer %r: like FEW020, BKN035 or OVC012CB" % tok)
                    f["clouds"].append({"cover": m.group(1), "ft": int(m.group(2)) * 100, "type": m.group(3) or ""})
            if "weather_text" in f:
                f["weather"] = str(f.pop("weather_text")).upper().split()
            self._built = weather.build_metar(f)
            self._built_err = ""
        except (ValueError, KeyError, TypeError) as e:
            self._built_err = str(e)
        self.changed.emit()

    @Slot(str, result="QVariantMap")
    def decode(self, raw):
        return weather.decode_metar(raw or "")

    @Slot(str)
    def usePreset(self, pid):
        p = next((x for x in weather.PRESETS if x["id"] == pid), None)
        if p:
            self.build(dict(p, station=self._station))

    @Slot("QVariantMap", result=str)
    def savePlan(self, p):
        try:
            self._plan = weather.save_plan(dict(p))
            msg = {"off": "Saved. Flights use live weather as before.",
                   "next": "Saved for your next flight started without the launcher window.",
                   "always": "Saved for every flight started without the launcher window."}[self._plan["apply"]]
        except (ValueError, KeyError, TypeError) as e:
            msg = "Not saved: %s" % e
        self._status = msg
        self.changed.emit()
        return msg

    @Slot("QVariantMap", result="QVariantList")
    def planArgs(self, p):
        try:
            plan = weather.validate_plan(dict(p, apply="always"))
            args = weather.plan_args(plan)
            if plan.get("taf_turbulence"):
                args.append("(+ %s's TAF turbulence layers, read at launch)" % plan["taf_station"])
            return args
        except (ValueError, KeyError, TypeError) as e:
            return ["(not valid: %s)" % e]

    @Slot(str, "QVariantMap", result=str)
    def flyNow(self, word, p):
        """Fly now with this weather: fgfs-mga WORD, the plan saved for the next flight first."""
        exe = fgfs_mga_command()
        if not exe:
            return "fgfs-mga isn't installed"
        if not hangar.FLEET_WORD_RE.fullmatch(word or ""):
            return "pick a plane first"
        try:
            weather.save_plan(dict(p, apply="next"))
        except (ValueError, KeyError, TypeError) as e:
            return "Not started: %s" % e
        return "Starting FlightGear with this weather" if start_detached([exe, word]) else "Couldn't start fgfs-mga"


class ModelBridge(QObject):
    changed = Signal()

    def __init__(self, studio: StudioBridge):
        super().__init__()
        self.studio = studio
        self._w = _Worker()
        self._w.done.connect(self._done)
        self._result = {}
        self._busy = False
        self._status = ""
        self._model = None

    @Property("QVariantMap", notify=changed)
    def result(self):
        return self._result

    @Property(bool, notify=changed)
    def busy(self):
        return self._busy

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Slot(str, str, str, str)
    def runTest(self, set_file, angles_text, pivot_x, ground_z):
        if not set_file or not os.path.isfile(set_file):
            self._status = "pick an aircraft variant first"
            self.changed.emit()
            return
        try:
            angles = [float(a) for a in angles_text.replace(",", " ").split()] if angles_text.strip() else None
            if angles and (len(angles) > 24 or any(not 0 <= a <= 30 for a in angles)):
                raise ValueError
        except ValueError:
            self._status = "angles: up to 24 numbers from 0 to 30 degrees"
            self.changed.emit()
            return
        px = float(pivot_x) if pivot_x.strip() else None
        gz = float(ground_z) if ground_z.strip() else None
        self._busy = True
        self._status = "reading the model"
        self.changed.emit()
        self._w.run("test", self._run, set_file, angles, px, gz)

    def _run(self, set_file, angles, px, gz):
        ac_dir = str(Path(set_file).parent)
        m = model.exterior_model(set_file, ac_dir, self.studio.fg_root or None)
        parts = {k: v for k, v in m["parts"].items() if v}
        res = model.ground_test(parts, angles, px, gz)
        out = store.cache_dir() / "model" / (Path(set_file).stem + "-ground-test.png")
        model.side_view_png(parts, out, [r["deg"] for r in res["rows"]], res["pivot_x"], res["ground_z"])
        names = sorted(parts, key=lambda n: res["rows"][-1]["clearance"].get(n, 0))[:14]
        table = [{"deg": r["deg"], "first": r["first"], "below": ", ".join(r["below"][:3]),
                  "cells": [r["clearance"].get(n) for n in names]} for r in res["rows"]]
        return {"stats": model.model_stats(m), "pivot_x": res["pivot_x"], "ground_z": res["ground_z"], "gear": res["gear"],
                "strike_deg": res["strike_deg"], "strike_part": res["strike_part"], "names": names, "table": table,
                "image": QUrl.fromLocalFile(str(out)).toString() + "?t=%d" % int(time.time()), "set_file": set_file}

    @Slot(str, object)
    def _done(self, key, res):
        self._busy = False
        if res.get("error"):
            self._status = res["error"]
        else:
            self._result = res
            s = res["strike_deg"]
            self._status = ("tail strike at %.1f° (%s)" % (s, res["strike_part"])) if s is not None else \
                "nothing but the wheels touches up to 30° nose up"
        self.changed.emit()


class HangarBridge(QObject):
    changed = Signal()

    def __init__(self, studio: StudioBridge):
        super().__init__()
        self.studio = studio
        self._specs = hangar.fleet_specs()
        self._sheets = {}
        self._status = ""

    def _roots(self):
        roots = [self.studio.aircraft_root, str(Path.home() / ".fgfs" / "Aircraft")]
        if self.studio.fg_root:
            roots.append(str(Path(self.studio.fg_root) / "Aircraft"))
        return [r for r in dict.fromkeys(roots) if r]

    def sheet(self, key):
        if key not in self._sheets:
            spec = next((s for s in self._specs if s.get("key") == key), None)
            if not spec:
                return {}
            self._sheets[key] = hangar.build_sheet(spec, self._roots())
        return self._sheets[key]

    @Property("QVariantList", notify=changed)
    def types(self):
        return [{"key": s.get("key"), "title": s.get("title"), "kind": s.get("kind")} for s in self._specs]

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Slot(str, result="QVariantMap")
    def sheetFor(self, key):
        return self.sheet(key)

    @Slot(str, str, result="QVariantList")
    def compare(self, a, b):
        sa, sb = self.sheet(a), self.sheet(b)
        if not sa or not sb:
            return []
        return hangar.compare(sa, sb)

    @Slot(str, str, result=str)
    def fly(self, key, livery):
        exe = fgfs_mga_command()
        if not exe:
            return "fgfs-mga isn't installed"
        try:
            args = hangar.fly_args(self.sheet(key), livery)
        except ValueError as e:
            return str(e)
        return "Starting FlightGear: fgfs-mga " + " ".join(args) if start_detached([exe] + args) else "Couldn't start fgfs-mga"


class DemoBridge(QObject):
    changed = Signal()

    def __init__(self, studio: StudioBridge):
        super().__init__()
        self.studio = studio
        self._status = ""

    @Property("QVariantList", notify=changed)
    def builtin(self):
        return demos.BUILTIN

    @Property("QVariantList", notify=changed)
    def own(self):
        return demos.own_demos()

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property("QVariantList", constant=True)
    def times(self):
        return list(demos.TIMES)

    @Property("QVariantList", constant=True)
    def views(self):
        return list(demos.VIEWS)

    @Slot("QVariantMap", result=str)
    def save(self, d):
        try:
            c = demos.save(dict(d))
            self._status = "Saved %s. Run it with: fgfs-mga demo %s" % (c["title"], c["name"])
        except (ValueError, TypeError, KeyError) as e:
            self._status = "Not saved: %s" % e
        self.changed.emit()
        return self._status

    @Slot(str, result=bool)
    def remove(self, name):
        ok = demos.delete(name)
        self._status = ("Deleted %s" % name) if ok else "Nothing deleted"
        self.changed.emit()
        return ok

    @Slot("QVariantMap", result=str)
    def preview(self, d):
        try:
            return "fgfs-mga " + " ".join(demos.demo_args(dict(d)))
        except (ValueError, TypeError, KeyError) as e:
            return "(not valid yet: %s)" % e

    @Slot(str, result=str)
    def fly(self, name):
        exe = fgfs_mga_command()
        if not exe:
            return "fgfs-mga isn't installed"
        if name not in {d["name"] for d in demos.BUILTIN} and not store.NAME_RE.fullmatch(name or ""):
            return "no such demo"
        return ("Starting the %s demo" % name) if start_detached([exe, "demo", name]) else "Couldn't start fgfs-mga"


class SoundBridge(QObject):
    """MGA Sound Studio is a separate, private install (mga-sound-studio). This tab only finds it, serves its own
    page on this computer and shows that page here, or opens it in its own window."""
    changed = Signal()
    urlReady = Signal(str)

    def __init__(self, studio: StudioBridge, web_engine: bool):
        super().__init__()
        self.studio = studio
        self._web = web_engine
        self._proc = None
        self._url = ""
        self._status = ""
        self.urlReady.connect(self._set_url)

    @Property(str, notify=changed)
    def command(self):
        p = shutil.which("mga-sound-studio") or str(Path.home() / ".local" / "bin" / "mga-sound-studio")
        return p if os.path.isfile(p) else ""

    @Property(bool, constant=True)
    def webEngine(self):
        return self._web

    @Property(str, notify=changed)
    def url(self):
        return self._url

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Slot()
    def startHere(self):
        cmd = self.command
        if not cmd:
            self._status = "MGA Sound Studio isn't installed on this computer"
            self.changed.emit()
            return
        if self._proc and self._proc.poll() is None and self._url:
            self.changed.emit()
            return
        try:
            self._proc = subprocess.Popen([cmd, "serve", "sim", "--no-browser", "--port", "0"], stdin=subprocess.DEVNULL,
                                          stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        except OSError as e:
            self._status = "couldn't start it: %s" % e
            self.changed.emit()
            return
        self._status = "starting MGA Sound Studio"
        self.changed.emit()

        def read():
            import re
            for line in self._proc.stdout:
                m = re.search(r"(http://127\.0\.0\.1:\d+/)", line)
                if m:
                    self.urlReady.emit(m.group(1) + "?app=1")
                    return
        threading.Thread(target=read, daemon=True).start()

    @Slot(str)
    def _set_url(self, u):
        self._url = u
        self._status = "MGA Sound Studio is running on this computer only"
        self.changed.emit()

    @Slot(result=str)
    def openWindow(self):
        cmd = self.command
        if not cmd:
            return "MGA Sound Studio isn't installed on this computer"
        return "Opening MGA Sound Studio in its own window" if start_detached([cmd, "app"]) else "Couldn't start it"

    def stop(self):
        if self._proc and self._proc.poll() is None:
            self._proc.terminate()



class WorldBridge(QObject):
    """World inventory and explicit controls for the existing scenery pipeline."""

    changed = Signal()

    def __init__(self, studio: StudioBridge):
        super().__init__()
        self.studio = studio
        self._w = _Worker()
        self._w.done.connect(self._done)
        self._snapshot = {}
        self._busy = 0
        self._status = "Reading local scenery inventory…"
        self._output = ""

    @Property("QVariantMap", notify=changed)
    def snapshot(self):
        return self._snapshot

    @Property(bool, notify=changed)
    def busy(self):
        return self._busy > 0

    @Property(str, notify=changed)
    def status(self):
        return self._status

    @Property(str, notify=changed)
    def output(self):
        return self._output

    @Slot()
    def refresh(self):
        if self._busy:
            self._status = "A World Studio task is still running."
            self.changed.emit()
            return
        self._busy += 1
        self._status = "Scanning local scenery and available tools…"
        self.changed.emit()
        self._w.run("inspect", world.inspect_world)

    @Slot(str)
    def runTool(self, action):
        if action not in world.ACTIONS:
            self._status = "That scenery action is not allowed."
            self.changed.emit()
            return
        if self._busy:
            self._status = "A World Studio task is already running."
            self.changed.emit()
            return
        self._busy += 1
        self._output = ""
        self._status = "Running " + action + "…"
        self.changed.emit()
        self._w.run("tool:" + action, world.run_tool, action, self.studio.fg_root)

    @Slot()
    def launchPhotoscenery(self):
        result = world.launch_photoscenery_generator(offline=self.studio.offline)
        self._status = result.get("message", "Photoscenery launch did not report a result.")
        self.changed.emit()

    @Slot(str, result=bool)
    def openReference(self, name):
        url = world.COMMUNITY_REFERENCES.get(name)
        if not url:
            return False
        from PySide6.QtGui import QDesktopServices
        return QDesktopServices.openUrl(QUrl(url))

    @Slot(str, object)
    def _done(self, key, result):
        self._busy = max(0, self._busy - 1)
        if key == "inspect":
            if isinstance(result, dict) and not result.get("error"):
                self._snapshot = result
                self._status = "Local world inventory updated. No network request was made."
            else:
                self._status = result.get("error", "World inventory failed.") if isinstance(result, dict) else "World inventory failed."
        elif key.startswith("tool:"):
            if isinstance(result, dict):
                self._output = result.get("output", "")
                self._status = ("%s completed." % result.get("action")) if result.get("ok") else (
                    "%s exited with status %s." % (result.get("action"), result.get("exit_code")))
            else:
                self._status = result.get("error", "Scenery tool failed.") if isinstance(result, dict) else "Scenery tool failed."
        self.changed.emit()
