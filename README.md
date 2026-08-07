# dictate

Offline push-to-talk voice-to-text for Linux. Press a hotkey, talk, press again — the transcript is typed into whatever window has focus: terminal, editor, browser, chat box.

## Privacy

Speech never leaves your machine. Transcription runs locally through [faster-whisper](https://github.com/SYSTRAN/faster-whisper) (CTranslate2), not an API. The only network access is the one-time model download on first start. Once cached, set `DICTATE_OFFLINE=1` in the service file to forbid network access outright.

Audio is written to a single temp file in `$XDG_RUNTIME_DIR` and overwritten on the next recording.

## How it works

Loading a Whisper model takes seconds, which would make every toggle feel broken. So a systemd **user service** holds the model in RAM and listens on a unix socket; the hotkey script records, hands over a file path, gets text back, and types it. A toggle costs inference time only.

```
hotkey ─▶ bin/dictate ──record──▶ /run/user/N/dictate.wav
                       │
                       └──socket──▶ src/daemon.py (model resident) ──text──▶ xdotool type
```

## Requirements

- Python 3.9+
- A recorder: `parecord` (PulseAudio/PipeWire) or `arecord` (ALSA)
- A way to type into the focused window — see [Session support](#session-support)

```sh
# Debian/Ubuntu
sudo apt-get install -y xdotool pulseaudio-utils libnotify-bin python3-venv
# Fedora
sudo dnf install -y xdotool pulseaudio-utils libnotify python3-virtualenv
# Arch
sudo pacman -S --needed xdotool libpulse libnotify python
```

## Install

```sh
git clone https://github.com/realrichi3/dictate.git
cd dictate
./install.sh
```

Creates a venv, symlinks the scripts into `~/.local`, enables the service, and (on GNOME) binds the hotkey. Re-runnable. Symlinks mean edits in the clone take effect without reinstalling.

First start downloads the model (~470MB):

```sh
journalctl --user -u dictate -f    # wait for "ready"
```

## Usage

| Action | Key |
|---|---|
| Start recording | `Ctrl+Alt+Space` |
| Stop, transcribe, type | `Ctrl+Alt+Space` again |

Notifications show state: `● Recording` → `Transcribing...` → `✓ <preview>`.

It never presses Enter, so you review the text before sending.

Different hotkey:

```sh
DICTATE_HOTKEY='<Super>grave' ./install.sh
```

On non-GNOME desktops the installer prints the command to bind yourself (KDE, i3, sway examples included).

## Session support

| Session | Output method |
|---|---|
| X11 | `xdotool` — autodetected, works everywhere |
| Wayland (sway, wlroots) | `wtype` — autodetected |
| Wayland (GNOME, KDE) | compositor blocks synthetic input; use `ydotool` (needs `ydotoold` and uinput access) or clipboard mode |
| Anything | `DICTATE_OUTPUT=clipboard` — copies instead of typing, paste with `Ctrl+V` |

Custom command, where `{}` is the transcript:

```sh
DICTATE_TYPE_CMD='xdotool type --delay 5 -- {}'
```

## Configuration

Edit `systemd/dictate.service` for daemon settings, then:

```sh
systemctl --user daemon-reload && systemctl --user restart dictate
```

| Variable | Default | Notes |
|---|---|---|
| `DICTATE_MODEL` | `small.en` | any faster-whisper model id |
| `DICTATE_DEVICE` | `cpu` | `cuda` with an NVIDIA GPU |
| `DICTATE_COMPUTE` | `int8` | `float16` on GPU |
| `DICTATE_LANGUAGE` | autodetect | e.g. `en`, `de`; pin it for speed |
| `DICTATE_PROMPT` | unset | words to bias decoding toward |
| `DICTATE_OFFLINE` | unset | `1` blocks network once the model is cached |

Client-side (set in the environment of `bin/dictate`, or export before the hotkey command):

| Variable | Default | Notes |
|---|---|---|
| `DICTATE_MAX_SECONDS` | `120` | auto-stop for a forgotten recording |
| `DICTATE_OUTPUT` | type | `clipboard` to copy instead |
| `DICTATE_TYPE_CMD` | autodetect | custom output command, `{}` = text |

### Model choice

| Model | RAM | Notes |
|---|---|---|
| `tiny.en` / `base.en` | <1GB | fast, drops technical words |
| `small.en` | ~1GB | default; good CPU balance |
| `distil-large-v3` | ~2GB | best accuracy, wants a GPU |

Drop the `.en` suffix for multilingual models.

### GPU

Faster and more accurate. In the service file:

```
Environment=DICTATE_MODEL=distil-large-v3
Environment=DICTATE_DEVICE=cuda
Environment=DICTATE_COMPUTE=float16
```

CUDA libraries must be visible to the venv:

```sh
~/.local/share/dictate/venv/bin/pip install nvidia-cublas-cu12 nvidia-cudnn-cu12
```

### Accuracy on jargon

Whisper guesses from context, so it mangles names it has never seen. Listing them in `DICTATE_PROMPT` is the highest-leverage fix:

```
Environment=DICTATE_PROMPT=Kubernetes, Postgres, nginx, monorepo, kubectl
```

## Layout

```
bin/dictate               toggle: record / stop / transcribe / output
src/daemon.py             resident whisper worker, unix socket
src/client.py             socket client used by the toggle
systemd/dictate.service   keeps the model loaded, starts at login
install.sh  uninstall.sh
```

Runtime state lives in `$XDG_RUNTIME_DIR`: `dictate.pid`, `dictate.wav`, `dictate.sock`.

## Troubleshooting

| Symptom | Check |
|---|---|
| Nothing happens on hotkey | `systemctl --user status dictate` — model may still be downloading |
| "Daemon not responding" | `journalctl --user -u dictate -n 50` |
| "No audio captured" | `pactl get-default-source`; confirm the mic is unmuted |
| "No typing tool" | Install `xdotool`/`wtype`/`ydotool`, or use `DICTATE_OUTPUT=clipboard` |
| Text lands in the wrong window | Focus must stay put while transcribing |
| Jargon transcribed wrong | Add the words to `DICTATE_PROMPT` |
| Service dies after login | `loginctl enable-linger $USER` if you use it outside a graphical session |

## Uninstall

```sh
./uninstall.sh            # keeps venv and cached models
./uninstall.sh --purge    # removes them too
```

## License

MIT
