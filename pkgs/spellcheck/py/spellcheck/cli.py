"""Cli orchestration for selection capture, ai/translate/speak tools, and apply."""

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
from .diff import build_diff, count_changed_lines, plain_row
from .llm import LlmError, complete_http
from .prompts import SYSTEM_PROMPT, build_user_prompt, clean_llm_output
from .runner import RunnerError, run_action_command, run_transform_command
from .types import ActionSpec, ApplyMode, SessionData
from .wayland import (
    can_paste_to_window,
    clear_primary_selection,
    copy_clipboard,
    get_focused_window,
    paste_into_window,
    read_primary_selection,
)


def toggle_existing_ui(ui_pid_file: Path) -> bool:
    """Close an already-open spellcheck popup and return True if one was active."""
    if not ui_pid_file.is_file():
        return False
    pid = int(ui_pid_file.read_text(encoding="utf-8"))
    ui_pid_file.unlink(missing_ok=True)
    try:
        os.kill(pid, signal.SIGTERM)
        return True
    except ProcessLookupError:
        return False


def execute_transform(
    cfg: AppConfig,
    action: ActionSpec,
    instruction: str,
    selection: str,
) -> str:
    """Run action-specific cli tool, custom ai cli tool, or default local ollama http."""
    user_prompt = build_user_prompt(instruction, selection)
    variables = {
        "text": selection,
        "instruction": instruction,
        "prompt": user_prompt,
        "system": SYSTEM_PROMPT,
        "language": action.language or "",
    }

    if action.runner and instruction == action.instruction:
        return run_transform_command(action.runner, variables, stdin_fallback=selection)
    if cfg.ai.runner:
        return run_transform_command(cfg.ai.runner, variables, stdin_fallback=user_prompt)
    return complete_http(cfg.ai, SYSTEM_PROMPT, user_prompt)


def capture_initial_session(cfg: AppConfig) -> SessionData:
    address = get_focused_window(cfg.tools.hyprctl)
    selection = read_primary_selection(cfg.tools.wl_paste) if address else ""
    return SessionData(
        text=selection,
        window_address=address or "",
        can_paste=bool(selection) and can_paste_to_window(address, cfg.paste),
    )


def build_ui_env(cfg: AppConfig, session: SessionData) -> dict[str, str]:
    init = {
        "actions": {
            name: {"title": spec.title, "prompt": spec.instruction}
            for name, spec in cfg.actions.items()
        },
        "text": session.text,
        "canPaste": session.can_paste,
        "canSpeak": cfg.speak is not None,
    }
    return {**os.environ, "SPELLCHECK_SESSION": json.dumps(init, ensure_ascii=False)}


def apply_staged(cfg: AppConfig, session: SessionData, apply_file: Path) -> None:
    if not apply_file.is_file():
        return
    staged = json.loads(apply_file.read_text(encoding="utf-8"))
    apply_file.unlink(missing_ok=True)

    replacement: str = staged["replacement"]
    mode: ApplyMode = staged["mode"]
    copy_clipboard(cfg.tools.wl_copy, replacement)
    clear_primary_selection(cfg.tools.wl_copy)
    if (
        mode == "apply"
        and session.can_paste
        and get_focused_window(cfg.tools.hyprctl) == session.window_address
    ):
        paste_into_window(cfg.paste, cfg.tools.hyprctl, session.window_address)


def cmd_trigger(cfg: AppConfig) -> int:
    rdir = runtime_dir()
    ui_pid_file = rdir / "ui.pid"
    if toggle_existing_ui(ui_pid_file):
        return 0

    session = capture_initial_session(cfg)
    apply_file = rdir / "apply.json"
    apply_file.unlink(missing_ok=True)

    proc = subprocess.Popen(
        [cfg.tools.quickshell, "-p", cfg.tools.qml_dir],
        env=build_ui_env(cfg, session),
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    ui_pid_file.write_text(f"{proc.pid}\n", encoding="utf-8")
    try:
        proc.wait()
    finally:
        ui_pid_file.unlink(missing_ok=True)

    apply_staged(cfg, session, apply_file)
    return 0


def emit_json(payload: dict[str, object]) -> int:
    print(json.dumps(payload, ensure_ascii=False), flush=True)
    return 0


def cmd_query(
    cfg: AppConfig,
    action_name: str,
    custom_prompt: str | None,
    text: str,
) -> int:
    action = cfg.actions[action_name]
    instruction = custom_prompt if custom_prompt is not None else action.instruction
    base = {"action": action.name, "prompt": instruction}

    try:
        raw_reply = execute_transform(cfg, action, instruction, text)
    except (LlmError, RunnerError) as exc:
        return emit_json({**base, "state": "error", "message": str(exc)})

    replacement = clean_llm_output(raw_reply, text)
    if action.name == "grammar" and replacement == text:
        context_rows = [asdict(plain_row("context", " ", line)) for line in text.split("\n")]
        return emit_json(
            {**base, "state": "unchanged", "replacement": text, "rows": context_rows}
        )

    rows_line = build_diff(text, replacement, "line", cfg.palette)
    rows_word = build_diff(text, replacement, "word", cfg.palette)
    return emit_json(
        {
            **base,
            "state": "preview",
            "replacement": replacement,
            "changes_line": count_changed_lines(rows_line),
            "changes_word": count_changed_lines(rows_word),
            "rows_line": [asdict(row) for row in rows_line],
            "rows_word": [asdict(row) for row in rows_word],
        }
    )


def cmd_speak(cfg: AppConfig, text: str) -> int:
    if cfg.speak:
        run_action_command(cfg.speak, {"text": text}, stdin_fallback=text)
    return 0


def cmd_stage(replacement: str, mode: ApplyMode) -> int:
    (runtime_dir() / "apply.json").write_text(
        json.dumps({"replacement": replacement, "mode": mode}, ensure_ascii=False),
        encoding="utf-8",
    )
    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(prog="spellcheck")
    sub = parser.add_subparsers(dest="subcommand", required=True)

    sub.add_parser("trigger", help="Capture selection or open input popup")

    qry = sub.add_parser("query", help="Run configured transform for active session")
    qry.add_argument("--action", default="grammar")
    qry.add_argument("--prompt")
    qry.add_argument("--text", required=True)

    spk = sub.add_parser("speak", help="Send text to configured speech tool")
    spk.add_argument("--text", required=True)

    stg = sub.add_parser("stage", help="Stage accepted replacement before quitting ui")
    stg.add_argument("--replacement", required=True)
    stg.add_argument("--mode", choices=("apply", "copy"), default="apply")

    return parser


def main(argv: list[str] | None = None) -> int:
    raw_args = sys.argv[1:] if argv is None else argv
    args = build_parser().parse_args(raw_args or ["trigger"])
    if args.subcommand == "stage":
        return cmd_stage(args.replacement, args.mode)

    cfg = AppConfig.load()
    if args.subcommand == "speak":
        return cmd_speak(cfg, args.text)
    if args.subcommand == "query":
        return cmd_query(cfg, args.action, args.prompt, args.text)
    return cmd_trigger(cfg)
