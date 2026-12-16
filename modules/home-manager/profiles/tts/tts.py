#!/usr/bin/env python3
"""Local english text-to-speech daemon using kokoro."""

from __future__ import annotations

import contextlib
import os
import queue
import socket
import subprocess
import threading
from collections.abc import Iterator
from pathlib import Path

import numpy as np

DEFAULT_THREADS = str(max(1, min(12, (os.cpu_count() or 4) // 2)))
os.environ.setdefault("OMP_NUM_THREADS", DEFAULT_THREADS)
os.environ.setdefault("MKL_NUM_THREADS", DEFAULT_THREADS)

SOCK = Path(os.environ["XDG_RUNTIME_DIR"]) / "tts.sock"
PW_PLAY = os.environ["TTS_PW_PLAY"]
WL_PASTE = os.environ["TTS_WL_PASTE"]
NOTIFY = os.environ["TTS_NOTIFY"]
VOICE = os.environ["TTS_VOICE"]
SPEED = float(os.environ["TTS_SPEED"])

SAMPLE_RATE = 24000
TRIM_THRESHOLD = 0.002
PAD_SAMPLES = int(0.025 * SAMPLE_RATE)
QUEUE_SIZE = 4


def silence(seconds: float) -> bytes:
    return np.zeros(int(seconds * SAMPLE_RATE / SPEED), dtype="<f4").tobytes()


SENTENCE_GAP = silence(0.35)
PARAGRAPH_GAP = silence(0.50)


class Session:
    def __init__(self) -> None:
        self.cancelled = threading.Event()
        self.chunks: queue.Queue[bytes] = queue.Queue(maxsize=QUEUE_SIZE)
        self.proc: subprocess.Popen[bytes] | None = None

    def stop(self) -> None:
        self.cancelled.set()
        self.chunks.shutdown(immediate=True)
        if self.proc is not None:
            self.proc.terminate()


pipe = None
active: Session | None = None
lock = threading.Lock()
model_lock = threading.Lock()


def read_selection() -> str:
    for flags in (["--primary"], []):
        res = subprocess.run([WL_PASTE, "--no-newline", *flags], capture_output=True, text=True)
        if res.returncode == 0 and res.stdout.strip():
            return res.stdout.strip()
    return ""


def get_pipeline():
    global pipe
    if pipe is None:
        from kokoro import KPipeline

        pipe = KPipeline(lang_code=VOICE[0], repo_id="hexgrad/Kokoro-82M", device="cpu")
    return pipe


def trim_audio(audio: np.ndarray) -> bytes | None:
    nz = np.flatnonzero(np.abs(audio) > TRIM_THRESHOLD)
    if nz.size == 0:
        return None
    start = max(0, int(nz[0]) - PAD_SAMPLES)
    end = min(audio.size, int(nz[-1]) + 1 + PAD_SAMPLES)
    return audio[start:end].astype("<f4", copy=False).tobytes()


def iter_chunks(session: Session, text: str) -> Iterator[bytes]:
    prev_para: int | None = None
    for res in get_pipeline()(text, voice=VOICE, speed=SPEED):
        if session.cancelled.is_set():
            return
        if res.audio is None:
            continue
        pcm = trim_audio(res.audio.detach().cpu().numpy())
        if pcm is None:
            continue
        if prev_para is not None:
            gap = SENTENCE_GAP if res.text_index == prev_para else PARAGRAPH_GAP
            pcm = gap + pcm
        prev_para = res.text_index
        yield pcm


def synthesize(session: Session, text: str) -> None:
    try:
        with model_lock:
            if session.cancelled.is_set():
                return
            for pcm in iter_chunks(session, text):
                session.chunks.put(pcm)
    except queue.ShutDown:
        pass
    finally:
        session.chunks.shutdown()


def open_player(session: Session) -> subprocess.Popen[bytes] | None:
    proc = subprocess.Popen(
        [PW_PLAY, "--raw", "--rate", str(SAMPLE_RATE), "--channels", "1", "--format", "f32", "-"],
        stdin=subprocess.PIPE,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    with lock:
        if session.cancelled.is_set():
            proc.terminate()
            proc.wait()
            return None
        session.proc = proc
    return proc


def close_player(proc: subprocess.Popen[bytes], kill: bool) -> None:
    if kill:
        proc.terminate()
    with contextlib.suppress(OSError):
        proc.stdin.close()
    proc.wait()


def play(session: Session) -> None:
    global active
    proc: subprocess.Popen[bytes] | None = None
    try:
        while True:
            data = session.chunks.get()
            proc = proc or open_player(session)
            if proc is None:
                return
            proc.stdin.write(data)
            proc.stdin.flush()
    except (queue.ShutDown, BrokenPipeError, OSError):
        pass
    finally:
        if proc is not None:
            close_player(proc, session.cancelled.is_set())
        with lock:
            if active is session:
                active = None


def toggle(explicit_text: str = "") -> None:
    global active
    with lock:
        if active is not None:
            active.stop()
            active = None
            return
        text = explicit_text or read_selection()
        if not text:
            subprocess.run([NOTIFY, "-u", "low", "tts", "No text selected"])
            return
        session = Session()
        active = session
    threading.Thread(target=synthesize, args=(session, text), daemon=True).start()
    threading.Thread(target=play, args=(session,), daemon=True).start()


def read_request(conn: socket.socket) -> str:
    conn.settimeout(0.2)
    chunks: list[bytes] = []
    with contextlib.suppress(OSError):
        while chunk := conn.recv(65536):
            chunks.append(chunk)
    return b"".join(chunks).decode("utf-8", errors="replace").strip()


def main() -> None:
    SOCK.unlink(missing_ok=True)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(str(SOCK))
    os.chmod(SOCK, 0o600)
    srv.listen(4)

    while True:
        conn, _ = srv.accept()
        with conn:
            payload = read_request(conn)
        toggle(payload)


if __name__ == "__main__":
    main()
