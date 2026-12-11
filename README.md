# tymeconfigs (v1)

Arch Linux + Hyprland desktop configs, dynamic theme switcher (`tyme-theme`), dual Waybar setup (top bar + left dock), Eww right hover dashboard, and the Arch Linux ISO snapshot.

## Release Assets (`v1`)

Download both archives from the **[v1 Release](https://github.com/tymetogonow555-arch/tymeconfigs/releases/tag/v1)**:

| File | Contents |
| --- | --- |
| `v1.zip` | Hyprland (`hyprland.conf` + `hyprland.lua` + `conf/*.lua`, `hyprlock`, `hypridle`, `hyprpaper`, wallpapers, scripts), Waybar (top + sidebar), Eww dashboard, Rofi, Mako, Dunst, Kitty, Btop, Cava, Fastfetch, Tmux, Yazi, Neovim, GTK/Qt6ct theming, `.bashrc`/`.bash_profile`, and `~/.local/bin/tyme-*` scripts. |
| `archisov1.zip` | Archived `archlinux-2026.12.01-x86_64.iso` installer image. |

---

## 1. Install Arch Linux (Optional — from `archisov1.zip`)

1. Download and extract `archisov1.zip`:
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
  waybar eww rofi-wayland mako dunst \
  kitty btop cava fastfetch tmux yazi neovim \
  grim slurp satty cliphist wl-clipboard \
  matugen qt6ct pavucontrol thunar \
  playerctl pamixer brightnessctl networkmanager \
  jq python libnotify \
  eza bat fzf zoxide thefuck \
  ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji
```

> **Note:** On Arch repos where `rofi-wayland` is merged into `rofi`, install `rofi` instead.

### AUR packages (`yay` / `paru`)

Optional tools used by the bar, dashboard, cursor theme, and live terminal wrappers:

```bash
yay -S --needed bibata-cursor-theme cmatrix tty-clock google-chrome
```

---

## 3. Install `v1.zip` Configs

1. **Back up your existing configs** (recommended):
   ```bash
   mkdir -p ~/config-backup
   cp -a ~/.config/hypr ~/.config/waybar ~/.config/eww ~/.config/rofi ~/.config/kitty ~/config-backup/ 2>/dev/null || true
   cp -a ~/.bashrc ~/.bash_profile ~/config-backup/ 2>/dev/null || true
   ```

2. **Extract `v1.zip` into `$HOME`**:
   ```bash
   unzip -o v1.zip -d "$HOME"
   ```

3. **Ensure scripts are executable**:
   ```bash
   chmod +x ~/.local/bin/tyme-* ~/.local/bin/btop ~/.local/bin/cmatrix ~/.local/bin/tty-clock \
     ~/.config/hypr/scripts/*.sh ~/.config/waybar/scripts/*.sh \
     ~/.config/eww/scripts/*.sh ~/.config/ml4w/scripts/*.sh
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

- **Theme Switcher (`~/.local/bin/tyme-theme`)**: Switches colors across Hyprland, Hyprlock, Hyprpaper, Waybar, Eww, Rofi, Mako, Dunst, Kitty, Btop, Cava, Fastfetch, Tmux, Yazi, Neovim, GTK 3/4, Qt6ct, and the Bash powerline prompt (`SUPER + SHIFT + T` or Waybar theme module / Eww right hover panel).
- **Launcher**: `SUPER + SPACE` or `SUPER + CTRL + ENTER` (`rofi -show drun`)
- **Terminal**: `F1` (`kitty`, auto-unbound while Counter-Strike 2 is focused)
- **Clipboard History**: `SUPER + V` (`cliphist` + `rofi`)
- **Screenshot**: `SUPER + SHIFT + S` (`slurp` + `grim` + `satty`) or `ALT + R` (`hyprshot`)
- **Reload Waybar**: `SUPER + SHIFT + B`
- **Reload Hyprpaper**: `SUPER + SHIFT + W`
