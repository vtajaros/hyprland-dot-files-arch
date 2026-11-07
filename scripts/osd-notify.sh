#!/usr/bin/env bash
# =============================================================================
# Quickshell Native OSD Bridge (~/.local/bin/osd-notify.sh)
# Forwards legacy osd-notify.sh calls directly to Quickshell's in-process OSD IPC
# =============================================================================

ACTION="${1:-}"
STEP="${2:-5}"

case "$ACTION" in
    vol_up)
        exec quickshell ipc call osd volumeUp "$STEP"
        ;;
    vol_down)
        exec quickshell ipc call osd volumeDown "$STEP"
        ;;
    vol_mute)
        exec quickshell ipc call osd toggleMute
        ;;
    mic_mute)
        exec quickshell ipc call osd micMute
        ;;
    airplane_toggle)
        exec quickshell ipc call osd toggle airplane
        ;;
    touchpad_toggle)
        exec quickshell ipc call osd toggle touchpad
        ;;
    screen_toggle)
        exec quickshell ipc call osd toggle screen
        ;;
    bri_up)
        exec quickshell ipc call osd brightnessUp "$STEP"
        ;;
    bri_down)
        exec quickshell ipc call osd brightnessDown "$STEP"
        ;;
    *)
        echo "Usage: $0 {vol_up|vol_down|vol_mute|mic_mute|airplane_toggle|touchpad_toggle|screen_toggle|bri_up|bri_down} [step]" >&2
        exit 1
        ;;
esac
