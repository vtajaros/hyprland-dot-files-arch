#!/usr/bin/env python3
# =============================================================================
# Hardware Toggle Indicator & OSD (~/.config/waybar/scripts/toggle-popup.py)
# Native Wayland LayerShell: Bottom-right indicator matching notifications
# Dynamically colored via colors.css
# Supports:
#   toggle-popup.py mic
#   toggle-popup.py airplane
#   toggle-popup.py touchpad
#   toggle-popup.py screen
#   toggle-popup.py --show <icon> <title> <subtitle>
# =============================================================================

import os
import sys
import time
import json
import signal
import socket
import threading
import subprocess
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gtk, Gdk, GLib, GtkLayerShell

PID_FILE = "/tmp/waybar-toggle-popup.pid"
SOCK_FILE = "/tmp/waybar-toggle-popup.sock"
VOL_SOCK_FILE = "/tmp/waybar-volume-popup.sock"
BRI_SOCK_FILE = "/tmp/waybar-brightness-popup.sock"
TOUCHPAD_STATE_FILE = "/tmp/touchpad_disabled"
OSD_TIMEOUT_MS = 1500


def send_socket_command(sock_path, cmd):
    """Deliver command to running instance via UNIX socket."""
    if os.path.exists(sock_path):
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.settimeout(0.3)
            s.connect(sock_path)
            s.sendall((cmd + "\n").encode("utf-8"))
            s.close()
            return True
        except Exception:
            try:
                os.remove(sock_path)
            except OSError:
                pass
    return False


def is_proc_alive(pid):
    try:
        return pid > 0 and os.path.exists(f"/proc/{pid}/cmdline")
    except Exception:
        return False


# --- Toggle Implementations ---

def handle_mic_toggle():
    """Toggles microphone mute and returns (icon, title, subtitle)."""
    subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], check=False)
    try:
        raw = subprocess.check_output(
            ["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"],
            text=True,
            timeout=0.8
        ).strip()
        is_muted = "[MUTED]" in raw
        parts = raw.split()
        vol = int(round(float(parts[1]) * 100)) if len(parts) >= 2 else 0
    except Exception:
        is_muted = True
        vol = 0

    if is_muted:
        return "󰍭", "Microphone", "Muted"
    else:
        return "󰍬", "Microphone", f"Active ({vol}%)"


def handle_airplane_toggle():
    """Syncs Bluetooth with Wi-Fi state and returns current Airplane Mode status."""
    try:
        raw = subprocess.check_output(["rfkill", "list", "wifi"], text=True, timeout=0.8)
        is_blocked = "Soft blocked: yes" in raw
    except Exception:
        is_blocked = False

    if is_blocked:
        subprocess.run(["rfkill", "block", "bluetooth"], check=False)
        return "󰀝", "Airplane Mode", "Enabled"
    else:
        subprocess.run(["rfkill", "unblock", "bluetooth"], check=False)
        return "󰀝", "Airplane Mode", "Disabled"


def handle_touchpad_toggle():
    """Toggles touchpad enabled state in Hyprland and returns (icon, title, subtitle)."""
    try:
        devs_raw = subprocess.check_output(["hyprctl", "devices", "-j"], text=True, timeout=0.8)
        devs = json.loads(devs_raw)
        touchpad_names = [m["name"] for m in devs.get("mice", []) if "touchpad" in m.get("name", "").lower()]
    except Exception:
        touchpad_names = ["pixa3815:00-093a:3817-touchpad"]

    is_currently_disabled = os.path.exists(TOUCHPAD_STATE_FILE)
    new_enabled = is_currently_disabled  # Toggle: if disabled, enable it

    if new_enabled:
        if os.path.exists(TOUCHPAD_STATE_FILE):
            try:
                os.remove(TOUCHPAD_STATE_FILE)
            except OSError:
                pass
    else:
        try:
            with open(TOUCHPAD_STATE_FILE, "w") as f:
                f.write("1")
        except OSError:
            pass

    for name in touchpad_names:
        cmd = f'hl.device({{ name = "{name}", enabled = {str(new_enabled).lower()} }})\n'
        try:
            p = subprocess.Popen(
                ["hyprctl", "repl"],
                stdin=subprocess.PIPE,
                stdout=subprocess.DEVNULL,
                stderr=subprocess.DEVNULL
            )
            p.communicate(cmd.encode(), timeout=0.8)
        except Exception:
            pass

    if new_enabled:
        return "󰟉", "Touchpad", "Enabled"
    else:
        return "󰟊", "Touchpad", "Disabled"


def handle_screen_toggle():
    """Displays screen turning off feedback then powers off screen via DPMS."""
    def turn_off():
        time.sleep(0.35)
        subprocess.run(["hyprctl", "dispatch", "dpms", "off"], check=False)

    threading.Thread(target=turn_off, daemon=True).start()
    return "󰶐", "Display", "Turning Off"


# --- GTK Indicator Window ---

class ToggleFlyoutWindow(Gtk.Window):
    def __init__(self, icon, title, subtitle):
        super().__init__()
        self.osd_timer_id = None
        self.has_cleaned_up = False

        # Dismiss volume and brightness flyouts if active
        send_socket_command(VOL_SOCK_FILE, "CLOSE")
        send_socket_command(BRI_SOCK_FILE, "CLOSE")

        # Native Wayland LayerShell integration
        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.BOTTOM, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.RIGHT, True)

        # 14px display margin from bottom and right edge (matching notifications)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.BOTTOM, 14)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.RIGHT, 14)

        GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)

        # Transparency support
        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual and screen.is_composited():
            self.set_visual(visual)

        self.apply_css()
        self.build_ui(icon, title, subtitle)
        self.setup_socket_server()
        self.reset_osd_timer()

    def apply_css(self):
        css_data = b"""
        @import url("file:///home/delata/.config/waybar/colors.css");
        @define-color foreground @fg;

        * {
            font-family: "JetBrainsMono Nerd Font", monospace;
            color: @foreground;
        }

        window, window.background {
            background-color: transparent;
            border: none;
            margin: 0;
            padding: 0;
            box-shadow: none;
        }

        .toggle-flyout {
            background-color: alpha(@bg, 0.95);
            border: 2px solid alpha(@accent, 0.7);
            border-radius: 10px;
            padding: 8px 16px;
            box-shadow: 0 4px 18px rgba(0, 0, 0, 0.5);
            min-width: 170px;
        }

        .toggle-icon {
            font-size: 22px;
            color: @accent;
            margin-right: 12px;
        }

        .toggle-title {
            font-size: 13px;
            font-weight: 700;
            color: @foreground;
        }

        .toggle-subtitle {
            font-size: 11px;
            font-weight: 600;
            color: alpha(@accent, 0.9);
        }
        """
        provider = Gtk.CssProvider()
        provider.load_from_data(css_data)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 10
        )

    def build_ui(self, icon, title, subtitle):
        self.box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.box.get_style_context().add_class("toggle-flyout")

        self.icon_lbl = Gtk.Label(label=icon)
        self.icon_lbl.get_style_context().add_class("toggle-icon")
        self.box.pack_start(self.icon_lbl, False, False, 0)

        vbox = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.title_lbl = Gtk.Label(label=title)
        self.title_lbl.get_style_context().add_class("toggle-title")
        self.title_lbl.set_xalign(0.0)
        vbox.pack_start(self.title_lbl, False, False, 0)

        self.subtitle_lbl = Gtk.Label(label=subtitle)
        self.subtitle_lbl.get_style_context().add_class("toggle-subtitle")
        self.subtitle_lbl.set_xalign(0.0)
        vbox.pack_start(self.subtitle_lbl, False, False, 0)

        self.box.pack_start(vbox, True, True, 0)
        self.add(self.box)

    def update_content(self, icon, title, subtitle):
        self.icon_lbl.set_text(icon)
        self.title_lbl.set_text(title)
        self.subtitle_lbl.set_text(subtitle)
        self.reset_osd_timer()

    def reset_osd_timer(self):
        if self.osd_timer_id is not None:
            GLib.source_remove(self.osd_timer_id)
        self.osd_timer_id = GLib.timeout_add(OSD_TIMEOUT_MS, self.cleanup)

    def setup_socket_server(self):
        try:
            if os.path.exists(SOCK_FILE):
                os.remove(SOCK_FILE)
            self.server_sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            self.server_sock.bind(SOCK_FILE)
            self.server_sock.listen(5)

            def accept_loop():
                while not self.has_cleaned_up:
                    try:
                        conn, _ = self.server_sock.accept()
                        data = conn.recv(256).decode("utf-8").strip()
                        conn.close()
                        if data == "CLOSE":
                            GLib.idle_add(self.cleanup)
                            break
                        elif data.startswith("SHOW:"):
                            parts = data[5:].split("::")
                            if len(parts) == 3:
                                GLib.idle_add(self.update_content, parts[0], parts[1], parts[2])
                    except Exception:
                        break

            threading.Thread(target=accept_loop, daemon=True).start()
        except Exception as e:
            print("Toggle socket setup error:", e, file=sys.stderr)

    def cleanup(self):
        if self.has_cleaned_up:
            return False
        self.has_cleaned_up = True
        try:
            if os.path.exists(PID_FILE):
                os.remove(PID_FILE)
            if os.path.exists(SOCK_FILE):
                os.remove(SOCK_FILE)
        except Exception:
            pass
        Gtk.main_quit()
        return False


def main():
    if len(sys.argv) < 2:
        print("Usage: toggle-popup.py {mic|airplane|touchpad|screen|--show <icon> <title> <subtitle>}")
        sys.exit(1)

    cmd = sys.argv[1]
    if cmd == "mic":
        icon, title, subtitle = handle_mic_toggle()
    elif cmd == "airplane":
        icon, title, subtitle = handle_airplane_toggle()
    elif cmd == "touchpad":
        icon, title, subtitle = handle_touchpad_toggle()
    elif cmd == "screen":
        icon, title, subtitle = handle_screen_toggle()
    elif cmd == "--show" and len(sys.argv) >= 5:
        icon, title, subtitle = sys.argv[2], sys.argv[3], sys.argv[4]
    else:
        icon, title, subtitle = "󰌌", "Shortcut", cmd

    # If instance already running, send socket update and exit
    if os.path.exists(SOCK_FILE):
        payload = f"SHOW:{icon}::{title}::{subtitle}"
        if send_socket_command(SOCK_FILE, payload):
            sys.exit(0)

    # Write current PID
    with open(PID_FILE, "w") as f:
        f.write(str(os.getpid()))

    win = ToggleFlyoutWindow(icon, title, subtitle)
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
