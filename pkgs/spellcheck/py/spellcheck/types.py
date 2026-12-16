"""Immutable domain types for the spellcheck package."""

from __future__ import annotations

from dataclasses import dataclass
from typing import Literal

DiffMode = Literal["line", "word"]
RowKind = Literal["context", "delete", "add", "word"]
ApplyMode = Literal["apply", "copy"]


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
    language: str | None = None


@dataclass(frozen=True)
class DiffPalette:
    add_fg: str
    add_word_bg: str
    del_fg: str
    del_word_bg: str


@dataclass(frozen=True)
class DiffRow:
    kind: RowKind
    sign: str
    html: str


@dataclass(frozen=True)
class SessionData:
    action_name: str
    text: str
    window_address: str
    can_paste: bool
