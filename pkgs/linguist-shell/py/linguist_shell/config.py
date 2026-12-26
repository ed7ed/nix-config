"""Typed runtime configuration loaded from nix-generated json."""

from __future__ import annotations

import json
import os
from dataclasses import dataclass
from pathlib import Path


@dataclass(frozen=True)
class LanguageConfig:
    primary: str
    secondary: str | None
    envelop: bool = True


@dataclass(frozen=True)
class AiConfig:
    endpoint: str
    model: str
    temperature: float
    check_prompt: str


@dataclass(frozen=True)
class SpeakConfig:
    command: str
    args: tuple[str, ...] = ()
    follow: bool = True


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
class AppConfig:
    tools: ToolPaths
    languages: LanguageConfig
    ai: AiConfig
    speak: SpeakConfig | None
    palette: DiffPalette

    @staticmethod
    def load() -> AppConfig:
        raw = json.loads(Path(os.environ["LINGUIST_SHELL_CONFIG"]).read_text(encoding="utf-8"))
        ai = raw["ai"]
        speak = raw["speak"]
        return AppConfig(
            tools=ToolPaths(**raw["tools"]),
            languages=LanguageConfig(**raw["languages"]),
            ai=AiConfig(
                endpoint=ai["endpoint"],
                model=ai["model"],
                temperature=ai["temperature"],
                check_prompt=ai["check_prompt"].strip(),
            ),
            speak=(
                SpeakConfig(speak["command"], tuple(speak["args"]), speak["follow"])
                if speak
                else None
            ),
            palette=DiffPalette(**raw["palette"]),
        )


def runtime_dir() -> Path:
    path = Path(os.environ["XDG_RUNTIME_DIR"]) / "linguist-shell"
    path.mkdir(exist_ok=True)
    return path
