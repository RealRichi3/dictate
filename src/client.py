"""Send an audio path to the dictate daemon, print the transcript."""

import socket
import sys
import time

sock_path, audio = sys.argv[1], sys.argv[2]

# The daemon binds its socket only after the model finishes loading, so a
# dictation fired right after login can arrive early. Retry briefly.
deadline = time.monotonic() + float(sys.argv[3] if len(sys.argv) > 3 else 15)
s = None
while True:
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(300)
    try:
        s.connect(sock_path)
        break
    except OSError as exc:
        s.close()
        if time.monotonic() >= deadline:
            print(f"dictate: cannot reach daemon: {exc}", file=sys.stderr)
            sys.exit(1)
        time.sleep(0.5)

try:
    s.sendall((audio + "\n").encode())
    buf = b""
    while not buf.endswith(b"\n"):
        chunk = s.recv(4096)
        if not chunk:
            break
        buf += chunk
except OSError as exc:
    print(f"dictate: {exc}", file=sys.stderr)
    sys.exit(1)
finally:
    s.close()

sys.stdout.write(buf.decode().strip())
