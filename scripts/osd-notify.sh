#!/usr/bin/env bash
# =============================================================================
# KDE-Style On-Screen Display (OSD) Indicator (~/.local/bin/osd-notify.sh)
# Uses wpctl, brightnessctl, and dunstify with x-dunst-stack-tag:osd
# =============================================================================

ACTION="${1:-}"
STEP="${2:-5}"

send_vol_osd() {
    local raw vol muted icon
    raw="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"
    vol="$(awk '{printf "%d", $2 * 100}' <<<"$raw")"
    if grep -q "\[MUTED\]" <<<"$raw"; then
        dunstify -a "osd" -u normal -h string:x-dunst-stack-tag:osd -h int:value:0 -t 1500 "󰝟  Muted (${vol}%)"
        return
    fi

    if (( vol < 34 )); then
        icon="󰕿"
    elif (( vol < 67 )); then
        icon="󰖀"
    else
        icon="󰕾"
    fi
    dunstify -a "osd" -u normal -h string:x-dunst-stack-tag:osd -h int:value:"${vol}" -t 1500 "${icon}  Volume: ${vol}%"
}

send_mic_osd() {
    local raw vol
    raw="$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null)"
    vol="$(awk '{printf "%d", $2 * 100}' <<<"$raw")"
    if grep -q "\[MUTED\]" <<<"$raw"; then
        dunstify -a "osd" -u normal -h string:x-dunst-stack-tag:osd -h int:value:0 -t 1500 "󰍭  Mic Muted"
    else
        dunstify -a "osd" -u normal -h string:x-dunst-stack-tag:osd -h int:value:"${vol}" -t 1500 "󰍬  Mic Active (${vol}%)"
    fi
}

send_bri_osd() {
    local cur max bri icon
    cur="$(brightnessctl get 2>/dev/null)"
    max="$(brightnessctl max 2>/dev/null)"
    if [[ -n "$cur" && -n "$max" && "$max" -gt 0 ]]; then
        bri=$(( (cur * 100 + max / 2) / max ))
    else
        bri=50
    fi

    if (( bri < 34 )); then
        icon="󰃞"
    elif (( bri < 67 )); then
        icon="󰃟"
    else
        icon="󰃠"
    fi
    dunstify -a "osd" -u normal -h string:x-dunst-stack-tag:osd -h int:value:"${bri}" -t 1500 "${icon}  Brightness: ${bri}%"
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
        wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle
        send_mic_osd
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
        echo "Usage: $0 {vol_up|vol_down|vol_mute|mic_mute|bri_up|bri_down} [step]" >&2
        exit 1
        ;;
esac
