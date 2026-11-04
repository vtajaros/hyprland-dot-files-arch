#!/usr/bin/env bash
# =============================================================================
# Interactive Wi-Fi Discovery Menu
# Triggered from Waybar network pill
# =============================================================================
set -u

# 1. Toggle check: if already running (wifi-popup or rofi), kill it and exit cleanly
if pgrep -f "wifi-popup.py" >/dev/null 2>&1; then
    pkill -f "wifi-popup.py"
    exit 0
fi
if pgrep -x rofi >/dev/null 2>&1; then
    pkill -x rofi
    exit 0
fi

# 2. Option A (Preferred): PyGObject GTK3 popup matching calendar & mpris popups
WIFI_POPUP="$HOME/.config/waybar/scripts/wifi-popup.py"
if [ "${1:-}" != "--rofi" ] && [ -f "$WIFI_POPUP" ]; then
    exec python3 "$WIFI_POPUP" "$@"
fi

# -----------------------------------------------------------------------------
# Rofi Fallback Mode (with tight 8px vertical offset below Waybar)
# -----------------------------------------------------------------------------
THEME="$HOME/.config/rofi/wifi.rasi"
ROFI_POS=(
    -location 3
    -yoffset 8
    -xoffset -14
)
ROFI_WIN_THEME="window { location: northeast; anchor: northeast; x-offset: -14px; y-offset: 8px; width: 340px; }"
RESCAN_LABEL="  Rescan Networks"

# Ensure Wi-Fi is enabled
wifi_status=$(nmcli -t -f WIFI general 2>/dev/null)
if [ "$wifi_status" = "disabled" ]; then
    dunstify -u critical "Network" "Wi-Fi is currently disabled. Enable Wi-Fi to scan networks."
    exit 1
fi

# Query cached nearby broadcasted networks instantly (no blocking rescan)
RAW_SCAN=$(nmcli -t -c no --fields "SECURITY,SSID,BARS" device wifi list --rescan no 2>/dev/null)

if [ -z "$RAW_SCAN" ]; then
    nmcli dev wifi rescan >/dev/null 2>&1 &
    dunstify -u normal "Network" "Scanning for Wi-Fi networks in background…"
    exit 0
fi

declare -A SEEN
declare -a PARSED_SSID
declare -a PARSED_BARS
declare -a PARSED_SEC

while IFS= read -r line; do
    [ -z "$line" ] && continue

    sec="${line%%:*}"
    rest="${line#*:}"
    bars="${rest##*:}"
    ssid="${rest%:*}"
    ssid="${ssid//\\:/:}"

    if [ -z "$ssid" ] || [ "$ssid" = "--" ]; then
        continue
    fi

    if [[ -n "${SEEN["$ssid"]:-}" ]]; then
        continue
    fi
    SEEN["$ssid"]=1

    [ -z "$sec" ] && sec="Open"

    PARSED_SSID+=("$ssid")
    PARSED_BARS+=("$bars")
    PARSED_SEC+=("$sec")
done <<< "$RAW_SCAN"

if [ ${#PARSED_SSID[@]} -eq 0 ]; then
    nmcli dev wifi rescan >/dev/null 2>&1 &
    dunstify -u normal "Network" "No Wi-Fi networks found. Scanning in background…"
    exit 0
fi

max_len=16
for s in "${PARSED_SSID[@]}"; do
    (( ${#s} > max_len )) && max_len=${#s}
done

declare -a DISPLAY_ENTRIES
declare -A ENTRY_TO_SSID
declare -A ENTRY_TO_SEC

for i in "${!PARSED_SSID[@]}"; do
    s="${PARSED_SSID[$i]}"
    b="${PARSED_BARS[$i]}"
    sec="${PARSED_SEC[$i]}"

    formatted=$(printf "  %-*s    %-4s  %s" "$max_len" "$s" "$b" "$sec")
    DISPLAY_ENTRIES+=("$formatted")
    ENTRY_TO_SSID["$formatted"]="$s"
    ENTRY_TO_SEC["$formatted"]="$sec"
done

DISPLAY_ENTRIES+=("$RESCAN_LABEL")

CHOSEN_ENTRY=$(printf '%s\n' "${DISPLAY_ENTRIES[@]}" | rofi -dmenu -i -p "󰤨  Wi-Fi" \
    "${ROFI_POS[@]}" \
    -theme "$THEME" \
    -theme-str "$ROFI_WIN_THEME")

[ -z "$CHOSEN_ENTRY" ] && exit 0

if [ "$CHOSEN_ENTRY" = "$RESCAN_LABEL" ] || [ "$(echo "$CHOSEN_ENTRY" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')" = "Rescan Networks" ]; then
    dunstify -u low -t 2000 "Network" "Rescanning Wi-Fi networks…"
    nmcli dev wifi rescan >/dev/null 2>&1 &
    sleep 2
    exec "$0"
fi

CHOSEN_SSID="${ENTRY_TO_SSID["$CHOSEN_ENTRY"]:-}"
CHOSEN_SEC="${ENTRY_TO_SEC["$CHOSEN_ENTRY"]:-}"

if [ -z "$CHOSEN_SSID" ]; then
    CHOSEN_SSID="$(echo "$CHOSEN_ENTRY" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//')"
    CHOSEN_SEC="WPA2"
fi

[ -z "$CHOSEN_SSID" ] && exit 0

if nmcli -t -f NAME connection show | grep -Fxq -- "$CHOSEN_SSID"; then
    if output=$(nmcli dev wifi connect "$CHOSEN_SSID" 2>&1); then
        dunstify -u normal "Network" "Connected to $CHOSEN_SSID"
    else
        dunstify -u critical "Network" "Failed to connect to $CHOSEN_SSID: $output"
    fi
else
    if [ "$CHOSEN_SEC" != "Open" ] && [ "$CHOSEN_SEC" != "--" ] && [ -n "$CHOSEN_SEC" ]; then
        PASSWORD=$(rofi -dmenu -password -p "Enter Password" \
            "${ROFI_POS[@]}" \
            -theme "$THEME" \
            -theme-str "$ROFI_WIN_THEME mainbox { children: [ inputbar ]; } entry { placeholder: \"Password…\"; }")

        [ -z "$PASSWORD" ] && exit 0

        if output=$(nmcli dev wifi connect "$CHOSEN_SSID" password "$PASSWORD" 2>&1); then
            dunstify -u normal "Network" "Connected to $CHOSEN_SSID"
        else
            dunstify -u critical "Network" "Failed to connect to $CHOSEN_SSID: $output"
        fi
    else
        if output=$(nmcli dev wifi connect "$CHOSEN_SSID" 2>&1); then
            dunstify -u normal "Network" "Connected to $CHOSEN_SSID"
        else
            dunstify -u critical "Network" "Failed to connect to $CHOSEN_SSID: $output"
        fi
    fi
fi
