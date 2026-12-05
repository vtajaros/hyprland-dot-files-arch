# Arch Linux Hyprland Dotfiles

A sleek, cohesive, and deeply customized desktop environment on Arch Linux featuring Hyprland (0.57+ Lua & Conf), a native Quickshell (QtQuick/QML) Desktop Shell, Matugen dynamic theming, a 3D Quickshell wallpaper carousel, Hyprdeck settings integration, custom-patched `wlogout`, a true-stereo PipeWire Cava audio visualizer, dynamically themed Walker + Elephant Spotlight launcher, Dolphin with KDE/Matugen theming, JetBrains Mono fonts & `Papirus-Dynamic` icons, dynamic Firefox (`pywalfox`) & Brave (`Use GTK`) theming, `hypr-spectacle` screenshots/recording/OCR, and Waybar legacy archives.

---

## Ricing & Customization Highlights

### 1. Window Manager: Hyprland Core & Dynamic Theming
- **Dual Configuration**: Synchronized `hyprland.lua` (primary Hyprland 0.57+ Lua config) and `hyprland.conf`, with `gaps_in = 8`, `gaps_out = 15`, and 2px dynamic gradient borders.
- **Tiling Workspaces**: Workspaces 1–10 configured in standard dynamic tiling mode.
- **Minimized Drawer (Scratchpad)**:
  - `Alt + Escape`: Minimizes the active window silently to `special:minimized`.
  - `Super + Escape`: Toggles the minimized window drawer open/closed.
- **KDE/Qt6 Platform Theme (`QT_QPA_PLATFORMTHEME=kde`)**: Exported to systemd/D-Bus via `dbus-update-activation-environment --systemd WAYLAND_DISPLAY XDG_CURRENT_DESKTOP QT_QPA_PLATFORMTHEME` so **Dolphin** and Qt6/KDE applications follow the active KDE dark color scheme (`plasma-integration` + `breeze`).
- **Window & Layer Rules**:
  - `pavucontrol` sized (`960x740`) and centered to prevent stream label and dropdown truncation.
  - Layer rules for Quickshell surfaces (`qs-bar`, `qs-popup-*` with `no_anim` & blur, `qs-osd`).
  - Layer rules for **Walker** (`^walker$` with `fade`, `blur = true`, `ignore_alpha = 0.2`) and **wlogout** (`^wlogout-backdrop$`, `^logout_dialog$`) with fast `fadeLayersOut` (`speed = 1.8`, `almostLinear`).
  - Layer rules for notification surfaces (`animation slide right` & `blur` for `notifications`) and the 3D wallpaper carousel (`fade` for `^wallpaper-backdrop$`, `slide top` for `^wallpaper-carousel$`).
  - Spectacle rules (`no_anim` on `class:^org\.kde\.spectacle$`, `fade` on `^spectacle-region$`) so region capture overlays align 1:1 without pop-in scaling artifacts.
- **Dynamic Theming via [Matugen](https://github.com/InioX/matugen)**:
  - Wallpaper colors are automatically extracted into Material Design 3 palettes.
  - Dynamically updates Quickshell (`theme/colors.json`), Walker (`[templates.walker]` → `~/.config/walker/themes/matugen/colors.css` + `walker.service` reload), `wlogout`, Kitty (`current-theme.conf`), Dunst notifications, Hyprlock, and GTK3/GTK4 apps on the fly.
  - **KDE/Dolphin Sync (`matugen-kde-sync`)**: Generates `~/.local/share/color-schemes/MatugenDark.colors` from `waybar/colors.css`, updates `~/.config/kdeglobals` (`ColorScheme=MatugenDark`, `Theme=Papirus-Dynamic`, `widgetStyle=Breeze`), and sends live D-Bus `KGlobalSettings.notifyChange` signals so open KDE windows update immediately.
  - **Dynamic Browser Theming**: `matugen-browser-sync` exports `~/.cache/wal/colors.json` and runs `pywalfox update` for **Firefox**, while **Brave** uses `Use GTK` themed via explicit Matugen surface/headerbar/accent rules in `.config/gtk-3.0/gtk.css`.
- **Dynamic Icons Sync (`matugen-icons-sync` & `wlogout-icons-sync`)**:
  - Automatically parses wallpaper accent hex colors and recolors `Papirus-Dynamic` folder icons (including Papirus-white `*/places/*.svg` variants such as `inode-directory.svg` used by Dolphin), invalidates `~/.cache/icon-cache.kcache`, emits KDE `IconChanged` D-Bus signals, and updates Dunst and `wlogout` icons in real-time without root privileges.
  - **Lean Inheritance Chain**: `.local/share/icons/Papirus-Dynamic/index.theme` uses `Inherits=Papirus-Dark,hicolor` (Papirus-Dark already pulls in `breeze-dark`). Inheriting both `Papirus-Dark` *and* `Papirus` made GTK4/libadwaita apps parse two ~300k-file themes on every launch; trimming it cut GNOME Text Editor / Loupe cold start from ~1.2 s to ~0.7 s.

### 2. Primary Desktop Shell: Quickshell (QtQuick/QML)
- **Systemd User Supervision**: Supervised natively via `quickshell.service` (`systemctl --user start quickshell.service`) with instant restart bound to `Super + Shift + B`.
- **Primary Bar (`Bar.qml`, `ShellConfig.qml`)**:
  - Configurable `top` / `bottom` / `left` / `right` docking with `floating`, `flush`, and `islands` shapes, concave frame corners, and an exact reserved workspace strip (`BarSpacer.qml`) for tiled clients.
  - Arch Distro Pill (toggles `PowerMenuCard`), rounded workspace pager with dynamic active indicators, center clock/calendar pill, hardware status pills (MPRIS marquee, audio, bluetooth, network, battery), and monochrome-override system tray (`Tray.qml` + `assets/tray/zoom-tray.svg` with matched tray menu icons).
  - **Media Source Icons & Continuous Marquee (`Marquee.qml`)**: Shows Spotify / YouTube / player glyphs and continuously scrolls playing track titles (including short titles with a `140px` minimum viewport) in both the bar pill and `MediaCard`.
  - **Top Bar Audio Visualizer**: Optional Cava waveform behind the bar (`components/AudioVisualizer.qml`) with `Full`, `Left`, `Right`, or `Split` zones (Split keeps the waveform clear of the center clock), independent Left/Right side settings, and amplitude invert.
  - Left-click on status pills toggles native overlay cards; right-click activates external fallback utilities (`pavucontrol`, `blueman-manager`, `nm-connection-editor`).
- **Caelestia-Style Morphing Popups (`PopupPanel.qml` & `TrayMenu.qml`)**:
  - Smooth spring-morphed popup cards and fused morphing system tray menus (`TrayMenu.qml`) sharing a unified single-pass translucent glass layer (`barOpacity`) with the bar.
- **Native Floating Popup Cards**:
  - **Session & Power Menu (`PowerMenuCard.qml`)**: Compact `228×332` card with a `user • Arch Linux` header + Hyprdeck settings gear button and Lock Screen, Suspend, Log Out, Restart, and Shut Down rows uniformly styled with the active Matugen wallpaper accent color (`Colors.accent`).
  - **Audio Mixer (`AudioCard.qml`)**: PipeWire-backed output sink switcher, input source switcher, and live per-application audio stream mixer. Bound to `Super + V`.
  - **Bluetooth Manager (`BluetoothCard.qml`)**: BlueZ adapter power toggle, active discovery/scanning, and connected/paired device management.
  - **Wi-Fi Network Manager (`NetworkCard.qml`)**: NetworkManager Wi-Fi radio power toggle, live SSID scanning with signal bars, and connection controls.
  - **Calendar & Reminders (`CalendarCard.qml`)**: Modular `410px` calendar (`CalendarReminderDrawer.qml`, `CalendarSettingsPanel.qml`, `CalendarDayTooltip.qml`) with live `12h` / `24h` header clock & short date (`h:mm AP MM/dd/yy`, click-to-jump-to-today), independent `12h/24h` toggle, KHolidays integration (`calendar-holidays`), and per-date reminder drawer.
  - **Media Player (`MediaCard.qml`)**: MPRIS controller with shared `Marquee` scrolling for long and short titles and async `ffmpeg` center-crop thumbnail extraction for local `mpv` video/audio files.
    - **Album Art Refresh**: `scripts/fetch-album-art.py` detects stale `plasma-browser-integration` artwork (e.g. Spotify Web keeping the previous album cover) and falls back to Deezer → iTunes cover lookups; images load with `cache: false` so track changes always refresh.
    - **Visualizer Settings Drawer**: Framed settings panel with `Player | Top Bar | Audio` tabs — styles (`Wave`, `Bars`, `Mirror`, `Peaks`, `LED`, `Line`), anchor (`Bot`/`Top`/`Mid`), zones, channel mode (`Stereo`, `Mono`, `Left Only`, `Right Only`), bar count, opacity, invert, reverse, trigger (`Media Only` / `All Audio`), response (`Smooth` / `Snappy`), gain, and live L/R levels. Settings persist to `data/cava-settings.json`.
  - **Native Notifications (`NotificationPopup.qml` & `services/Notifications.qml`)**: Native Quickshell notification toasts (`qs-popup-notifications`) with configurable corner placement, offsets, timeout, opacity, and edge-border hiding.
  - **Clipboard & Screenshot Drawer (`ScreenshotDrawer.qml`, `services/Clipboard.qml`, `clipboard-capture.py`)**: Native clipboard history and screenshot drawer supporting `bottom-left`, `bottom-center`, and `bottom-right` placement.
- **Stereo Cava Service (`services/Cava.qml`)**: Single shared PipeWire `cava` process feeding independent left/right channel values to both the player card and the top bar.
- **Native In-Process OSD HUD (`OsdOverlay.qml` & `services/Osd.qml`)**:
  - LayerShell overlay HUD (`qs-osd`) with smooth progress bars and Nerd Font icons for Volume, Mic Mute, Screen Brightness, Touchpad Toggle, and Airplane Mode with zero process spawn overhead.
  - `~/.local/bin/osd-notify.sh` forwards external CLI calls straight to `quickshell ipc call osd ...`.

### 3. Spotlight Launcher: Walker & Elephant
- **Background Services (`elephant.service` + `walker.service`)**: Supervised via systemd (`walker --gapplication-service`) for instant `Super + Space` / `Alt + Space` toggling with zero cold-start delay.
- **Spotlight Providers**: Searches desktop applications, live calculator (`=`), files (`/`), clipboard history (`:`), command runner (`>`), web search (`@`), and provider switcher (`;`).
- **Dynamic Matugen Styling**: `~/.config/walker/themes/matugen/style.css` imports Matugen-generated `colors.css` (`[templates.walker]`) and reloads automatically on wallpaper change via `wallpaper-picker.sh`.

### 4. Desktop Notifications: Dunst & Hyprland Layer Rules
- **Windows 11 & KDE Plasma 6 Toast Aesthetic**: Clean, modern notification toasts replacing boxy legacy notifications.
- **Flush Screen-Edge Docking**: Positioned at `offset = (0, 60)` against the right monitor bezel while elevated 60px above the bottom screen boundary.
- **Smooth Swipe Animation**: Hyprland `layersIn`/`layersOut` slide animation swiping smoothly in from and back out past the right monitor edge.
- **Asymmetric Geometry & Framing**: `corners = left` (`corner_radius = 8`), `1px` neutral border, dark frosted surface background, and Hyprland layer blur.

### 5. 3D Wallpaper Carousel (Quickshell QML)
- **Standalone 3D Carousel Launcher** (`wallpaper-carousel` / `shell.qml`):
  - Built with [Quickshell](https://quickshell.outfoxxed.me/) and QtQuick QML for smooth 3D cover-flow transitions.
  - Asynchronous wallpaper scanning (`get-wallpapers.py`) with cache storage in `wallpapers.json`.
  - Bound to `Super + Shift + W`, with automatic `walker --dmenu` fallback (`wallpaper-picker.sh --rofi`).

### 5b. Wallpaper Transition FX (`WallpaperFx.qml` + `wallpaper-fx.frag`)
- **GPU ink-blot transition**: `windows/WallpaperFx.qml` mounts a click-through `qs-wallpaper-fx` layer (only while a transition runs) and drives `shaders/wallpaper-fx.frag` (compiled to `wallpaper-fx.v1.frag.qsb` with `qsb`) over `awww-daemon`. Controlled via `quickshell ipc call wallfx play|state|stats`.
- **HD anti-aliased blots**: the colony front uses the smooth 16-bit arrival field plus native-resolution fbm noise and `fwidth()` anti-aliasing (no blocky 4px cells), with a glowing rim, trailing burn and micro-sparks.
- **Stutter-free start**: a `FrameAnimation` clock renders 2 warm-up frames at `t=0`, clamps frame `dt` to 40 ms, and defers the underlying `awww` swap until `t >= 0.72`. `wallpaper-picker.sh` waits for `wallfx state == idle` and runs `matugen`/`magick` under `nice` before theme reloads.
- **Native generators**: `scripts/wallpaper-fx-gen.cpp` (build via `make` in `scripts/`) produces spread/outline maps.

### 5c. Quickshell Memory Optimizations
- `quickshell.service` sets `MALLOC_CONF=thp:never,narenas:2,dirty_decay_ms:1000,muzzy_decay_ms:0` (jemalloc), cutting idle RSS from ~605 MB to ~316 MB (PSS ~402 -> ~154 MB).
- OSD, screenshot flash/chip, notification popup and wallpaper-fx windows are lazy-mounted and unloaded when idle, so no idle GPU render threads/contexts remain.

### 6. Custom Power Menu (`wlogout`) with Dynamic Icon Theming & Arrow Navigation
- **Custom-Patched Binary**: Located in `src/wlogout/` and installed to `~/.local/bin/wlogout`.
- **Keyboard Arrow Navigation**: Full support for `Left` / `Right` / `Up` / `Down` and `Tab` / `Shift+Tab` with smooth cyclic wrap-around.
- **Unified Selection Priority Logic**:
  - Mouse hover immediately selects/highlights; keyboard arrow keys move selection and clear mouse-pointer highlight to eliminate dual-highlight bugs.
  - `Return`/`Enter` or `Space` executes the selected action; hotkeys (`l`ock, `e`xit, s`u`spend, `r`eboot, `s`hutdown) and `Escape` remain instant.
- **Smooth Fade In/Out**: Both `^wlogout-backdrop$` and `^logout_dialog$` use `animation = "fade"` so selecting Shutdown/Restart fades cleanly without a mid-shutdown slide-up artifact.
- **Dynamic Icon Recoloring (`wlogout-icons-sync`)**: Pristine SVG templates and dynamic PNG generation automatically tint power menu icons to match the active wallpaper accent color.

### 7. Login, Session Lock & Idle: Hyprlock, Hypridle & SDDM
- **Hyprlock**: Configured as both session lock and primary login screen with live wallpaper blur, large clock, and Matugen accent input ring.
- **Hypridle**: Dim display after 10 min (`600s`), lock session after 15 min (`900s`), and turn off display (`dpms off`) after 35 min (`2100s`).
- **SDDM Minimal Handoff**: `etc/sddm.conf.d/zz-session.conf` bypasses bulky greeter themes and hands off authentication directly to Hyprlock.

### 8. Terminal & Utilities
- **Kitty Terminal**: GPU-accelerated terminal with Matugen `current-theme.conf` auto-reload and a custom `select_all.py` kitten mapped to `Ctrl + Shift + A`.
- **Bluetooth Speaker Auto-Connect**: `scripts/bt-autoconnect.sh` ensures controller power and retries connection to the paired Bluetooth speaker on boot.

### 9. Minimalist System Lifecycle Sound Effects
- **Original Synthesized WAV Assets** (`.config/sounds/system/`): Subtle, cohesive 48 kHz stereo chimes for `startup`, `login`, `logout`, `shutdown`, and `restart` generated via `.config/sounds/generate-system-sounds.py`.
- **Centralized Playback (`scripts/system-sound` & `scripts/system-power`)**: Uses native PipeWire (`pw-play`, with `paplay`/`mpv` fallbacks) and `flock` serialization.
  - `startup` waits for PipeWire's default audio sink and `quickshell.service` readiness (single-shot per `HYPRLAND_INSTANCE_SIGNATURE`).
  - `login` wraps the initial boot `hyprlock` screen via `system-sound login-lock`, playing once upon session unlock without duplicate playback.
  - `logout`, `restart`, and `shutdown` play synchronously before `hyprctl dispatch 'hl.dsp.exit()'`, `systemctl reboot`, or `systemctl poweroff` in both Quickshell `PowerMenuCard.qml` and `wlogout`.
- **Customization (`.config/sounds/sounds.conf`)**: Configure master toggle (`SOUNDS_ENABLED`), master volume (`SOUND_VOLUME`), preferred player, per-event toggles, and custom audio paths. See [`.config/sounds/README.md`](.config/sounds/README.md) for troubleshooting.

### 10. Screenshots, Screen Recording & OCR (`hypr-spectacle`)
- **Wrapper (`scripts/spectacle-hypr`)**: Launches the custom `hypr-spectacle` binary with `--new-instance` (`-i`) for screenshot keybinds while preserving the single D-Bus instance for recording start/stop commands (`-R`, `--record`, `--stop-recording`).
- **Native Hyprland Recording & OCR**: Supports H.264/MP4 screen/region/window recording via `wf-recorder` with PipeWire audio source selection, plus Tesseract (`tesseract-data-eng`) OCR text extraction.
- **Notifications (`.config/spectacle.notifyrc`)**: Enables `Action=Popup` for `newScreenshotSaved` and `ocrTextExtracted` so background captures (`Print`) surface clean Dunst toasts.

---

## Directory Structure

```text
.
├── .config/
│   ├── dunst/              # Dunst notification daemon configuration & 90-matugen.conf
│   ├── fastfetch/          # Fastfetch system info layout (config.jsonc)
│   ├── gtk-3.0/            # GTK3 & Brave 'Use GTK' Matugen surface/accent styles
│   ├── gtk-4.0/            # GTK4 configuration & dark theme preference
│   ├── hypr/               # Hyprland (lua & conf), Hypridle, Hyprlock, Hyprpaper, theme colors
│   ├── kitty/              # Kitty terminal config, current-theme.conf & select_all.py kitten
│   ├── matugen/            # Matugen templates & color extraction settings (Quickshell, Hypr, Kitty)
│   ├── quickshell/         # Quickshell Desktop Shell (Bar, OSD, Popups, Theme & 3D Carousel)
│   │   ├── shell.qml       # Main ShellRoot entrypoint & screen variants
│   │   ├── assets/         # Monochrome system tray icon overrides (zoom-tray.svg)
│   │   ├── theme/          # Dynamic theme adapter (Colors.qml, Metrics.qml, colors.json)
│   │   ├── components/     # UI primitives (Pill, PopupPanel, Marquee, BarIconSlot, TrayMenu, AudioVisualizer)
│   │   ├── windows/        # LayerShell windows (Bar, PowerMenuCard, AudioCard, BluetoothCard, NetworkCard, CalendarCard, MediaCard, HksCard, OsdOverlay)
│   │   ├── services/       # In-process PipeWire, Cava, BlueZ, NM, MPRIS, Power, Reminders, and Hyprland IPC services
│   │   ├── shaders/        # wallpaper-fx.frag + compiled .qsb (HD ink-blot transition)
│   │   ├── scripts/        # fetch-album-art.py, calendar-holidays & wallpaper-fx-gen helpers
│   │   └── wallpaper-carousel/ # Standalone 3D coverflow wallpaper carousel
│   ├── rofi/               # Legacy Rofi menu archive (rofi uninstalled)
│   ├── sounds/             # System lifecycle WAV assets, sounds.conf & generator script
│   ├── spectacle.notifyrc  # Spectacle popup notification event configuration
│   ├── systemd/user/       # Systemd user services (elephant.service, walker.service, quickshell.service, fix-webcam.service)
│   ├── walker/             # Walker Spotlight config & Matugen theme (style.css, colors.css)
│   ├── waybar/             # Waybar legacy configuration archive & shared Matugen colors.css
│   ├── wlogout/            # wlogout layout, style.css & dynamic icons
│   └── wofi/               # Legacy Wofi configuration archive (wofi uninstalled)
├── .local/share/icons/
│   └── Papirus-Dynamic/    # index.theme for the Matugen-recolored icon theme (lean Inherits chain)
├── etc/
│   └── sddm.conf.d/        # SDDM minimal direct handoff configuration
├── scripts/
│   ├── bt-autoconnect.sh         # Bluetooth speaker auto-reconnect script
│   ├── fix-webcam.sh             # Webcam initialization & setup script
│   ├── link-papirus-dark-folders.sh
│   ├── matugen-browser-sync      # Pywalfox JSON generator & Firefox color sync
│   ├── matugen-icons-sync        # Live SVG recolorer for Papirus-Dynamic (incl. Dolphin folders)
│   ├── matugen-kde-sync          # KDE MatugenDark color-scheme & D-Bus live reload sync
│   ├── osd-notify.sh             # Quickshell IPC OSD forwarder
│   ├── papirus-folders           # Folder recoloring utility
│   ├── rofi-wifi-menu.sh         # Interactive Wi-Fi selector
│   ├── setup-sddm-login.sh       # Script to install SDDM minimal autologin config
│   ├── spectacle-hypr            # Hyprland wrapper for custom hypr-spectacle builds
│   ├── system-power              # Synchronous power-action wrapper with lifecycle audio cues
│   ├── system-sound              # Centralized PipeWire lifecycle sound manager
│   ├── toggle-input-remapper.sh  # Input-remapper profile toggle
│   ├── wallpaper-carousel        # Quickshell 3D carousel runner
│   ├── wallpaper-picker.sh       # Wallpaper switcher engine (awww + matugen + theme sync)
│   ├── waybar                    # Waybar launch wrapper
│   └── wlogout-icons-sync        # Live recolorer for wlogout power menu icons
├── src/
│   └── wlogout/            # Source code & Makefile for custom arrow-nav wlogout
├── .gitignore
└── README.md
```

---

## Companion Repositories

Custom companion projects maintained separately and intentionally not bundled here:

- **Hyprdeck**: [https://github.com/vtajaros/hyprdeck](https://github.com/vtajaros/hyprdeck) — Hyprland keybind cheat-sheet and system settings suite powering `HksCard` and the settings gear button in `PowerMenuCard`.
- **hypr-spectacle**: [https://github.com/vtajaros/hypr-spectacle](https://github.com/vtajaros/hypr-spectacle) (`hyprland-backend` branch) — Custom KDE Spectacle fork with native Hyprland screenshot, `wf-recorder` screen recording, and OCR support.

---

## Key Keybindings

| Keybinding | Action |
| :--- | :--- |
| `Super + Grave` | Open Kitty Terminal |
| `Super + Space` / `Alt + Space` | Toggle Spotlight Launcher (Walker) |
| `Super + Q` | Open Firefox Browser |
| `Super + W` | Open Dolphin File Manager |
| `Super + Shift + W` | Open 3D Wallpaper Carousel (`wallpaper-carousel`) |
| `Super + E` | Open GNOME Text Editor (`gnome-text-editor`) |
| `Super + R` | Open Antigravity IDE |
| `Super + F2` | Open Obsidian Notes |
| `Super + B` | Open Bluetooth Manager (`blueman-manager`) |
| `Super + Shift + B` | Restart Quickshell Service (`systemctl --user restart quickshell.service`) |
| `Super + V` | Toggle Audio Mixer Card (`quickshell ipc call popups toggle audio`) |
| `Super + Shift + L` | Lock Screen (`hyprlock`) |
| `Super + Shift + P` / `Ctrl + Alt + Del` | Open Custom Power Menu (`wlogout -b 5`) |
| `Print` | Quiet Fullscreen Screenshot to `~/Pictures/Screenshots/` + Clipboard + Toast (`spectacle-hypr -f -b -c -o ...`) |
| `Shift + Print` | Current Monitor Screenshot (`spectacle-hypr -m`) |
| `Alt + Print` | Active Window Screenshot (`spectacle-hypr -a`) |
| `Ctrl + Alt + Print` | Window Under Cursor Screenshot (`spectacle-hypr -u`) |
| `Super + Shift + S` | Region Screenshot (`spectacle-hypr -r`) |
| `Super + Shift + R` | Record Region (`spectacle-hypr -R r`) |
| `Super + Ctrl + R` | Record Full Screen (`spectacle-hypr -R s`) |
| `Super + Alt + R` | Stop Active Screen Recording (`spectacle-hypr --stop-recording`) |
| `Alt + Escape` | Minimize active window to drawer (`special:minimized`) |
| `Super + Escape` | Toggle minimized window drawer |
| `Alt + Tab` | Cycle between windows |
| `Super + C` | Close Active Window |
| `Super + M` | Exit Hyprland Session |

---

## Installed Applications & Packages List

Complete inventory of applications, utilities, and packages used to power this desktop setup.

### 1. Window Manager, Shell, Bar & Lock Screen
- **`hyprland`**: Dynamic tiling Wayland compositor (configured with native `hyprland.lua` & `hyprland.conf`).
- **`hypridle`**: Idle management daemon.
- **`hyprlock`**: GPU-accelerated screen locker for session lock and login.
- **`hyprpaper`**: Wallpaper daemon.
- **`quickshell`**: QML-based desktop shell powering the primary top bar, morphing popup cards, OSD HUD, and 3D wallpaper carousel.
- **`wlogout`**: Custom-built Wayland power menu with unified arrow key navigation and priority focus.
- **`waybar`**: Legacy GTK status bar archive (also exports shared Matugen `colors.css` used by `wlogout`).
- **`sddm` & `sddm-kcm`**: Display manager configured for direct Hyprlock handoff.
- **`dunst`**: Lightweight notification daemon with live Matugen color injection.
- **`walker`** *(AUR)* & **`elephant`** *(AUR: `elephant`, `elephant-desktopapplications`, `elephant-files`, `elephant-calc`, `elephant-clipboard`, `elephant-runner`, `elephant-websearch`, `elephant-providerlist`)*: Instant Spotlight launcher and datasource daemon with live Matugen theming *(replacing `wofi` and `rofi`)*.
- **`awww`**: Animated wallpaper daemon.
- **`xdg-desktop-portal-hyprland` & `xdg-utils`**: Desktop portal integration (screensharing, file pickers).

### 2. Theming, Colors, Icons & Fonts
- **`matugen`**: Material Design 3 dynamic color engine.
- **`python-pywal`**: Palette extraction utility.
- **`pywalfox`** *(installed via `uv tool install pywalfox`)*: Native messaging bridge for live Firefox Matugen theming (`matugen-browser-sync`).
- **`breeze`, `breeze-gtk`, `breeze-icons`, `plasma-integration`**: KDE widget style & Qt6 platform theme (`QT_QPA_PLATFORMTHEME=kde`) enabling dynamic dark theming in Dolphin.
- **`papirus-icon-theme`**: Base icon theme (live-recolored to `Papirus-Dynamic` via `matugen-icons-sync`).
- **`cosmic-icon-theme`**: Modern desktop icon theme.
- **`ttf-jetbrains-mono-nerd`**: Primary UI + monospace font (`JetBrainsMono Nerd Font`) used by Quickshell, Kitty, Walker, GTK (`gtk-font-name`), and Dolphin/KDE apps (`kdeglobals`).
- **`inter-font`**: Clean UI sans-serif font.
- **`ttf-dm-mono-git`**: Alternative clean monospace font.
- **`noto-fonts-cjk` & `noto-fonts-extra`**: Multilingual CJK and extended unicode fonts.
- **`terminus-font`**: Bitmap terminal font.
- **`cava`**: Audio visualizer backend powering the Quickshell stereo waveform (`services/Cava.qml`).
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
- **`wf-recorder`**: Wayland screen recorder used by `hypr-spectacle` for MP4/H.264 capture with PipeWire audio.
- **`snapshot` & `cameractrls`**: Webcam viewer, capture, and V4L2 camera controls.
- **`yt-dlp`**: Command-line media downloader.
- **GStreamer & VLC Codecs**: `gst-plugins-good`, `gst-plugins-bad`, `gst-plugins-ugly`, `gst-libav`, `vlc-plugins-all`, `vlc-plugin-ffmpeg`, `vlc-plugin-x264`, `vlc-plugin-x265`.

### 4. File Management, Storage & Archives
*(Thunar and Nautilus have been removed in favor of Dolphin.)*
- **`dolphin`**: Primary KDE file manager (`Super + W`), themed dynamically via `QT_QPA_PLATFORMTHEME=kde`, `matugen-kde-sync`, and `Papirus-Dynamic`.
- **`polkit-kde-agent` & `udiskie`**: Polkit authentication agent and removable media automounter.
- **`tumbler` & `ffmpegthumbnailer`**: D-Bus thumbnail generator and video thumbnailer.
- **`ark`, `7zip`, `zip`**: Archive compression and extraction tools.
- **Filesystems & Storage**: `gvfs-mtp`, `gvfs-smb`, `samba`, `ntfs-3g`, `ntfsprogs`.

### 5. Terminals, CLI Utilities & Hardware Control
- **`kitty`**: GPU-accelerated terminal with Matugen color auto-reload and `select_all.py` kitten.
- **`konsole`**: KDE terminal emulator.
- **`vim`, `nano`, `gnome-text-editor`**: Command-line and GUI text editors (`Super + E`).
- **`brightnessctl`**: Screen brightness control tool.
- **`spectacle`** *(or `hypr-spectacle` companion repo)*, **`grim`**, **`slurp`**: Screenshot/recording/region capture tools (`plasma-wayland-protocols` & `ninja` for building `hypr-spectacle`).
- **`wl-clipboard`**: Wayland clipboard utilities (`wl-copy`, `wl-paste`).
- **`input-remapper`**: Hardware key and mouse remapping daemon.
- **System CLI Tools**: `fzf`, `jq`, `socat`, `chafa`, `libsixel`, `tree`, `less`, `shellcheck`, `wev`, `wget`, `smartmontools`, `usbutils`, `pacman-contrib`.

### 6. Web, Productivity, Office & Development
- **`firefox`**: Primary web browser (`Super + Q`), dynamically themed from wallpaper colors via `pywalfox` and `matugen-browser-sync`.
- **`brave-bin`** *(AUR)*: Privacy-oriented browser set to **Use GTK** and styled via Matugen GTK3 rules in `.config/gtk-3.0/gtk.css`.
- **`antigravity-ide`** *(AUR)*: Agentic coding IDE (`Super + R`).
- **`code`**: Visual Studio Code (open-source binary).
- **`android-studio`** *(AUR)*: Android development IDE.
- **`obsidian`**: Markdown knowledge base and note-taking (`Super + F2`).
- **`libreoffice-fresh`**: Comprehensive office productivity suite.
- **`hyprkcs-git`** *(AUR)* & **`flatpak`**: Hyprland keybind utility and Flatpak runtime support.
- **Developer Tools**: `git`, `cmake`, `extra-cmake-modules`, `ninja`, `base-devel`, `jdk21-openjdk`, `gradle`, `nodejs`, `npm`, `uv`, `python-pip`, `python-virtualenv`, `python-websockets`.
- **Windows Compatibility**: `wine`, `wine-gecko`, `wine-mono`.

### 7. Communication, Remote & Gaming
- **`discord`**: Voice, video, and text communication.
- **`zoom`** *(AUR)*: Video conferencing (with monochrome tray override in Quickshell).
- **`rustdesk-bin`** *(AUR)*: Remote desktop access client.
- **`steam` & `umu-launcher`**: Digital gaming platform and Proton game launcher.
- **`qbittorrent`**: BitTorrent client.

### 8. Graphics, Accessibility & Speech
- **`gimp`**: Advanced image editor.
- **`pinta`**: Simple drawing and image editing program.
- **`loupe`**: Modern image viewer.
- **`tesseract-data-eng`**: English OCR engine data (with `tesseract` dependency) used by `hypr-spectacle`.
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

## Reproducing on a New PC

1. **Install packages** using the Native Pacman and AUR lists below.
2. **Deploy dotfiles & scripts**: Copy `.config/*` into `~/.config/`, `.local/share/*` into `~/.local/share/`, and `scripts/*` into `~/.local/bin/`, then make scripts executable (`chmod +x ~/.local/bin/*`).
3. **Enable desktop user services**:
   ```bash
   systemctl --user enable --now quickshell.service elephant.service walker.service
   ```
4. **Configure Dolphin as default**:
   ```bash
   xdg-mime default org.kde.dolphin.desktop inode/directory
   ```
   Ensure no hardcoded `ColorScheme=` key remains in `~/.config/dolphinrc` so `matugen-kde-sync` (`kdeglobals`) controls Dolphin's palette.
5. **Set Dolphin / KDE fonts to JetBrains Mono** (kept intact by `matugen-kde-sync`):
   ```bash
   F="JetBrainsMono Nerd Font"
   for k in font fixed menuFont; do kwriteconfig6 --file kdeglobals --group General --key $k "$F,10,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"; done
   kwriteconfig6 --file kdeglobals --group General --key toolBarFont "$F,9,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
   kwriteconfig6 --file kdeglobals --group General --key smallestReadableFont "$F,8,-1,5,400,0,0,0,0,0,0,0,0,0,0,1"
   ```
6. **Install Companion Repositories**:
   - Install **Hyprdeck** (`https://github.com/vtajaros/hyprdeck`).
   - Build **hypr-spectacle** (`https://github.com/vtajaros/hypr-spectacle`, `hyprland-backend` branch) and ensure `SPECTACLE_HYPR_BIN` in `~/.local/bin/spectacle-hypr` points to your compiled `spectacle` binary.
7. **Enable Dynamic Browser Theming**:
   - **Firefox**: Run `uv tool install pywalfox && pywalfox install`, then install the **Pywalfox** Firefox extension.
   - **Brave**: Open **Settings → Appearance → Theme** and select **Use GTK** (do not choose *Use Qt* on Wayland).
8. **Generate Initial Theme**: Run `~/.local/bin/wallpaper-picker.sh --restore` (or press `Super + Shift + W`) to generate Matugen palettes, `Papirus-Dynamic`, `MatugenDark.colors`, Walker `colors.css`, and Pywalfox colors.

---

## Troubleshooting & Performance Notes

- **Slow GTK4 / libadwaita app startup (Text Editor, Loupe)**: Usually caused by the icon theme. Keep `Papirus-Dynamic`'s `Inherits=` chain short (`Papirus-Dark,hicolor`) and rebuild its cache with `gtk-update-icon-cache -f ~/.local/share/icons/Papirus-Dynamic`. Compare with `strace -f -tt` or by temporarily launching with Adwaita icons.
- **Stale album art for Spotify Web**: Handled automatically by `fetch-album-art.py`; restart Quickshell (`Super + Shift + B`) if the card still shows an old cover.
- **Blurry `hypr-spectacle` toolbar text on fractional scaling (1.25x)**: Fixed upstream in the `hyprland-backend` branch (offscreen layers only during fades + DPR-rounded positions).
- **Small Discord text on fractional scaling**: Discord runs under XWayland with `force_zero_scaling = true`; adjust Discord's own zoom/font size in its Appearance settings.

---

### Quick Copy: Native Pacman Packages
```text
7zip alsa-firmware alsa-utils ark audacity awww base base-devel blueman bluez-utils breeze breeze-gtk breeze-icons brightnessctl btop cameractrls cava chafa cmake cmatrix code cosmic-icon-theme discord dolphin dunst efibootmgr espeak-ng extra-cmake-modules fastfetch ffmpegthumbnailer firefox flatpak fzf gimp git gnome-text-editor gradle grim gst-libav gst-plugins-bad gst-plugins-good gst-plugins-ugly gvfs-mtp gvfs-smb htop hypridle hyprland hyprlock hyprpaper intel-media-driver intel-ucode inter-font jdk21-openjdk jq kitty konsole less libreoffice-fresh libsixel libva-intel-driver linux linux-firmware linux-lts loupe matugen mkinitcpio mpv nano network-manager-applet networkmanager ninja nodejs noto-fonts-cjk noto-fonts-extra npm ntfs-3g ntfsprogs obs-studio obsidian pacman-contrib pamixer papirus-icon-theme pavucontrol pinta pipewire-alsa plasma-browser-integration plasma-integration plasma-wayland-protocols polkit-kde-agent python-pip python-virtualenv python-websockets qbittorrent qt5-x11extras qt5ct qt6-wayland qt6ct quickshell rtkit samba shellcheck slurp smartmontools snapshot sof-firmware spectacle speech-dispatcher steam sudo terminus-font tesseract-data-eng tree ttf-jetbrains-mono-nerd tumbler udiskie umu-launcher usbutils uv vim vlc-plugin-ffmpeg vlc-plugin-x264 vlc-plugin-x265 vulkan-headers vulkan-intel waybar wev wf-recorder wget wine wine-gecko wine-mono wl-clipboard wpa_supplicant xdg-desktop-portal-hyprland xdg-utils yt-dlp zip zram-generator
```

### Quick Copy: AUR Packages (Yay)
```text
android-studio antigravity-ide brave-bin elephant elephant-calc elephant-clipboard elephant-desktopapplications elephant-files elephant-providerlist elephant-runner elephant-websearch hyprkcs-git input-remapper mbrola mbrola-voices-us1 piper-tts-bin python-pywal rustdesk-bin ttf-dm-mono-git tty-clock walker yay-bin zoom
```
