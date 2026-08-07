#!/usr/bin/env bash
# Install dictate: venv, symlinks, systemd user service, and (on GNOME) a hotkey.
# Re-runnable; symlinks mean edits in this repo take effect immediately.
set -euo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARE="$HOME/.local/share/dictate"
HOTKEY="${DICTATE_HOTKEY:-<Control><Alt>space}"

# --- dependency check -------------------------------------------------------
missing=()
have() { command -v "$1" >/dev/null; }

have parecord || have arecord || missing+=("a recorder: pulseaudio-utils (parecord) or alsa-utils (arecord)")

if [[ "${XDG_SESSION_TYPE:-}" == wayland ]]; then
  have wtype || have ydotool || have wl-copy \
    || missing+=("a Wayland output tool: wtype, ydotool, or wl-clipboard (with DICTATE_OUTPUT=clipboard)")
  echo "Note: Wayland session detected."
  echo "  GNOME Wayland blocks synthetic typing; wtype will not work there."
  echo "  Use ydotool (needs a ydotoold daemon + uinput access), or run with"
  echo "  DICTATE_OUTPUT=clipboard and paste manually."
else
  have xdotool || missing+=("xdotool")
fi

python3 -c "import venv" 2>/dev/null || missing+=("python3-venv")
have notify-send || echo "Note: libnotify-bin not installed; status notifications disabled."

if ((${#missing[@]})); then
  printf 'Missing dependencies:\n'
  printf '  - %s\n' "${missing[@]}"
  cat <<'EOF'

Debian/Ubuntu: sudo apt-get install -y xdotool pulseaudio-utils libnotify-bin python3-venv
Fedora:        sudo dnf install -y xdotool pulseaudio-utils libnotify python3-virtualenv
Arch:          sudo pacman -S --needed xdotool libpulse libnotify python
EOF
  exit 1
fi

# --- install ----------------------------------------------------------------
mkdir -p "$SHARE" "$HOME/.local/bin" "$HOME/.config/systemd/user"

if [[ ! -x "$SHARE/venv/bin/python" ]]; then
  echo "Creating venv..."
  python3 -m venv "$SHARE/venv"
fi
"$SHARE/venv/bin/pip" install -q --upgrade pip
"$SHARE/venv/bin/pip" install -q -r "$REPO/requirements.txt"

ln -sfn "$REPO/bin/dictate"             "$HOME/.local/bin/dictate"
ln -sfn "$REPO/src/daemon.py"           "$SHARE/daemon.py"
ln -sfn "$REPO/src/client.py"           "$SHARE/client.py"
ln -sfn "$REPO/systemd/dictate.service" "$HOME/.config/systemd/user/dictate.service"

systemctl --user daemon-reload
systemctl --user enable --now dictate.service
systemctl --user restart dictate.service

case ":$PATH:" in
  *":$HOME/.local/bin:"*) ;;
  *) echo "Note: ~/.local/bin is not on PATH; the hotkey uses an absolute path anyway." ;;
esac

# --- hotkey -----------------------------------------------------------------
P="org.gnome.settings-daemon.plugins.media-keys"
KEYPATH="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dictate/"

if command -v gsettings >/dev/null && gsettings list-schemas 2>/dev/null | grep -qx "$P"; then
  owner=$(gsettings list-recursively 2>/dev/null \
    | grep -v "custom-keybindings/dictate" | grep -iF "'$HOTKEY'" | head -1 || true)
  [[ -n "$owner" ]] && echo "WARNING: $HOTKEY already bound: ${owner%% \[*}"

  existing=$(gsettings get $P custom-keybindings)
  if [[ "$existing" != *"$KEYPATH"* ]]; then
    if [[ "$existing" == "@as []" || "$existing" == "[]" ]]; then
      gsettings set $P custom-keybindings "['$KEYPATH']"
    else
      gsettings set $P custom-keybindings "${existing%]}, '$KEYPATH']"
    fi
  fi
  gsettings set "$P.custom-keybinding:$KEYPATH" name 'Dictate'
  gsettings set "$P.custom-keybinding:$KEYPATH" command "$HOME/.local/bin/dictate"
  gsettings set "$P.custom-keybinding:$KEYPATH" binding "$HOTKEY"
  echo
  echo "Installed. Hotkey: $HOTKEY (press to record, press again to transcribe)."
else
  echo
  echo "Installed. No GNOME settings schema found, so bind the hotkey yourself:"
  echo "  command: $HOME/.local/bin/dictate"
  echo "  KDE:  System Settings > Shortcuts > Add Command"
  echo "  i3:   bindsym \$mod+space exec --no-startup-id $HOME/.local/bin/dictate"
  echo "  sway: bindsym \$mod+space exec $HOME/.local/bin/dictate"
fi

echo "First run downloads the model (~470MB); watch: journalctl --user -u dictate -f"
