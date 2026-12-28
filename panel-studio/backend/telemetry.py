"""Read-only FlightGear telemetry listener and managed generic-protocol exporter."""
from __future__ import annotations

import time
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import QObject, Signal, Slot, Property, QTimer
from PySide6.QtNetwork import QUdpSocket, QHostAddress

from .avionics_core import FlightGearAvionicsAdapter, parse_generic_protocol_packet


DEFAULT_CHANNELS = [
    ("Airspeed", "/velocities/airspeed-kt", "kt"),
    ("Altitude", "/position/altitude-ft", "ft"),
    ("Vertical speed", "/velocities/vertical-speed-fps", "ft/s"),
    ("Groundspeed", "/velocities/groundspeed-kt", "kt"),
    ("Heading", "/orientation/heading-deg", "deg"),
    ("Pitch", "/orientation/pitch-deg", "deg"),
    ("Roll", "/orientation/roll-deg", "deg"),
    ("Indicated heading", "/instrumentation/heading-indicator/indicated-heading-deg", "deg"),
    ("Indicated altitude", "/instrumentation/altimeter/indicated-altitude-ft", "ft"),
    ("Altimeter setting", "/instrumentation/altimeter/setting-inhg", "inHg"),
    ("Engine RPM", "/engines/engine/rpm", "rpm"),
    ("Manifold pressure", "/engines/engine/manifold-pressure-inhg", "inHg"),
    ("Throttle", "/controls/engines/engine[0]/throttle", "ratio"),
    ("Aileron", "/controls/flight/aileron", "ratio"),
    ("Elevator", "/controls/flight/elevator", "ratio"),
    ("Rudder", "/controls/flight/rudder", "ratio"),
    ("Elapsed time", "/sim/time/elapsed-sec", "s"),
]


# Optional appended indications preserve compatibility with older 17-field exports.
OPTIONAL_CHANNELS = [
    ("Indicated airspeed", "/instrumentation/airspeed-indicator/indicated-speed-kt", "kt"),
]

REQUIRED_CHANNEL_COUNT = len(DEFAULT_CHANNELS)


class FlightGearTelemetry(QObject):
    changed = Signal()

    def __init__(self, parent=None, port: int = 5621):
        super().__init__(parent)
        self.port = int(port)
        self.fields = list(DEFAULT_CHANNELS) + list(OPTIONAL_CHANNELS)
        self.values: dict[str, float | None] = {}
        self.avionics_adapter = FlightGearAvionicsAdapter()
        self.packet_count = 0
        self.last_packet = 0.0
        self.connected = False
        self.status = f"Listening for FlightGear telemetry on 127.0.0.1:{self.port}"
        self.socket = QUdpSocket(self)
        self.bound = self.socket.bind(QHostAddress("127.0.0.1"), self.port)
        self.socket.readyRead.connect(self._read_pending)
        if not self.bound:
            self.status = f"UDP listener unavailable: {self.socket.errorString()}"
        self.timer = QTimer(self)
        self.timer.setInterval(500)
        self.timer.timeout.connect(self._check_stale)
        self.timer.start()

    @Property(bool, notify=changed)
    def isConnected(self):
        return self.connected

    @Property(str, notify=changed)
    def statusText(self):
        return self.status

    @Property(int, notify=changed)
    def packetsReceived(self):
        return self.packet_count

    @Property("QVariantList", notify=changed)
    def telemetry(self):
        rows = []
        for name, path, unit in self.fields:
            value = self.values.get(path)
            rows.append({
                "name": name,
                "path": path,
                "unit": unit,
                "value": value if value is not None else "—",
                "display": f"{value:.2f}" if isinstance(value, (int, float)) else "—",
                "available": value is not None,
            })
        return rows

    @Property("QVariantMap", notify=changed)
    def avionicsState(self):
        """Canonical read-only state for cockpit displays and trainer consumers."""
        timing = {}
        if self.last_packet:
            timing = {"received_at": self.last_packet, "now": time.monotonic()}
        return self.avionics_adapter.adapt(self.values, **timing).to_dict()

    @Property(str, constant=True)
    def launchArgument(self):
        return f"--generic=socket,out,10,127.0.0.1,{self.port},udp,panel-studio-live"

    def _read_pending(self):
        while self.socket.hasPendingDatagrams():
            datagram = self.socket.receiveDatagram()
            raw = bytes(datagram.data()).decode("utf-8", errors="replace").rstrip("\\r\\n")
            if not raw.strip():
                continue
            field_paths = tuple(path for _name, path, _unit in self.fields)
            try:
                self.values = parse_generic_protocol_packet(
                    raw,
                    field_paths,
                    required_fields=REQUIRED_CHANNEL_COUNT,
                )
            except (TypeError, ValueError) as exc:
                self.status = f"Rejected telemetry packet · {exc}"
                self.changed.emit()
                continue
            self.last_packet = time.monotonic()
            self.packet_count += 1
            self.connected = True
            self.status = f"Live · {len(self.fields)} channels · UDP {self.port} · packet {self.packet_count}"
            self.changed.emit()

    def _check_stale(self):
        fresh = bool(self.last_packet and time.monotonic() - self.last_packet <= 3.0)
        if fresh != self.connected:
            self.connected = fresh
            if fresh:
                self.status = f"Live · {len(self.fields)} channels · UDP {self.port} · packet {self.packet_count}"
            else:
                self.status = f"Waiting for FlightGear telemetry · localhost UDP {self.port}"
            self.changed.emit()

    @Slot(str, result=str)
    def prepareProtocol(self, fg_root: str) -> str:
        root = Path(fg_root).expanduser().resolve()
        if not root.is_dir():
            raise FileNotFoundError(f"FG_ROOT not found: {root}")
        protocol_dir = root / "Protocol"
        protocol_dir.mkdir(parents=True, exist_ok=True)
        target = protocol_dir / "panel-studio-live.xml"
        marker = "PANEL_STUDIO_MANAGED_TELEMETRY"
        if target.exists() and marker not in target.read_text(encoding="utf-8", errors="replace"):
            backup = target.with_suffix(
                target.suffix + f".pre-panel-studio-{datetime.now().strftime('%Y%m%d-%H%M%S')}"
            )
            backup.write_bytes(target.read_bytes())

        root_node = ET.Element("PropertyList")
        generic = ET.SubElement(root_node, "generic")
        output = ET.SubElement(generic, "output")
        ET.SubElement(output, "line_separator").text = "newline"
        ET.SubElement(output, "var_separator").text = "tab"
        for name, path, _unit in self.fields:
            chunk = ET.SubElement(output, "chunk")
            ET.SubElement(chunk, "name").text = name
            ET.SubElement(chunk, "node").text = path
            ET.SubElement(chunk, "type").text = "double"
            ET.SubElement(chunk, "format").text = "%.6f"

        payload = (
            '<?xml version="1.0" encoding="UTF-8"?>\n'
            f"<!-- {marker} · read-only property telemetry export -->\n"
            + ET.tostring(root_node, encoding="unicode")
            + "\n"
        )
        temporary = target.with_suffix(".xml.tmp")
        temporary.write_text(payload, encoding="utf-8")
        temporary.replace(target)
        return str(target)
