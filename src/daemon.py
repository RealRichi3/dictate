"""Persistent faster-whisper worker.

Keeps the model resident so a dictation toggle costs only inference time.
Protocol: a client connects to the unix socket, sends one audio path plus a
newline, and reads back the transcript (possibly empty) plus a newline.

Inference is entirely local. The only network access is the one-time model
download on first start; set DICTATE_OFFLINE=1 once cached to forbid even that.
"""

import os
import socket
import sys
import threading

RUNTIME = os.environ.get("XDG_RUNTIME_DIR") or f"/tmp/dictate-{os.getuid()}"
SOCKET_PATH = os.environ.get("DICTATE_SOCKET", f"{RUNTIME}/dictate.sock")
MODEL = os.environ.get("DICTATE_MODEL", "small.en")
DEVICE = os.environ.get("DICTATE_DEVICE", "cpu")
COMPUTE = os.environ.get("DICTATE_COMPUTE", "int8")
LANGUAGE = os.environ.get("DICTATE_LANGUAGE") or None
# Optional decoding bias: a comma-separated list of words Whisper would
# otherwise guess wrong (project names, libraries, jargon). Empty by default.
PROMPT = os.environ.get("DICTATE_PROMPT") or None

if os.environ.get("DICTATE_OFFLINE") == "1":
    os.environ.setdefault("HF_HUB_OFFLINE", "1")

from faster_whisper import WhisperModel  # noqa: E402  (after the offline flag)

print(f"loading {MODEL} on {DEVICE}/{COMPUTE}", flush=True)
model = WhisperModel(MODEL, device=DEVICE, compute_type=COMPUTE)
print("ready", flush=True)

lock = threading.Lock()


def transcribe(path):
    with lock:
        segments, _ = model.transcribe(
            path,
            language=LANGUAGE,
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
        try:
            text = transcribe(data.decode().strip())
        except Exception as exc:  # report to the client rather than dying
            print(f"error: {exc}", file=sys.stderr, flush=True)
            text = ""
        conn.sendall((text + "\n").encode())


os.makedirs(os.path.dirname(SOCKET_PATH), exist_ok=True)
if os.path.exists(SOCKET_PATH):
    os.unlink(SOCKET_PATH)

server = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
server.bind(SOCKET_PATH)
os.chmod(SOCKET_PATH, 0o600)
server.listen(4)

while True:
    conn, _ = server.accept()
    threading.Thread(target=handle, args=(conn,), daemon=True).start()
