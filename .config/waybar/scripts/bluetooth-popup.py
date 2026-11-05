#!/usr/bin/env python3
# =============================================================================
# Interactive Minimalist Bluetooth Popup for Waybar
# Matches the aesthetic of wifi-popup.py with dynamic Matugen wallpaper theming
# Closes on focus-out / click-outside / Escape / toggle click
# =============================================================================

import os
import sys
import signal
import time
import socket
import threading
import subprocess

PID_FILE = "/tmp/waybar-bluetooth-popup.pid"


def notify(title, msg, urgency="normal"):
    try:
        subprocess.run(["dunstify", "-u", urgency, "-t", "2500", "-a", "bluetooth", title, msg], check=False)
    except Exception:
        pass


def start_hyprland_ipc_listener(on_lost_focus):
    """Closes popup when clicking on any other window or workspace in Hyprland."""
    his = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not his:
        return
    sock_path = f"/run/user/{os.getuid()}/hypr/{his}/.socket2.sock"
    if not os.path.exists(sock_path):
        sock_path = f"/tmp/hypr/{his}/.socket2.sock"
        if not os.path.exists(sock_path):
            return

    def listener():
        time.sleep(0.15)
        has_seen_self = False
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.connect(sock_path)
            buf = ""
            while True:
                data = s.recv(1024).decode("utf-8", errors="ignore")
                if not data:
                    break
                buf += data
                while "\n" in buf:
                    line, buf = buf.split("\n", 1)
                    line = line.strip()
                    if line.startswith("activewindow>>"):
                        target = line.split(">>", 1)[1]
                        cls = target.split(",", 1)[0].strip()
                        if cls in ("waybar-bluetooth-popup", "bluetooth-popup.py") or "Bluetooth" in target:
                            has_seen_self = True
                        elif has_seen_self:
                            import gi
                            gi.require_version("Gtk", "3.0")
                            from gi.repository import GLib
                            GLib.idle_add(on_lost_focus)
                            return
                    elif line.startswith("workspace>>") or line.startswith("focusedmon>>"):
                        if has_seen_self:
                            import gi
                            gi.require_version("Gtk", "3.0")
                            from gi.repository import GLib
                            GLib.idle_add(on_lost_focus)
                            return
        except Exception:
            pass

    t = threading.Thread(target=listener, daemon=True)
    t.start()


def is_proc_alive(pid):
    try:
        if pid <= 0 or pid == os.getpid():
            return False
        cmdline_path = f"/proc/{pid}/cmdline"
        if not os.path.exists(cmdline_path):
            return False
        with open(cmdline_path, "rb") as f:
            cmd = f.read().decode("utf-8", "ignore")
            return "bluetooth-popup.py" in cmd
    except Exception:
        return False


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                content = f.read().strip()
            if content.isdigit():
                old_pid = int(content)
                if is_proc_alive(old_pid):
                    os.kill(old_pid, signal.SIGTERM)
                    sys.exit(0)
        except Exception:
            pass
        try:
            os.remove(PID_FILE)
        except OSError:
            pass


def get_adapter_power():
    try:
        out = subprocess.check_output(["bluetoothctl", "show"], text=True, timeout=1.0)
        return "Powered: yes" in out
    except Exception:
        return False


def set_adapter_power(powered: bool):
    cmd = "power on" if powered else "power off"
    subprocess.run(["bluetoothctl", cmd], check=False)


def get_device_info(mac):
    info = {"mac": mac, "name": mac, "icon": "", "connected": False, "paired": False}
    try:
        out = subprocess.check_output(["bluetoothctl", "info", mac], text=True, timeout=1.0)
        for line in out.splitlines():
            line = line.strip()
            if line.startswith("Alias:"):
                info["name"] = line.split(":", 1)[1].strip()
            elif line.startswith("Name:") and info["name"] == mac:
                info["name"] = line.split(":", 1)[1].strip()
            elif line.startswith("Connected:"):
                info["connected"] = "yes" in line.lower()
            elif line.startswith("Paired:"):
                info["paired"] = "yes" in line.lower()
            elif line.startswith("Icon:"):
                raw_icon = line.split(":", 1)[1].strip()
                if "headset" in raw_icon or "headphone" in raw_icon:
                    info["icon"] = "󰋋"
                elif "audio" in raw_icon or "speaker" in raw_icon:
                    info["icon"] = "󰓃"
                elif "phone" in raw_icon:
                    info["icon"] = "󰏲"
                elif "keyboard" in raw_icon:
                    info["icon"] = "󰌌"
                elif "mouse" in raw_icon:
                    info["icon"] = "󰍽"
    except Exception:
        pass
    return info


def list_devices():
    """Returns (connected_list, paired_list)."""
    connected = []
    paired = []
    seen = set()

    # Query paired devices
    try:
        out = subprocess.check_output(["bluetoothctl", "devices", "Paired"], text=True, timeout=1.2)
        for line in out.splitlines():
            parts = line.strip().split()
            if len(parts) >= 3 and parts[0] == "Device":
                mac = parts[1]
                seen.add(mac)
                info = get_device_info(mac)
                if info["connected"]:
                    connected.append(info)
                else:
                    paired.append(info)
    except Exception:
        pass

    # Query connected devices to catch non-paired if any
    try:
        out = subprocess.check_output(["bluetoothctl", "devices", "Connected"], text=True, timeout=1.2)
        for line in out.splitlines():
            parts = line.strip().split()
            if len(parts) >= 3 and parts[0] == "Device":
                mac = parts[1]
                if mac not in seen:
                    info = get_device_info(mac)
                    connected.append(info)
    except Exception:
        pass

    return connected, paired


def main():
    toggle_existing()

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gtk, Gdk, GLib

    GLib.set_prgname("waybar-bluetooth-popup")
    GLib.set_application_name("Waybar Bluetooth")

    css = b"""
    @import url("file:///home/delata/.config/waybar/colors.css");
    @define-color foreground @fg;

    * {
        font-family: "JetBrainsMono Nerd Font", "JetBrainsMonoNL Nerd Font", monospace;
        color: @foreground;
    }
    label {
        color: @foreground;
    }
    window, window.csd, decoration {
        background-color: @bg;
        color: @foreground;
        border: 2px solid alpha(@accent, 0.6);
        border-radius: 12px;
        box-shadow: none;
        margin: 0;
    }
    decoration {
        border: none;
    }
    .bt-container {
        padding: 12px 14px;
        background-color: @bg;
        border-radius: 12px;
    }
    .bt-header {
        padding-bottom: 8px;
        border-bottom: 1px solid alpha(@accent, 0.35);
        margin-bottom: 8px;
    }
    .title-lbl {
        color: @accent;
        font-weight: 700;
        font-size: 13px;
    }
    .action-btn {
        background-color: @surface;
        color: @accent;
        border: 1px solid alpha(@accent, 0.45);
        border-radius: 6px;
        padding: 3px 10px;
        font-size: 11px;
        font-weight: 600;
        transition: all 0.15s ease;
    }
    .action-btn:hover {
        background-color: @accent;
        color: @bg;
    }
    .action-btn.active {
        background-color: @accent;
        color: @bg;
    }
    .section-title {
        color: alpha(@accent, 0.85);
        font-size: 11px;
        font-weight: 700;
        margin-top: 8px;
        margin-bottom: 4px;
    }
    .dev-row {
        background-color: @surface;
        border-radius: 8px;
        padding: 7px 10px;
        margin: 3px 0;
        transition: all 0.15s ease;
    }
    .dev-row:hover {
        background-color: @elevated;
    }
    .dev-icon {
        font-size: 15px;
        color: @accent;
        margin-right: 8px;
    }
    .dev-name {
        font-size: 12px;
        font-weight: 600;
    }
    .dev-status {
        font-size: 10px;
        color: alpha(@fg, 0.65);
    }
    .dev-btn {
        background-color: alpha(@accent, 0.15);
        color: @accent;
        border: 1px solid alpha(@accent, 0.4);
        border-radius: 6px;
        padding: 2px 8px;
        font-size: 10px;
        font-weight: 700;
    }
    .dev-btn:hover {
        background-color: @accent;
        color: @bg;
    }
    .dev-btn.disconnect-btn {
        background-color: alpha(#cc241d, 0.15);
        color: #ff8b80;
        border: 1px solid alpha(#cc241d, 0.4);
    }
    .dev-btn.disconnect-btn:hover {
        background-color: #cc241d;
        color: #ffffff;
    }
    .empty-lbl {
        color: alpha(@fg, 0.5);
        font-size: 11px;
        font-style: italic;
        padding: 12px;
    }
    """

    provider = Gtk.CssProvider()
    provider.load_from_data(css)
    Gtk.StyleContext.add_provider_for_screen(
        Gdk.Screen.get_default(),
        provider,
        Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
    )

    win = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
    win.set_title("Waybar Bluetooth")
    win.set_role("waybar-bluetooth-popup")
    win.set_default_size(340, 390)
    win.set_decorated(False)
    win.set_skip_taskbar_hint(True)
    win.set_skip_pager_hint(True)

    outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    outer.get_style_context().add_class("bt-container")

    # Header
    header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    header.get_style_context().add_class("bt-header")

    title_lbl = Gtk.Label(label="  Bluetooth")
    title_lbl.set_xalign(0.0)
    title_lbl.get_style_context().add_class("title-lbl")
    header.pack_start(title_lbl, True, True, 0)

    # Scan button
    scan_btn = Gtk.Button(label="󰑐  Scan")
    scan_btn.get_style_context().add_class("action-btn")
    header.pack_end(scan_btn, False, False, 0)

    # Power toggle button
    power_btn = Gtk.Button(label="ON")
    power_btn.get_style_context().add_class("action-btn")
    header.pack_end(power_btn, False, False, 0)
    outer.pack_start(header, False, False, 0)

    # Scrolled List
    scroller = Gtk.ScrolledWindow()
    scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    dev_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    scroller.add(dev_box)
    outer.pack_start(scroller, True, True, 0)

    win.add(outer)

    is_scanning = False
    scan_proc = None

    def cleanup(*args):
        nonlocal scan_proc
        if scan_proc:
            try:
                scan_proc.terminate()
            except Exception:
                pass
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
        except Exception:
            pass
        Gtk.main_quit()

    win.connect("destroy", cleanup)
    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    def on_key_press(_w, event):
        if event.keyval == Gdk.KEY_Escape:
            cleanup()
            return True
        return False

    win.connect("key-press-event", on_key_press)
    start_hyprland_ipc_listener(cleanup)

    def make_device_row(dev, is_connected):
        row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        row.get_style_context().add_class("dev-row")

        icon_lbl = Gtk.Label(label=dev["icon"])
        icon_lbl.get_style_context().add_class("dev-icon")
        row.pack_start(icon_lbl, False, False, 0)

        vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=1)
        name_lbl = Gtk.Label(label=dev["name"])
        name_lbl.set_xalign(0.0)
        name_lbl.get_style_context().add_class("dev-name")
        vbox.pack_start(name_lbl, False, False, 0)

        status_text = "Connected" if is_connected else "Paired"
        status_lbl = Gtk.Label(label=status_text)
        status_lbl.set_xalign(0.0)
        status_lbl.get_style_context().add_class("dev-status")
        vbox.pack_start(status_lbl, False, False, 0)

        row.pack_start(vbox, True, True, 0)

        btn = Gtk.Button()
        if is_connected:
            btn.set_label("Disconnect")
            btn.get_style_context().add_class("dev-btn")
            btn.get_style_context().add_class("disconnect-btn")

            def on_disc(_b):
                btn.set_sensitive(False)
                threading.Thread(target=lambda: (
                    subprocess.run(["bluetoothctl", "disconnect", dev["mac"]], check=False),
                    GLib.idle_add(refresh_ui)
                ), daemon=True).start()
            btn.connect("clicked", on_disc)
        else:
            btn.set_label("Connect")
            btn.get_style_context().add_class("dev-btn")

            def on_conn(_b):
                btn.set_sensitive(False)
                threading.Thread(target=lambda: (
                    subprocess.run(["bluetoothctl", "connect", dev["mac"]], check=False),
                    GLib.idle_add(refresh_ui)
                ), daemon=True).start()
            btn.connect("clicked", on_conn)

        row.pack_end(btn, False, False, 0)
        return row

    def refresh_ui():
        powered = get_adapter_power()
        if powered:
            power_btn.set_label("ON")
            power_btn.get_style_context().add_class("active")
            scan_btn.set_sensitive(True)
        else:
            power_btn.set_label("OFF")
            power_btn.get_style_context().remove_class("active")
            scan_btn.set_sensitive(False)

        for child in dev_box.get_children():
            dev_box.remove(child)

        if not powered:
            empty = Gtk.Label(label="Bluetooth is powered off.")
            empty.get_style_context().add_class("empty-lbl")
            dev_box.pack_start(empty, True, True, 20)
            dev_box.show_all()
            return

        connected_devs, paired_devs = list_devices()

        if connected_devs:
            sec_lbl = Gtk.Label(label="CONNECTED")
            sec_lbl.set_xalign(0.0)
            sec_lbl.get_style_context().add_class("section-title")
            dev_box.pack_start(sec_lbl, False, False, 0)
            for d in connected_devs:
                dev_box.pack_start(make_device_row(d, True), False, False, 0)

        if paired_devs:
            sec_lbl = Gtk.Label(label="PAIRED DEVICES")
            sec_lbl.set_xalign(0.0)
            sec_lbl.get_style_context().add_class("section-title")
            dev_box.pack_start(sec_lbl, False, False, 0)
            for d in paired_devs:
                dev_box.pack_start(make_device_row(d, False), False, False, 0)

        if not connected_devs and not paired_devs:
            empty = Gtk.Label(label="No paired Bluetooth devices.")
            empty.get_style_context().add_class("empty-lbl")
            dev_box.pack_start(empty, True, True, 20)

        dev_box.show_all()

    def on_power_click(_btn):
        powered = get_adapter_power()
        set_adapter_power(not powered)
        time.sleep(0.3)
        refresh_ui()

    power_btn.connect("clicked", on_power_click)

    def on_scan_click(_btn):
        nonlocal is_scanning, scan_proc
        if is_scanning:
            is_scanning = False
            scan_btn.set_label("󰑐  Scan")
            scan_btn.get_style_context().remove_class("active")
            if scan_proc:
                try:
                    scan_proc.terminate()
                except Exception:
                    pass
                scan_proc = None
        else:
            is_scanning = True
            scan_btn.set_label("󰑐  Scanning…")
            scan_btn.get_style_context().add_class("active")

            def scan_worker():
                nonlocal scan_proc
                try:
                    scan_proc = subprocess.Popen(
                        ["bluetoothctl", "scan", "on"],
                        stdout=subprocess.DEVNULL,
                        stderr=subprocess.DEVNULL
                    )
                    time.sleep(15)
                    scan_proc.terminate()
                    scan_proc = None
                except Exception:
                    pass
                finally:
                    GLib.idle_add(stop_scanning_ui)

            threading.Thread(target=scan_worker, daemon=True).start()

    def stop_scanning_ui():
        nonlocal is_scanning
        is_scanning = False
        scan_btn.set_label("󰑐  Scan")
        scan_btn.get_style_context().remove_class("active")
        refresh_ui()

    scan_btn.connect("clicked", on_scan_click)

    refresh_ui()
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
