# Arch Linux Hyprland Dotfiles

A sleek, cohesive desktop environment on Arch Linux featuring Hyprland, Waybar, Matugen dynamic theming, Thunar with GTK3/GTK4 accent styling, and custom interactive popups.

---

## Highlights

- **Window Manager**: [Hyprland](https://hyprland.org/) (configured via `hyprland.conf` and `hyprland.lua`).
- **Status Bar**: [Waybar](https://github.com/Alexays/Waybar) with dynamic Matugen accent colors, compact MPRIS media capsule, and interactive GTK3 popups for Calendar, Wi-Fi, and Media.
- **Lock & Login Screen**: [Hyprlock](https://wiki.hyprland.org/Hypr-Ecosystem/hyprlock/) used for both session locking and minimal initial login (with dynamic accent input field, live blurred wallpaper, and large clock).
- **Display Manager**: SDDM configured for minimal direct handoff to Hyprlock, removing bulky greeter themes.
- **Dynamic Theming**: [Matugen](https://github.com/InioX/matugen) extracting palette tokens from wallpaper directly to Waybar, Kitty, Dunst, Rofi, Hyprlock, and GTK3/4.
- **File Manager**: [Thunar](https://docs.xfce.org/xfce/thunar/start) with dark monochrome Papirus folders and dynamic `@accent` selection highlights.
- **Dynamic Icons**: `matugen-icons-sync` automatically recolors `Papirus-Dynamic` folder and mimetype icons to match the current wallpaper accent without root/sudo.
- **Application Launchers**: Rofi and Wofi with wallpaper accent theming.
- **Terminal**: Kitty with Matugen color scheme integration.

---

## Directory Structure

```text
.
├── .config/
│   ├── gtk-3.0/          # GTK3 configuration & custom Thunar accent styles
│   ├── gtk-4.0/          # GTK4 configuration & dark theme preference
│   ├── hypr/             # Hyprland (conf & lua), Hypridle, Hyprlock
│   ├── kitty/            # Kitty terminal configuration & current theme
│   ├── matugen/          # Matugen templates & color extraction settings
│   ├── rofi/             # Rofi menus (wallpaper switcher, Wi-Fi)
│   ├── waybar/           # Waybar layout (config.jsonc), style.css & popup scripts
│   └── wofi/             # Wofi launcher configuration & stylesheet
├── etc/
│   └── sddm.conf.d/      # SDDM minimal direct handoff configuration
├── scripts/
│   ├── matugen-icons-sync        # Live SVG recolorer for Papirus-Dynamic
│   ├── wallpaper-picker.sh       # Rofi wallpaper gallery + dynamic theme trigger
│   ├── setup-sddm-login.sh       # Script to install SDDM minimal autologin config
│   ├── papirus-folders           # Folder recoloring utility
│   ├── link-papirus-dark-folders.sh
│   ├── osd-notify.sh             # On-screen notifications for volume/brightness
│   ├── rofi-wifi-menu.sh         # Interactive Wi-Fi selector
│   ├── toggle-input-remapper.sh
│   └── waybar                    # Waybar launch wrapper
├── .gitignore
└── README.md
```

---

## Key Keybindings

| Keybinding | Action |
| :--- | :--- |
| `Super + W` | Open Thunar File Manager |
| `Super + Shift + W` | Open Wallpaper Gallery Picker (`wallpaper-picker.sh`) |
| `Super + Q` | Open Firefox |
| `Super + Return` | Open Kitty Terminal |
| `Super + Space` | Open Application Menu (Wofi) |
| `Super + E` | Open Kate Text Editor |
| `Super + R` | Open Antigravity IDE |
| `Super + B` | Open Bluetooth Manager |
| `Super + Shift + B` | Restart Waybar |
| `Super + C` | Close Active Window |
| `Super + M` | Exit Hyprland Session |
