#!/usr/bin/env bash
# Remove dictate. Keeps the repo and (unless --purge) the downloaded models.
set -euo pipefail

systemctl --user disable --now dictate.service 2>/dev/null || true
rm -f "$HOME/.config/systemd/user/dictate.service"
systemctl --user daemon-reload

rm -f "$HOME/.local/bin/dictate" \
      "$HOME/.local/share/dictate/daemon.py" \
      "$HOME/.local/share/dictate/client.py"

P="org.gnome.settings-daemon.plugins.media-keys"
PATH_="/org/gnome/settings-daemon/plugins/media-keys/custom-keybindings/dictate/"
if command -v gsettings >/dev/null; then
  cur=$(gsettings get $P custom-keybindings)
  gsettings set $P custom-keybindings \
    "$(printf '%s' "$cur" | sed "s|, *'$PATH_'||; s|'$PATH_', *||; s|\['$PATH_'\]|[]|")"
fi

if [[ "${1:-}" == "--purge" ]]; then
  rm -rf "$HOME/.local/share/dictate" "$HOME/.cache/huggingface/hub/models--Systran"*
  echo "Purged venv and cached models."
fi

echo "Uninstalled."
