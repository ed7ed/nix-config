"""Pure diff computation supporting per-line and inline per-word rendering."""

from __future__ import annotations

import html
import re
from collections.abc import Sequence
from difflib import SequenceMatcher

from .types import DiffMode, DiffPalette, DiffRow, RowKind

TOKEN_RE = re.compile(r"\w+|[^\w\s]|\n|[ \t]+")
WORD_SIMILARITY_FLOOR = 0.35


def tokenize(text: str) -> list[str]:
    return TOKEN_RE.findall(text)


def escape_html(text: str) -> str:
    return html.escape(text, quote=False).replace("  ", "&nbsp; ")


def highlight_span(text: str, bg: str, fg: str, strike: bool = False) -> str:
    if not text:
        return ""
    decoration = " text-decoration: line-through;" if strike else ""
    return (
        f'<span style="background-color: {bg}; color: {fg};{decoration}">'
        f"{escape_html(text)}</span>"
    )


def plain_row(kind: RowKind, sign: str, line: str) -> DiffRow:
    return DiffRow(kind=kind, sign=sign, html=escape_html(line) or "&nbsp;")


def alpha_similarity(old_text: str, new_text: str) -> float:
    """Measure character similarity across letters and digits."""
    old_chars = "".join(ch.lower() for ch in old_text if ch.isalnum())
    new_chars = "".join(ch.lower() for ch in new_text if ch.isalnum())
    if not old_chars and not new_chars:
        return 1.0
    if not old_chars or not new_chars:
        return 0.0
    return SequenceMatcher(None, old_chars, new_chars, autojunk=False).ratio()


def build_line_hunk(
    old_slice: Sequence[str],
    new_slice: Sequence[str],
    _palette: DiffPalette,
) -> tuple[DiffRow, ...]:
    """Format a replaced block as whole '-' and '+' line rows."""
    deleted = tuple(plain_row("delete", "-", line) for line in old_slice)
    added = tuple(plain_row("add", "+", line) for line in new_slice)
    return (*deleted, *added)


def render_deleted_tokens(tokens: Sequence[str], palette: DiffPalette) -> str:
    joined = "".join("↵" if tok == "\n" else tok for tok in tokens)
    return highlight_span(joined, palette.del_word_bg, palette.del_fg, strike=True)


def render_added_tokens(tokens: Sequence[str], palette: DiffPalette) -> str:
    lines = "".join(tokens).split("\n")
    return "\n".join(
        highlight_span(seg, palette.add_word_bg, palette.add_fg) for seg in lines
    )


def render_word_stream(
    old_tokens: Sequence[str],
    new_tokens: Sequence[str],
    palette: DiffPalette,
) -> str:
    """Render token opcodes into a newline-delimited rich-text html stream."""
    matcher = SequenceMatcher(None, old_tokens, new_tokens, autojunk=False)
    chunks: list[str] = []

    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":
            chunks.append(escape_html("".join(old_tokens[i1:i2])))
        else:
            if i1 < i2:
                chunks.append(render_deleted_tokens(old_tokens[i1:i2], palette))
            if j1 < j2:
                chunks.append(render_added_tokens(new_tokens[j1:j2], palette))

    return "".join(chunks)


def html_line_to_row(line_html: str) -> DiffRow:
    changed = "<span " in line_html
    return DiffRow(
        kind="word" if changed else "context",
        sign="~" if changed else " ",
        html=line_html or "&nbsp;",
    )


def build_word_hunk(
    old_slice: Sequence[str],
    new_slice: Sequence[str],
    palette: DiffPalette,
) -> tuple[DiffRow, ...]:
    """Format a replaced block as inline per-word diff rows with strikethrough deletions."""
    old_block = "\n".join(old_slice)
    new_block = "\n".join(new_slice)

    if alpha_similarity(old_block, new_block) < WORD_SIMILARITY_FLOOR:
        return build_line_hunk(old_slice, new_slice, palette)

    stream = render_word_stream(tokenize(old_block), tokenize(new_block), palette)
    return tuple(html_line_to_row(line) for line in stream.split("\n"))


def build_diff(
    old_text: str,
    new_text: str,
    mode: DiffMode,
    palette: DiffPalette,
) -> tuple[DiffRow, ...]:
    """Build diff rows between `old_text` and `new_text` using `mode` ('line' or 'word')."""
    old_lines = old_text.split("\n")
    new_lines = new_text.split("\n")
    build_hunk = build_word_hunk if mode == "word" else build_line_hunk
    matcher = SequenceMatcher(None, old_lines, new_lines, autojunk=False)

    rows: list[DiffRow] = []
    for tag, i1, i2, j1, j2 in matcher.get_opcodes():
        if tag == "equal":
            rows.extend(plain_row("context", " ", line) for line in old_lines[i1:i2])
        elif tag == "delete":
            rows.extend(plain_row("delete", "-", line) for line in old_lines[i1:i2])
        elif tag == "insert":
            rows.extend(plain_row("add", "+", line) for line in new_lines[j1:j2])
        elif tag == "replace":
            rows.extend(build_hunk(old_lines[i1:i2], new_lines[j1:j2], palette))
    return tuple(rows)


def count_changed_lines(rows: Sequence[DiffRow]) -> int:
    return sum(1 for row in rows if row.kind != "context")
