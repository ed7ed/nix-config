"""Pure prompt construction and model response normalization."""

from __future__ import annotations

import re
from collections.abc import Sequence

SYSTEM_PROMPT = (
    "You are a concise language assistant.\n"
    "Follow the user's instruction and return only the resulting text without commentary."
)

OUTPUT_GUARD = "Return ONLY the resulting text without explanations or commentary:"

THINK_BLOCK_RE = re.compile(r"^\s*<think>.*?</think>\s*", flags=re.DOTALL)
ANSI_ESCAPE_RE = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
FENCE_OPEN_RE = re.compile(r"^```[\w-]*\n")
FENCE_CLOSE_RE = re.compile(r"\n```\s*$")
LEADING_WS_RE = re.compile(r"^[ \t]*")


def build_user_prompt(instruction: str, selection: str) -> str:
    clean_inst = instruction.strip()
    if "{{selection}}" in clean_inst:
        return clean_inst.replace("{{selection}}", selection)
    return f"{clean_inst}\n{OUTPUT_GUARD}\n\n{selection}"


def strip_code_fence(text: str, original: str) -> str:
    if original.lstrip().startswith("```"):
        return text
    if FENCE_OPEN_RE.match(text) and FENCE_CLOSE_RE.search(text):
        unwrapped = FENCE_OPEN_RE.sub("", text, count=1)
        return FENCE_CLOSE_RE.sub("", unwrapped, count=1).strip()
    return text


def common_indent(lines: Sequence[str]) -> str:
    non_empty = [line for line in lines if line.strip()]
    if not non_empty:
        return ""
    indents = [LEADING_WS_RE.match(line).group(0) for line in non_empty]  # type: ignore[union-attr]
    prefix = min(indents, key=len)
    return prefix if all(line.startswith(prefix) for line in non_empty) else ""


def restore_indentation(cleaned: str, original: str) -> str:
    orig_indent = common_indent(original.split("\n"))
    if not orig_indent:
        return cleaned
    out_lines = cleaned.split("\n")
    if common_indent(out_lines):
        return cleaned
    return "\n".join(
        f"{orig_indent}{line}" if line.strip() else line for line in out_lines
    )


def clean_llm_output(raw: str, original: str) -> str:
    """Strip ansi escapes, reasoning tags, and wrapper fences while keeping indentation."""
    stripped = THINK_BLOCK_RE.sub("", ANSI_ESCAPE_RE.sub("", raw)).strip()
    unwrapped = strip_code_fence(stripped, original)
    restored = restore_indentation(unwrapped, original)
    return f"{restored}\n" if original.endswith("\n") and not restored.endswith("\n") else restored
