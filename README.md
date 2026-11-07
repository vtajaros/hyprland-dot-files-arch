# Arch Linux Hyprland Dotfiles

A sleek, cohesive, and deeply customized desktop environment on Arch Linux featuring Hyprland, Quickshell (QtQuick/QML) Desktop Shell, Matugen dynamic theming, Quickshell 3D carousel, custom-patched `wlogout`, Thunar with GTK3/GTK4 accent styling, and Waybar legacy archives.

---

## Ricing & Customization Highlights

### 1. Window Manager: Hyprland Core & Dynamic Theming
- **Dual Configuration**: Fully configured with synchronized `hyprland.conf` and `hyprland.lua`.
- **Tiling Workspaces**: Workspaces 1-10 configured in standard dynamic tiling mode.
- **Minimized Drawer (Scratchpad)**:
  - `Alt + Escape`: Minimizes the active window silently to `special:minimized`.
  - `Super + Escape`: Toggles the minimized window drawer open/closed.
- **Window & Layer Rules**:
  - Pavucontrol sized (`960x740`) and centered to prevent stream label and dropdown truncation.
  - Layer rules for Quickshell surfaces (`qs-bar`, `qs-media`, `qs-calendar`, `qs-audio`, `qs-bluetooth`, `qs-network`, `qs-osd`).
  - Layer rules for notification surfaces (`layerrule = animation slide right, notifications` & `layerrule = blur, notifications`).
- **Dynamic Theming via [Matugen](https://github.com/InioX/matugen)**:
  - Wallpaper colors are automatically extracted into Material Design 3 palettes.
  - Dynamically updates Quickshell, Kitty, Dunst notifications, Rofi, Wofi, Hyprlock, and GTK3/GTK4 apps on the fly.
- **Dynamic Icons Sync (`matugen-icons-sync` & `wlogout-icons-sync`)**:
  - Automatically parses wallpaper accent hex colors and recolors `Papirus-Dynamic` folder icons, Dunst notifications, and `wlogout` power menu icons in real-time without requiring root/sudo privileges.

### 2. Primary Desktop Shell: Quickshell (QtQuick/QML)
- **Systemd User Supervision**: Supervised natively via `quickshell.service` (`systemctl --user start quickshell.service`) with instant restart bound to `Super + Shift + B`.
- **Primary Top Bar (`Bar.qml`)**:
  - Floating pill aesthetic (`xywh: 14 8 1508 38` on 1536x960 display) maintaining an exact 46px reserved top workspace strip for tiled clients.
  - Arch Distro Pill with system info, rounded workspace pager with dynamic active indicators, and hardware status pills (audio, bluetooth, network, battery, clock).
  - Left-click on status pills toggles native overlay cards; right-click activates external fallback utilities (`pavucontrol`, `blueman-manager`, `nm-connection-editor`).
- **Native In-Process OSD HUD (`OsdOverlay.qml` & `services/Osd.qml`)**:
  - LayerShell overlay HUD (`qs-osd`) with smooth progress bars and Nerdfont icons.
  - Direct hardware keybind control for Volume, Mic Mute, Screen Brightness, Touchpad Toggle, and Airplane Mode with zero process spawn overhead.
  - `~/.local/bin/osd-notify.sh` forwards external CLI calls straight to `quickshell ipc call osd ...`.
- **Native Floating Popup Cards**:
  - **Audio Mixer (`AudioCard.qml`)**: PipeWire-backed output sink switcher, input source switcher, and live per-application audio stream mixer. Bound to `Super + V`.
  - **Bluetooth Manager (`BluetoothCard.qml`)**: BlueZ adapter power toggle, active discovery/scanning, and connected/paired device management.
  - **Wi-Fi Network Manager (`NetworkCard.qml`)**: NetworkManager Wi-Fi radio power toggle, live SSID scanning with signal bars, and connection controls.
  - **Calendar & Reminders (`CalendarCard.qml`)**: Month grid calendar with dynamic today highlight and custom reminder drawer.
  - **Media Player (`MediaCard.qml`)**: MPRIS controller with hardware-accelerated dual-text linear pixel marquee (38 px/s) and async `ffmpeg` center-crop thumbnail extraction for local `mpv` video/audio files.

### 3. Desktop Notifications: Dunst & Hyprland Layer Rules
- **Windows 11 & KDE Plasma 6 Toast Aesthetic**: Clean, modern notification toasts replacing boxy legacy notifications.
- **Flush Screen-Edge Docking**: Positioned at `offset = (0, 60)`, docking directly against the right monitor bezel while elevated 60px above the bottom screen boundary to float cleanly above window tiling borders and bottom docks.
- **Smooth Swipe Animation**:
  - Hyprland layer animations configured with `style = "slide"` (`layersIn` and `layersOut`).
  - Notifications smoothly swipe in from off-screen past the right monitor bezel and swipe back out to the right when dismissed.
- **Asymmetric Modern Geometry**:
  - `corners = left` with `corner_radius = 8`: Desktop-facing left side features modern rounded corners, while the right side sits flush against the monitor edge.
- **Refined Neutral Framing**:
  - `1px` subtle neutral border (`outline_variant`), dark frosted surface container background, and Hyprland layer blur (`layerrule = blur, notifications`), eliminating cartoonish neon accent outlines.

### 4. 3D Wallpaper Carousel (Quickshell QML)
- **Standalone 3D Carousel Launcher** (`wallpaper-carousel` / `shell.qml`):
  - Built with [Quickshell](https://quickshell.outfoxxed.me/) and QtQuick QML for smooth 3D cover-flow transitions.
  - Asynchronous wallpaper scanning (`get-wallpapers.py`) with cache storage in `wallpapers.json`.
  - Bound to `Super + Shift + W`.
  - Automatically falls back to Rofi grid gallery (`wallpaper-picker.sh --rofi`) if Quickshell is unavailable.

### 5. Custom Power Menu (`wlogout`) with Dynamic Icon Theming & Arrow Navigation
- **Custom-Patched Binary**: Located in `src/wlogout/` and installed to `~/.local/bin/wlogout`.
- **Keyboard Arrow Navigation**: Full support for `Left` / `Right` / `Up` / `Down` and `Tab` / `Shift+Tab` with smooth cyclic wrap-around.
- **Unified Selection Priority Logic**:
  - Hovering with the mouse immediately selects and highlights the button.
  - Pressing keyboard arrow keys moves the active selection to the arrow-selected button and strips the highlight from the button under the mouse pointer.
  - Eliminates the GTK dual-highlight bug (no more two buttons highlighted simultaneously).
  - Pressing `Return` / `Enter` or `Space` executes the selected button action.
  - Hotkeys (`l`ock, `e`xit, s`u`spend, `r`eboot, `s`hutdown) and `Escape` remain instantly active.
- **Dynamic Icon Recoloring (`wlogout-icons-sync`)**:
  - Pristine SVG templates and dynamic PNG generation automatically tint power menu icons (Lock, Logout, Suspend, Restart, Shutdown) to match the active wallpaper accent color on the fly.

### 6. Login & Session Lock: Hyprlock & SDDM Handoff
- **Hyprlock**: Configured as both session lock and primary login screen with live wallpaper blur, large clock, and Matugen accent input ring.
- **SDDM Minimal Handoff**: `etc/sddm.conf.d/zz-session.conf` bypasses bulky greeter themes and hands off authentication directly to Hyprlock.

### 7. Bluetooth Speaker Auto-Connect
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
│   ├── hypr/               # Hyprland (conf & lua), Hypridle, Hyprlock, Hyprpaper, theme colors
│   ├── kitty/              # Kitty terminal configuration & current theme
│   ├── matugen/            # Matugen templates & color extraction settings (Quickshell, Hypr, Kitty)
│   ├── quickshell/         # Quickshell Desktop Shell (Bar, OSD, Popups, Theme & 3D Carousel)
│   │   ├── shell.qml       # Main ShellRoot entrypoint & screen variants
│   │   ├── theme/          # Dynamic theme adapter (Colors.qml, Metrics.qml, colors.json)
│   │   ├── components/     # UI primitives (Pill, PopupPanel, Marquee, BarIconSlot)
│   │   ├── windows/        # LayerShell windows (Bar, AudioCard, BluetoothCard, NetworkCard, OSD)
│   │   ├── services/       # In-process PipeWire, BlueZ, NM, MPRIS, and Hyprland IPC services
│   │   └── wallpaper-carousel/ # Standalone 3D coverflow wallpaper carousel
│   ├── rofi/               # Rofi menus (wallpaper switcher, Wi-Fi)
│   ├── systemd/user/       # Systemd user services (quickshell.service, fix-webcam.service, etc.)
│   ├── waybar/             # Waybar legacy configuration archive
│   ├── wlogout/            # wlogout layout, Sumi Ink style.css & icons
│   └── wofi/               # Wofi launcher configuration & stylesheet
├── etc/
│   └── sddm.conf.d/        # SDDM minimal direct handoff configuration
├── scripts/
│   ├── bt-autoconnect.sh         # Bluetooth speaker auto-reconnect script
│   ├── fix-webcam.sh             # Webcam initialization & setup script
│   ├── link-papirus-dark-folders.sh
│   ├── matugen-icons-sync        # Live SVG recolorer for Papirus-Dynamic
│   ├── osd-notify.sh             # Quickshell IPC OSD forwarder
│   ├── papirus-folders           # Folder recoloring utility
│   ├── rofi-wifi-menu.sh         # Interactive Wi-Fi selector
│   ├── setup-sddm-login.sh       # Script to install SDDM minimal autologin config
│   ├── toggle-input-remapper.sh  # Input-remapper profile toggle
│   ├── wallpaper-carousel        # Quickshell 3D carousel runner
│   ├── wallpaper-picker.sh       # Wallpaper switcher engine (awww + matugen + quickshell sync)
│   ├── waybar                    # Waybar launch wrapper
│   └── wlogout-icons-sync        # Live recolorer for wlogout power menu icons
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

## Installed Applications & Packages List

Complete inventory of applications, utilities, and packages used to power this desktop setup.

### 1. Window Manager, Shell, Bar & Lock Screen
- **`hyprland`**: Dynamic tiling Wayland compositor.
- **`hypridle`**: Idle management daemon.
- **`hyprlock`**: GPU-accelerated screen locker for session lock and login.
- **`hyprpaper`**: Wallpaper daemon.
- **`waybar`**: Highly customizable GTK status bar with dynamic Matugen styling.
- **`wlogout`**: Custom-built Wayland power menu with unified arrow key navigation and priority focus.
- **`quickshell`**: QML-based desktop shell used for the 3D wallpaper carousel.
- **`sddm` & `sddm-kcm`**: Display manager configured for direct Hyprlock handoff.
- **`dunst`**: Lightweight notification daemon with live Matugen color injection.
- **`wofi`**: Wayland application launcher.
- **`rofi`**: Application launcher and menu switcher (Wi-Fi menu and fallback wallpaper gallery).
- **`awww`**: Animated wallpaper daemon.
- **`xdg-desktop-portal-hyprland` & `xdg-utils`**: Desktop portal integration (screensharing, file pickers).

### 2. Theming, Colors, Icons & Fonts
- **`matugen`**: Material Design 3 dynamic color engine.
- **`python-pywal`**: Palette extraction utility.
- **`papirus-icon-theme`**: Base icon theme (live-recolored to `Papirus-Dynamic` via `matugen-icons-sync`).
- **`cosmic-icon-theme`**: Modern desktop icon theme.
- **`ttf-jetbrains-mono-nerd`**: Primary monospace font with Nerd Font glyphs.
- **`inter-font`**: Clean UI sans-serif font.
- **`ttf-dm-mono-git`**: Alternative clean monospace font.
- **`noto-fonts-cjk` & `noto-fonts-extra`**: Multilingual CJK and extended unicode fonts.
- **`terminus-font`**: Bitmap terminal font.
- **`cava`**: Console audio visualizer.
- **`fastfetch`**: Fast, modular system information tool.
- **`cmatrix` & `tty-clock`**: Terminal aesthetic tools.

### 3. Audio, Video & Multimedia
- **`pipewire` & `pipewire-alsa`**: Low-latency multimedia and audio server.
- **`pavucontrol`**: PulseAudio Volume Control with tailored floating window rules.
- **`alsa-utils` & `alsa-firmware`**: ALSA sound tools and firmware.
- **`sof-firmware`**: Sound Open Firmware for Intel/AMD audio hardware.
- **`pamixer`**: Command-line PulseAudio mixer.
- **`mpv`**: High performance video player.
- **`audacity`**: Audio recording and editing software.
- **`obs-studio`**: Video recording and live streaming suite.
- **`snapshot`**: Webcam viewer and capture tool.
- **`yt-dlp`**: Command-line media downloader.
- **GStreamer & VLC Codecs**: `gst-plugins-good`, `gst-plugins-bad`, `gst-plugins-ugly`, `gst-libav`, `vlc-plugins-all`, `vlc-plugin-ffmpeg`, `vlc-plugin-x264`, `vlc-plugin-x265`.

### 4. File Management, Storage & Archives
- **`thunar`**: Lightweight GTK file manager with custom Matugen accent styles.
- **`thunar-archive-plugin` & `thunar-volman`**: Archive and removable media plugins for Thunar.
- **`tumbler`**: D-Bus thumbnail generator service.
- **Thumbnailers**: `ffmpegthumbnailer`, `ffmpegthumbs`, `kdegraphics-thumbnailers`.
- **`dolphin`**: KDE advanced file manager.
- **`ark`, `7zip`, `zip`**: Archive compression and extraction tools.
- **Filesystems & Storage**: `gvfs-mtp`, `gvfs-smb`, `samba`, `ntfs-3g`, `ntfsprogs`.

### 5. Terminals, CLI Utilities & Hardware Control
- **`kitty`**: GPU-accelerated terminal with Matugen color auto-reload.
- **`konsole`**: KDE terminal emulator.
- **`vim` & `nano`**: Command-line text editors.
- **`kate`**: Advanced text and code editor.
- **`brightnessctl`**: Screen brightness control tool.
- **`grim` & `slurp`**: Wayland screen area grabber and selector.
- **`wl-clipboard`**: Wayland clipboard utilities (`wl-copy`, `wl-paste`).
- **`input-remapper`**: Hardware key and mouse remapping daemon.
- **System CLI Tools**: `fzf`, `jq`, `socat`, `chafa`, `libsixel`, `tree`, `less`, `shellcheck`, `wev`, `wget`, `smartmontools`, `usbutils`, `pacman-contrib`.

### 6. Web, Productivity, Office & Development
- **`firefox`**: Primary web browser.
- **`brave-bin`** *(AUR)*: Privacy-oriented browser.
- **`antigravity-ide`** *(AUR)*: Agentic coding IDE.
- **`code`**: Visual Studio Code (open-source binary).
- **`android-studio`** *(AUR)*: Android development IDE.
- **`obsidian`** *(AUR)*: Markdown knowledge base and note-taking.
- **`libreoffice-fresh`**: Comprehensive office productivity suite.
- **`gnome-calendar`**: Calendar application.
- **Developer Tools**: `git`, `cmake`, `extra-cmake-modules`, `base-devel`, `nodejs`, `npm`, `uv`, `python-pip`, `python-virtualenv`, `python-websockets`.
- **Windows Compatibility**: `wine`, `wine-gecko`, `wine-mono`.

### 7. Communication, Remote & Gaming
- **`discord`**: Voice, video, and text communication.
- **`zoom`** *(AUR)*: Video conferencing.
- **`rustdesk-bin`** *(AUR)*: Remote desktop access client.
- **`steam`**: Digital gaming platform.
- **`qbittorrent`**: BitTorrent client.
- **`kdeconnect`**: Phone and device synchronization.

### 8. Graphics, Accessibility & Speech
- **`gimp`**: Advanced image editor.
- **`pinta`**: Simple drawing and image editing program.
- **`gwenview`**: Image viewer.
- **`tesseract-data-eng`**: English OCR engine data.
- **`espeak-ng`, `mbrola`, `mbrola-voices-us1`, `piper-tts-bin`** *(AUR)*: Text-to-speech engines and voice packages.

### 9. Networking & Bluetooth
- **`networkmanager` & `network-manager-applet`**: Network connection management and tray icon.
- **`wpa_supplicant`**: Wi-Fi security protocol support.
- **`blueman` & `bluez-utils`**: Bluetooth management GUI and CLI tools.

### 10. System, Hardware & Drivers
- **Kernels**: `linux`, `linux-lts`, `linux-firmware`.
- **Microcode**: `intel-ucode`.
- **Graphics Acceleration**: `intel-media-driver`, `libva-intel-driver`, `vulkan-intel`, `vulkan-radeon`, `vulkan-nouveau`, `vulkan-headers`.
- **Display Drivers**: `xf86-video-amdgpu`, `xf86-video-ati`, `xf86-video-nouveau`.
- **System Utilities**: `rtkit`, `zram-generator`, `efibootmgr`, `mkinitcpio`, `sudo`, `yay-bin` *(AUR)*.

---

### Quick Copy: Native Pacman Packages
```text
7zip alsa-firmware alsa-utils ark audacity awww base base-devel blueman bluez-utils brightnessctl btop cava chafa cmake cmatrix code cosmic-icon-theme discord dolphin dunst efibootmgr espeak-ng extra-cmake-modules fastfetch ffmpegthumbnailer ffmpegthumbs firefox frameworkintegration5 fzf gimp git gnome-calendar grim gst-libav gst-plugins-bad gst-plugins-good gst-plugins-ugly gvfs-mtp gvfs-smb gwenview htop hypridle hyprland hyprlock hyprpaper intel-media-driver intel-ucode inter-font jq kate kcmutils5 kconfigwidgets5 kdeconnect kdegraphics-thumbnailers kdepim-addons kdepim-runtime kiconthemes5 kitty konsole kwindowsystem5 less libreoffice-fresh libsixel libva-intel-driver linux linux-firmware linux-lts matugen mkinitcpio mpv nano network-manager-applet networkmanager nodejs noto-fonts-cjk noto-fonts-extra npm ntfs-3g ntfsprogs obs-studio pacman-contrib pamixer papirus-icon-theme pavucontrol pinta pipewire-alsa plasma-browser-integration python-pip python-virtualenv python-websockets qbittorrent qt5-declarative qt5-x11extras qt5ct qt6-wayland qt6ct quickshell rofi rtkit samba sddm sddm-kcm shellcheck slurp smartmontools snapshot sof-firmware speech-dispatcher steam sudo terminus-font tesseract-data-eng thunar thunar-archive-plugin thunar-volman tree ttf-jetbrains-mono-nerd tumbler usbutils uv vim vlc-plugin-ffmpeg vlc-plugin-x264 vlc-plugin-x265 vlc-plugins-all vulkan-headers vulkan-intel vulkan-nouveau vulkan-radeon waybar wev wget wine wine-gecko wine-mono wl-clipboard wofi wpa_supplicant xdg-desktop-portal-hyprland xdg-utils xf86-video-amdgpu xf86-video-ati xf86-video-nouveau yt-dlp zip zram-generator
```

### Quick Copy: AUR Packages (Yay)
```text
android-studio antigravity-ide brave-bin input-remapper kirigami2 mbrola mbrola-voices-us1 obsidian piper-tts-bin python-pywal rustdesk-bin ttf-dm-mono-git tty-clock yay-bin zoom
```
