#!/usr/bin/env python3
# =============================================================================
# Windows 8 Style Vertical Volume Flyout & OSD for Waybar
# Native Wayland LayerShell: perfectly anchored beneath the Waybar volume icon
# Supports:
#   --osd     : Temporary auto-dismiss OSD (1.5s timeout)
#   --toggle  : Interactive popup (click outside or Esc to dismiss)
# =============================================================================

import os
import sys
import signal
import socket
import threading
import subprocess
import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gtk, Gdk, GLib, GtkLayerShell

PID_FILE = "/tmp/waybar-volume-popup.pid"
SOCK_FILE = "/tmp/waybar-volume-popup.sock"
BRI_SOCK_FILE = "/tmp/waybar-brightness-popup.sock"
TOGGLE_SOCK_FILE = "/tmp/waybar-toggle-popup.sock"
OSD_TIMEOUT_MS = 1500


def get_volume_state():
    """Returns (volume_int 0..100, is_muted bool) via wpctl."""
    try:
        raw = subprocess.check_output(
            ["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"],
            text=True,
            timeout=0.8
        ).strip()
        is_muted = "[MUTED]" in raw
        parts = raw.split()
        if len(parts) >= 2:
            vol = int(round(float(parts[1]) * 100))
            return max(0, min(100, vol)), is_muted
    except Exception:
        pass
    return 50, False


def set_volume_state(vol_int):
    """Sets volume via wpctl."""
    val = max(0, min(100, vol_int)) / 100.0
    subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{val:.2f}"], check=False)


def toggle_mute_state():
    """Toggles mute via wpctl."""
    subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)


def get_volume_icon(vol, muted):
    if muted or vol == 0:
        return "󰝟"
    elif vol < 34:
        return "󰕿"
    elif vol < 67:
        return "󰖀"
    else:
        return "󰕾"


def is_proc_alive(pid):
    try:
        return pid > 0 and os.path.exists(f"/proc/{pid}/cmdline")
    except Exception:
        return False


def send_socket_command(cmd):
    """Deliver command to running instance via UNIX socket."""
    if os.path.exists(SOCK_FILE):
        try:
            s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
            s.settimeout(0.4)
            s.connect(SOCK_FILE)
            s.sendall((cmd + "\n").encode("utf-8"))
            s.close()
            return True
        except Exception:
            try:
                os.remove(SOCK_FILE)
            except OSError:
                pass
    return False


def start_hyprland_focus_listener(on_lost_focus):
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
        import time
        time.sleep(0.15)  # Allow initial launch to settle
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
                    if line.startswith("activewindow>>") or line.startswith("workspace>>") or line.startswith("focusedmon>>"):
                        GLib.idle_add(on_lost_focus)
                        return
        except Exception:
            pass

    t = threading.Thread(target=listener, daemon=True)
    t.start()


class VolumeFlyoutWindow(Gtk.Window):
    def __init__(self, mode="osd"):
        super().__init__()
        self.mode = mode
        self.osd_timer_id = None
        self.is_updating_slider = False
        self.has_cleaned_up = False

        # Dismiss brightness and toggle flyouts if currently active
        for sf in [BRI_SOCK_FILE, TOGGLE_SOCK_FILE]:
            try:
                if os.path.exists(sf):
                    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
                    s.settimeout(0.3)
                    s.connect(sf)
                    s.sendall(b"CLOSE\n")
                    s.close()
            except Exception:
                pass

        # Native Wayland LayerShell integration
        GtkLayerShell.init_for_window(self)
        GtkLayerShell.set_layer(self, GtkLayerShell.Layer.OVERLAY)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.TOP, True)
        GtkLayerShell.set_anchor(self, GtkLayerShell.Edge.RIGHT, True)

        # 8px below Waybar, centered beneath the Waybar volume speaker icon
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.TOP, 8)
        GtkLayerShell.set_margin(self, GtkLayerShell.Edge.RIGHT, 76)

        if self.mode == "osd":
            GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.NONE)
        else:
            GtkLayerShell.set_keyboard_mode(self, GtkLayerShell.KeyboardMode.ON_DEMAND)

        # Transparency support
        screen = self.get_screen()
        visual = screen.get_rgba_visual()
        if visual and screen.is_composited():
            self.set_visual(visual)

        self.apply_css()
        self.build_ui()
        self.setup_socket_server()

        # Auto-dismiss on click outside in BOTH modes
        start_hyprland_focus_listener(self.cleanup)

        if self.mode == "osd":
            self.reset_osd_timer()

        self.connect("key-press-event", self.on_key_press)
        self.connect("destroy", self.cleanup)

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

        .volume-flyout {
            background-color: alpha(@bg, 0.95);
            border: 2px solid alpha(@accent, 0.7);
            border-radius: 0px;
            padding: 10px 8px;
            box-shadow: 0 4px 18px rgba(0, 0, 0, 0.5);
            min-width: 48px;
        }

        .vol-icon-btn {
            background: transparent;
            border: none;
            padding: 2px;
            margin-bottom: 4px;
        }
        .vol-icon-btn:hover {
            background: alpha(@accent, 0.15);
        }

        .vol-icon {
            font-size: 18px;
            color: @accent;
        }
        .vol-icon.muted {
            color: #e06c75;
        }

        .vol-percent {
            font-size: 12px;
            font-weight: 700;
            color: @accent;
            margin-top: 6px;
        }

        scale.vertical {
            min-height: 140px;
            padding: 0;
            margin: 4px 0;
        }
        scale.vertical trough {
            background-color: alpha(@surface, 0.9);
            border-radius: 0px;
            min-width: 8px;
            border: 1px solid alpha(@accent, 0.3);
        }
        scale.vertical highlight {
            background-color: @accent;
            border-radius: 0px;
            min-width: 8px;
        }
        scale.vertical slider {
            min-width: 18px;
            min-height: 10px;
            margin: -5px -5px;
            border-radius: 0px;
            background-color: @accent;
            border: 1px solid alpha(#000000, 0.4);
            box-shadow: 0 1px 3px rgba(0,0,0,0.4);
        }
        scale.vertical slider:hover {
            background-color: #ffffff;
        }

        .mixer-btn {
            background: transparent;
            border: none;
            padding: 2px;
            margin-top: 4px;
            font-size: 12px;
            color: alpha(@fg, 0.6);
        }
        .mixer-btn:hover {
            color: @accent;
            background: alpha(@accent, 0.15);
        }
        """
        provider = Gtk.CssProvider()
        provider.load_from_data(css_data)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(),
            provider,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 10
        )

    def build_ui(self):
        container = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        container.get_style_context().add_class("volume-flyout")

        # Top: Speaker icon button (click to mute/unmute)
        self.icon_btn = Gtk.Button()
        self.icon_btn.get_style_context().add_class("vol-icon-btn")
        self.icon_lbl = Gtk.Label(label="󰕾")
        self.icon_lbl.get_style_context().add_class("vol-icon")
        self.icon_btn.add(self.icon_lbl)
        self.icon_btn.connect("clicked", self.on_mute_clicked)
        container.pack_start(self.icon_btn, False, False, 0)

        # Center: Inverted vertical scale (0 at bottom, 100 at top)
        self.scale = Gtk.Scale.new_with_range(Gtk.Orientation.VERTICAL, 0, 100, 1)
        self.scale.set_inverted(True)
        self.scale.set_draw_value(False)
        self.scale.connect("value-changed", self.on_slider_changed)
        self.scale.connect("scroll-event", self.on_scroll)
        container.pack_start(self.scale, True, True, 2)

        # Percentage label
        self.percent_lbl = Gtk.Label(label="80%")
        self.percent_lbl.get_style_context().add_class("vol-percent")
        container.pack_start(self.percent_lbl, False, False, 0)

        # Bottom: Mixer icon button to open pavucontrol
        self.mixer_btn = Gtk.Button()
        self.mixer_btn.get_style_context().add_class("mixer-btn")
        self.mixer_lbl = Gtk.Label(label="󰒓")
        self.mixer_btn.add(self.mixer_lbl)
        self.mixer_btn.set_tooltip_text("Open Volume Control (Pavucontrol)")
        self.mixer_btn.connect("clicked", self.on_open_mixer)
        container.pack_start(self.mixer_btn, False, False, 0)

        self.add(container)
        self.refresh_display()

    def refresh_display(self):
        vol, muted = get_volume_state()
        self.is_updating_slider = True
        self.scale.set_value(vol)
        self.is_updating_slider = False

        self.percent_lbl.set_text(f"{vol}%")
        icon_str = get_volume_icon(vol, muted)
        self.icon_lbl.set_text(icon_str)
        if muted:
            self.icon_lbl.get_style_context().add_class("muted")
        else:
            self.icon_lbl.get_style_context().remove_class("muted")

    def on_slider_changed(self, scale):
        if self.is_updating_slider:
            return
        vol = int(scale.get_value())
        set_volume_state(vol)
        self.percent_lbl.set_text(f"{vol}%")
        self.icon_lbl.set_text(get_volume_icon(vol, False))
        self.icon_lbl.get_style_context().remove_class("muted")
        if self.mode == "osd":
            self.reset_osd_timer()

    def on_scroll(self, widget, event):
        if event.direction == Gdk.ScrollDirection.UP:
            val = min(100, int(self.scale.get_value()) + 2)
            self.scale.set_value(val)
        elif event.direction == Gdk.ScrollDirection.DOWN:
            val = max(0, int(self.scale.get_value()) - 2)
            self.scale.set_value(val)
        return True

    def on_mute_clicked(self, _btn):
        toggle_mute_state()
        self.refresh_display()
        if self.mode == "osd":
            self.reset_osd_timer()

    def on_open_mixer(self, _btn):
        subprocess.Popen(["/home/delata/.config/waybar/scripts/volume-mixer-popup.py"])
        self.cleanup()

    def reset_osd_timer(self):
        if self.osd_timer_id is not None:
            GLib.source_remove(self.osd_timer_id)
        self.osd_timer_id = GLib.timeout_add(OSD_TIMEOUT_MS, self.cleanup)

    def on_key_press(self, widget, event):
        if event.keyval == Gdk.KEY_Escape or event.keyval == Gdk.KEY_q:
            self.cleanup()
            return True
        return False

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
                        data = conn.recv(128).decode("utf-8").strip()
                        conn.close()
                        if data == "CLOSE":
                            GLib.idle_add(self.cleanup)
                            break
                        elif data.startswith("UPDATE") or data == "PING":
                            GLib.idle_add(self.handle_socket_update)
                    except Exception:
                        break

            threading.Thread(target=accept_loop, daemon=True).start()
        except Exception as e:
            print("Socket setup error:", e, file=sys.stderr)

    def handle_socket_update(self):
        self.refresh_display()
        if self.mode == "osd":
            self.reset_osd_timer()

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
    mode = "osd"
    if "--toggle" in sys.argv:
        mode = "toggle"

    # If already running, handle toggle or update
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r") as f:
                old_pid = int(f.read().strip())
            if is_proc_alive(old_pid):
                if mode == "toggle":
                    send_socket_command("CLOSE")
                    try:
                        os.kill(old_pid, signal.SIGTERM)
                    except OSError:
                        pass
                    sys.exit(0)
                else:
                    if send_socket_command("UPDATE"):
                        sys.exit(0)
        except Exception:
            pass

    # Write current PID
    with open(PID_FILE, "w") as f:
        f.write(str(os.getpid()))

    win = VolumeFlyoutWindow(mode=mode)
    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
