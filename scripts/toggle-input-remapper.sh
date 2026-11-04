#!/usr/bin/env bash

# Check if the service or an injection process is running
if pgrep -f "/usr/bin/input-remapper" > /dev/null || systemctl is-active --quiet input-remapper; then
    # Notify first so pkill won't cut it off
    notify-send -u low "Input Remapper" "Disabled (Mapping Off)" -i input-keyboard
    
    # Gracefully stop injections, stop service, and kill lingering python workers
    input-remapper-control --command stop-all 2>/dev/null
    sudo /usr/bin/systemctl stop input-remapper 2>/dev/null
    pkill -9 -f "/usr/bin/input-remapper" 2>/dev/null
else
    # Start service and reload profiles
    sudo /usr/bin/systemctl start input-remapper
    sleep 0.5
    input-remapper-control --command autoload 2>/dev/null
    notify-send -u low "Input Remapper" "Enabled (Mapping Active)" -i input-keyboard
fi
