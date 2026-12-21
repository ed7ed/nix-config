"""Typed runtime configuration loaded from nix-generated json."""

from __future__ import annotations

import json
import os
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class CommandSpec:
    command: str
    args: tuple[str, ...] = ()


@dataclass(frozen=True)
class ActionSpec:
    name: str
    title: str
    instruction: str
    runner: CommandSpec | None = None
    primary: str = ""
    secondary: str = ""
    models: dict[str, str] = field(default_factory=dict)


@dataclass(frozen=True)
class DiffPalette:
    add_fg: str
    add_word_bg: str
    del_fg: str
    del_word_bg: str


@dataclass(frozen=True)
class ToolPaths:
    hyprctl: str
    tmux: str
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
    return CommandSpec(raw["command"], tuple(raw["args"])) if raw else None


@dataclass(frozen=True)
class AppConfig:
    tools: ToolPaths
    ai: AiConfig
    speak: CommandSpec | None
    speak_follow: bool
    paste: CommandSpec | None
    actions: dict[str, ActionSpec]
    palette: DiffPalette

    @staticmethod
    def load() -> AppConfig:
        raw = json.loads(Path(os.environ["LINGUIST_SHELL_CONFIG"]).read_text(encoding="utf-8"))
        ai = raw["ai"]
        return AppConfig(
            tools=ToolPaths(**raw["tools"]),
            ai=AiConfig(parse_command(ai["runner"]), ai["endpoint"], ai["model"], ai["temperature"]),
            speak=parse_command(raw["speak"]),
            speak_follow=raw["speak_follow"],
            paste=parse_command(raw["paste"]),
            actions={
                name: ActionSpec(
                    name,
                    spec["title"],
                    spec["instruction"].strip(),
                    parse_command(spec["runner"]),
                    spec.get("primary", ""),
                    spec.get("secondary") or "",
                    spec.get("models", {}),
                )
                for name, spec in raw["actions"].items()
            },
            palette=DiffPalette(**raw["palette"]),
        )


def runtime_dir() -> Path:
    path = Path(os.environ["XDG_RUNTIME_DIR"]) / "linguist-shell"
    path.mkdir(exist_ok=True)
    return path
