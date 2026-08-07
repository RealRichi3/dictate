"""Persistent faster-whisper worker.

Keeps the model resident so a dictation toggle costs only inference time.
Protocol: a client connects to the unix socket, sends one wav path plus a
newline, and reads back the transcript (possibly empty) plus a newline.
"""

import os
import socket
import sys
import threading

from faster_whisper import WhisperModel

SOCKET_PATH = os.environ.get(
    "DICTATE_SOCKET", f"{os.environ['XDG_RUNTIME_DIR']}/dictate.sock"
)
MODEL = os.environ.get("DICTATE_MODEL", "small.en")
DEVICE = os.environ.get("DICTATE_DEVICE", "cpu")
COMPUTE = os.environ.get("DICTATE_COMPUTE", "int8")
# Nudges Whisper towards the vocabulary that actually shows up in prompts here.
PROMPT = os.environ.get(
    "DICTATE_PROMPT",
    "Claude Code, TypeScript, Prisma, Postgres, Docker, OANDA, GBPUSD, "
    "monorepo, refactor, endpoint, schema, repo, config, worktree, CLI.",
)

print(f"loading {MODEL} on {DEVICE}/{COMPUTE}", flush=True)
model = WhisperModel(MODEL, device=DEVICE, compute_type=COMPUTE)
print("ready", flush=True)

lock = threading.Lock()


def transcribe(wav):
    with lock:
        segments, _ = model.transcribe(
            wav,
            language="en",
            beam_size=1,
            vad_filter=True,
            condition_on_previous_text=False,
            initial_prompt=PROMPT,
        )
        return " ".join(s.text.strip() for s in segments).strip()


def handle(conn):
    with conn:
        data = b""
        while not data.endswith(b"\n"):
            chunk = conn.recv(4096)
            if not chunk:
                return
            data += chunk
        wav = data.decode().strip()
        try:
            text = transcribe(wav)
        except Exception as exc:  # report to the client rather than dying
            print(f"error: {exc}", file=sys.stderr, flush=True)
            text = ""
        conn.sendall((text + "\n").encode())


if os.path.exists(SOCKET_PATH):
    os.unlink(SOCKET_PATH)

server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(SOCKET_PATH)
os.chmod(SOCKET_PATH, 0o600)
server.listen(4)

while True:
    conn, _ = server.accept()
    threading.Thread(target=handle, args=(conn,), daemon=True).start()
