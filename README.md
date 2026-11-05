# Arch Linux Hyprland Dotfiles

A sleek, cohesive, and deeply customized desktop environment on Arch Linux featuring Hyprland, Waybar, Matugen dynamic theming, Quickshell 3D carousel, custom-patched `wlogout`, Thunar with GTK3/GTK4 accent styling, and interactive GTK3 popups.

---

## Ricing & Customization Highlights

### 1. Window Manager: Hyprland Core & Dynamic Theming
- **Dual Configuration**: Fully configured with synchronized `hyprland.conf` and `hyprland.lua`.
- **Minimized Drawer (Scratchpad)**:
  - `Alt + Escape`: Minimizes the active window silently to `special:minimized`.
  - `Super + Escape`: Toggles the minimized window drawer open/closed.
- **Window Rules**:
  - Pavucontrol sized (`960x740`) and centered to prevent stream label and dropdown truncation.
  - Floating rules and exact positioning for custom Waybar popups (Wi-Fi, Volume, Brightness, Calendar, MPRIS).
- **Dynamic Theming via [Matugen](https://github.com/InioX/matugen)**:
  - Wallpaper colors are automatically extracted into Material Design 3 palettes.
  - Dynamically updates Waybar, Kitty, Dunst notifications, Rofi, Wofi, Hyprlock, and GTK3/GTK4 apps on the fly.
- **Dynamic Icons Sync (`matugen-icons-sync`)**:
  - Automatically parses wallpaper accent hex colors and recolors `Papirus-Dynamic` folder and mimetype SVG icons in real-time without requiring root/sudo privileges.

### 2. Status Bar: Waybar & Interactive GTK3 Popups
- **Systemd User Management**: Managed via `waybar.service` (`systemctl --user start waybar.service`) with instant reload bound to `Super + Shift + B`.
- **Distro Capsule**: Clean, branded Arch Linux logo (`distro-icon.py`) embedded into the left capsule.
- **MPRIS Media Capsule**: Compact media controller with auto-scrolling marquee title and interactive popup (`mpris-popup.py`).
- **Interactive GTK3 Popups (Replacing clunky menus)**:
  - **Calendar**: `calendar-popup.py` with custom events support via `calendar-events.json`.
  - **Wi-Fi Manager**: `wifi-popup.py` with real-time SSID scanning, signal strength bars, and connection dialog.
  - **Volume & Brightness**: Slider popups (`volume-popup.py`, `brightness-popup.py`).
  - **Socket-Based OSD**: `osd-notify.sh` communicates with volume and brightness popups over UNIX domain sockets (`/tmp/waybar-volume-popup.sock`, `/tmp/waybar-brightness-popup.sock`) for ultra-responsive OSD bar animations.
  - **Hardware Toggles**: `toggle-popup.py` displays animated on-screen feedback for Microphone Mute, Touchpad Toggle, Airplane Mode, and Screen Toggle.

### 3. 3D Wallpaper Carousel (Quickshell QML)
- **Standalone 3D Carousel Launcher** (`wallpaper-carousel` / `shell.qml`):
  - Built with [Quickshell](https://quickshell.outfoxxed.me/) and QtQuick QML for smooth 3D cover-flow transitions.
  - Asynchronous wallpaper scanning (`get-wallpapers.py`) with cache storage in `wallpapers.json`.
  - Bound to `Super + Shift + W`.
  - Automatically falls back to Rofi grid gallery (`wallpaper-picker.sh --rofi`) if Quickshell is unavailable.

### 4. Custom Power Menu (`wlogout`) with Unified Arrow Key Navigation
- **Custom-Patched Binary**: Located in `src/wlogout/` and installed to `~/.local/bin/wlogout`.
- **Keyboard Arrow Navigation**: Full support for `Left` / `Right` / `Up` / `Down` and `Tab` / `Shift+Tab` with smooth cyclic wrap-around.
- **Unified Selection Priority Logic**:
  - Hovering with the mouse immediately selects and highlights the button.
  - Pressing keyboard arrow keys moves the active selection to the arrow-selected button and strips the highlight from the button under the mouse pointer.
  - Eliminates the GTK dual-highlight bug (no more two buttons highlighted simultaneously).
  - Pressing `Return` / `Enter` or `Space` executes the selected button action.
  - Hotkeys (`l`ock, `e`xit, s`u`spend, `r`eboot, `s`hutdown) and `Escape` remain instantly active.

### 5. Login & Session Lock: Hyprlock & SDDM Handoff
- **Hyprlock**: Configured as both session lock and primary login screen with live wallpaper blur, large clock, and Matugen accent input ring.
- **SDDM Minimal Handoff**: `etc/sddm.conf.d/zz-session.conf` bypasses bulky greeter themes and hands off authentication directly to Hyprlock.

### 6. Bluetooth Speaker Auto-Connect
- `scripts/bt-autoconnect.sh` automatically ensures controller power and retries connection to the paired Bluetooth speaker on boot.

---

## Directory Structure

```text
.
├── .config/
│   ├── dunst/              # Dunst notification daemon configuration & 90-matugen.conf
│   ├── fastfetch/          # Fastfetch system info layout (config.jsonc)
│   ├── gtk-3.0/            # GTK3 configuration & custom Thunar accent styles
│   ├── gtk-4.0/            # GTK4 configuration & dark theme preference
│   ├── hypr/               # Hyprland (conf & lua), Hypridle, Hyprlock, Hyprpaper
│   ├── kitty/              # Kitty terminal configuration & current theme
│   ├── matugen/            # Matugen templates & color extraction settings
│   ├── quickshell/         # Quickshell 3D wallpaper carousel (shell.qml & get-wallpapers.py)
│   ├── rofi/               # Rofi menus (wallpaper switcher, Wi-Fi)
│   ├── systemd/user/       # Systemd user services (waybar.service)
│   ├── waybar/             # Waybar layout, style.css, colors.css & interactive GTK3 popups
│   ├── wlogout/            # wlogout layout, Sumi Ink style.css & icons
│   └── wofi/               # Wofi launcher configuration & stylesheet
├── etc/
│   └── sddm.conf.d/        # SDDM minimal direct handoff configuration
├── scripts/
│   ├── bt-autoconnect.sh         # Bluetooth speaker auto-reconnect script
│   ├── link-papirus-dark-folders.sh
│   ├── matugen-icons-sync        # Live SVG recolorer for Papirus-Dynamic
│   ├── osd-notify.sh             # UNIX socket OSD volume/brightness & hardware toggles
│   ├── papirus-folders           # Folder recoloring utility
│   ├── rofi-wifi-menu.sh         # Interactive Wi-Fi selector
│   ├── setup-sddm-login.sh       # Script to install SDDM minimal autologin config
│   ├── toggle-input-remapper.sh  # Input-remapper profile toggle
│   ├── wallpaper-carousel        # Quickshell 3D carousel runner
│   ├── wallpaper-picker.sh       # Wallpaper switcher engine
│   └── waybar                    # Waybar launch wrapper
├── src/
│   └── wlogout/            # Source code & Makefile for custom arrow-nav wlogout
├── .gitignore
└── README.md
```

---

## Key Keybindings

| Keybinding | Action |
| :--- | :--- |
| `Super + Return` | Open Kitty Terminal |
| `Super + Space` | Open Application Menu (Wofi) |
| `Super + Q` | Open Firefox Browser |
| `Super + W` | Open Thunar File Manager |
| `Super + Shift + W` | Open 3D Wallpaper Carousel (`wallpaper-carousel`) |
| `Super + E` | Open Kate Text Editor |
| `Super + R` | Open Antigravity IDE |
| `Super + F2` | Open Obsidian Notes |
| `Super + B` | Open Bluetooth Manager (`blueman-manager`) |
| `Super + Shift + B` | Restart Waybar Service (`systemctl --user restart waybar.service`) |
| `Super + Shift + P` / `Ctrl + Alt + Del` | Open Custom Power Menu (`wlogout -b 5`) |
| `Super + Shift + S` / `Print` | Screenshot Area to Clipboard (`grim + slurp + wl-copy`) |
| `Alt + Escape` | Minimize active window to drawer (`special:minimized`) |
| `Super + Escape` | Toggle minimized window drawer |
| `Alt + Tab` | Cycle between windows |
| `Super + C` | Close Active Window |
| `Super + M` | Exit Hyprland Session |

---

## Installed Software & Recreation Package List

To recreate this setup on another Arch Linux system, install the following packages:

### 1. Core Window Manager & Desktop Environment
```bash
# Hyprland ecosystem, bar, display manager, notifications, menus
sudo pacman -S hyprland hypridle hyprlock hyprpaper waybar sddm dunst wofi rofi awww quickshell
```

### 2. Audio, Video & Multimedia
```bash
# Audio stack, PipeWire, codecs, media players
sudo pacman -S pipewire pipewire-alsa alsa-utils pavucontrol pamixer mpv audacity vlc-plugins-all gst-plugins-good gst-plugins-bad gst-plugins-ugly gst-libav
```

### 3. Theming, Fonts & Icons
```bash
# Fonts, icon themes, palette extraction
sudo pacman -S papirus-icon-theme ttf-jetbrains-mono-nerd inter-font noto-fonts-cjk noto-fonts-extra chafa cava fastfetch matugen
```

### 4. File Management & Utilities
```bash
# File manager, thumbnails, archives, clipboards, screenshots
sudo pacman -S thunar thunar-archive-plugin thunar-volman tumbler gvfs-mtp gvfs-smb ark 7zip zip grim slurp wl-clipboard brightnessctl btop htop fzf jq socat input-remapper
```

### 5. Web, Productivity & Daily Drivers
```bash
# Web browsers, text editors, document viewers, development
sudo pacman -S firefox kate libreoffice-fresh git cmake base-devel nodejs npm uv python-pip wine wine-gecko wine-mono
```

### 6. Networking & Bluetooth
```bash
# Network & Bluetooth managers
sudo pacman -S networkmanager network-manager-applet blueman bluez-utils
```

### 7. AUR Packages (via Yay)
```bash
# Proprietary / AUR apps and utilities
yay -S brave-bin antigravity-ide obsidian discord zoom android-studio rustdesk-bin ttf-dm-mono-git tty-clock
```

---

## Desktop Recreation Guide (Step-by-Step)

If setting up on a new PC:

### Step 1: Clone Dotfiles
```bash
git clone git@github.com:vtajaros/hyprland-dot-files-arch.git ~/hyprland-dot-files-arch
cd ~/hyprland-dot-files-arch
```

### Step 2: Copy Configurations & Scripts
```bash
# Copy user configs
cp -r .config/* ~/.config/

# Copy user scripts & set executable
mkdir -p ~/.local/bin
cp -r scripts/* ~/.local/bin/
chmod +x ~/.local/bin/*
chmod +x ~/.config/waybar/scripts/*.py
chmod +x ~/.config/quickshell/wallpaper-carousel/*.py
```

### Step 3: Build & Install Custom Arrow-Nav `wlogout`
```bash
cd ~/hyprland-dot-files-arch/src/wlogout
make
make install
# The binary is now installed to ~/.local/bin/wlogout
```

### Step 4: Configure SDDM & Hyprlock Direct Handoff
```bash
# Copy minimal SDDM autologin configuration
sudo mkdir -p /etc/sddm.conf.d
sudo cp ~/hyprland-dot-files-arch/etc/sddm.conf.d/zz-session.conf /etc/sddm.conf.d/
```

### Step 5: Enable System & User Services
```bash
# System services
sudo systemctl enable --now sddm.service
sudo systemctl enable --now NetworkManager.service
sudo systemctl enable --now bluetooth.service

# User services (run as normal user inside session)
systemctl --user enable --now waybar.service
```

### Step 6: Initial Theme Extraction
```bash
# Set an initial wallpaper and trigger Matugen dynamic colors
~/.local/bin/wallpaper-picker.sh
```
