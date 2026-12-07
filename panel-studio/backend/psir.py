"""Panel Studio Intermediate Representation (PSIR) project model."""
from dataclasses import dataclass, field, asdict
from pathlib import Path
from typing import Any
import json
import os
import tempfile
import uuid


@dataclass
class Component:
    id: str = field(default_factory=lambda: str(uuid.uuid4()))
    kind: str = "instrument"
    family: str = "generic"
    name: str = "New Instrument"
    x: float = 48
    y: float = 48
    width: float = 174
    height: float = 142
    properties: dict[str, Any] = field(default_factory=dict)
    source: dict[str, Any] = field(default_factory=dict)


@dataclass
class AircraftProject:
    id: str = field(default_factory=lambda: str(uuid.uuid4()))
    schema_version: str = "0.2"
    name: str = "Untitled Cockpit Project"
    aircraft_id: str = ""
    aircraft_root: str = ""
    variant: str = "Base"
    components: list[Component] = field(default_factory=list)
    metadata: dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> dict:
        return asdict(self)

    @classmethod
    def from_dict(cls, data: dict):
        components = []
        for item in data.get("components", []):
            item = dict(item)
            # Tolerate earlier project documents and retain unknown property payloads.
            item.setdefault("properties", {})
            item.setdefault("source", {})
            components.append(Component(**{
                key: item[key] for key in
                ("id", "kind", "family", "name", "x", "y", "width", "height",
                 "properties", "source") if key in item
            }))
        return cls(
            id=data.get("id", str(uuid.uuid4())),
            schema_version=data.get("schema_version", "0.1"),
            name=data.get("name", "Untitled Cockpit Project"),
            aircraft_id=data.get("aircraft_id", ""),
            aircraft_root=data.get("aircraft_root", ""),
            variant=data.get("variant", "Base"),
            components=components,
            metadata=data.get("metadata", {}),
        )

    def save(self, path: str):
        target = Path(path).expanduser()
        target.parent.mkdir(parents=True, exist_ok=True)
        data = json.dumps(self.to_dict(), indent=2, ensure_ascii=False)
        fd, temp_name = tempfile.mkstemp(prefix=f".{target.name}.", suffix=".tmp",
                                         dir=str(target.parent))
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as handle:
                handle.write(data)
                handle.flush()
                os.fsync(handle.fileno())
            os.replace(temp_name, target)
        except Exception:
            try:
                os.unlink(temp_name)
            except OSError:
                pass
            raise

    @classmethod
    def load(cls, path: str):
        source = Path(path).expanduser()
        return cls.from_dict(json.loads(source.read_text(encoding="utf-8")))
