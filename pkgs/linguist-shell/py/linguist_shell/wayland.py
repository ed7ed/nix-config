"""Wayland selection, clipboard, paste, and tmux copy-mode helpers."""

from __future__ import annotations

import json
import os
import shlex
import subprocess
import tempfile
import time
import unicodedata
from dataclasses import dataclass
from pathlib import Path
from typing import Any

from .config import CommandSpec
from .transform import expand_args

_TMUX_STATE_FMT = (
    "#{pane_in_mode}\t#{selection_present}\t#{selection_mode}\t#{history_size}\t"
    "#{selection_start_x}\t#{selection_start_y}\t#{selection_end_x}\t#{selection_end_y}\t"
    "#{cursor_x}\t#{cursor_y}\t#{cursor_flag}\t#{pane_input_off}\t"
    "#{pane_height}\t#{pane_current_command}"
)
_LEADING_CHROME_CHARS = " │┃║|>"
Bounds = tuple[int, int, int, int]
Pos = tuple[int, int]


@dataclass(frozen=True)
class TmuxPaneState:
    selection: Bounds | None
    selection_mode: str
    history_size: int
    cursor_x: int
    cursor_y: int
    editable: bool
    height: int
    command: str

    @property
    def cursor_abs_y(self) -> int:
        return self.history_size + self.cursor_y


@dataclass(frozen=True)
class TmuxSelection:
    pane_id: str
    text: str
    state: TmuxPaneState


def hyprland_active() -> bool:
    return "HYPRLAND_INSTANCE_SIGNATURE" in os.environ


def run_quiet(cmd: list[str], stdin: str | None = None) -> bool:
    try:
        res = subprocess.run(
            cmd,
            input=stdin,
            text=stdin is not None,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=2.0,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return False
    return res.returncode == 0


def hyprctl_json(hyprctl: str, topic: str) -> Any:
    res = subprocess.run(
        [hyprctl, topic, "-j"], capture_output=True, text=True, timeout=1.5, check=True
    )
    return json.loads(res.stdout)


def get_focused_window_info(hyprctl: str) -> tuple[str | None, int | None]:
    """Return focused window (address, pid) under hyprland, or generic marker on other compositors."""
    if not hyprland_active():
        return "wayland", None
    monitors = hyprctl_json(hyprctl, "monitors")
    win = hyprctl_json(hyprctl, "activewindow")
    addr = win.get("address")
    if not addr or not win["mapped"] or win["hidden"]:
        return None, None
    mon = next((m for m in monitors if m["focused"]), monitors[0])
    visible = {
        (mon.get("activeWorkspace") or {}).get("id"),
        (mon.get("specialWorkspace") or {}).get("id"),
    } - {None, 0}
    if (win.get("workspace") or {}).get("id") not in visible:
        return None, None
    pid = win["pid"]
    return addr, pid if pid > 0 else None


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
        run_quiet([hyprctl, "eval", lua])


def _tmux_output(tmux: str, *args: str) -> str | None:
    try:
        res = subprocess.run([tmux, *args], capture_output=True, text=True, timeout=1.5, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return None
    return res.stdout if res.returncode == 0 else None


def _send_keys(tmux: str, pane_id: str, *keys: str) -> bool:
    return run_quiet([tmux, "send-keys", "-t", pane_id, *keys])


def _pid_descends_from(pid: int, ancestor_pid: int) -> bool:
    cur = pid
    while cur > 1:
        if cur == ancestor_pid:
            return True
        try:
            status = Path(f"/proc/{cur}/status").read_text(encoding="utf-8")
        except OSError:
            return False
        cur = int(next(line.split()[1] for line in status.splitlines() if line.startswith("PPid:")))
    return False


def _parse_pane_state(raw: str) -> TmuxPaneState:
    parts = raw.rstrip("\n").split("\t", 13)
    selection: Bounds | None = None
    if parts[0] != "0" and parts[1] == "1":
        sx, sy, ex, ey = map(int, parts[4:8])
        selection = (ex, ey, sx, sy) if (sy, sx) > (ey, ex) else (sx, sy, ex, ey)
    return TmuxPaneState(
        selection=selection,
        selection_mode=parts[2],
        history_size=int(parts[3]),
        cursor_x=int(parts[8]),
        cursor_y=int(parts[9]),
        editable=parts[10] == "1" and parts[11] == "0",
        height=int(parts[12]),
        command=parts[13],
    )


def _read_pane_state(tmux: str, pane_id: str) -> TmuxPaneState | None:
    out = _tmux_output(tmux, "display-message", "-t", pane_id, "-p", _TMUX_STATE_FMT)
    return _parse_pane_state(out) if out is not None else None


def _wait_for_cursor(
    tmux: str,
    pane_id: str,
    *,
    target: Pos | None = None,
    avoid: Pos | None = None,
    timeout: float = 0.2,
) -> Pos | None:
    deadline = time.monotonic() + timeout
    while True:
        out = _tmux_output(tmux, "display-message", "-t", pane_id, "-p", "#{cursor_x}\t#{cursor_y}")
        if out is None:
            return None
        x, y = out.rstrip("\n").split("\t")
        cur = (int(x), int(y))
        if (target is not None and cur == target) or (avoid is not None and cur != avoid):
            return cur
        if time.monotonic() >= deadline:
            return cur
        time.sleep(0.005)


def _move_cursor_keys(
    tmux: str,
    pane_id: str,
    key: str,
    count: int,
    *,
    target: Pos | None = None,
    avoid: Pos | None = None,
    timeout: float | None = None,
) -> Pos | None:
    if not _send_keys(tmux, pane_id, "-N", str(count), key):
        return None
    wait_s = timeout if timeout is not None else max(0.25, min(2.0, 0.2 + count * 0.004))
    return _wait_for_cursor(tmux, pane_id, target=target, avoid=avoid, timeout=wait_s)


def _is_plain_char(ch: str) -> bool:
    return ord(ch) >= 32 and ch != "\x7f" and unicodedata.combining(ch) == 0


def _char_width(ch: str) -> int:
    return 2 if unicodedata.east_asian_width(ch) in ("W", "F") else 1


def _slice_cols(line: str, col_start: int, col_end: int) -> str | None:
    if col_start == col_end:
        return ""
    col = 0
    out: list[str] = []
    for ch in line:
        if not _is_plain_char(ch):
            return None
        width = _char_width(ch)
        if col >= col_start and col + width <= col_end:
            out.append(ch)
        elif col < col_end and col + width > col_start:
            return None
        col += width
        if col >= col_end:
            break
    if col < col_end:
        out.append(" " * (col_end - col))
    return "".join(out)


def _count_chars_cols(line: str, col_start: int, col_end: int) -> int | None:
    sliced = _slice_cols(line, col_start, col_end)
    return None if sliced is None else len(sliced)


def _selection_end_col(line: str, end_x: int) -> int | None:
    col = 0
    for ch in line:
        if not _is_plain_char(ch):
            return None
        width = _char_width(ch)
        if col <= end_x < col + width:
            return col + width
        col += width
    return end_x + 1


def _leading_chrome_cols(line: str, limit_col: int) -> int:
    return min(limit_col, len(line) - len(line.lstrip(_LEADING_CHROME_CHARS)))


def _capture_rows(
    tmux: str,
    pane_id: str,
    y_start: int,
    y_end: int,
    *,
    joined: bool = False,
    preserve_spaces: bool = False,
) -> list[str] | None:
    cmd = ["capture-pane", "-t", pane_id, "-p"]
    if joined:
        cmd.append("-J")
    if preserve_spaces:
        cmd.append("-N")
    cmd.extend(["-S", str(y_start), "-E", str(y_end)])
    out = _tmux_output(tmux, *cmd)
    if out is None:
        return None
    return (out[:-1] if out.endswith("\n") else out).split("\n")


def _validate_live_selection(sel: TmuxSelection, live: TmuxPaneState) -> Bounds | None:
    if (
        not live.editable
        or live.selection_mode != "char"
        or live.selection is None
        or live.selection != sel.state.selection
        or (live.cursor_x, live.cursor_abs_y) != (sel.state.cursor_x, sel.state.cursor_abs_y)
        or live.command != sel.state.command
        or not all(ch == "\n" or _is_plain_char(ch) for ch in sel.text)
    ):
        return None
    _, start_y, _, end_y = live.selection
    if start_y < live.history_size or end_y >= live.history_size + live.height:
        return None
    return live.selection


def _pos_to_logical_offset(raw_rows: list[str], row_idx: int, col: int) -> int | None:
    part = _slice_cols(raw_rows[row_idx], 0, col)
    return None if part is None else sum(len(r) for r in raw_rows[:row_idx]) + len(part)


def _compute_replace_plan(
    tmux: str,
    sel: TmuxSelection,
    live: TmuxPaneState,
    bounds: Bounds,
) -> tuple[str | None, int, int] | None:
    """Return (move_key, move_count, delete_count) for single-row or soft-wrapped replace."""
    if "\n" in sel.text:
        return None
    start_x, start_y, end_x, end_y = bounds
    y_top_abs = min(start_y, live.cursor_abs_y)
    y_bot_abs = max(end_y, live.cursor_abs_y)
    y_top = y_top_abs - live.history_size
    y_bot = y_bot_abs - live.history_size

    raw_rows = _capture_rows(tmux, sel.pane_id, y_top, y_bot, preserve_spaces=True)
    if raw_rows is None or len(raw_rows) != y_bot - y_top + 1:
        return None
    if y_top != y_bot:
        joined_rows = _capture_rows(tmux, sel.pane_id, y_top, y_bot, joined=True)
        if joined_rows is None or len(joined_rows) != 1:
            return None
        if "".join(raw_rows[:-1]) + raw_rows[-1].rstrip(" ") != joined_rows[0].rstrip(" "):
            return None

    end_col = _selection_end_col(raw_rows[end_y - y_top_abs], end_x)
    if end_col is None:
        return None
    start_off = _pos_to_logical_offset(raw_rows, start_y - y_top_abs, start_x)
    end_off = _pos_to_logical_offset(raw_rows, end_y - y_top_abs, end_col)
    cursor_off = _pos_to_logical_offset(raw_rows, live.cursor_abs_y - y_top_abs, live.cursor_x)
    if start_off is None or end_off is None or cursor_off is None:
        return None
    logical = "".join(raw_rows)
    if end_off > len(logical) or cursor_off > len(logical) or logical[start_off:end_off] != sel.text:
        return None

    delta = end_off - cursor_off
    move_key = "Right" if delta > 0 else "Left" if delta < 0 else None
    return move_key, abs(delta), len(sel.text)


def _move_to_selection_end(
    tmux: str,
    pane_id: str,
    end_row: str,
    end_pos: Pos,
    orig_cur: Pos,
) -> bool | None:
    """Move cursor to end_pos; return True if reached, None if unchanged, False if left partway."""
    end_col, end_y = end_pos
    cur_x, cur_y = orig_cur
    while cur_y < end_y:
        nxt = _move_cursor_keys(tmux, pane_id, "Down", 1, avoid=(cur_x, cur_y), timeout=0.15)
        if nxt is None or nxt[1] <= cur_y or nxt[1] > end_y:
            return None if (nxt or (cur_x, cur_y)) == orig_cur else False
        cur_x, cur_y = nxt

    if cur_x == end_col:
        return True
    move_key = "Left" if cur_x > end_col else "Right"
    count = _count_chars_cols(end_row, min(cur_x, end_col), max(cur_x, end_col))
    if count is None:
        return None if (cur_x, cur_y) == orig_cur else False
    nxt = _move_cursor_keys(tmux, pane_id, move_key, count, target=end_pos)
    if nxt == end_pos:
        return True
    return None if (nxt or (cur_x, cur_y)) == orig_cur else False


def _walk_left_to_start(
    tmux: str,
    pane_id: str,
    rows: list[str],
    start_pos: Pos,
    cur: Pos,
) -> tuple[int | None, int]:
    """Non-destructively walk Left to selection start; return (exact_steps, recoverable_steps)."""
    start_x, start_y = start_pos
    cur_x, cur_y = cur
    total_left = 0
    max_iters = (cur_y - start_y) * 16 + 32
    max_steps = sum(len(r) for r in rows) + 32

    for _ in range(max_iters):
        if (cur_x, cur_y) == start_pos:
            return total_left, total_left
        if total_left > max_steps:
            return None, -1
        row_idx = cur_y - start_y
        if not (0 <= row_idx < len(rows)):
            return None, -1
        row = rows[row_idx]

        if cur_y > start_y:
            target_col = _leading_chrome_cols(row, cur_x)
            if cur_x == target_col:
                nxt = _move_cursor_keys(tmux, pane_id, "Left", 1, avoid=(cur_x, cur_y), timeout=0.15)
                if nxt is None or nxt == (cur_x, cur_y):
                    return None, total_left
                if nxt[1] > cur_y or (nxt[1] == cur_y and nxt[0] >= cur_x):
                    return None, -1
                total_left += 1
                cur_x, cur_y = nxt
                continue
        else:
            if cur_x < start_x:
                return None, total_left
            target_col = start_x

        batch = _count_chars_cols(row, target_col, cur_x)
        if not batch:
            return None, total_left
        nxt = _move_cursor_keys(tmux, pane_id, "Left", batch, target=(target_col, cur_y))
        if nxt != (target_col, cur_y):
            if cur_y > start_y and nxt is not None and nxt[1] == cur_y and target_col < nxt[0] < cur_x:
                moved = _count_chars_cols(row, nxt[0], cur_x)
                if moved is not None:
                    return None, total_left + moved
            return None, -1
        total_left += batch
        if cur_y == start_y:
            return total_left, total_left
        cur_x = target_col

    return None, -1


def _prepare_multiline(
    tmux: str,
    pane_id: str,
    live: TmuxPaneState,
    bounds: Bounds,
) -> tuple[list[str], Pos, Pos] | None:
    start_x, start_y, end_x, end_y = bounds
    if not (start_y <= live.cursor_abs_y <= end_y):
        return None
    rows = _capture_rows(tmux, pane_id, start_y - live.history_size, end_y - live.history_size)
    if rows is None or len(rows) != end_y - start_y + 1:
        return None
    end_col = _selection_end_col(rows[-1], end_x)
    if end_col is None:
        return None
    return rows, (start_x, start_y - live.history_size), (end_col, end_y - live.history_size)


def _replace_multiline_selection(
    tmux: str,
    pane_id: str,
    orig_cur: Pos,
    rows: list[str],
    start_pos: Pos,
    end_pos: Pos,
    replacement: str,
) -> bool | None:
    """Replace a visible multi-row selection via non-destructive Left counting and BSpace.

    Returns True if handled (replaced or stopped with uncertain cursor), False if delete/paste
    failed, or None if the cursor remained cleanly at orig_cur.
    """
    if _wait_for_cursor(tmux, pane_id, target=orig_cur, timeout=0.05) != orig_cur:
        return True
    moved = _move_to_selection_end(tmux, pane_id, rows[-1], end_pos, orig_cur)
    if moved is not True:
        return None if moved is None else True

    exact_steps, recoverable = _walk_left_to_start(tmux, pane_id, rows, start_pos, end_pos)
    steps = exact_steps if exact_steps is not None else recoverable
    if steps > 0 and _move_cursor_keys(tmux, pane_id, "Right", steps, target=end_pos) != end_pos:
        return True
    if exact_steps is None:
        return None if recoverable > 0 and orig_cur == end_pos else True
    if not _send_keys(tmux, pane_id, "-N", str(exact_steps), "BSpace"):
        return False
    return _paste_tmux_text(tmux, pane_id, replacement)


def _paste_tmux_text(tmux: str, pane_id: str, text: str) -> bool:
    if not text:
        return True
    buf = f"linguist-shell-{os.getpid()}"
    if not run_quiet([tmux, "load-buffer", "-b", buf, "-"], stdin=text):
        return False
    if run_quiet([tmux, "paste-buffer", "-d", "-p", "-r", "-b", buf, "-t", pane_id]):
        return True
    run_quiet([tmux, "delete-buffer", "-b", buf])
    return False


def read_tmux_selection(tmux: str, window_pid: int) -> TmuxSelection | None:
    """Read an active copy-mode selection and coordinates from the focused window's tmux client."""
    out = _tmux_output(tmux, "list-clients", "-F", f"#{{client_pid}}\t#{{pane_id}}\t{_TMUX_STATE_FMT}")
    if out is None:
        return None

    match: tuple[str, TmuxPaneState] | None = None
    for line in out.splitlines():
        client_pid_s, pane_id, rest = line.split("\t", 2)
        state = _parse_pane_state(rest)
        if state.selection is not None and _pid_descends_from(int(client_pid_s), window_pid):
            match = pane_id, state
            break
    if match is None:
        return None
    pane_id, state = match

    with tempfile.TemporaryDirectory() as tmpdir:
        part = Path(tmpdir) / "sel.part"
        sel_file = Path(tmpdir) / "sel"
        pipe_cmd = f"cat > {shlex.quote(str(part))} && mv {shlex.quote(str(part))} {shlex.quote(str(sel_file))}"
        if not _send_keys(tmux, pane_id, "-X", "copy-pipe-no-clear", "-C", "-P", pipe_cmd):
            return None

        deadline = time.monotonic() + 0.5
        while time.monotonic() < deadline:
            if sel_file.is_file():
                text = sel_file.read_text(encoding="utf-8", errors="replace").replace("\r\n", "\n")
                return TmuxSelection(pane_id=pane_id, text=text, state=state) if text.strip() else None
            time.sleep(0.005)
    return None


def apply_tmux_selection(tmux: str, sel: TmuxSelection, replacement: str) -> bool:
    """Exit copy mode, replace in place when safe across single or multi-row text, else paste at cursor."""
    live = _read_pane_state(tmux, sel.pane_id)
    plan = None
    multiline = None
    if live is not None and (bounds := _validate_live_selection(sel, live)) is not None:
        plan = _compute_replace_plan(tmux, sel, live, bounds)
        if plan is None and bounds[1] < bounds[3]:
            multiline = _prepare_multiline(tmux, sel.pane_id, live, bounds)

    _send_keys(tmux, sel.pane_id, "-X", "cancel")
    if plan is not None:
        move_key, move_count, delete_count = plan
        ok = not (move_key and move_count) or _send_keys(tmux, sel.pane_id, "-N", str(move_count), move_key)
        if ok:
            ok = _send_keys(tmux, sel.pane_id, "-N", str(delete_count), "BSpace")
        return _paste_tmux_text(tmux, sel.pane_id, replacement) if ok else False
    if multiline is not None and live is not None:
        rows, start_pos, end_pos = multiline
        handled = _replace_multiline_selection(
            tmux, sel.pane_id, (live.cursor_x, live.cursor_y), rows, start_pos, end_pos, replacement
        )
        if handled is not None:
            return handled
    elif live is not None and not live.editable:
        return True
    return _paste_tmux_text(tmux, sel.pane_id, replacement)
