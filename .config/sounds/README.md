# Minimalist System Lifecycle Sound Effects

Subtle, lightweight audio feedback for Hyprland system lifecycle events using native PipeWire (`pw-play`) with automatic `paplay`/`mpv` fallbacks.

## Files & Layout

- `~/.config/sounds/sounds.conf` — User configuration (master toggle, volume, player, per-event toggles, and file paths)
- `~/.config/sounds/system/` — 48 kHz 16-bit stereo PCM WAV assets:
  - `startup.wav` (~1.15s) — Warm rising Dmaj9 chord bloom
  - `login.wav` (~0.74s) — Subtle two-tone confirmation on initial session unlock
  - `logout.wav` (~0.79s) — Soft descending two-tone disconnect
  - `shutdown.wav` (~1.17s) — Grounding three-note descending cadence
  - `restart.wav` (~0.99s) — Recognizable dip-and-lift transition
- `~/.config/sounds/generate-system-sounds.py` — Pure-Python stdlib synthesizer to regenerate original WAV assets
- `~/.local/bin/system-sound` — Centralized playback & session-readiness manager
- `~/.local/bin/system-power` — Synchronous power-action wrapper for logout, reboot, and poweroff

## Installation & Integration

1. Ensure scripts and assets are in place and executable:
   ```bash
   chmod +x ~/.local/bin/system-sound ~/.local/bin/system-power ~/.config/sounds/generate-system-sounds.py
   ```
2. **Hyprland Startup & Boot Login** (`~/.config/hypr/hyprland.lua` & `hyprland.conf`):
   - `system-sound startup` runs at `hyprland.start`, waits for PipeWire's default audio sink and `quickshell.service` to become active, and plays once per `HYPRLAND_INSTANCE_SIGNATURE`.
   - `system-sound login-lock` wraps the initial boot `hyprlock` screen and plays `login.wav` once when the user unlocks into the desktop. Subsequent manual or idle locks still call `hyprlock` directly.
3. **Power Menus**:
   - **Quickshell Bar Power Menu** (`~/.config/quickshell/windows/PowerMenuCard.qml`) and **`wlogout`** (`~/.config/wlogout/layout`) invoke `system-power <logout|reboot|poweroff>`, which plays the corresponding cue synchronously to completion before executing `hyprctl dispatch exit`, `systemctl reboot`, or `systemctl poweroff`.

## Configuration (`~/.config/sounds/sounds.conf`)

| Variable | Default | Description |
| :--- | :--- | :--- |
| `SOUNDS_ENABLED` | `"true"` | Master enable/disable (`"true"` or `"false"`) |
| `SOUND_VOLUME` | `"0.55"` | Playback volume scalar (`0.0` to `1.0`) |
| `SOUND_PLAYER` | `"auto"` | `"auto"`, `"pw-play"`, `"paplay"`, or `"mpv"` |
| `ENABLE_STARTUP` | `"true"` | Toggle startup sound |
| `ENABLE_LOGIN` | `"true"` | Toggle initial login sound |
| `ENABLE_LOGOUT` | `"true"` | Toggle logout sound |
| `ENABLE_SHUTDOWN` | `"true"` | Toggle shutdown sound |
| `ENABLE_RESTART` | `"true"` | Toggle restart sound |
| `SOUND_<EVENT>` | `~/.config/sounds/system/<event>.wav` | Custom WAV/OGG file path |

## Verification & CLI

```bash
# Inspect resolved config, backend, default sink, and asset status
system-sound status

# Audition one or all events
system-sound test
system-sound test shutdown

# Safely verify power-menu playback + completion without powering off
system-power --dry-run logout
system-power --dry-run reboot
system-power --dry-run poweroff
```

## Troubleshooting

- **No sound plays**: Run `system-sound status` and verify `pipewire.service`, `pipewire-pulse.service`, and `wireplumber.service` are running (`systemctl --user status pipewire wireplumber`). Check that `Default sink` is `ready` and not muted (`wpctl get-volume @DEFAULT_AUDIO_SINK@`).
- **Missing or custom sound file**: Missing/unreadable files log a warning to stderr and never block startup, login, logout, reboot, or shutdown. Replace any `.wav` path in `~/.config/sounds/sounds.conf` or regenerate defaults with `~/.config/sounds/generate-system-sounds.py`.
- **Clipped start on Bluetooth speakers**: Each generated WAV includes 40ms of leading silence so idle Bluetooth/ALSA sinks wake cleanly, plus 150ms of trailing silence so PipeWire drains its buffer before exit.
- **Startup replays or doesn't play**: `system-sound startup` guards per `HYPRLAND_INSTANCE_SIGNATURE` in `$XDG_RUNTIME_DIR/system-sound-startup-*.stamp`, so `hyprctl reload` will not replay it. Remove that stamp only when intentionally testing in a live session.
- **Temporarily mute all cues**: Set `SOUNDS_ENABLED="false"` in `~/.config/sounds/sounds.conf` (or `SOUND_VOLUME="0.0"`).
