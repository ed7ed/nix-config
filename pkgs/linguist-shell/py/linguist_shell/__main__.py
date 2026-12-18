"""Package entrypoint for `python -m linguist_shell`."""

from __future__ import annotations

from .cli import main

if __name__ == "__main__":
    raise SystemExit(main())
