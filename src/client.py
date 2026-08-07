"""Send a wav path to the dictate daemon, print the transcript."""

import socket
import sys

sock_path, wav = sys.argv[1], sys.argv[2]

s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
s.settimeout(180)
try:
    s.connect(sock_path)
    s.sendall((wav + "\n").encode())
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
