"""Cli orchestration for selection capture, check/speak/translate modes, and apply."""

from __future__ import annotations

import argparse
import json
import os
import signal
import subprocess
import sys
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


def resolve_translate_direction(cfg: AppConfig, from_lang: str) -> tuple[str, str]:
    primary = cfg.languages.primary
    secondary = cfg.languages.secondary
    if not secondary:
        raise ValueError("Translation is not configured (secondary language is unset)")
    needle = from_lang.lower()
    if needle == primary.lower():
        return primary, secondary
    if needle == secondary.lower():
        return secondary, primary
    raise ValueError(f"Unknown language '{from_lang}' (expected '{primary}' or '{secondary}')")


def cmd_trigger(
    cfg: AppConfig, mode: str, follow: bool, from_lang: str | None, envelop: bool
) -> int:
    primary = cfg.languages.primary
    secondary = cfg.languages.secondary
    if mode == "translate" and not secondary:
        print("linguist-shell: translation is not configured", file=sys.stderr)
        return 2

    src_dst: tuple[str, str] | None = None
    if from_lang is not None:
        try:
            src_dst = resolve_translate_direction(cfg, from_lang)
        except ValueError as exc:
            print(f"linguist-shell: {exc}", file=sys.stderr)
            return 2

    rdir = runtime_dir()
    ui_pid_file = rdir / "ui.pid"
    if toggle_existing_ui(ui_pid_file):
        return 0

    modes: dict[str, dict[str, object]] = {
        "check": {
            "title": f"{primary.capitalize()} check",
            "prompt": cfg.ai.check_prompt,
            "canSpeak": cfg.speak is not None,
        }
    }
    if secondary:
        if src_dst:
            src, dst = src_dst
            modes["translate"] = {
                "title": "Translate",
                "prompt": translate_prompt(src, dst),
                "canSpeak": cfg.speak is not None and dst == primary,
                "canSpeakInput": cfg.speak is not None and src == primary,
            }
        else:
            modes["translate"] = {
                "title": f"Translate ({secondary})",
                "prompt": translate_prompt(primary, secondary, bidirectional=True),
                "canSpeak": False,
            }

    address, tmux_sel, text = "", None, ""
    should_capture = not src_dst or envelop
    if should_capture and (focused := get_focused_window_info(cfg.tools.hyprctl))[0]:
        address, window_pid = focused
        tmux_sel = read_tmux_selection(cfg.tools.tmux, window_pid) if window_pid else None
        text = tmux_sel.text if tmux_sel else read_primary_selection(cfg.tools.wl_paste)

    can_paste = bool(text and hyprland_active())

    apply_file = rdir / "apply.json"
    apply_file.unlink(missing_ok=True)

    init = {
        "mode": mode,
        "follow": follow,
        "text": text,
        "startInInput": src_dst is not None,
        "canPaste": can_paste,
        "canReset": src_dst is not None,
        "speakTitle": f"{primary.capitalize()} speech",
        "modes": modes,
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
                paste_into_window(cfg.tools.hyprctl, address)
    return 0


def emit_json(payload: dict[str, object]) -> int:
    print(json.dumps(payload, ensure_ascii=False), flush=True)
    return 0


def cmd_query(cfg: AppConfig, mode: str, prompt: str, text: str) -> int:
    base = {"mode": mode}
    try:
        replacement = run_transform(cfg.ai, prompt, text)
    except TransformError as exc:
        return emit_json({**base, "state": "error", "message": str(exc)})

    if mode == "translate":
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
    sub = parser.add_subparsers(dest="command")

    sub.add_parser("check", help="Check spelling and grammar (default)")

    spk = sub.add_parser("speak", help="Open text and read it aloud")
    spk.add_argument(
        "--follow",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="Highlight spoken words during speech",
    )

    tr = sub.add_parser("translate", help="Translate selection or typed text")
    tr.add_argument(
        "--from",
        dest="from_lang",
        metavar="LANG",
        help="Open input and translate from LANG into the other configured language",
    )
    tr.add_argument(
        "--envelop",
        action=argparse.BooleanOptionalAction,
        default=None,
        help="Pre-fill --from input with the current selection when present",
    )
    return parser


def build_worker_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="linguist-shell _worker")
    sub = parser.add_subparsers(dest="worker_cmd", required=True)

    qry = sub.add_parser("query")
    qry.add_argument("--mode", choices=("check", "translate"), default="check")
    qry.add_argument("--prompt", required=True)
    qry.add_argument("--text", required=True)

    spk = sub.add_parser("speak")
    spk.add_argument("--text", required=True)

    stg = sub.add_parser("stage")
    stg.add_argument("--replacement", required=True)
    stg.add_argument("--mode", choices=("apply", "copy"), default="apply")
    return parser


def run_worker(argv: list[str]) -> int:
    args = build_worker_parser().parse_args(argv)
    if args.worker_cmd == "stage":
        (runtime_dir() / "apply.json").write_text(
            json.dumps({"replacement": args.replacement, "mode": args.mode}, ensure_ascii=False),
            encoding="utf-8",
        )
        return 0

    cfg = AppConfig.load()
    if args.worker_cmd == "speak":
        if cfg.speak:
            exec_speak(cfg.speak, args.text)
        return 0
    return cmd_query(cfg, args.mode, args.prompt, args.text)


def main(argv: list[str] | None = None) -> int:
    raw_argv = sys.argv[1:] if argv is None else argv
    if raw_argv[:1] == ["_worker"]:
        return run_worker(raw_argv[1:])

    parser = build_parser()
    args = parser.parse_args(raw_argv)
    mode = args.command or "check"
    from_lang = args.from_lang if mode == "translate" else None
    if mode == "translate" and args.envelop is not None and not from_lang:
        parser.error("--envelop/--no-envelop requires --from")
    cfg = AppConfig.load()
    default_follow = cfg.speak.follow if cfg.speak else False
    follow = args.follow if mode == "speak" and args.follow is not None else default_follow
    envelop = (
        args.envelop
        if mode == "translate" and args.envelop is not None
        else cfg.languages.envelop
    )
    return cmd_trigger(cfg, mode, follow, from_lang, envelop)
