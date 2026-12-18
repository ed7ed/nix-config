"""Typed runtime configuration loaded from nix-generated json."""

from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .types import ActionSpec, CommandSpec, DiffPalette


@dataclass(frozen=True)
class ToolPaths:
    hyprctl: str
    wl_copy: str
    wl_paste: str
    quickshell: str
    qml_dir: str


@dataclass(frozen=True)
class AiConfig:
    runner: CommandSpec | None
    endpoint: str
    model: str
    temperature: float


def parse_command(raw: dict[str, Any] | None) -> CommandSpec | None:
    return CommandSpec(command=raw["command"], args=tuple(raw["args"])) if raw else None


@dataclass(frozen=True)
class AppConfig:
    tools: ToolPaths
    ai: AiConfig
    speak: CommandSpec | None
    paste: CommandSpec | None
    actions: dict[str, ActionSpec]
    palette: DiffPalette

    @staticmethod
    def load() -> AppConfig:
        raw = json.loads(Path(os.environ["SPELLCHECK_CONFIG"]).read_text(encoding="utf-8"))
        ai_raw = raw["ai"]

        actions = {
            name: ActionSpec(
                name=name,
                title=spec["title"],
                instruction=spec["instruction"].strip(),
                runner=parse_command(spec["runner"]),
                language=spec.get("language"),
            )
            for name, spec in raw["actions"].items()
        }

        return AppConfig(
            tools=ToolPaths(**raw["tools"]),
            ai=AiConfig(
                runner=parse_command(ai_raw["runner"]),
                endpoint=ai_raw["endpoint"],
                model=ai_raw["model"],
                temperature=ai_raw["temperature"],
            ),
            speak=parse_command(raw["speak"]),
            paste=parse_command(raw["paste"]),
            actions=actions,
            palette=DiffPalette(**raw["palette"]),
        )


def runtime_dir() -> Path:
    """Return per-user runtime directory for transient session files."""
    path = Path(os.environ["XDG_RUNTIME_DIR"]) / "wm-spellcheck"
    path.mkdir(exist_ok=True)
    return path
