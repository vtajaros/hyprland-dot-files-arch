#!/usr/bin/env bash
# =============================================================================
# KDE-Style On-Screen Display (OSD) Indicator (~/.local/bin/osd-notify.sh)
# Uses wpctl, brightnessctl, and dunstify with x-dunst-stack-tag:osd
# =============================================================================

ACTION="${1:-}"
STEP="${2:-5}"

send_vol_osd() {
    local sock="/tmp/waybar-volume-popup.sock"
    if [ -S "$sock" ]; then
        if echo "UPDATE" | socat - UNIX-CONNECT:"$sock" 2>/dev/null; then
            return
        fi
    fi
    /home/delata/.config/waybar/scripts/volume-popup.py --osd >/dev/null 2>&1 &
}

send_toggle_osd() {
    /home/delata/.config/waybar/scripts/toggle-popup.py "$1" >/dev/null 2>&1 &
}

send_bri_osd() {
    local sock="/tmp/waybar-brightness-popup.sock"
    if [ -S "$sock" ]; then
        if echo "UPDATE" | socat - UNIX-CONNECT:"$sock" 2>/dev/null; then
            return
        fi
    fi
    /home/delata/.config/waybar/scripts/brightness-popup.py --osd >/dev/null 2>&1 &
}

case "$ACTION" in
    vol_up)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ 0
        wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ "${STEP}%+"
        send_vol_osd
        ;;
    vol_down)
        wpctl set-volume @DEFAULT_AUDIO_SINK@ "${STEP}%-"
        send_vol_osd
        ;;
    vol_mute)
        wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
        send_vol_osd
        ;;
    mic_mute)
        send_toggle_osd mic
        ;;
    airplane_toggle)
        send_toggle_osd airplane
        ;;
    touchpad_toggle)
        send_toggle_osd touchpad
        ;;
    screen_toggle)
        send_toggle_osd screen
        ;;
    bri_up)
        brightnessctl set "+${STEP}%" >/dev/null
        send_bri_osd
        ;;
    bri_down)
        brightnessctl set "${STEP}%-" >/dev/null
        send_bri_osd
        ;;
    *)
        echo "Usage: $0 {vol_up|vol_down|vol_mute|mic_mute|airplane_toggle|touchpad_toggle|screen_toggle|bri_up|bri_down} [step]" >&2
        exit 1
        ;;
esac
