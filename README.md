# tymeconfigs (v1.1)

Arch Linux + Hyprland desktop configs, dynamic theme switcher (`tyme-theme`), dual Waybar setup (top bar + left dock), Eww right hover dashboard with live Drum Cat visualizer and MPRIS player, synthesized keyboard/UI SFX daemon (`tyme-sfx`), Fish + Bash powerline prompts, and Fcitx5 multi-language IME support.

## What's New in `v1.1`

- **Fish Shell + Dynamic Prompt**: Auto-launches `fish` from `.bashrc` (toggle back to Bash anytime with `Ctrl+P`) with a matching powerline prompt synced to `tyme-theme`.
- **Keyboard & UI Sound Effects (`tyme-sfx` / `tyme-sfx-daemon`)**: Low-latency synthesized mechanical key & UI SFX daemon (`creamy`, `clicky`, `thocky`, `poppy` profiles) controllable from the Eww dashboard.
- **Upgraded Eww Right Hover Dashboard**: Live Cava-driven Drum Cat SVG visualizer (`drumcat_daemon.py`), built-in headless MPRIS2 + GStreamer audio player (`tyme_player.py`), universal media search/controls, SFX controls, and a singleton `eww` wrapper (`~/.local/bin/eww`).
- **Multi-Language Input (`fcitx5` + Waybar)**: Fcitx5 configuration (`EN`, `RU`, `TH`, `ZH` Pinyin) with a Waybar language indicator (`~/.config/waybar/scripts/language.sh`) and `Alt+Shift` cycling.
- **Hyprland & Audio Updates**: Added `SUPER + Home` fullscreen console terminal (`kitty-console`), updated layer/window rules, and EasyEffects audio presets.
- **Sanitized Repository**: Configs are committed directly in this repository with all sensitive files, browser profiles, auth tokens, and caches excluded.

## Release Assets

Download `v1.1.zip` from the **[v1.1 Release](https://github.com/tymetogonow555-arch/tymeconfigs/releases/tag/v1.1)** (or clone this repo directly). The Arch Linux installer ISO (`archisov1.zip`) remains available on the **[v1 Release](https://github.com/tymetogonow555-arch/tymeconfigs/releases/tag/v1)**.

| File | Contents |
| --- | --- |
| `v1.1.zip` | Sanitized `.config/`, `.local/bin/`, `.local/share/tyme-*`, `.bashrc`, `.bash_profile`, and `.gtkrc-2.0`. |
| `archisov1.zip` (`v1`) | Archived `archlinux-2026.12.01-x86_64.iso` installer image. |

---

## 1. Install Arch Linux (Optional — from `archisov1.zip`)

1. Download and extract `archisov1.zip` from the `v1` release:
   ```bash
   unzip archisov1.zip
   ```
2. Flash `archlinux-2026.12.01-x86_64.iso` to a USB drive (replace `/dev/sdX` with your target device):
   ```bash
   sudo dd bs=4M if=archlinux-2026.12.01-x86_64.iso of=/dev/sdX conv=fsync oflag=direct status=progress
   ```
3. Boot the USB and install Arch Linux (e.g., via `archinstall` with PipeWire, NetworkManager, and your user account).

---

## 2. Install Desktop Packages

### Official Arch repositories (`pacman`)

```bash
sudo pacman -S --needed \
  hyprland hyprpaper hypridle hyprlock hyprshot xdg-desktop-portal-hyprland \
  waybar eww rofi mako dunst \
  kitty fish btop cava fastfetch tmux yazi neovim \
  grim slurp satty cliphist wl-clipboard \
  fcitx5 fcitx5-configtool fcitx5-chinese-addons \
  easyeffects matugen qt6ct pavucontrol thunar \
  playerctl pamixer brightnessctl networkmanager \
  jq python python-evdev python-numpy python-dbus python-gobject \
  gstreamer gst-plugins-base gst-plugins-good libnotify \
  eza bat fzf zoxide thefuck \
  ttf-jetbrains-mono-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji
```

### AUR packages (`yay` / `paru`)

Optional tools used by the bar, dashboard, cursor theme, and live terminal wrappers:

```bash
yay -S --needed bibata-cursor-theme cmatrix tty-clock google-chrome
```

---

## 3. Install `v1.1` Configs

1. **Back up your existing configs** (recommended):
   ```bash
   mkdir -p ~/config-backup
   cp -a ~/.config/hypr ~/.config/waybar ~/.config/eww ~/.config/rofi ~/.config/kitty ~/.config/fish ~/config-backup/ 2>/dev/null || true
   cp -a ~/.bashrc ~/.bash_profile ~/config-backup/ 2>/dev/null || true
   ```

2. **Install via `v1.1.zip` or `git clone`**:
   - Using the release archive:
     ```bash
     unzip -o v1.1.zip -d "$HOME"
     ```
   - Or cloning the repository:
     ```bash
     git clone https://github.com/tymetogonow555-arch/tymeconfigs.git
     cp -a tymeconfigs/.config tymeconfigs/.local tymeconfigs/.bashrc tymeconfigs/.bash_profile tymeconfigs/.gtkrc-2.0 "$HOME/"
     ```

3. **Ensure scripts are executable**:
   ```bash
   chmod +x ~/.local/bin/tyme-* ~/.local/bin/eww ~/.local/bin/btop ~/.local/bin/cmatrix ~/.local/bin/tty-clock \
     ~/.config/hypr/scripts/*.sh ~/.config/waybar/scripts/*.sh \
     ~/.config/eww/scripts/* ~/.config/ml4w/scripts/*.sh
   ```

4. **If your Linux username is not `tyme`**:
   A few config and script paths reference `/home/tyme`. Update them to your `$HOME`:
   ```bash
   grep -rl '/home/tyme' ~/.config ~/.local/bin ~/.bashrc ~/.bash_profile 2>/dev/null \
     | xargs -r sed -i "s|/home/tyme|$HOME|g"
   ```

5. **Check monitor settings**:
   Edit `~/.config/hypr/conf/monitor.lua` and `~/.config/hypr/hyprpaper.conf` if your display output is not `eDP-1` or `1920x1080@144`.

6. **Enable `tyme-theme` and reload**:
   ```bash
   source ~/.bashrc
   tyme-theme blue   # or: red | green | purple | wall | next | prev | menu
   ```
   Then start Hyprland from a TTY (`Hyprland`) or your display manager.

---

## Key Highlights & Shortcuts

- **Theme Switcher (`~/.local/bin/tyme-theme`)**: Switches colors across Hyprland, Hyprlock, Hyprpaper, Waybar, Eww, Rofi, Mako, Dunst, Kitty, Btop, Cava, Fastfetch, Tmux, Yazi, Neovim, GTK 3/4, Qt6ct, Fish, and Bash (`SUPER + SHIFT + T` or Waybar theme module / Eww right hover panel).
- **Launcher**: `SUPER + SPACE` or `SUPER + CTRL + RETURN` (`rofi -show drun`)
- **Terminal / Console**: `F1` (`kitty`, auto-unbound while Counter-Strike 2 is focused) or `SUPER + Home` (`kitty-console` fullscreen)
- **Dashboard**: `SUPER + D` or hover right screen edge (`eww` right dashboard)
- **Clipboard History**: `SUPER + V` (`cliphist` + `rofi`)
- **Screenshot**: `SUPER + SHIFT + S` (`slurp` + `grim` + `satty`) or `ALT + R` (`hyprshot`)
- **Input Method Cycle**: `ALT + SHIFT` (`EN` / `RU` / `TH` / `ZH` via `fcitx5`)
- **Reload Waybar / Hyprpaper**: `SUPER + SHIFT + B` / `SUPER + SHIFT + W`
