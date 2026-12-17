#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/tyme/.local/share/config-profiles/tymeconfig-v2"
CFG="${XDG_CONFIG_HOME:-$HOME/.config}"
BIN="$HOME/.local/bin"

mkdir -p "$CFG" "$CFG/quickshell" "$BIN"

ln -sfn "$ROOT/.config/tymeconfig" "$CFG/tymeconfig"
ln -sfn "$CFG/tymeconfig/quickshell" "$CFG/quickshell/tymeconfig"

for f in tyme-config-switch tyme-palette tyme-v2-theme; do
    ln -sfn "$ROOT/bin/$f" "$BIN/$f"
    chmod +x "$ROOT/bin/$f"
done

# Ensure reboot-persistent state matches active profile before Hyprland launches
if [[ -f "$HOME/.bash_profile" ]] && ! grep -q "tyme-config-switch restore" "$HOME/.bash_profile"; then
    printf '\n# Ensure active tymeconfig/caelestia profile symlinks match persisted state\ncommand -v tyme-config-switch >/dev/null 2>&1 && tyme-config-switch restore >/dev/null 2>&1 || true\n' >> "$HOME/.bash_profile"
fi

mkdir -p "$CFG/systemd/user"
cat > "$CFG/systemd/user/tyme-config-restore.service" <<'EOF'
[Unit]
Description=Restore active tymeconfig/caelestia profile symlinks
Before=graphical-session-pre.target

[Service]
Type=oneshot
ExecStart=/home/tyme/.local/bin/tyme-config-switch restore

[Install]
WantedBy=default.target
EOF
if command -v systemctl >/dev/null 2>&1; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    systemctl --user enable tyme-config-restore.service >/dev/null 2>&1 || true
fi

echo "Installed tymeconfig v2 links to $CFG and $BIN."
echo "Run: tyme-config-switch v2"
