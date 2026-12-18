#!/usr/bin/env python3
"""Local english text-to-speech daemon using kokoro."""

from __future__ import annotations

import contextlib
import json
import os
import queue
import select
import socket
import subprocess
import threading
import time
from collections.abc import Iterator
from pathlib import Path

import numpy as np

DEFAULT_THREADS = str(max(1, min(12, (os.cpu_count() or 4) // 2)))
os.environ.setdefault("OMP_NUM_THREADS", DEFAULT_THREADS)
os.environ.setdefault("MKL_NUM_THREADS", DEFAULT_THREADS)

SOCK = Path(os.environ["XDG_RUNTIME_DIR"]) / "tts.sock"
PW_PLAY = os.environ["TTS_PW_PLAY"]
VOICE = os.environ["TTS_VOICE"]
SPEED = float(os.environ["TTS_SPEED"])

SAMPLE_RATE = 24000
BYTES_PER_SEC = 4 * SAMPLE_RATE
TRIM_THRESHOLD = 0.002
PAD_SAMPLES = int(0.025 * SAMPLE_RATE)
PLAYBACK_LATENCY = 0.08
QUEUE_SIZE = 4

Chunk = tuple[bytes, list[tuple[float, int, int]]]


def silence(seconds: float) -> bytes:
    return np.zeros(int(seconds * SAMPLE_RATE / SPEED), dtype="<f4").tobytes()


SENTENCE_GAP = silence(0.35)
PARAGRAPH_GAP = silence(0.50)


class Session:
    def __init__(self) -> None:
        self.cancelled = threading.Event()
        self.chunks: queue.Queue[Chunk] = queue.Queue(maxsize=QUEUE_SIZE)
        self.events: queue.Queue[tuple[float, int, int]] = queue.Queue()
        self.proc: subprocess.Popen[bytes] | None = None

    def stop(self) -> None:
        self.cancelled.set()
        self.chunks.shutdown(immediate=True)
        self.events.shutdown(immediate=True)
        if self.proc is not None:
            self.proc.terminate()


pipe = None
active: Session | None = None
lock = threading.Lock()
model_lock = threading.Lock()


def get_pipeline():
    global pipe
    if pipe is None:
        from kokoro import KPipeline

        pipe = KPipeline(lang_code=VOICE[0], repo_id="hexgrad/Kokoro-82M", device="cpu")
    return pipe


def iter_chunks(session: Session, text: str) -> Iterator[Chunk]:
    prev_para: int | None = None
    cursor = 0
    for res in get_pipeline()(text, voice=VOICE, speed=SPEED):
        if session.cancelled.is_set():
            return
        if res.audio is None:
            continue
        audio = res.audio.detach().cpu().numpy()
        nz = np.flatnonzero(np.abs(audio) > TRIM_THRESHOLD)
        if nz.size == 0:
            continue
        start = max(0, int(nz[0]) - PAD_SAMPLES)
        end = min(audio.size, int(nz[-1]) + 1 + PAD_SAMPLES)
        pcm = audio[start:end].astype("<f4", copy=False).tobytes()
        trim_start = start / SAMPLE_RATE

        gap_sec = 0.0
        if prev_para is not None:
            gap = SENTENCE_GAP if res.text_index == prev_para else PARAGRAPH_GAP
            gap_sec = len(gap) / BYTES_PER_SEC
            pcm = gap + pcm
        prev_para = res.text_index

        marks: list[tuple[float, int, int]] = []
        for tok in res.tokens or ():
            pos = text.find(tok.text, cursor)
            if pos == -1:
                continue
            cursor = pos + len(tok.text)
            if tok.start_ts is not None and any(ch.isalnum() for ch in tok.text):
                marks.append((gap_sec + max(0.0, tok.start_ts - trim_start), pos, cursor))
        yield pcm, marks


def synthesize(session: Session, text: str) -> None:
    try:
        with model_lock:
            if not session.cancelled.is_set():
                for chunk in iter_chunks(session, text):
                    session.chunks.put(chunk)
    except queue.ShutDown:
        pass
    finally:
        session.chunks.shutdown()


def play(session: Session) -> None:
    global active
    proc: subprocess.Popen[bytes] | None = None
    play_start = audio_cursor = 0.0
    try:
        while True:
            data, marks = session.chunks.get()
            if proc is None:
                p = subprocess.Popen(
                    [PW_PLAY, "--raw", "--rate", str(SAMPLE_RATE), "--channels", "1", "--format", "f32", "-"],
                    stdin=subprocess.PIPE,
                    stdout=subprocess.DEVNULL,
                    stderr=subprocess.DEVNULL,
                )
                with lock:
                    if session.cancelled.is_set():
                        p.terminate()
                        p.wait()
                        return
                    session.proc = proc = p
                play_start = time.monotonic() + PLAYBACK_LATENCY
            for offset, start, end in marks:
                session.events.put((play_start + audio_cursor + offset, start, end))
            proc.stdin.write(data)
            proc.stdin.flush()
            audio_cursor += len(data) / BYTES_PER_SEC
    except (queue.ShutDown, BrokenPipeError, OSError):
        pass
    finally:
        if proc is not None:
            if session.cancelled.is_set():
                proc.terminate()
            with contextlib.suppress(OSError):
                proc.stdin.close()
            proc.wait()
        session.events.shutdown()
        with lock:
            if active is session:
                active = None


def stream_events(session: Session, conn: socket.socket) -> None:
    conn.settimeout(None)
    poller = select.poll()
    poller.register(conn, select.POLLHUP | select.POLLERR)

    def hung_up(ms: int) -> bool:
        if poller.poll(ms):
            session.stop()
            return True
        return False

    try:
        while not session.cancelled.is_set():
            try:
                at, start, end = session.events.get(timeout=0.1)
            except queue.Empty:
                if hung_up(0):
                    return
                continue
            except queue.ShutDown:
                return
            while not session.cancelled.is_set() and (rem := at - time.monotonic()) > 0:
                if hung_up(int(min(rem, 0.1) * 1000) or 1):
                    return
            if session.cancelled.is_set():
                return
            conn.sendall(f"{json.dumps({'start': start, 'end': end})}\n".encode("utf-8"))
    except OSError:
        session.stop()
    finally:
        conn.close()


def main() -> None:
    global active
    SOCK.unlink(missing_ok=True)
    srv = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    srv.bind(str(SOCK))
    os.chmod(SOCK, 0o600)
    srv.listen(4)

    while True:
        conn, _ = srv.accept()
        conn.settimeout(0.2)
        chunks: list[bytes] = []
        with contextlib.suppress(OSError):
            while chunk := conn.recv(65536):
                chunks.append(chunk)
        text = b"".join(chunks).decode("utf-8", errors="replace")
        if not text.strip():
            conn.close()
            continue
        with lock:
            if active is not None:
                active.stop()
            active = session = Session()
        threading.Thread(target=synthesize, args=(session, text), daemon=True).start()
        threading.Thread(target=play, args=(session,), daemon=True).start()
        threading.Thread(target=stream_events, args=(session, conn), daemon=True).start()


if __name__ == "__main__":
    main()
