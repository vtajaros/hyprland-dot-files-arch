#!/usr/bin/env python3
# =============================================================================
# Dynamic Distro Logo for Waybar
# Inspects /etc/os-release and outputs the corresponding Nerd Font distro icon
# Formatted for Waybar JSON: text, tooltip, class
# =============================================================================

import os
import sys
import json

DISTRO_MAP = {
    "arch": ("󰣇", "Arch Linux"),
    "archarm": ("󰣇", "Arch Linux ARM"),
    "endeavouros": ("", "EndeavourOS"),
    "manjaro": ("", "Manjaro"),
    "artix": ("", "Artix Linux"),
    "garuda": ("󰣇", "Garuda Linux"),
    "cachyos": ("󰣇", "CachyOS"),
    "debian": ("", "Debian"),
    "ubuntu": ("", "Ubuntu"),
    "pop": ("", "Pop!_OS"),
    "linuxmint": ("", "Linux Mint"),
    "elementary": ("", "elementary OS"),
    "zorin": ("", "Zorin OS"),
    "fedora": ("", "Fedora"),
    "rhel": ("", "Red Hat Enterprise Linux"),
    "centos": ("", "CentOS"),
    "rocky": ("", "Rocky Linux"),
    "almalinux": ("", "AlmaLinux"),
    "opensuse": ("", "openSUSE"),
    "opensuse-tumbleweed": ("", "openSUSE Tumbleweed"),
    "opensuse-leap": ("", "openSUSE Leap"),
    "nixos": ("", "NixOS"),
    "gentoo": ("", "Gentoo"),
    "alpine": ("", "Alpine Linux"),
    "void": ("", "Void Linux"),
    "slackware": ("", "Slackware"),
    "kali": ("", "Kali Linux"),
    "tails": ("󰣳", "Tails"),
    "freebsd": ("", "FreeBSD"),
}


def read_os_release():
    data = {}
    for path in ["/etc/os-release", "/usr/lib/os-release"]:
        if os.path.exists(path):
            try:
                with open(path, "r", encoding="utf-8") as f:
                    for line in f:
                        line = line.strip()
                        if "=" in line and not line.startswith("#"):
                            k, v = line.split("=", 1)
                            data[k.strip()] = v.strip("\"'")
                return data
            except Exception:
                pass
    return data


def get_kernel():
    try:
        return os.uname().release
    except Exception:
        return ""


def get_uptime():
    try:
        with open("/proc/uptime", "r") as f:
            total_seconds = float(f.readline().split()[0])
            hours = int(total_seconds // 3600)
            mins = int((total_seconds % 3600) // 60)
            if hours > 0:
                return f"{hours}h {mins}m"
            return f"{mins}m"
    except Exception:
        return ""


def main():
    os_info = read_os_release()
    distro_id = os_info.get("ID", "linux").lower()
    id_like = [x.lower() for x in os_info.get("ID_LIKE", "").split()]
    pretty_name = os_info.get("PRETTY_NAME", os_info.get("NAME", "Linux"))

    icon = None
    display_name = pretty_name

    if distro_id in DISTRO_MAP:
        icon, display_name = DISTRO_MAP[distro_id]
    else:
        for like in id_like:
            if like in DISTRO_MAP:
                icon, _ = DISTRO_MAP[like]
                break
        if not icon:
            icon = "󰌽"

    kernel = get_kernel()
    uptime = get_uptime()

    tooltip_lines = [f"<b>{display_name}</b>"]
    if kernel:
        tooltip_lines.append(f"Kernel: {kernel}")
    if uptime:
        tooltip_lines.append(f"Uptime: {uptime}")
    tooltip_lines.append("───────────────────────")
    tooltip_lines.append("Left-click: Application Menu")
    tooltip_lines.append("Right-click: System Info")

    output = {
        "text": icon,
        "alt": distro_id,
        "tooltip": "\n".join(tooltip_lines),
        "class": f"distro-{distro_id}"
    }

    print(json.dumps(output))


if __name__ == "__main__":
    main()
