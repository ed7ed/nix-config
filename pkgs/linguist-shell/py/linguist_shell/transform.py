"""Prompt construction, external command runners, local llm http client, and output cleanup."""

from __future__ import annotations

import json
import os
import re
import subprocess
import urllib.error
import urllib.request
from collections.abc import Mapping

from .config import ActionSpec, AiConfig, AppConfig, CommandSpec

SYSTEM_PROMPT = (
    "You are a concise language assistant.\n"
    "Follow the user's instruction and return only the resulting text without commentary."
)
OUTPUT_GUARD = "Return ONLY the resulting text without explanations or commentary:"

THINK_BLOCK_RE = re.compile(r"^\s*<think>.*?</think>\s*", flags=re.DOTALL)
ANSI_ESCAPE_RE = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
FENCE_OPEN_RE = re.compile(r"^```[\w-]*\n")
FENCE_CLOSE_RE = re.compile(r"\n```\s*$")


class TransformError(RuntimeError):
    """User-facing error raised when an external tool or model request fails."""


def expand_args(args: tuple[str, ...], variables: Mapping[str, str]) -> tuple[list[str], set[str]]:
    expanded: list[str] = []
    used: set[str] = set()
    for arg in args:
        for key, val in variables.items():
            token = f"{{{key}}}"
            if token in arg:
                arg = arg.replace(token, val)
                used.add(key)
        expanded.append(arg)
    return expanded, used


def run_transform_command(
    spec: CommandSpec,
    variables: Mapping[str, str],
    stdin_fallback: str,
) -> str:
    expanded, used = expand_args(spec.args, variables)
    try:
        res = subprocess.run(
            [spec.command, *expanded],
            input=None if (used & {"text", "prompt"}) else stdin_fallback,
            capture_output=True,
            text=True,
            timeout=60.0,
            check=False,
        )
    except subprocess.TimeoutExpired as exc:
        raise TransformError(f"Command timed out: {spec.command}") from exc
    except OSError as exc:
        raise TransformError(f"Failed to execute {spec.command}: {exc}") from exc

    if res.returncode != 0:
        detail = (res.stderr or res.stdout).strip()
        raise TransformError(f"{spec.command} exited {res.returncode}: {detail[:140] or 'failed'}")
    if not res.stdout.strip():
        raise TransformError(f"{spec.command} returned empty output")
    return res.stdout


def complete_http(cfg: AiConfig, user_prompt: str, model: str) -> str:
    body = json.dumps(
        {
            "model": model,
            "messages": [
                {"role": "system", "content": SYSTEM_PROMPT},
                {"role": "user", "content": user_prompt},
            ],
            "temperature": cfg.temperature,
            "top_p": 0.9,
            "reasoning_effort": "none",
            "stream": False,
        }
    ).encode("utf-8")
    req = urllib.request.Request(
        cfg.endpoint,
        data=body,
        headers={"Content-Type": "application/json", "Authorization": "Bearer ollama"},
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=60.0) as resp:
            content: str = json.loads(resp.read().decode("utf-8"))["choices"][0]["message"]["content"]
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace").strip()
        raise TransformError(f"Model http {exc.code}: {detail[:140] or exc.reason}") from exc
    except urllib.error.URLError as exc:
        raise TransformError(f"Cannot reach ollama ({exc.reason})") from exc
    except TimeoutError as exc:
        raise TransformError("Model request timed out") from exc

    if not content.strip():
        raise TransformError("Model returned an empty response")
    return content


def common_indent(lines: list[str]) -> str:
    non_empty = [line for line in lines if line.strip()]
    if not non_empty:
        return ""
    return os.path.commonprefix([line[: len(line) - len(line.lstrip(" \t"))] for line in non_empty])


def clean_output(raw: str, original: str) -> str:
    text = THINK_BLOCK_RE.sub("", ANSI_ESCAPE_RE.sub("", raw)).strip()
    if not original.lstrip().startswith("```") and FENCE_OPEN_RE.match(text) and FENCE_CLOSE_RE.search(text):
        text = FENCE_CLOSE_RE.sub("", FENCE_OPEN_RE.sub("", text, count=1), count=1).strip()

    indent = common_indent(original.split("\n"))
    if indent:
        out_lines = text.split("\n")
        if not common_indent(out_lines):
            text = "\n".join(f"{indent}{line}" if line.strip() else line for line in out_lines)

    return f"{text}\n" if original.endswith("\n") and not text.endswith("\n") else text


def run_transform(
    cfg: AppConfig,
    action: ActionSpec,
    instruction: str,
    model: str,
    selection: str,
) -> str:
    user_prompt = (
        instruction.replace("{{selection}}", selection)
        if "{{selection}}" in instruction
        else f"{instruction}\n{OUTPUT_GUARD}\n\n{selection}"
    )
    variables = {
        "text": selection,
        "instruction": instruction,
        "prompt": user_prompt,
        "system": SYSTEM_PROMPT,
        "language": action.secondary,
    }
    if action.runner:
        raw = run_transform_command(action.runner, variables, stdin_fallback=selection)
    elif cfg.ai.runner:
        raw = run_transform_command(cfg.ai.runner, variables, stdin_fallback=user_prompt)
    else:
        raw = complete_http(cfg.ai, user_prompt, model)
    return clean_output(raw, selection)


def exec_speak(spec: CommandSpec, text: str) -> None:
    expanded, used = expand_args(spec.args, {"text": text})
    if "text" not in used:
        fd = os.memfd_create("linguist-shell-stdin")
        os.write(fd, text.encode("utf-8"))
        os.lseek(fd, 0, os.SEEK_SET)
        os.dup2(fd, 0)
        os.close(fd)
    devnull = os.open(os.devnull, os.O_WRONLY)
    os.dup2(devnull, 2)
    os.close(devnull)
    os.execvp(spec.command, [spec.command, *expanded])
