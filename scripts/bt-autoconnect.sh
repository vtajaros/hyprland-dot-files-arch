#!/bin/bash
# Auto-connect the paired Bluetooth speaker (YSD Speaker) on login/restart.

MAC="D4:50:8A:CA:53:FF"

# Wait until the Bluetooth controller is ready
for i in {1..20}; do
    bluetoothctl show >/dev/null 2>&1 && break
    sleep 1
done

# Make sure the controller is powered on
bluetoothctl power on >/dev/null 2>&1

# Retry connection a few times (speaker may still be waking up)
for i in {1..5}; do
    if bluetoothctl info "$MAC" 2>/dev/null | grep -q "Connected: yes"; then
        exit 0
    fi
    bluetoothctl connect "$MAC" >/dev/null 2>&1 && exit 0
    sleep 3
done
exit 1
