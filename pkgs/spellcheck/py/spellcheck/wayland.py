"""Compositor-generic wayland selection, clipboard, and paste helpers."""

from __future__ import annotations

import json
import os
import subprocess
import time
from typing import Any

from .runner import run_action_command
from .types import CommandSpec


def hyprland_active() -> bool:
    return "HYPRLAND_INSTANCE_SIGNATURE" in os.environ


def run_quiet(cmd: list[str], stdin: str | None = None) -> None:
    subprocess.run(
        cmd,
        input=stdin,
        text=stdin is not None,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        timeout=2.0,
        check=False,
    )


def hyprctl_json(hyprctl: str, topic: str) -> Any:
    res = subprocess.run(
        [hyprctl, topic, "-j"], capture_output=True, text=True, timeout=1.5, check=True
    )
    return json.loads(res.stdout)


def focused_workspace_ids(monitors: list[dict[str, Any]]) -> set[int]:
    """Return visible workspace ids on the currently focused monitor."""
    mon = next((m for m in monitors if m["focused"]), monitors[0])
    ids = {mon["activeWorkspace"]["id"], mon["specialWorkspace"]["id"]}
    ids.discard(0)
    return ids


def parse_focused_window(monitors: list[dict[str, Any]], win: dict[str, Any]) -> str | None:
    """Return active window address on the focused monitor's workspace, or None."""
    addr = win.get("address")
    if not addr or not win["mapped"] or win["hidden"]:
        return None
    if win["workspace"]["id"] not in focused_workspace_ids(monitors):
        return None
    return addr


def get_focused_window(hyprctl: str) -> str | None:
    """Return focused window address under hyprland, or generic marker on other compositors."""
    if not hyprland_active():
        return "wayland"
    return parse_focused_window(
        hyprctl_json(hyprctl, "monitors"),
        hyprctl_json(hyprctl, "activewindow"),
    )


def can_paste_to_window(address: str | None, paste_spec: CommandSpec | None) -> bool:
    return bool(address and (paste_spec or hyprland_active()))


def read_primary_selection(wl_paste: str) -> str:
    """Read active wayland primary selection without falling back to stale clipboard."""
    res = subprocess.run(
        [wl_paste, "--no-newline", "--primary"],
        capture_output=True,
        text=True,
        timeout=1.5,
        check=False,
    )
    if res.returncode != 0 or not res.stdout.strip():
        return ""
    return res.stdout.replace("\r\n", "\n")


def copy_clipboard(wl_copy: str, text: str) -> None:
    """Copy `text` to wayland clipboard without blocking on wl-copy's daemon child."""
    run_quiet([wl_copy], stdin=text)


def clear_primary_selection(wl_copy: str) -> None:
    run_quiet([wl_copy, "--primary", "--clear"])


def paste_into_window(paste_spec: CommandSpec | None, hyprctl: str, address: str) -> None:
    time.sleep(0.025)
    if paste_spec:
        run_action_command(paste_spec, {"address": address})
    else:
        run_quiet([hyprctl, "dispatch", "sendshortcut", f"SHIFT, Insert, address:{address}"])
