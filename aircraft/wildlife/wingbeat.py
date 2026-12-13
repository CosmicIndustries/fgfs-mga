"""Data-driven wingbeat phase generator for wildlife kinematic visualization.

This module outputs wing-angle and angular-rate commands only. It is not an
unsteady aerodynamic model and produces no lift, thrust, or aerodynamic moments.
Profiles are loaded from the source-backed species registry so the measured
condition and provenance remain attached to the selected dataset.
"""
from __future__ import annotations

from dataclasses import dataclass
import json
import math
from pathlib import Path
from typing import Mapping


@dataclass(frozen=True)
class WingbeatChannelProfile:
    name: str
    frequency_hz: float
    stroke_amplitude_deg: float
    stroke_plane_angle_deg: float
    phase_offset_deg: float = 0.0

    def __post_init__(self) -> None:
        if not isinstance(self.name, str) or not self.name.strip():
            raise ValueError("channel name must be a non-empty string")
        for name in (
            "frequency_hz", "stroke_amplitude_deg",
            "stroke_plane_angle_deg", "phase_offset_deg",
        ):
            value = float(getattr(self, name))
            if not math.isfinite(value):
                raise ValueError(f"{name} must be finite")
            object.__setattr__(self, name, value)
        if self.frequency_hz <= 0.0:
            raise ValueError("frequency_hz must be greater than zero")
        if not 0.0 < self.stroke_amplitude_deg <= 180.0:
            raise ValueError("stroke_amplitude_deg must be in (0, 180]")
        if not -90.0 <= self.stroke_plane_angle_deg <= 90.0:
            raise ValueError("stroke_plane_angle_deg must be between -90 and 90")


@dataclass(frozen=True)
class WingbeatPose:
    channel: str
    phase_deg: float
    stroke_angle_deg: float
    stroke_rate_deg_s: float
    stroke_plane_angle_deg: float


class WingbeatRig:
    """Advance multiple independently phased sinusoidal wing-angle channels."""

    def __init__(
        self,
        channels: tuple[WingbeatChannelProfile, ...],
        *,
        initial_phase_deg: float = 0.0,
        metadata: Mapping[str, str] | None = None,
    ) -> None:
        if not channels:
            raise ValueError("at least one wingbeat channel is required")
        names = [channel.name for channel in channels]
        if len(names) != len(set(names)):
            raise ValueError("wingbeat channel names must be unique")
        phase = float(initial_phase_deg)
        if not math.isfinite(phase):
            raise ValueError("initial_phase_deg must be finite")
        self.channels = tuple(channels)
        self.metadata = dict(metadata or {})
        if any(not isinstance(key, str) or not isinstance(value, str)
               for key, value in self.metadata.items()):
            raise ValueError("rig metadata keys and values must be strings")
        self._phase_rad = {
            channel.name: math.radians(phase + channel.phase_offset_deg) % (2.0 * math.pi)
            for channel in self.channels
        }
        self.elapsed_seconds = 0.0

    @classmethod
    def from_species_registry(
        cls,
        registry_path: str | Path,
        *,
        species_id: str,
        dataset_id: str,
    ) -> "WingbeatRig":
        """Create the standard four-wing rig only when the dataset has required values.

        The convention is left/right forewings in phase and left/right hindwings
        offset by the dataset's reported hindwing lead/phase relationship.
        The source dataset condition (e.g. hovering) must be retained by caller.
        """
        with Path(registry_path).open("r", encoding="utf-8") as stream:
            registry = json.load(stream)
        if registry.get("schema_version") != 1:
            raise ValueError("unsupported species registry schema")
        species = next(
            (item for item in registry.get("species", [])
             if item.get("species_id") == species_id),
            None,
        )
        if species is None:
            raise KeyError(f"unknown species_id: {species_id}")
        dataset = next(
            (item for item in species.get("datasets", [])
             if item.get("dataset_id") == dataset_id),
            None,
        )
        if dataset is None:
            raise KeyError(f"unknown dataset_id: {dataset_id}")
        required = (
            "wingbeat_frequency_hz",
            "stroke_plane_angle_deg",
            "hindwing_lead_phase_deg",
        )
        missing = [key for key in required if key not in dataset]
        has_amplitude = (
            "stroke_amplitude_deg" in dataset or "stroke_angle_range_deg" in dataset
        )
        if not has_amplitude:
            missing.append("stroke_amplitude_deg or stroke_angle_range_deg")
        if missing:
            raise ValueError(
                f"dataset cannot define a four-wing oscillator; missing: {', '.join(missing)}"
            )
        frequency = float(dataset["wingbeat_frequency_hz"])
        if "stroke_amplitude_deg" in dataset:
            amplitude = float(dataset["stroke_amplitude_deg"])
            amplitude_derivation = "direct dataset amplitude parameter"
        else:
            # Norberg's original approximately 60-degree stroke angle is
            # treated as a full excursion for this illustrative sinusoid.
            amplitude = float(dataset["stroke_angle_range_deg"]) / 2.0
            amplitude_derivation = "half of reported stroke-angle excursion; sinusoidal approximation"
        stroke_plane = float(dataset["stroke_plane_angle_deg"])
        hind_phase = float(dataset["hindwing_lead_phase_deg"])
        channels = (
            WingbeatChannelProfile("fore-left", frequency, amplitude, stroke_plane, 0.0),
            WingbeatChannelProfile("fore-right", frequency, amplitude, stroke_plane, 0.0),
            WingbeatChannelProfile("hind-left", frequency, amplitude, stroke_plane, hind_phase),
            WingbeatChannelProfile("hind-right", frequency, amplitude, stroke_plane, hind_phase),
        )
        provenance = dataset.get("provenance", {})
        return cls(
            channels,
            metadata={
                "species_id": species_id,
                "dataset_id": dataset_id,
                "condition": str(dataset.get("condition", "")),
                "provenance_url": str(provenance.get("url", "")),
                "provenance_doi": str(provenance.get("doi", "")),
                "animation_parameter_source": "published_kinematic_dataset",
                "stroke_amplitude_derivation": amplitude_derivation,
            },
        )

    @classmethod
    def from_single_pair_frequency_dataset(
        cls,
        registry_path: str | Path,
        *,
        species_id: str,
        dataset_id: str,
        visual_amplitude_deg: float,
        visual_stroke_plane_angle_deg: float,
    ) -> "WingbeatRig":
        """Build a two-wing visualization using only a published frequency.

        Stroke amplitude and stroke-plane angle are explicit visualization
        parameters supplied by the caller because the selected dataset does
        not report them. They must not be treated as measured species values.
        """
        with Path(registry_path).open("r", encoding="utf-8") as stream:
            registry = json.load(stream)
        if registry.get("schema_version") != 1:
            raise ValueError("unsupported species registry schema")
        species = next(
            (item for item in registry.get("species", [])
             if item.get("species_id") == species_id),
            None,
        )
        if species is None:
            raise KeyError(f"unknown species_id: {species_id}")
        dataset = next(
            (item for item in species.get("datasets", [])
             if item.get("dataset_id") == dataset_id),
            None,
        )
        if dataset is None:
            raise KeyError(f"unknown dataset_id: {dataset_id}")
        if "wingbeat_frequency_mean_hz" in dataset:
            frequency = float(dataset["wingbeat_frequency_mean_hz"])
        elif "wingbeat_frequency_hz" in dataset:
            frequency = float(dataset["wingbeat_frequency_hz"])
        else:
            raise ValueError("dataset does not contain a published wingbeat frequency")
        amplitude = float(visual_amplitude_deg)
        stroke_plane = float(visual_stroke_plane_angle_deg)
        # WingbeatChannelProfile validates finite frequency, amplitude and plane.
        channels = (
            WingbeatChannelProfile("left", frequency, amplitude, stroke_plane, 0.0),
            WingbeatChannelProfile("right", frequency, amplitude, stroke_plane, 0.0),
        )
        provenance = dataset.get("provenance", {})
        return cls(
            channels,
            metadata={
                "species_id": species_id,
                "dataset_id": dataset_id,
                "condition": str(dataset.get("condition", "")),
                "provenance_url": str(provenance.get("url", "")),
                "provenance_doi": str(provenance.get("doi", "")),
                "animation_parameter_source": "caller_configured_visual_parameters",
                "visual_amplitude_deg": str(amplitude),
                "visual_stroke_plane_angle_deg": str(stroke_plane),
            },
        )

    def sample(self) -> tuple[WingbeatPose, ...]:
        """Return the instantaneous sinusoidal pose without advancing phase."""
        poses = []
        for channel in self.channels:
            phase = self._phase_rad[channel.name]
            amplitude = channel.stroke_amplitude_deg
            omega = 2.0 * math.pi * channel.frequency_hz
            poses.append(
                WingbeatPose(
                    channel=channel.name,
                    phase_deg=math.degrees(phase) % 360.0,
                    stroke_angle_deg=amplitude * math.sin(phase),
                    stroke_rate_deg_s=amplitude * omega * math.cos(phase),
                    stroke_plane_angle_deg=channel.stroke_plane_angle_deg,
                )
            )
        return tuple(poses)

    def advance(self, dt_seconds: float) -> tuple[WingbeatPose, ...]:
        """Advance oscillator phases; reject large frames to preserve phase resolution."""
        dt = float(dt_seconds)
        if not math.isfinite(dt) or dt <= 0.0:
            raise ValueError("dt_seconds must be finite and greater than zero")
        if dt > 0.05:
            raise ValueError("dt_seconds must not exceed 0.05 s; substep large frames")
        for channel in self.channels:
            omega = 2.0 * math.pi * channel.frequency_hz
            self._phase_rad[channel.name] = (
                self._phase_rad[channel.name] + omega * dt
            ) % (2.0 * math.pi)
        self.elapsed_seconds += dt
        return self.sample()
