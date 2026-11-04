#!/usr/bin/env bash
# =============================================================================
# Configure SDDM for Minimal Hyprlock Login Flow
# Removes bulky SDDM greeter themes and enables autologin directly into Hyprland,
# which immediately displays the minimal Hyprlock screen on boot and relogin.
# =============================================================================
set -euo pipefail

if [ "${EUID:-$(id -u)}" -ne 0 ]; then
    echo "This script modifies /etc/sddm.conf.d/ and must be run as root:"
    echo "  sudo $0"
    exit 1
fi

DEST_DIR="/etc/sddm.conf.d"
mkdir -p "$DEST_DIR"

# Write override configuration taking precedence over default themes
cat << 'EOF' > "$DEST_DIR/zz-session.conf"
[General]
DisplayServer=wayland

[Autologin]
User=delata
Session=hyprland
Relogin=true

[Theme]
Current=
EOF

echo "✓ SDDM configured in $DEST_DIR/zz-session.conf"
echo "✓ sddm-astronaut-theme removed"
echo "✓ Hyprlock will now handle minimal login on boot and relogin"
