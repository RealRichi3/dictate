#!/usr/bin/env bash
# Install dictate: venv, symlinks, systemd user service, GNOME hotkey.
# Re-runnable; symlinks mean edits in this repo take effect immediately.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARE="$HOME/.local/share/dictate"
HOTKEY="${DICTATE_HOTKEY:-<Control><Alt>space}"

need=()
for c in xdotool parecord notify-send; do command -v "$c" >/dev/null || need+=("$c"); done
python3 -c "import venv" 2>/dev/null || need+=(python3-venv)
if ((${#need[@]})); then
  echo "Missing: ${need[*]}"
  echo "Run: sudo apt-get install -y xdotool pulseaudio-utils libnotify-bin python3-venv"
  exit 1
fi

mkdir -p "$SHARE" "$HOME/.local/bin" "$HOME/.config/systemd/user"

if [[ ! -x "$SHARE/venv/bin/python" ]]; then
  echo "Creating venv..."
  python3 -m venv "$SHARE/venv"
fi
"$SHARE/venv/bin/pip" install -q --upgrade pip
"$SHARE/venv/bin/pip" install -q -r "$REPO/requirements.txt"

ln -sfn "$REPO/bin/dictate"            "$HOME/.local/bin/dictate"
ln -sfn "$REPO/src/daemon.py"          "$SHARE/daemon.py"
ln -sfn "$REPO/src/client.py"          "$SHARE/client.py"
ln -sfn "$REPO/systemd/dictate.service" "$HOME/.config/systemd/user/dictate.service"

systemctl --user daemon-reload
systemctl --user enable --now dictate.service
systemctl --user restart dictate.service

# GNOME custom keybinding. Warn rather than silently fight an existing owner.
P="org.gnome.settings-daemon.plugins.media-keys"
PATH_="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dictate/"
if command -v gsettings >/dev/null; then
  owner=$(gsettings list-recursively 2>/dev/null \
    | grep -v "custom-keybindings/dictate" | grep -iF "'$HOTKEY'" | head -1 || true)
  [[ -n "$owner" ]] && echo "WARNING: $HOTKEY already bound: ${owner%% \[*}"

  existing=$(gsettings get $P custom-keybindings)
  [[ "$existing" == *"$PATH_"* ]] || {
    if [[ "$existing" == "@as []" || "$existing" == "[]" ]]; then
      gsettings set $P custom-keybindings "['$PATH_']"
    else
      gsettings set $P custom-keybindings "${existing%]}, '$PATH_']"
    fi
  }
  gsettings set "$P.custom-keybinding:$PATH_" name 'Dictate'
  gsettings set "$P.custom-keybinding:$PATH_" command "$HOME/.local/bin/dictate"
  gsettings set "$P.custom-keybinding:$PATH_" binding "$HOTKEY"
fi

echo
echo "Installed. Hotkey: $HOTKEY (press to record, press again to transcribe)."
echo "First run downloads the model (~470MB); watch: journalctl --user -u dictate -f"
