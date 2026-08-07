# dictate

Offline push-to-talk voice-to-text for Linux. Press a hotkey, talk, press again — the transcript is typed into whatever window has focus (terminal, editor, browser, Claude Code prompt).

Whisper runs locally. No audio leaves the machine.

## Why a daemon

Loading a Whisper model takes seconds. A resident systemd user service keeps it in RAM, so a toggle costs inference time only. The hotkey script talks to it over a unix socket.

## Requirements

X11 session (uses `xdotool`), GNOME for the hotkey binding, PulseAudio/PipeWire.

```sh
sudo apt-get install -y xdotool pulseaudio-utils libnotify-bin python3-venv
```

## Install

```sh
git clone <this repo> ~/Desktop/repos/dictate
cd ~/Desktop/repos/dictate
./install.sh
```

Creates a venv, symlinks the scripts into `~/.local`, enables the service, and binds the hotkey. Re-runnable. Symlinks mean edits here take effect without reinstalling.

First start downloads the model (~470MB):

```sh
journalctl --user -u dictate -f    # wait for "ready"
```

## Usage

| Action | Key |
|---|---|
| Start recording | `Ctrl+Alt+Space` |
| Stop, transcribe, type | `Ctrl+Alt+Space` again |

Desktop notifications show state: `● Recording` → `Transcribing...` → `✓ <preview>`.

Never presses Enter — you review the text before submitting.

Different hotkey:

```sh
DICTATE_HOTKEY='<Super>grave' ./install.sh
```

## Configuration

Edit `systemd/dictate.service`, then `systemctl --user daemon-reload && systemctl --user restart dictate`.

| Variable | Default | Notes |
|---|---|---|
| `DICTATE_MODEL` | `small.en` | any faster-whisper model id |
| `DICTATE_DEVICE` | `cpu` | `cuda` if you have a working NVIDIA driver |
| `DICTATE_COMPUTE` | `int8` | `float16` on GPU |
| `DICTATE_PROMPT` | jargon list | biases decoding toward your vocabulary |
| `DICTATE_MAX_SECONDS` | `120` | auto-stop for a forgotten recording (set in the environment of `bin/dictate`) |

### GPU

Much faster and more accurate. In the unit file:

```
Environment=DICTATE_MODEL=distil-large-v3
Environment=DICTATE_DEVICE=cuda
Environment=DICTATE_COMPUTE=float16
```

Needs CUDA libraries visible to the venv; `pip install nvidia-cublas-cu12 nvidia-cudnn-cu12` inside `~/.local/share/dictate/venv` covers most setups.

### Accuracy on technical speech

Whisper guesses from context, so it mangles identifiers it has never seen. Add your own terms to `DICTATE_PROMPT` in the unit file — project names, libraries, tickers, filenames. This is the highest-leverage tuning knob.

## Layout

```
bin/dictate            toggle: record / stop / transcribe / type
src/daemon.py          resident whisper worker, unix socket
src/client.py          socket client used by the toggle
systemd/dictate.service  keeps the model loaded, starts at login
install.sh uninstall.sh
```

Runtime state lives in `$XDG_RUNTIME_DIR`: `dictate.pid`, `dictate.wav`, `dictate.sock`.

## Troubleshooting

| Symptom | Check |
|---|---|
| Nothing happens on hotkey | `systemctl --user status dictate` — model may still be downloading |
| "Dictate daemon not responding" | `journalctl --user -u dictate -n 50` |
| "No audio captured" | `pactl get-default-source`, confirm the mic is unmuted |
| Text appears in the wrong window | Focus must stay put while transcribing; don't click away |
| Wrong words for known jargon | Add them to `DICTATE_PROMPT` |

## Uninstall

```sh
./uninstall.sh            # keeps venv and cached models
./uninstall.sh --purge    # removes them too
```
