#!/usr/bin/env python3
# =============================================================================
# Interactive Wi-Fi Popup for Waybar (Sumi Ink & Washi Parchment Aesthetic)
# Closes on focus-out / click-outside / Escape / toggle click
# =============================================================================

import os
import sys
import signal
import time
import socket
import threading
import subprocess

PID_FILE = "/tmp/waybar-wifi-popup.pid"


def notify(title, msg, urgency="normal"):
    try:
        subprocess.run(["dunstify", "-u", urgency, "-t", "2500", title, msg], check=False)
    except Exception:
        pass


def start_hyprland_ipc_listener(on_lost_focus):
    """
    Listens to Hyprland socket2. Closes popup immediately if user clicks outside
    (active window changes) or switches workspaces.
    """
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
                        if cls in ("waybar-wifi-popup", "wifi-popup.py") or "Waybar Wi-Fi" in target:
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


def is_wifi_popup_proc(pid):
    try:
        if pid <= 0 or pid == os.getpid():
            return False
        cmdline_path = f"/proc/{pid}/cmdline"
        if not os.path.exists(cmdline_path):
            return False
        with open(cmdline_path, "rb") as f:
            cmd = f.read().decode("utf-8", "ignore")
            return "wifi-popup.py" in cmd
    except Exception:
        return False


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                content = f.read().strip()
            if content.isdigit():
                old_pid = int(content)
                if is_wifi_popup_proc(old_pid):
                    try:
                        os.kill(old_pid, signal.SIGTERM)
                    except OSError:
                        pass
                    try:
                        os.remove(PID_FILE)
                    except OSError:
                        pass
                    sys.exit(0)
            try:
                os.remove(PID_FILE)
            except OSError:
                pass
        except Exception:
            try:
                os.remove(PID_FILE)
            except OSError:
                pass


def cleanup(*_args):
    try:
        if os.path.exists(PID_FILE):
            os.remove(PID_FILE)
    except OSError:
        pass
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        if Gtk.main_level() > 0:
            Gtk.main_quit()
    except Exception:
        pass
    sys.exit(0)


def scan_networks():
    """Returns cached list of networks instantly without --rescan yes."""
    try:
        raw = subprocess.check_output(
            ["nmcli", "-t", "-c", "no", "--fields", "IN-USE,SECURITY,SSID,BARS,SIGNAL", "device", "wifi", "list", "--rescan", "no"],
            text=True,
            stderr=subprocess.DEVNULL
        )
    except Exception:
        return []

    seen = set()
    networks = []
    for line in raw.splitlines():
        line = line.strip()
        if not line:
            continue
        parts = line.split(":")
        if len(parts) < 5:
            continue
        in_use = (parts[0] == "*")
        sec = parts[1] if parts[1] else "Open"
        # SSID can contain escaped colons, parts 2..len-2
        ssid = ":".join(parts[2:-2]).replace("\\:", ":")
        bars = parts[-2]
        try:
            signal_pct = int(parts[-1])
        except ValueError:
            signal_pct = 0

        if not ssid or ssid == "--" or ssid in seen:
            continue
        seen.add(ssid)

        networks.append({
            "in_use": in_use,
            "security": sec,
            "ssid": ssid,
            "bars": bars,
            "signal": signal_pct
        })

    return networks


def main():
    toggle_existing()

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gtk, Gdk, GLib, Pango

    GLib.set_prgname("waybar-wifi-popup")
    GLib.set_application_name("Waybar Wi-Fi")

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
    .wifi-container {
        padding: 10px 12px;
        background-color: @bg;
        border-radius: 12px;
    }
    .wifi-header {
        padding-bottom: 6px;
        border-bottom: 1px solid alpha(@accent, 0.35);
        margin-bottom: 6px;
    }
    .title-lbl {
        color: @accent;
        font-weight: 700;
        font-size: 13px;
    }
    .rescan-btn {
        background-color: @surface;
        color: @accent;
        border: 1px solid alpha(@accent, 0.45);
        border-radius: 6px;
        padding: 2px 8px;
        font-size: 11px;
        font-weight: 600;
    }
    .rescan-btn:hover {
        background-color: @accent;
        color: @bg;
    }
    .net-row {
        background-color: @surface;
        border-radius: 8px;
        padding: 6px 10px;
        margin: 2px 0;
        transition: all 0.15s ease;
    }
    .net-row:hover {
        background-color: @elevated;
    }
    .net-row.active-net {
        border: 1px solid @accent;
        background-color: alpha(@accent, 0.15);
    }
    label.net-ssid {
        color: @foreground;
        font-size: 12px;
        font-weight: 600;
    }
    label.net-meta {
        color: @muted;
        font-size: 11px;
    }
    label.net-sec-badge {
        color: @accent;
        font-size: 10px;
        background-color: alpha(@accent, 0.20);
        border-radius: 4px;
        padding: 1px 5px;
    }
    label.active-badge {
        color: @bg;
        background-color: @accent;
        font-size: 10px;
        font-weight: 700;
        border-radius: 4px;
        padding: 1px 5px;
    }
    .pwd-entry {
        background-color: @bg;
        color: @foreground;
        border: 1px solid @accent;
        border-radius: 6px;
        padding: 4px 8px;
        font-size: 11px;
    }
    .pwd-btn {
        background-color: @accent;
        color: @bg;
        border-radius: 6px;
        padding: 2px 10px;
        font-size: 11px;
        font-weight: 700;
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
    win.set_title("Waybar Wi-Fi")
    win.set_role("waybar-wifi-popup")
    win.set_default_size(340, 360)
    win.set_decorated(False)
    win.set_skip_taskbar_hint(True)
    win.set_skip_pager_hint(True)

    outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    outer.get_style_context().add_class("wifi-container")

    # Header Box
    header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    header.get_style_context().add_class("wifi-header")

    title_lbl = Gtk.Label(label="󰤨  Wi-Fi Networks")
    title_lbl.set_xalign(0.0)
    title_lbl.get_style_context().add_class("title-lbl")
    header.pack_start(title_lbl, True, True, 0)

    rescan_btn = Gtk.Button(label="󰑐  Rescan")
    rescan_btn.get_style_context().add_class("rescan-btn")
    header.pack_end(rescan_btn, False, False, 0)
    outer.pack_start(header, False, False, 0)

    # Scrolled List
    scroller = Gtk.ScrolledWindow()
    scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    scroller.set_propagate_natural_height(True)
    scroller.set_min_content_height(250)

    net_listbox = Gtk.ListBox()
    net_listbox.set_selection_mode(Gtk.SelectionMode.NONE)
    net_listbox.get_style_context().add_class("net-list")
    scroller.add(net_listbox)
    outer.pack_start(scroller, True, True, 2)

    active_pwd_box = None

    def connect_to_network(ssid, password=None):
        def worker():
            cmd = ["nmcli", "dev", "wifi", "connect", ssid]
            if password:
                cmd.extend(["password", password])
            res = subprocess.run(cmd, capture_output=True, text=True)
            if res.returncode == 0:
                notify("Network", f"Connected to {ssid}", "normal")
            else:
                notify("Network", f"Failed to connect to {ssid}: {res.stderr.strip() or res.stdout.strip()}", "critical")
            GLib.idle_add(refresh_networks)
        threading.Thread(target=worker, daemon=True).start()

    def make_row(net):
        row = Gtk.ListBoxRow()
        row_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        row_box.get_style_context().add_class("net-row")
        if net["in_use"]:
            row_box.get_style_context().add_class("active-net")

        main_line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)

        ssid_lbl = Gtk.Label(label=net["ssid"])
        ssid_lbl.set_xalign(0.0)
        ssid_lbl.set_ellipsize(Pango.EllipsizeMode.END)
        ssid_lbl.set_max_width_chars(20)
        ssid_lbl.get_style_context().add_class("net-ssid")
        main_line.pack_start(ssid_lbl, True, True, 0)

        # Signal bars & security
        bars_lbl = Gtk.Label(label=net["bars"])
        bars_lbl.get_style_context().add_class("net-meta")
        main_line.pack_end(bars_lbl, False, False, 0)

        if net["in_use"]:
            badge = Gtk.Label(label="Connected")
            badge.get_style_context().add_class("active-badge")
            main_line.pack_end(badge, False, False, 2)
        elif net["security"] == "Open":
            sec_lbl = Gtk.Label(label="Open")
            sec_lbl.get_style_context().add_class("net-sec-badge")
            main_line.pack_end(sec_lbl, False, False, 2)
        else:
            sec_short = "WPA" if "WPA" in net["security"] else net["security"]
            sec_lbl = Gtk.Label(label=sec_short)
            sec_lbl.get_style_context().add_class("net-sec-badge")
            main_line.pack_end(sec_lbl, False, False, 2)

        row_box.pack_start(main_line, True, True, 0)

        # Inline password form container (hidden by default)
        pwd_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        pwd_box.set_no_show_all(True)
        pwd_entry = Gtk.Entry()
        pwd_entry.set_visibility(False)
        pwd_entry.set_placeholder_text("Password…")
        pwd_entry.get_style_context().add_class("pwd-entry")
        pwd_box.pack_start(pwd_entry, True, True, 0)

        connect_btn = Gtk.Button(label="Connect")
        connect_btn.get_style_context().add_class("pwd-btn")
        pwd_box.pack_end(connect_btn, False, False, 0)
        row_box.pack_start(pwd_box, False, False, 2)

        def on_connect_click(_b=None):
            pwd = pwd_entry.get_text().strip()
            if pwd:
                pwd_box.hide()
                connect_to_network(net["ssid"], pwd)

        connect_btn.connect("clicked", on_connect_click)
        pwd_entry.connect("activate", on_connect_click)

        def on_row_clicked(_event_box, _event):
            nonlocal active_pwd_box
            if net["in_use"]:
                return False
            # Check if network profile exists
            check = subprocess.run(["nmcli", "-t", "-f", "NAME", "connection", "show"], capture_output=True, text=True)
            saved = any(line.strip() == net["ssid"] for line in check.stdout.splitlines())
            if saved or net["security"] == "Open":
                connect_to_network(net["ssid"])
            else:
                if active_pwd_box and active_pwd_box != pwd_box:
                    active_pwd_box.hide()
                pwd_box.set_no_show_all(False)
                pwd_box.show_all()
                pwd_entry.grab_focus()
                active_pwd_box = pwd_box
            return True

        ev_box = Gtk.EventBox()
        ev_box.connect("button-press-event", on_row_clicked)
        ev_box.add(row_box)
        row.add(ev_box)
        return row

    def refresh_networks():
        for child in net_listbox.get_children():
            net_listbox.remove(child)
        networks = scan_networks()
        if not networks:
            empty_lbl = Gtk.Label(label="No Wi-Fi networks found.")
            empty_lbl.get_style_context().add_class("net-meta")
            net_listbox.add(empty_lbl)
        else:
            for net in networks:
                net_listbox.add(make_row(net))
        net_listbox.show_all()

    def on_rescan_clicked(_btn):
        notify("Network", "Rescanning Wi-Fi networks…", "low")
        def worker():
            subprocess.run(["nmcli", "dev", "wifi", "rescan"], capture_output=True)
            time.sleep(1.8)
            GLib.idle_add(refresh_networks)
        threading.Thread(target=worker, daemon=True).start()

    rescan_btn.connect("clicked", on_rescan_clicked)

    # Initial population
    refresh_networks()

    # Focus tracking & Auto-close on click outside
    has_gained_focus = False

    def arm_focus_tracking():
        nonlocal has_gained_focus
        if win.is_active():
            has_gained_focus = True
        return False

    GLib.timeout_add(250, arm_focus_tracking)

    def on_is_active(_widget, _pspec):
        nonlocal has_gained_focus
        if win.is_active():
            has_gained_focus = True
        elif has_gained_focus:
            cleanup()

    def on_focus_out(_widget, _event):
        if has_gained_focus:
            cleanup()
        return False

    win.connect("notify::is-active", on_is_active)
    win.connect("focus-out-event", on_focus_out)
    start_hyprland_ipc_listener(cleanup)

    def on_key_press(_widget, event):
        if event.keyval == Gdk.KEY_Escape:
            cleanup()
            return True
        return False

    win.connect("key-press-event", on_key_press)
    win.connect("destroy", cleanup)

    win.add(outer)
    win.show_all()
    win.present()
    Gtk.main()


if __name__ == "__main__":
    main()
