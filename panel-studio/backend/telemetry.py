"""Read-only FlightGear telemetry listener and managed generic-protocol exporter."""
from __future__ import annotations

import time
import xml.etree.ElementTree as ET
from datetime import datetime
from pathlib import Path

from PySide6.QtCore import QObject, Signal, Slot, Property, QTimer
from PySide6.QtNetwork import QUdpSocket, QHostAddress

from .avionics_core import (
    DEFAULT_TELEMETRY_KEYS,
    FLIGHTGEAR_SIGNAL_SPECS,
    OPTIONAL_TELEMETRY_KEYS,
    FlightGearAvionicsAdapter,
    flightgear_protocol_type_and_format,
    parse_generic_protocol_packet,
 )


_SIGNAL_SPECS_BY_KEY = {spec.key: spec for spec in FLIGHTGEAR_SIGNAL_SPECS}
_SIGNAL_VALUE_TYPES_BY_PATH = {spec.property_path: spec.value_type for spec in FLIGHTGEAR_SIGNAL_SPECS}
_STRING_CHANNEL_PATHS = tuple(
    path for path, value_type in _SIGNAL_VALUE_TYPES_BY_PATH.items() if value_type == "string"
)


def _protocol_channel(key: str) -> tuple[str, str, str]:
    spec = _SIGNAL_SPECS_BY_KEY[key]
    return spec.label, spec.property_path, spec.source_unit


DEFAULT_CHANNELS = [_protocol_channel(key) for key in DEFAULT_TELEMETRY_KEYS]
OPTIONAL_CHANNELS = [_protocol_channel(key) for key in OPTIONAL_TELEMETRY_KEYS]
REQUIRED_CHANNEL_COUNT = len(DEFAULT_CHANNELS)


class FlightGearTelemetry(QObject):
    changed = Signal()

    def __init__(self, parent=None, port: int = 5621):
        super().__init__(parent)
        self.port = int(port)
        self.fields = list(DEFAULT_CHANNELS) + list(OPTIONAL_CHANNELS)
        self.values: dict[str, float | str | None] = {}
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
                "display": (f"{value:.2f}" if isinstance(value, (int, float)) else str(value))
                           if value is not None else "—",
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
            raw = bytes(datagram.data()).decode("utf-8", errors="replace").rstrip("\r\n")
            if not raw.strip():
                continue
            field_paths = tuple(path for _name, path, _unit in self.fields)
            try:
                self.values = parse_generic_protocol_packet(
                    raw,
                    field_paths,
                    required_fields=REQUIRED_CHANNEL_COUNT,
                    string_fields=_STRING_CHANNEL_PATHS,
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
            value_type = _SIGNAL_VALUE_TYPES_BY_PATH.get(path, "float")
            protocol_type, ascii_format = flightgear_protocol_type_and_format(value_type)
            ET.SubElement(chunk, "type").text = protocol_type
            ET.SubElement(chunk, "format").text = ascii_format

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
