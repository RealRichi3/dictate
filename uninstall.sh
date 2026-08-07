#!/usr/bin/env bash
# Remove dictate. Keeps the repo and (unless --purge) the venv and models.
set -euo pipefail

systemctl --user disable --now dictate.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/dictate.service"
systemctl --user daemon-reload 2>/dev/null || true

rm -f "$HOME/.local/bin/dictate" \
      "$HOME/.local/share/dictate/daemon.py" \
      "$HOME/.local/share/dictate/client.py"

P="org.gnome.settings-daemon.plugins.media-keys"
KEYPATH="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dictate/"
if command -v gsettings >/dev/null && gsettings list-schemas 2>/dev/null | grep -qx "$P"; then
  cur=$(gsettings get $P custom-keybindings)
  gsettings set $P custom-keybindings \
    "$(printf '%s' "$cur" | sed "s|, *'$KEYPATH'||; s|'$KEYPATH', *||; s|\['$KEYPATH'\]|[]|")"
fi

if [[ "${1:-}" == "--purge" ]]; then
  rm -rf "$HOME/.local/share/dictate"
  # faster-whisper caches converted models under the HuggingFace hub cache.
  rm -rf "${HF_HOME:-$HOME/.cache/huggingface}"/hub/models--*faster-whisper* \
         "${HF_HOME:-$HOME/.cache/huggingface}"/hub/models--Systran--faster-*
  echo "Purged venv and cached models."
fi

echo "Uninstalled."
