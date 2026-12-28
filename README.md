# tymeconfigs (v2.3)

Unified 3-way Arch Linux + Hyprland desktop suite bundling **`tymeconfig v2`** (Quickshell / QML), **`tymeconfig v1`** (dual Waybar + Eww hover panels), and **`Caelestia Shell`** (`caelestiaconfigs`) with seamless live switching, a universal `Super + -` glassmorphic command palette, and an interactive `Super + D` tabbed dashboard with Games and VMs.

## What's New in `v2.3`

- **Session Switchers (`tyme-hypr`, `tyme-kde`)**: SDDM autologin session switchers between Hyprland and KDE Plasma.
- **Hyprland & Keybind Updates**: Added `hyprland-gui.lua` (HyprMod managed settings), `Super + Shift + mouse_down/mouse_up` window workspace movement, and `Super + S` emergency stop binding.
- **Soundfcker & Theme Refinements**: Updated `SoundfckerCard.qml`, `soundfcker-ctl.py`, `soundfcker-daemon.py`, `fuzzel`, `rofi/graphite-dark.rasi`, `adw-gtk3-dark` / `Graphite-dark-cursors` / `Tela-circle-dark` GTK/xsettings theme updates, and `tyme-matugen` colors.
- **Neovim & Caelestia Updates**: Added `web-rust.lua` plugin config, `nvim` `ftdetect/` + `syntax/`, and Caelestia `shell.json` + `monitors/` configs.
- **Shell & Environment**: Added Ollama 4GB VRAM optimization exports in `.bashrc`.

## What's in `v2.2`

- **AI Studio (`AiStudioCard.qml`, `ai-studio.py`)**: Local Numpy Neural LM trainer and interactive chat inside the `Super + D` dashboard.
- **Screen Recorder (`ScreenRecorderCard.qml`, `screen-recorder.py`)**: Integrated screen recording and 60s replay buffer controls in the dashboard.
- **Soundfcker (`SoundfckerCard.qml`, `soundfcker-ctl.py`, `soundfcker-daemon.py`)**: Dashboard audio effects/routing card paired with updated `tyme-sfx-daemon` (`soundfcker-monitor` + `STATE_HW_SINK` tracking).
- **Mouse5 Scroll-Click & Workspace Scroll (`scroll-click.py`, `scroll-click-toggle.sh`)**: Autostarted scroll-click daemon plus zero-delay `Super + mouse_down/mouse_up` workspace switching.
- **UI & Profile Polish**: Updated `DashboardDrawer.qml`, `TopBar.qml`, `BarPopouts.qml`, `MediaAudioService.qml`, `palette/shell.qml`, `animations.lua`, `binds.lua`, and `v1` `nvim` `ftdetect/` + `syntax/`.

## What's in `v2.1`

- **Games Hub (`GamesHubCard.qml`)**: Interactive **Tetris** + **3D Rubik's Cube** (`RubiksCubeCard.qml`, `RubiksCube3DView.qml`, `CubeLogic.js`, `ScrambleNet2D.qml`) inside the `Super + D` dashboard.
- **VMs Tab (`VMsCard.qml`)**: Integrated QEMU/KVM VM manager (`vm-manager.py`, `vm-console-bridge.py`, `vm-clone-pc.sh`, `vm-build-secret-hypr.sh`) in the dashboard.
- **Dashboard, Palette & Profile Switcher Polish**: Updated `DashboardDrawer.qml`, `CalendarCard.qml`, `MediaMixerCard.qml`, `tyme-palette`, `tyme-theme`, `tyme-v2-theme`, `tyme-config-switch` (with `restore` on login in `.bash_profile`), `autostart.sh`, and `Caelestia Shell` (`keybinds.lua`, `hypr-user.lua`).

## What's in `v2.0`

- **Unified 3-Way Desktop Architecture (`tyme-config-switch`)**: Switch cleanly between `tymeconfig v2` (Quickshell), `tymeconfig v1` (Waybar + Eww), and `Caelestia Shell` with reboot-persistent profile state (`~/.local/state/tyme-config-profile`).
- **Modular Lua Hyprland Configs (`~/.config/tymeconfig/`)**: `hyprland.lua` + `conf/*.lua` using `hl.bind` / `hl.config` / `hl.layer_rule` / `hl.window_rule` syntax (`Super + K` removed across all three profiles).
- **Universal Command Palette & Switcher (`Super + -` / `tyme-palette`)**: Works across `v2`, `v1`, and `Caelestia Shell` (`#0d1117` glassmorphic card, `#1e90ff` accent):
  - Searchable window actions (float, pin, fullscreen, close, `hyprctl kill`, Satty screenshot, `hyprpicker`), accent theme switching (`Dodger Blue`, `Cyber Emerald`, `Neon Violet`, `Matugen`), `hyprpaper` wallpaper swapping, and Tyme CLI launchers (`tymefetch`, `tymer`, `tyme-mathcli`, `shapespeak`, `tymevim`).
  - Dedicated **Switch** entry: left-click cycles profiles; right-click opens a 3-way dropdown (`tymeconfig v2`, `tymeconfig v1`, `Caelestia Shell`).
- **`tymeconfig v2` Quickshell UI**:
  - **Top Capsule Bar**: Launcher + workspaces, dynamic media/notification + clock pill, and interactive Caelestia-style popouts (Media/Notifications scrubber, Wi-Fi scanner/connect, Bluetooth manager, PipeWire Output/App Mixer, `BAT1` + power profiles, and IME selector).
  - **Left Dock**: Pinned apps (`rofi`, `kitty`, `thunar`, `google-chrome-stable`, `tymevim`), live `wlr-foreign-toplevel` taskbar with XDG icons, Wi-Fi, `hyprlock`, and power menu.
  - **Tabbed Interactive Dashboard (`Super + D`)**: `Dashboard` overview + dedicated tabs for `Calendar` (local Markdown notes), `Performance` (CPU/RAM/`BAT1`, power profiles, process kill controls), `Media & Mixer` (MPRIS scrubber + per-app PipeWire sliders), `Themes & Walls` (synced across Hyprland, Quickshell, Kitty, and `tymevim`), and `Games` (interactive Tetris with emulator D-pad/buttons, heuristic Auto-Play AI, and manual/auto-level speed scaling).

## Release Assets

Download `v2.3.zip` from the **[v2.3 Release](https://github.com/tymetogonow555-arch/tymeconfigs/releases/tag/v2.3)** (sanitized bundle with no sensitive files, tokens, caches, or browser profiles).

| File | Contents |
| --- | --- |
| `v2.3.zip` | Sanitized `.config/` (including `tymeconfig` v2 + `v1`, `fuzzel`), `.local/bin/`, `.local/share/config-profiles/` (`tymeconfig-v2`, `tymeconfigs`, `caelestiaconfigs`), `.bashrc`, `.bash_profile`, `.gtkrc-2.0`. |
| `v2.2.zip` (`v2.2`) | Previous `v2.2` AI Studio, Screen Recorder & Soundfcker bundle. |
| `v2.1.zip` (`v2.1`) | Previous `v2.1` Games Hub + VMs bundle. |
| `v2.0.zip` (`v2.0`) | Previous `v2.0` 3-way suite bundle. |
| `v1.1.zip` (`v1.1`) | Previous `v1.1` Waybar + Eww bundle. |
| `archisov1.zip` (`v1`) | Archived `archlinux-2026.12.01-x86_64.iso` installer image. |

## Packages (`pacman` / AUR)

```bash
sudo pacman -S --needed \
  hyprland hyprpaper hypridle hyprlock hyprshot hyprpicker xdg-desktop-portal-hyprland \
  quickshell waybar eww rofi mako dunst \
  kitty fish btop cava fastfetch tmux yazi neovim \
  grim slurp satty cliphist wl-clipboard \
  fcitx5 fcitx5-configtool fcitx5-chinese-addons \
  easyeffects matugen qt6ct pavucontrol thunar \
  playerctl pamixer brightnessctl networkmanager power-profiles-daemon \
  jq python python-evdev python-numpy python-dbus python-gobject \
  gstreamer gst-plugins-base gst-plugins-good libnotify \
  eza bat fzf zoxide thefuck \
  ttf-jetbrains-mono-nerd noto-fonts noto-fonts-cjk noto-fonts-emoji
```

Optional AUR packages (including Caelestia Shell for the 3rd profile):

```bash
yay -S --needed caelestia-shell caelestia-cli bibata-cursor-theme cmatrix tty-clock google-chrome
```

## Install `v2.2`

```bash
unzip -o v2.2.zip -d "$HOME"
chmod +x ~/.local/bin/tyme-* ~/.local/bin/eww ~/.local/bin/btop ~/.local/bin/cmatrix ~/.local/bin/tty-clock \
  ~/.local/bin/caelestiaconfigs ~/.local/bin/tymeconfigs \
  ~/.local/share/config-profiles/tymeconfig-v2/install.sh \
  ~/.local/share/config-profiles/tymeconfig-v2/bin/* \
  ~/.config/tymeconfig/scripts/* ~/.config/hypr/scripts/*.sh ~/.config/waybar/scripts/*.sh \
  ~/.config/eww/scripts/* ~/.config/ml4w/scripts/*.sh 2>/dev/null || true
~/.local/share/config-profiles/tymeconfig-v2/install.sh
tyme-config-switch v2
```

If your Linux username is not `tyme`, update `/home/tyme` references to `$HOME`:

```bash
grep -rl '/home/tyme' ~/.config ~/.local/bin ~/.local/share/config-profiles ~/.bashrc ~/.bash_profile 2>/dev/null \
  | xargs -r sed -i "s|/home/tyme|$HOME|g"
```
