"""Prompt construction, local llm http client, speech exec, and output cleanup."""

from __future__ import annotations

import json
import os
import re
import urllib.error
import urllib.request

from .config import AiConfig, SpeakConfig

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
    """User-facing error raised when a model request fails."""


def complete_http(cfg: AiConfig, user_prompt: str) -> str:
    body = json.dumps(
        {
            "model": cfg.model,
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


def run_transform(cfg: AiConfig, instruction: str, selection: str) -> str:
    user_prompt = f"{instruction}\n{OUTPUT_GUARD}\n\n{selection}"
    return clean_output(complete_http(cfg, user_prompt), selection)


def exec_speak(spec: SpeakConfig, text: str) -> None:
    used_text = any("{text}" in arg for arg in spec.args)
    expanded = [arg.replace("{text}", text) for arg in spec.args]
    if not used_text:
        fd = os.memfd_create("linguist-shell-stdin")
        os.write(fd, text.encode("utf-8"))
        os.lseek(fd, 0, os.SEEK_SET)
        os.dup2(fd, 0)
        os.close(fd)
    devnull = os.open(os.devnull, os.O_WRONLY)
    os.dup2(devnull, 2)
    os.close(devnull)
    os.execvp(spec.command, [spec.command, *expanded])
