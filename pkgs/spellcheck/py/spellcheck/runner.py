"""Generic external command runner supporting placeholder expansion or stdin piping."""

from __future__ import annotations

import subprocess
from collections.abc import Mapping

from .types import CommandSpec


class RunnerError(RuntimeError):
    """User-facing error raised when an external tool command fails."""


def expand_args(
    args: tuple[str, ...],
    variables: Mapping[str, str],
) -> tuple[list[str], set[str]]:
    """Replace `{key}` tokens in `args` without interpreting braces inside user text."""
    expanded: list[str] = []
    used: set[str] = set()

    for arg in args:
        out = arg
        for key, val in variables.items():
            token = f"{{{key}}}"
            if token in out:
                out = out.replace(token, val)
                used.add(key)
        expanded.append(out)

    return (expanded, used)


def run_transform_command(
    spec: CommandSpec,
    variables: Mapping[str, str],
    stdin_fallback: str,
    timeout_sec: float = 60.0,
) -> str:
    """Execute a text transformation cli command and return stdout."""
    expanded, used = expand_args(spec.args, variables)
    uses_arg_input = bool(used & {"text", "prompt"})

    try:
        res = subprocess.run(
            [spec.command, *expanded],
            input=None if uses_arg_input else stdin_fallback,
            capture_output=True,
            text=True,
            timeout=timeout_sec,
            check=False,
        )
    except FileNotFoundError as exc:
        raise RunnerError(f"Command not found: {spec.command}") from exc
    except subprocess.TimeoutExpired as exc:
        raise RunnerError(f"Command timed out: {spec.command}") from exc
    except OSError as exc:
        raise RunnerError(f"Failed to execute {spec.command}: {exc}") from exc

    if res.returncode != 0:
        detail = (res.stderr or res.stdout).strip()
        raise RunnerError(
            f"{spec.command} exited {res.returncode}: {detail[:140] or 'failed'}"
        )

    if not res.stdout.strip():
        raise RunnerError(f"{spec.command} returned empty output")
    return res.stdout


def run_action_command(
    spec: CommandSpec,
    variables: Mapping[str, str],
    stdin_fallback: str | None = None,
    timeout_sec: float = 10.0,
) -> None:
    """Execute a side-effect command silently."""
    expanded, used = expand_args(spec.args, variables)
    send_stdin = stdin_fallback is not None and "text" not in used

    try:
        subprocess.run(
            [spec.command, *expanded],
            input=stdin_fallback if send_stdin else None,
            text=send_stdin,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=timeout_sec,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return
