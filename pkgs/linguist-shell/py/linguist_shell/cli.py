"""Cli orchestration for selection capture, ai/translate/speak tools, and apply."""

from __future__ import annotations

import argparse
import json
import os
import signal
import subprocess
from dataclasses import asdict
from pathlib import Path

from .config import AppConfig, runtime_dir
from .diff import build_diff
from .transform import TransformError, exec_speak, run_transform
from .wayland import (
    apply_tmux_selection,
    get_focused_window_info,
    hyprland_active,
    paste_into_window,
    read_primary_selection,
    read_tmux_selection,
    run_quiet,
)


def toggle_existing_ui(ui_pid_file: Path) -> bool:
    if not ui_pid_file.is_file():
        return False
    pid = int(ui_pid_file.read_text(encoding="utf-8"))
    ui_pid_file.unlink(missing_ok=True)
    try:
        os.killpg(pid, signal.SIGTERM)
        return True
    except ProcessLookupError:
        return False


def translate_prompt(src: str, dst: str, bidirectional: bool = False) -> str:
    direction = (
        f"Detect whether the following text is in {src} or {dst}.\n"
        f"Translate it naturally into the other language ({src} -> {dst}, or {dst} -> {src})."
        if bidirectional
        else f"Translate the following {src} text naturally into {dst}."
    )
    return (
        f"{direction}\n"
        "If the input is a single word or short phrase, translate its natural-language meaning "
        "rather than keeping it as a technical/code identifier.\n"
        "Preserve formatting and tone."
    )


def cmd_trigger(cfg: AppConfig, mode: str, follow: bool, translate_from: str | None) -> int:
    rdir = runtime_dir()
    ui_pid_file = rdir / "ui.pid"
    if toggle_existing_ui(ui_pid_file):
        return 0

    address, tmux_sel, text = "", None, ""
    actions = {
        name: {
            "title": spec.title,
            "prompt": spec.instruction,
            "model": cfg.ai.model,
            "canSpeak": cfg.speak is not None and name == "grammar",
            "canReset": False,
        }
        for name, spec in cfg.actions.items()
    }
    if translate_from:
        tr = cfg.actions["translate"]
        target = tr.secondary if translate_from == tr.primary else tr.primary
        actions["translate"] = {
            "title": f"Translate ({translate_from} -> {target})",
            "prompt": translate_prompt(translate_from, target),
            "model": tr.models.get(target, cfg.ai.model),
            "canSpeak": cfg.speak is not None and target == tr.primary,
            "canReset": True,
        }
    else:
        if (tr := cfg.actions.get("translate")) and not tr.instruction and tr.secondary:
            actions["translate"]["prompt"] = translate_prompt(tr.primary, tr.secondary, bidirectional=True)
        if (focused := get_focused_window_info(cfg.tools.hyprctl))[0]:
            address, window_pid = focused
            tmux_sel = read_tmux_selection(cfg.tools.tmux, window_pid) if window_pid else None
            text = tmux_sel.text if tmux_sel else read_primary_selection(cfg.tools.wl_paste)

    can_paste = bool(text and (cfg.paste or hyprland_active()))

    apply_file = rdir / "apply.json"
    apply_file.unlink(missing_ok=True)

    init = {
        "actions": actions,
        "mode": mode,
        "follow": follow,
        "text": text,
        "canPaste": can_paste,
    }
    proc = subprocess.Popen(
        [cfg.tools.quickshell, "-p", cfg.tools.qml_dir],
        env={**os.environ, "LINGUIST_SHELL_SESSION": json.dumps(init, ensure_ascii=False)},
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )
    ui_pid_file.write_text(f"{proc.pid}\n", encoding="utf-8")
    try:
        proc.wait()
    finally:
        ui_pid_file.unlink(missing_ok=True)

    if apply_file.is_file():
        staged = json.loads(apply_file.read_text(encoding="utf-8"))
        apply_file.unlink(missing_ok=True)
        run_quiet([cfg.tools.wl_copy], stdin=staged["replacement"])
        run_quiet([cfg.tools.wl_copy, "--primary", "--clear"])
        if staged["mode"] == "apply" and can_paste and address and get_focused_window_info(cfg.tools.hyprctl)[0] == address:
            if not (tmux_sel and apply_tmux_selection(cfg.tools.tmux, tmux_sel, staged["replacement"])):
                paste_into_window(cfg.paste, cfg.tools.hyprctl, address)
    return 0


def emit_json(payload: dict[str, object]) -> int:
    print(json.dumps(payload, ensure_ascii=False), flush=True)
    return 0


def cmd_query(cfg: AppConfig, action_name: str, prompt: str, model: str, text: str) -> int:
    action = cfg.actions[action_name]
    base = {"action": action.name}
    try:
        replacement = run_transform(cfg, action, prompt, model, text)
    except TransformError as exc:
        return emit_json({**base, "state": "error", "message": str(exc)})

    if action.name == "translate":
        return emit_json({**base, "state": "preview", "replacement": replacement})
    if replacement == text:
        return emit_json({**base, "state": "unchanged", "replacement": text})

    rows_line = build_diff(text, replacement, "line", cfg.palette)
    rows_word = build_diff(text, replacement, "word", cfg.palette)
    return emit_json(
        {
            **base,
            "state": "preview",
            "replacement": replacement,
            "changes_line": sum(r.kind != "context" for r in rows_line),
            "changes_word": sum(r.kind != "context" for r in rows_word),
            "rows_line": [asdict(r) for r in rows_line],
            "rows_word": [asdict(r) for r in rows_word],
        }
    )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="linguist-shell")
    mode_group = parser.add_mutually_exclusive_group()
    mode_group.add_argument(
        "--translate",
        nargs="?",
        const=True,
        metavar="LANG",
        help="Open translation directly (pass LANG for empty input translation)",
    )
    mode_group.add_argument("--speech", action="store_true", help="Open plain text and speak")
    parser.add_argument(
        "--follow",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="Highlight spoken words during speech",
    )

    sub = parser.add_subparsers(dest="subcommand")

    qry = sub.add_parser("query")
    qry.add_argument("--action", default="grammar")
    qry.add_argument("--prompt", required=True)
    qry.add_argument("--model", required=True)
    qry.add_argument("--text", required=True)

    spk = sub.add_parser("speak")
    spk.add_argument("--text", required=True)

    stg = sub.add_parser("stage")
    stg.add_argument("--replacement", required=True)
    stg.add_argument("--mode", choices=("apply", "copy"), default="apply")

    return parser


def main(argv: list[str] | None = None) -> int:
    args = build_parser().parse_args(argv)
    if args.subcommand == "stage":
        (runtime_dir() / "apply.json").write_text(
            json.dumps({"replacement": args.replacement, "mode": args.mode}, ensure_ascii=False),
            encoding="utf-8",
        )
        return 0

    cfg = AppConfig.load()
    if args.subcommand == "speak":
        if cfg.speak:
            exec_speak(cfg.speak, args.text)
        return 0
    if args.subcommand == "query":
        return cmd_query(cfg, args.action, args.prompt, args.model, args.text)

    translate_from = args.translate if isinstance(args.translate, str) else None
    mode = "translate" if args.translate else "speech" if args.speech else "grammar"
    follow = cfg.speak_follow if args.follow is None else args.follow
    return cmd_trigger(cfg, mode, follow, translate_from)
