"""Compositor-generic wayland selection, clipboard, and paste helpers."""

from __future__ import annotations

import json
import os
import subprocess
import time
from typing import Any

from .config import CommandSpec
from .transform import expand_args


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


def get_focused_window(hyprctl: str) -> str | None:
    """Return focused window address under hyprland, or generic marker on other compositors."""
    if not hyprland_active():
        return "wayland"
    monitors = hyprctl_json(hyprctl, "monitors")
    win = hyprctl_json(hyprctl, "activewindow")
    addr = win.get("address")
    if not addr or not win["mapped"] or win["hidden"]:
        return None
    mon = next((m for m in monitors if m["focused"]), monitors[0])
    visible = {
        (mon.get("activeWorkspace") or {}).get("id"),
        (mon.get("specialWorkspace") or {}).get("id"),
    } - {None, 0}
    return addr if (win.get("workspace") or {}).get("id") in visible else None


def read_primary_selection(wl_paste: str) -> str:
    res = subprocess.run(
        [wl_paste, "--no-newline", "--primary"],
        capture_output=True,
        text=True,
        timeout=1.5,
        check=False,
    )
    return res.stdout.replace("\r\n", "\n") if res.returncode == 0 and res.stdout.strip() else ""


def paste_into_window(paste_spec: CommandSpec | None, hyprctl: str, address: str) -> None:
    time.sleep(0.025)
    if paste_spec:
        expanded, _ = expand_args(paste_spec.args, {"address": address})
        run_quiet([paste_spec.command, *expanded])
    else:
        target = json.dumps(f"address:{address}")
        lua = (
            f'hl.dispatch(hl.dsp.send_key_state({{ mods = "SHIFT", key = "Insert", state = "down", window = {target} }})); '
            f'hl.timer(function() hl.dispatch(hl.dsp.send_key_state({{ mods = "SHIFT", key = "Insert", state = "up", window = {target} }})) end, '
            f'{{ timeout = 50, type = "oneshot" }})'
        )
        res = subprocess.run(
            [hyprctl, "eval", lua],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
            check=False,
        )
        if res.returncode != 0:
            run_quiet([hyprctl, "dispatch", "sendshortcut", f"SHIFT, Insert, address:{address}"])
