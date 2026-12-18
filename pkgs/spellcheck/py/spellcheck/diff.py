"""Pure diff computation supporting per-line and inline per-word rendering."""

from __future__ import annotations

import html
import re
from collections.abc import Sequence
from dataclasses import dataclass
from difflib import SequenceMatcher

from .config import DiffPalette

TOKEN_RE = re.compile(r"\w+|[^\w\s]|\n|[ \t]+")
WORD_SIMILARITY_FLOOR = 0.35


@dataclass(frozen=True)
class DiffRow:
    kind: str
    sign: str
    html: str


def escape_html(text: str) -> str:
    return html.escape(text, quote=False).replace("  ", "&nbsp; ")


def highlight_span(text: str, bg: str, fg: str, strike: bool = False) -> str:
    if not text:
        return ""
    deco = " text-decoration: line-through;" if strike else ""
    return f'<span style="background-color: {bg}; color: {fg};{deco}">{escape_html(text)}</span>'


def plain_row(kind: str, sign: str, line: str) -> DiffRow:
    return DiffRow(kind, sign, escape_html(line) or "&nbsp;")


def alpha_similarity(old_text: str, new_text: str) -> float:
    old_c = "".join(ch.lower() for ch in old_text if ch.isalnum())
    new_c = "".join(ch.lower() for ch in new_text if ch.isalnum())
    if not old_c and not new_c:
        return 1.0
    if not old_c or not new_c:
        return 0.0
    return SequenceMatcher(None, old_c, new_c, autojunk=False).ratio()


def build_word_hunk(
    old_slice: Sequence[str],
    new_slice: Sequence[str],
    palette: DiffPalette,
) -> list[DiffRow]:
    old_block = "\n".join(old_slice)
    new_block = "\n".join(new_slice)
    if alpha_similarity(old_block, new_block) < WORD_SIMILARITY_FLOOR:
        return [
            *(plain_row("delete", "-", line) for line in old_slice),
            *(plain_row("add", "+", line) for line in new_slice),
        ]

    old_toks = TOKEN_RE.findall(old_block)
    new_toks = TOKEN_RE.findall(new_block)
    chunks: list[str] = []
    for tag, i1, i2, j1, j2 in SequenceMatcher(None, old_toks, new_toks, autojunk=False).get_opcodes():
        if tag == "equal":
            chunks.append(escape_html("".join(old_toks[i1:i2])))
            continue
        if i1 < i2:
            deleted = "".join("↵" if tok == "\n" else tok for tok in old_toks[i1:i2])
            chunks.append(highlight_span(deleted, palette.del_word_bg, palette.del_fg, strike=True))
        if j1 < j2:
            added = "".join(new_toks[j1:j2]).split("\n")
            chunks.append("\n".join(highlight_span(s, palette.add_word_bg, palette.add_fg) for s in added))

    return [
        DiffRow("word" if "<span " in line else "context", "~" if "<span " in line else " ", line or "&nbsp;")
        for line in "".join(chunks).split("\n")
    ]


def build_diff(old_text: str, new_text: str, mode: str, palette: DiffPalette) -> list[DiffRow]:
    old_lines = old_text.split("\n")
    new_lines = new_text.split("\n")
    rows: list[DiffRow] = []
    for tag, i1, i2, j1, j2 in SequenceMatcher(None, old_lines, new_lines, autojunk=False).get_opcodes():
        if tag == "equal":
            rows.extend(plain_row("context", " ", line) for line in old_lines[i1:i2])
        elif tag == "delete":
            rows.extend(plain_row("delete", "-", line) for line in old_lines[i1:i2])
        elif tag == "insert":
            rows.extend(plain_row("add", "+", line) for line in new_lines[j1:j2])
        elif mode == "word":
            rows.extend(build_word_hunk(old_lines[i1:i2], new_lines[j1:j2], palette))
        else:
            rows.extend(plain_row("delete", "-", line) for line in old_lines[i1:i2])
            rows.extend(plain_row("add", "+", line) for line in new_lines[j1:j2])
    return rows
