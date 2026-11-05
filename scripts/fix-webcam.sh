#!/usr/bin/env bash
# =============================================================================
# fix-webcam.sh - Diagnose & Fix Webcam Lag, Motion Blur, & Wobble for OBS
# Tailored for Arch Linux & UVC/V4L2 Webcams
# =============================================================================

set -uo pipefail

# --- Color formatting ---
if [ -t 1 ]; then
    BOLD="\033[1m"
    GREEN="\033[1;32m"
    YELLOW="\033[1;33m"
    RED="\033[1;31m"
    CYAN="\033[1;36m"
    BLUE="\033[1;34m"
    RESET="\033[0m"
else
    BOLD=""
    GREEN=""
    YELLOW=""
    RED=""
    CYAN=""
    BLUE=""
    RESET=""
fi

# Default parameters
DEVICE=""
EXPOSURE_VAL=166  # ~1/60s shutter time in 100µs units (balanced, zero motion blur)
POWER_LINE_FREQ=2 # 2 = 60 Hz (anti-flicker for 60Hz lighting)
INSTALL_SERVICE=false
CREATE_UDEV=false

show_help() {
    cat << EOF
Usage: $(basename "$0") [OPTIONS] [DEVICE]

Diagnose and optimize webcam parameters to eliminate shutter lag, frame drops,
motion blur, and auto-focus wobble in OBS Studio on Arch Linux.

Options:
  -d, --device <path>     Specify video device node (e.g. /dev/video0)
  -e, --exposure <val>    Set manual exposure time (default: 166, range usually 39-10000)
  -s, --install-service   Install and enable systemd user service for persistence across reboots
  -u, --create-udev       Generate udev rules template for persistence across hotplugs
  -h, --help              Show this help message

Examples:
  $(basename "$0")                      # Auto-detect primary webcam and apply fixes
  $(basename "$0") /dev/video0          # Target specific webcam node
  $(basename "$0") --exposure 180       # Set slightly brighter manual exposure
  $(basename "$0") --install-service    # Apply fixes and enable user systemd service

EOF
}

# --- Parse Arguments ---
while [[ $# -gt 0 ]]; do
    case "$1" in
        -d|--device)
            DEVICE="$2"
            shift 2
            ;;
        -e|--exposure)
            EXPOSURE_VAL="$2"
            shift 2
            ;;
        -s|--install-service)
            INSTALL_SERVICE=true
            shift
            ;;
        -u|--create-udev)
            CREATE_UDEV=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        /dev/video*)
            DEVICE="$1"
            shift
            ;;
        *)
            echo -e "${RED}[ERROR] Unknown option: $1${RESET}" >&2
            show_help
            exit 1
            ;;
    esac
done

echo -e "${BOLD}${CYAN}=== OBS Webcam Diagnostic & Performance Fixer ===${RESET}\n"

# -----------------------------------------------------------------------------
# 1. Check for v4l-utils dependency
# -----------------------------------------------------------------------------
if ! command -v v4l2-ctl >/dev/null 2>&1; then
    echo -e "${RED}${BOLD}[ERROR] 'v4l-utils' is not installed!${RESET}" >&2
    echo -e "${YELLOW}Please install it using the Arch Linux package manager:${RESET}" >&2
    echo -e "  ${BOLD}sudo pacman -S v4l-utils${RESET}\n" >&2
    exit 1
fi
echo -e "${GREEN}✓${RESET} Dependency check: ${BOLD}v4l-utils${RESET} is installed."

# -----------------------------------------------------------------------------
# 2. Detect primary video capture device
# -----------------------------------------------------------------------------
detect_primary_device() {
    local detected=""
    
    # Iterate through available /dev/video* nodes
    for node in /dev/video*; do
        [ -e "$node" ] || continue
        
        local caps
        caps=$(v4l2-ctl -d "$node" --all 2>/dev/null || true)
        [ -z "$caps" ] && continue
        
        # Verify node supports actual video capture (and not metadata only)
        if echo "$caps" | awk '/Device Caps/,/Media Driver Info/' | grep -q "Video Capture"; then
            local card
            card=$(echo "$caps" | awk -F: '/Card type/ {print $2}' | tr '[:upper:]' '[:lower:]')
            # Prefer standard RGB webcam over IR / depth cameras
            if [[ "$card" =~ ir|infra ]]; then
                continue
            fi
            detected="$node"
            break
        fi
    done

    # Fallback to /dev/video0 if multiple or ambiguous
    if [ -z "$detected" ] || [ ! -e "$detected" ]; then
        detected="/dev/video0"
    fi
    echo "$detected"
}

if [ -z "$DEVICE" ]; then
    echo -e "${BLUE}ℹ${RESET} Auto-detecting primary video capture device..."
    DEVICE=$(detect_primary_device)
fi

if [ ! -e "$DEVICE" ]; then
    echo -e "${RED}${BOLD}[ERROR] Device node '$DEVICE' not found.${RESET}" >&2
    echo -e "${YELLOW}Ensure your webcam is securely connected and recognized by the kernel.${RESET}" >&2
    exit 1
fi

DEVICE_CARD=$(v4l2-ctl -d "$DEVICE" --all 2>/dev/null | awk -F: '/Card type/ {print $2}' | sed 's/^[ \t]*//')
echo -e "${GREEN}✓${RESET} Using primary video capture device: ${BOLD}${DEVICE}${RESET} (${DEVICE_CARD:-"V4L2 Device"})"

# -----------------------------------------------------------------------------
# 3. Query controls and apply optimal settings
# -----------------------------------------------------------------------------
echo -e "\n${BOLD}${CYAN}--- Applying Optimized V4L2 Controls ---${RESET}"

CTRLS=$(v4l2-ctl -d "$DEVICE" -l 2>/dev/null || true)
if [ -z "$CTRLS" ]; then
    echo -e "${RED}[ERROR] Could not query controls for '$DEVICE'.${RESET}" >&2
    exit 1
fi

APPLIED_CTRLS=()

# 3a. Auto Exposure -> Manual Mode (1)
# Eliminates shutter lag / frame drops caused by dynamic auto-exposure ramping down to 5-15 FPS
if echo "$CTRLS" | grep -qw "exposure_auto"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=exposure_auto=1 >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("exposure_auto=1 (Manual Mode)")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}exposure_auto=1${RESET} (Manual Mode)"
elif echo "$CTRLS" | grep -qw "auto_exposure"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=auto_exposure=1 >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("auto_exposure=1 (Manual Mode)")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}auto_exposure=1${RESET} (Manual Mode)"
else
    echo -e "  ${YELLOW}-${RESET} Auto-exposure control not found on this device."
fi

# 3b. Shutter Speed / Exposure Absolute (e.g. 150-200)
# Locks high shutter speed so rapid movements do not smear or introduce motion blur
if echo "$CTRLS" | grep -qw "exposure_absolute"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=exposure_absolute="$EXPOSURE_VAL" >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("exposure_absolute=${EXPOSURE_VAL}")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}exposure_absolute=${EXPOSURE_VAL}${RESET} (High shutter speed, no motion blur)"
elif echo "$CTRLS" | grep -qw "exposure_time_absolute"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=exposure_time_absolute="$EXPOSURE_VAL" >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("exposure_time_absolute=${EXPOSURE_VAL}")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}exposure_time_absolute=${EXPOSURE_VAL}${RESET} (High shutter speed, no motion blur)"
else
    echo -e "  ${YELLOW}-${RESET} Absolute exposure control not found."
fi

# 3c. Power Line Frequency (Anti-Flicker) -> 60 Hz (2)
if echo "$CTRLS" | grep -qw "power_line_frequency"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=power_line_frequency="$POWER_LINE_FREQ" >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("power_line_frequency=${POWER_LINE_FREQ}")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}power_line_frequency=${POWER_LINE_FREQ}${RESET} (60 Hz Anti-Flicker)"
else
    echo -e "  ${YELLOW}-${RESET} Power line frequency control not found."
fi

# 3d. Auto Focus -> Disabled (0)
# Prevents lens hunting, breathing, and screen wobble during streams
if echo "$CTRLS" | grep -qw "focus_auto"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=focus_auto=0 >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("focus_auto=0")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}focus_auto=0${RESET} (Auto-focus disabled - eliminates wobble/hunting)"
elif echo "$CTRLS" | grep -qw "focus_automatic_continuous"; then
    v4l2-ctl -d "$DEVICE" --set-ctrl=focus_automatic_continuous=0 >/dev/null 2>&1 || true
    APPLIED_CTRLS+=("focus_automatic_continuous=0")
    echo -e "  ${GREEN}✓${RESET} Set ${BOLD}focus_automatic_continuous=0${RESET} (Auto-focus disabled)"
else
    echo -e "  ${BLUE}ℹ${RESET} Auto-focus control: Not present (fixed-focus lens - no wobble risk)"
fi

# -----------------------------------------------------------------------------
# 4. Print Current Video Formats & OBS Studio Reminders
# -----------------------------------------------------------------------------
echo -e "\n${BOLD}${CYAN}--- Supported Video Formats for ${DEVICE} ---${RESET}"
v4l2-ctl -d "$DEVICE" --list-formats-ext 2>/dev/null || true

cat << 'EOF'

================================================================================
💡 CRITICAL OBS STUDIO CONFIGURATION TO PREVENT LAG
================================================================================
In OBS Studio -> Sources -> Video Capture Device (V4L2) -> Properties:

  1. Video Format:
     -> Set explicitly to 'MJPEG' (Motion-JPEG)!
     * WARNING: Leaving this on 'YUYV' or 'Default' forces uncompressed video
       over USB 2.0 bandwidth, which drops 1080p frame rates to 5 FPS!

  2. Resolution:
     -> Choose '1920x1080' (or '1280x720')

  3. Frame Rate:
     -> Choose '30 FPS' (or '60 FPS' if supported)

  4. Buffering:
     -> Set to 'Disable' (minimizes A/V desync / audio delay)
================================================================================
EOF

# -----------------------------------------------------------------------------
# 5. Verification Output
# -----------------------------------------------------------------------------
echo -e "\n${BOLD}${CYAN}--- Active Controls Verification ---${RESET}"
QUERY_CTRLS=""
for c in auto_exposure exposure_auto exposure_time_absolute exposure_absolute power_line_frequency focus_auto; do
    if echo "$CTRLS" | grep -qw "$c"; then
        [ -n "$QUERY_CTRLS" ] && QUERY_CTRLS="${QUERY_CTRLS},"
        QUERY_CTRLS="${QUERY_CTRLS}${c}"
    fi
done

if [ -n "$QUERY_CTRLS" ]; then
    v4l2-ctl -d "$DEVICE" --get-ctrl="$QUERY_CTRLS" | while read -r line; do
        echo -e "  ${GREEN}•${RESET} ${BOLD}${line}${RESET}"
    done
else
    echo -e "  ${YELLOW}No queried controls available for direct readout.${RESET}"
fi

# -----------------------------------------------------------------------------
# 6. Persistence: Systemd User Service & Udev Rule Templates
# -----------------------------------------------------------------------------
SERVICE_DIR="${HOME}/.config/systemd/user"
SERVICE_FILE="${SERVICE_DIR}/fix-webcam.service"
SCRIPT_PATH="$(realpath "$0")"

if [ ! -f "$SERVICE_FILE" ] || [ "$INSTALL_SERVICE" = true ]; then
    mkdir -p "$SERVICE_DIR"
    cat << EOF > "$SERVICE_FILE"
[Unit]
Description=Fix Webcam Lag, Exposure, and Motion Blur for OBS
After=default.target sound.target

[Service]
Type=oneshot
ExecStart=${SCRIPT_PATH} ${DEVICE}
RemainAfterExit=yes

[Install]
WantedBy=default.target
EOF
fi

# Extract USB vendor/product IDs for udev rule template
UDEV_DIR="${HOME}/.config/fix-webcam"
UDEV_FILE="${UDEV_DIR}/99-webcam-obs.rules"

if [ ! -f "$UDEV_FILE" ] || [ "$CREATE_UDEV" = true ]; then
    mkdir -p "$UDEV_DIR"
    USB_VENDOR=$(udevadm info -a -n "$DEVICE" 2>/dev/null | awk -F'==' '/ATTRS{idVendor}/ {gsub(/"/, "", $2); print $2; exit}' || echo "04f2")
    USB_PRODUCT=$(udevadm info -a -n "$DEVICE" 2>/dev/null | awk -F'==' '/ATTRS{idProduct}/ {gsub(/"/, "", $2); print $2; exit}' || echo "b783")

    cat << EOF > "$UDEV_FILE"
# /etc/udev/rules.d/99-webcam-obs.rules
# Automatically optimize webcam settings on plug-in or wake
ACTION=="add", SUBSYSTEM=="video4linux", KERNEL=="video[0-9]*", ATTRS{idVendor}=="${USB_VENDOR}", ATTRS{idProduct}=="${USB_PRODUCT}", RUN+="/usr/bin/su - ${USER} -c '${SCRIPT_PATH} %N'"
EOF
fi

echo -e "\n${BOLD}${CYAN}--- Persistence Templates Generated ---${RESET}"
echo -e "  ${GREEN}✓${RESET} Systemd user service template: ${BOLD}${SERVICE_FILE}${RESET}"
echo -e "  ${GREEN}✓${RESET} Udev rule template:            ${BOLD}${UDEV_FILE}${RESET}"

if [ "$INSTALL_SERVICE" = true ]; then
    echo -e "\n${BLUE}ℹ${RESET} Enabling and starting systemd user service..."
    systemctl --user daemon-reload
    systemctl --user enable --now fix-webcam.service
    echo -e "  ${GREEN}✓${RESET} ${BOLD}fix-webcam.service${RESET} is now active and enabled across reboots!"
else
    echo -e "\n${BOLD}To enable persistent settings across reboots:${RESET}"
    echo -e "  Run with ${BOLD}--install-service${RESET} or execute:"
    echo -e "  ${CYAN}systemctl --user enable --now fix-webcam.service${RESET}"
    echo -e "\n${BOLD}To enable persistent settings on hotplug / USB reconnection:${RESET}"
    echo -e "  ${CYAN}sudo cp ${UDEV_FILE} /etc/udev/rules.d/${RESET}"
    echo -e "  ${CYAN}sudo udevadm control --reload-rules && sudo udevadm trigger${RESET}"
fi

echo -e "\n${BOLD}${GREEN}✔ Webcam optimization complete!${RESET}\n"
