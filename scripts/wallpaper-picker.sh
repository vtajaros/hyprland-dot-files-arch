#!/usr/bin/env bash
# Wallpaper picker + dynamic theming (awww / rofi / matugen)
#   wallpaper-picker.sh            open the rofi thumbnail grid and apply the selection
#   wallpaper-picker.sh --apply F  apply wallpaper F (animated) and regenerate theme
#   wallpaper-picker.sh --restore  re-apply the saved wallpaper instantly (used at login)
set -u

WALL_DIR="/mnt/BEWD/wallpaper bg/goated"
WALL_DIR_CFG="$HOME/.config/hyprdeck/wallpaper-dir"
if [ -f "$WALL_DIR_CFG" ]; then
    _cfg_dir="$(head -n1 "$WALL_DIR_CFG" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
    [ -n "$_cfg_dir" ] && WALL_DIR="$_cfg_dir"
fi
DEFAULT_WALL="$WALL_DIR/wallhaven-9o2m18.png"
STATE="$HOME/.cache/current_wallpaper"
STATE_PATH="$HOME/.cache/current_wallpaper_path"
THUMB_DIR="$HOME/.cache/wallpaper-thumbs"
ENV_FILE="$HOME/.cache/matugen/hypr-colors.env"
DEFAULTS="$HOME/.config/matugen/defaults/colors.css"
REQ_FILE="$HOME/.cache/wallpaper-apply.req"
AWWW_LOCK="$HOME/.cache/wallpaper-awww.lock"
THEME_LOCK="$HOME/.cache/wallpaper-theme.lock"
WALLFX_GEN="$HOME/.config/quickshell/scripts/wallpaper-fx-gen"
WALLFX_CFG="$HOME/.config/quickshell/data/wallpaper-fx-settings.json"

is_stale() {
    [ "$(cat "$REQ_FILE" 2>/dev/null || true)" != "$1" ]
}

ensure_daemon() {
    pgrep -x awww-daemon >/dev/null || { setsid awww-daemon >/dev/null 2>&1 & }
    for _ in $(seq 1 30); do
        awww query >/dev/null 2>&1 && return 0
        sleep 0.1
    done
    return 1
}

# Reject palettes whose background is bright (keeps bars/notifications dark & readable)
palette_ok() {
    python3 - "$HOME/.config/quickshell/theme/colors.json" <<'EOF'
import json, sys
c = json.load(open(sys.argv[1]))
def lum(h):
    r, g, b = [int(h[i:i+2], 16) / 255 for i in (1, 3, 5)]
    f = lambda c: c / 12.92 if c <= 0.03928 else ((c + 0.055) / 1.055) ** 2.4
    return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
ratio = lambda a, b: (max(lum(a), lum(b)) + 0.05) / (min(lum(a), lum(b)) + 0.05)
ok = lum(c["bg"]) < 0.05 and ratio(c["fg"], c["bg"]) >= 7 and ratio(c["accent"], c["bg"]) >= 4.5
sys.exit(0 if ok else 1)
EOF
}

use_defaults() {
    mkdir -p "$HOME/.config/quickshell/theme"
    cp "$HOME/.config/matugen/defaults/quickshell-colors.json" "$HOME/.config/quickshell/theme/colors.json" 2>/dev/null || true
    mkdir -p "$HOME/.config/walker/themes/matugen"
    cp "$DEFAULTS" "$HOME/.config/walker/themes/matugen/colors.css"
    mkdir -p "$HOME/.cache/matugen"
    cp "$DEFAULTS" "$HOME/.cache/matugen/gtk-colors.css"
    cat > "$ENV_FILE" <<'EOF'
BG=121619
SURFACE=1b2126
ELEVATED=2b3238
FG=e0dacc
MUTED=9c988e
ACCENT=c4bca6
SECONDARY=85867c
EOF
    cat > "$HOME/.config/hypr/hyprlock-colors.conf" <<'EOF'
# Generated fallback defaults
$background = rgb(121619)
$foreground = rgb(e0dacc)
$accent = rgb(c4bca6)
$secondary = rgb(85867c)
$surface = rgb(1b2126)
$elevated = rgb(2b3238)
$muted = rgb(9c988e)
$background_rgba = rgba(121619ff)
$foreground_rgba = rgba(e0daccff)
$accent_rgba = rgba(c4bca6ee)
$secondary_rgba = rgba(85867cee)
EOF
    cat > "$HOME/.config/hypr/theme-colors.lua" <<'EOF'
-- Generated fallback defaults (Parchment & Sage)
return {
    active_border = { "rgba(c4bca6ee)", "rgba(85867cee)" },
    inactive_border = "rgba(2b3238aa)",
    accent = "#c4bca6",
    secondary = "#85867c",
    surface = "#1b2126",
    elevated = "#2b3238",
    background = "#121619",
    foreground = "#e0dacc",
}
EOF
    cat > "$HOME/.config/hypr/theme-colors.conf" <<'EOF'
# Generated fallback defaults (Parchment & Sage)
$col_active_border = rgba(c4bca6ee) rgba(85867cee) 45deg
$col_inactive_border = rgba(2b3238aa)
EOF
    cat > "$HOME/.config/kitty/current-theme.conf" <<'EOF'
# Generated fallback defaults (Parchment & Sage)
foreground            #e0dacc
background            #121619
selection_foreground  #161618
selection_background  #c4bca6
cursor                #c4bca6
cursor_text_color     #161618
url_color             #c4bca6

active_border_color     #c4bca6
inactive_border_color   #2b3238
active_tab_foreground   #161618
active_tab_background   #c4bca6
inactive_tab_foreground #9c988e
inactive_tab_background #1b2126
tab_bar_background      #121619

# Black
color0   #121619
color8   #3a4046
# Red
color1   #d2646d
color9   #e07a82
# Green
color2   #85867c
color10  #9c988e
# Yellow
color3   #c4bca6
color11  #d5c5a0
# Blue
color4   #c4bca6
color12  #b5ad98
# Magenta
color5   #a89984
color13  #cfc5b4
# Cyan
color6   #c4bca6
color14  #85867c
# White
color7   #9c988e
color15  #e0dacc
EOF
}

apply_borders() {
    # shellcheck disable=SC1090
    . "$ENV_FILE"
    cat > "$HOME/.config/hypr/theme-colors.lua" <<EOF
return {
    active_border = { "rgba(${ACCENT}ee)", "rgba(${SECONDARY}ee)" },
    inactive_border = "rgba(${ELEVATED}aa)",
    accent = "#${ACCENT}",
    secondary = "#${SECONDARY}",
    surface = "#${SURFACE}",
    elevated = "#${ELEVATED}",
    background = "#${BG}",
    foreground = "#${FG}",
}
EOF
    cat > "$HOME/.config/hypr/theme-colors.conf" <<EOF
\$col_active_border = rgba(${ACCENT}ee) rgba(${SECONDARY}ee) 45deg
\$col_inactive_border = rgba(${ELEVATED}aa)
EOF
    local lua="hl.config({ general = { col = { active_border = { colors = { \"rgba(${ACCENT}ee)\", \"rgba(${SECONDARY}ee)\" }, angle = 45 }, inactive_border = \"rgba(${ELEVATED}aa)\" } } })"
    hyprctl eval "$lua" >/dev/null 2>&1 \
        || { hyprctl keyword general:col.active_border "rgba(${ACCENT}ee) rgba(${SECONDARY}ee) 45deg" >/dev/null 2>&1
             hyprctl keyword general:col.inactive_border "rgba(${ELEVATED}aa)" >/dev/null 2>&1; }
}

apply() {
    local img="$1" mode="${2:-animated}"
    [ -f "$img" ] || { echo "No such file: $img" >&2; exit 1; }
    ensure_daemon || { echo "awww-daemon not responding" >&2; exit 1; }

    # Claim latest request token atomically before any work so rapid switches supersede older runs
    local req_id="$$-$(date +%s%N)"
    mkdir -p "$(dirname "$REQ_FILE")"
    printf '%s\n' "$req_id" > "${REQ_FILE}.tmp.$$" && mv -f "${REQ_FILE}.tmp.$$" "$REQ_FILE"

    local awww_rc=0
    (
        flock 8
        is_stale "$req_id" && exit 10

        # Capture the currently displayed wallpaper before updating state symlinks
        local old_img=""
        old_img="$(awww query 2>/dev/null | sed -n 's/.*currently displaying: image: //p' | head -n1)"
        if [ -z "$old_img" ] && [ -L "$STATE" ]; then
            old_img="$(readlink -f "$STATE" 2>/dev/null || true)"
        fi

        # Update state symlink and inotify-watched path immediately so live previews react right away
        ln -sfn "$img" "$STATE"
        printf '%s\n' "$img" > "$STATE_PATH"

        if [ "$mode" = "instant" ]; then
            awww img "$img" --transition-type none
        else
            local fx_enabled=1 fx_mode="auto" fx_density=9 fx_sub=1 fx_timeout=1200
            if [ -f "$WALLFX_CFG" ]; then
                read -r fx_enabled fx_mode fx_density fx_sub fx_timeout < <(
                    python3 - "$WALLFX_CFG" <<'PYEOF' 2>/dev/null || echo "1 auto 9 1 1200"
import json, sys
try:
    d = json.load(open(sys.argv[1]))
    en = 1 if d.get("enabled", True) else 0
    md = d.get("transitionMode", "auto")
    if md not in ("auto", "colony", "outline", "random"): md = "auto"
    dn = max(3, min(24, int(d.get("colonyDensity", 9))))
    sb = 1 if d.get("subjectExtractionEnabled", True) else 0
    tm = max(0, min(5000, int(d.get("subjectTimeoutMs", 1200))))
    print(f"{en} {md} {dn} {sb} {tm}")
except Exception:
    print("1 auto 9 1 1200")
PYEOF
                )
            fi

            local wallfx_ok=0
            if [ "$fx_enabled" -eq 1 ] && [ -x "$WALLFX_GEN" ] && [ -n "$old_img" ] && [ -f "$old_img" ]; then
                local sel_args=("$img" "--mode" "$fx_mode" "--density" "$fx_density" "--timeout-ms" "$fx_timeout")
                [ "$fx_sub" -eq 0 ] && sel_args=("$img" "--mode" "colony" "--density" "$fx_density")
                [ "$fx_timeout" -eq 0 ] && sel_args+=("--no-block")

                local sel_out="" wfx_kind="" wfx_field="" wfx_line=""
                if [ "$fx_sub" -eq 0 ]; then
                    sel_out="$(WALLFX_NO_SEGMENTATION=1 "$WALLFX_GEN" select "${sel_args[@]}" 2>/dev/null || true)"
                else
                    sel_out="$("$WALLFX_GEN" select "${sel_args[@]}" 2>/dev/null || true)"
                fi
                read -r wfx_kind wfx_field wfx_line <<<"$sel_out"

                is_stale "$req_id" && exit 10

                if [ -n "$wfx_kind" ] && [ -f "$wfx_field" ] && [ -f "${wfx_line:-$wfx_field}" ]; then
                    local ipc_res=""
                    ipc_res="$(qs ipc call wallfx play "$old_img" "$img" "$wfx_kind" "$wfx_field" "${wfx_line:-$wfx_field}" 2>/dev/null || true)"
                    if [ "$ipc_res" = "ok" ]; then
                        wallfx_ok=1
                    fi
                fi
            fi

            if [ "$wallfx_ok" -eq 0 ]; then
                is_stale "$req_id" && exit 10
                awww img "$img" --transition-type fade --transition-duration 0.5
            fi

            if [ "$fx_sub" -eq 1 ] && [ -x "$WALLFX_GEN" ]; then
                nice -n 15 "$WALLFX_GEN" warm "$WALL_DIR" >/dev/null 2>&1 8>&- &
            fi
        fi
    ) 8>"$AWWW_LOCK" || awww_rc=$?

    if [ "$awww_rc" -eq 10 ] || is_stale "$req_id"; then
        return 0
    fi

    # Wait for the GPU wallpaper transition to finish before running heavy
    # magick/matugen/theme-reload work so the animation never stutters mid-flight.
    if [ "$mode" != "instant" ]; then
        local w_try=0
        while [ "$w_try" -lt 16 ]; do
            is_stale "$req_id" && return 0
            local w_st=""
            w_st="$(qs ipc call wallfx state 2>/dev/null || true)"
            [ "$w_st" = "idle" ] || [ -z "$w_st" ] && break
            sleep 0.15
            w_try=$((w_try + 1))
        done
    fi

    local rc=0
    (
        flock 9
        is_stale "$req_id" && exit 10

        # True-tone color extraction: measure image saturation to prevent M3 synthetic blue fallback
        local sat int_sat matugen_ok=1
        sat=$(nice -n 10 magick -define jpeg:size=256x256 "$img" -thumbnail 128x128 -colorspace HSL -format "%[fx:mean.g*100]" info: 2>/dev/null || echo "50")
        int_sat="${sat%%.*}"
        int_sat="${int_sat:-50}"

        if [ "$int_sat" -lt 10 ]; then
            # Low saturation / monochrome / manga sketches (< 10%):
            # Use scheme-neutral with Parchment fallback and closest-to-fallback selection
            if nice -n 10 matugen image "$img" --mode dark --type scheme-neutral --prefer closest-to-fallback --fallback-color c4bca6 -q </dev/null; then
                matugen_ok=0
            fi
        else
            # Normal colorful wallpaper (>= 10%):
            # Use scheme-content for faithful hue preservation without synthetic shift
            if nice -n 10 matugen image "$img" --mode dark --type scheme-content --source-color-index 0 -q </dev/null; then
                matugen_ok=0
            fi
        fi

        if [ "$matugen_ok" -eq 0 ] && palette_ok; then
            :
        else
            echo "Matugen palette unavailable or low-contrast; using Parchment/Sage defaults" >&2
            use_defaults
        fi

        is_stale "$req_id" && exit 10

        apply_borders
        dunstctl reload >/dev/null 2>&1 || true
        killall -USR1 kitty 2>/dev/null || true

        # Sync icons before KDE palette reload so KIconLoader never caches stale icons under the new palette
        "$HOME/.local/bin/matugen-icons-sync" 9>&- >/dev/null 2>&1 || true
        is_stale "$req_id" && exit 10
        "$HOME/.local/bin/matugen-kde-sync" 9>&- >/dev/null 2>&1 || true
    ) 9>"$THEME_LOCK" || rc=$?

    if [ "$rc" -eq 10 ] || is_stale "$req_id"; then
        return 0
    fi

    "$HOME/.local/bin/matugen-browser-sync" >/dev/null 2>&1 &
    systemctl --user try-restart walker.service >/dev/null 2>&1 &
}

make_thumbs() {
    mkdir -p "$THUMB_DIR"
    find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print0 |
        xargs -0 -P 4 -I{} bash -c '
            f="$1"; t="$2/$(basename "$f").png"
            [ -s "$t" ] && [ "$t" -nt "$f" ] && exit 0
            ffmpeg -loglevel error -y -i "$f" -frames:v 1 -vf "scale=300:300:force_original_aspect_ratio=increase,crop=300:300" "$t" 2>/dev/null
        ' _ {} "$THUMB_DIR"
}

pick() {
    local sel
    if command -v rofi >/dev/null; then
        make_thumbs
        sel=$(find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -printf '%f\n' | sort |
            while IFS= read -r name; do
                printf '%s\0icon\x1f%s\n' "$name" "$THUMB_DIR/$name.png"
            done | rofi -dmenu -i -show-icons -p "󰸉 Wallpaper" -theme "$HOME/.config/rofi/wallpaper.rasi")
    elif command -v walker >/dev/null; then
        sel=$(find "$WALL_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -printf '%f\n' | sort |
            walker --dmenu -p "Wallpaper")
    else
        echo "Neither rofi nor walker installed" >&2
        exit 1
    fi
    [ -n "$sel" ] && apply "$WALL_DIR/$sel"
}

case "${1:-}" in
    --apply)   apply "${2:?usage: --apply FILE}" ;;
    --restore)
        if [ -L "$STATE" ]; then
            img=$(readlink -f "$STATE" 2>/dev/null)
        else
            img=$(cat "$STATE" 2>/dev/null)
        fi
        [ -f "$img" ] || img="$DEFAULT_WALL"
        apply "$img" instant ;;
    --rofi)    pick ;;
    *)         exec "$HOME/.local/bin/wallpaper-carousel" ;;
esac
