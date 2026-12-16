"""Minimal openai-compatible http client for local ollama inference."""

from __future__ import annotations

import json
import urllib.error
import urllib.request

from .config import AiConfig


class LlmError(RuntimeError):
    """User-facing error raised when the local model request fails."""


def complete_http(
    cfg: AiConfig,
    system_prompt: str,
    user_prompt: str,
    timeout_sec: float = 60.0,
) -> str:
    """Request a non-streaming completion from the configured chat endpoint."""
    body = json.dumps(
        {
            "model": cfg.model,
            "messages": [
                {"role": "system", "content": system_prompt},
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
        with urllib.request.urlopen(req, timeout=timeout_sec) as resp:
            parsed = json.loads(resp.read().decode("utf-8"))
    except urllib.error.HTTPError as exc:
        detail = exc.read().decode("utf-8", errors="replace").strip()
        raise LlmError(f"Model http {exc.code}: {detail[:140] or exc.reason}") from exc
    except urllib.error.URLError as exc:
        raise LlmError(f"Cannot reach ollama ({exc.reason})") from exc
    except TimeoutError as exc:
        raise LlmError("Model request timed out") from exc

    content: str = parsed["choices"][0]["message"]["content"]
    if not content.strip():
        raise LlmError("Model returned an empty response")
    return content
