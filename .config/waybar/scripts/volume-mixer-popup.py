#!/usr/bin/env python3
# =============================================================================
# Interactive Volume Mixer Popup for Waybar
# Compact 2-section layout: Master Output & Input, plus per-application streams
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
import re

PID_FILE = "/tmp/waybar-volume-mixer.pid"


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
                        if cls in ("waybar-volume-mixer", "volume-mixer-popup.py") or "Volume Mixer" in target:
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
            return "volume-mixer-popup.py" in cmd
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


def get_master_output_state():
    try:
        raw = subprocess.check_output(["wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@"], text=True, timeout=0.6).strip()
        is_muted = "[MUTED]" in raw
        parts = raw.split()
        vol = int(round(float(parts[1]) * 100)) if len(parts) >= 2 else 50
        return max(0, min(100, vol)), is_muted
    except Exception:
        return 50, False


def set_master_output_volume(vol_int):
    val = max(0, min(100, vol_int)) / 100.0
    subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{val:.2f}"], check=False)


def toggle_master_output_mute():
    subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"], check=False)


def get_master_input_state():
    try:
        raw = subprocess.check_output(["wpctl", "get-volume", "@DEFAULT_AUDIO_SOURCE@"], text=True, timeout=0.6).strip()
        is_muted = "[MUTED]" in raw
        parts = raw.split()
        vol = int(round(float(parts[1]) * 100)) if len(parts) >= 2 else 50
        return max(0, min(100, vol)), is_muted
    except Exception:
        return 50, False


def set_master_input_volume(vol_int):
    val = max(0, min(100, vol_int)) / 100.0
    subprocess.run(["wpctl", "set-volume", "@DEFAULT_AUDIO_SOURCE@", f"{val:.2f}"], check=False)


def toggle_master_input_mute():
    subprocess.run(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"], check=False)


def get_sinks():
    sinks = []
    current = None
    default_sink = ""
    try:
        default_sink = subprocess.check_output(["pactl", "get-default-sink"], text=True, timeout=0.8).strip()
    except Exception:
        pass

    try:
        out = subprocess.check_output(["pactl", "list", "sinks"], text=True, timeout=0.8)
        for line in out.splitlines():
            line = line.strip()
            m = re.match(r"Sink #(\d+)", line)
            if m:
                if current:
                    sinks.append(current)
                current = {"id": m.group(1), "name": "", "desc": "", "vol": 100, "muted": False}
                continue
            if current is None:
                continue
            if line.startswith("Name:"):
                current["name"] = line.split(":", 1)[1].strip()
            elif line.startswith("Description:"):
                current["desc"] = line.split(":", 1)[1].strip()
            elif line.startswith("Mute:"):
                current["muted"] = "yes" in line.lower()
            elif line.startswith("Volume:") and "%" in line:
                vm = re.search(r"(\d+)%", line)
                if vm:
                    current["vol"] = int(vm.group(1))
        if current:
            sinks.append(current)
    except Exception:
        pass
    return sinks, default_sink


def set_default_sink(name):
    subprocess.run(["pactl", "set-default-sink", name], check=False)


def get_sink_inputs():
    inputs = []
    current = None
    try:
        out = subprocess.check_output(["pactl", "list", "sink-inputs"], text=True, timeout=0.8)
        for line in out.splitlines():
            line = line.strip()
            m = re.match(r"Sink Input #(\d+)", line)
            if m:
                if current:
                    inputs.append(current)
                current = {"id": m.group(1), "name": "App", "vol": 100, "muted": False}
                continue
            if current is None:
                continue
            if line.startswith("application.name ="):
                current["name"] = line.split("=", 1)[1].strip().strip("\"")
            elif line.startswith("media.name =") and current["name"] == "App":
                current["name"] = line.split("=", 1)[1].strip().strip("\"")
            elif line.startswith("Mute:"):
                current["muted"] = "yes" in line.lower()
            elif line.startswith("Volume:") and "%" in line:
                vm = re.search(r"(\d+)%", line)
                if vm:
                    current["vol"] = int(vm.group(1))
        if current:
            inputs.append(current)
    except Exception:
        pass
    return inputs


def set_sink_input_volume(stream_id, vol):
    subprocess.run(["pactl", "set-sink-input-volume", str(stream_id), f"{vol}%"], check=False)


def toggle_sink_input_mute(stream_id):
    subprocess.run(["pactl", "set-sink-input-mute", str(stream_id), "toggle"], check=False)


def get_vol_icon(vol, muted):
    if muted or vol == 0:
        return "󰝟"
    elif vol < 34:
        return "󰕿"
    elif vol < 67:
        return "󰖀"
    else:
        return "󰕾"


def get_mic_icon(muted):
    return "󰍭" if muted else "󰍬"


def main():
    toggle_existing()

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gtk, Gdk, GLib

    GLib.set_prgname("waybar-volume-mixer")
    GLib.set_application_name("Waybar Volume Mixer")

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
    .mixer-container {
        padding: 14px 16px;
        background-color: @bg;
        border-radius: 12px;
    }
    .mixer-header {
        padding-bottom: 8px;
        border-bottom: 1px solid alpha(@accent, 0.35);
        margin-bottom: 8px;
    }
    .title-lbl {
        color: @accent;
        font-weight: 700;
        font-size: 13px;
    }
    .section-title {
        color: alpha(@accent, 0.85);
        font-size: 10px;
        font-weight: 700;
        letter-spacing: 0.5px;
        margin-top: 6px;
        margin-bottom: 2px;
    }
    .card-box {
        background-color: @surface;
        border-radius: 8px;
        padding: 8px 10px;
        margin: 3px 0;
    }
    .sink-combo {
        background-color: @elevated;
        color: @foreground;
        border: 1px solid alpha(@accent, 0.4);
        border-radius: 6px;
        padding: 2px 6px;
        font-size: 11px;
    }
    .icon-btn {
        background: transparent;
        border: none;
        padding: 4px;
        border-radius: 6px;
        font-size: 15px;
        color: @accent;
    }
    .icon-btn:hover {
        background-color: alpha(@accent, 0.15);
    }
    .icon-btn.muted {
        color: #e06c75;
    }
    .vol-pct {
        font-size: 11px;
        font-weight: 700;
        color: alpha(@fg, 0.8);
        min-width: 36px;
        margin-left: 6px;
    }
    scale.horizontal {
        min-width: 140px;
        padding: 0;
        margin: 0 4px;
    }
    scale.horizontal trough {
        background-color: alpha(@elevated, 0.9);
        border-radius: 4px;
        min-height: 6px;
    }
    scale.horizontal highlight {
        background-color: @accent;
        border-radius: 4px;
        min-height: 6px;
    }
    scale.horizontal slider {
        min-width: 12px;
        min-height: 12px;
        margin: -3px 0;
        border-radius: 6px;
        background-color: @accent;
        border: none;
    }
    scale.horizontal slider:hover {
        background-color: #ffffff;
    }
    .app-row {
        background-color: @surface;
        border-radius: 8px;
        padding: 6px 10px;
        margin: 2px 0;
    }
    .app-name {
        font-size: 11px;
        font-weight: 600;
        color: @foreground;
    }
    .pavu-link {
        font-size: 10px;
        color: alpha(@accent, 0.8);
        background: transparent;
        border: none;
        padding: 2px 6px;
        margin-top: 6px;
    }
    .pavu-link:hover {
        color: @accent;
        text-decoration: underline;
    }
    .empty-lbl {
        color: alpha(@fg, 0.5);
        font-size: 11px;
        font-style: italic;
        padding: 8px;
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
    win.set_title("Waybar Volume Mixer")
    win.set_role("waybar-volume-mixer")
    win.set_default_size(360, 440)
    win.set_decorated(False)
    win.set_skip_taskbar_hint(True)
    win.set_skip_pager_hint(True)

    outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    outer.get_style_context().add_class("mixer-container")

    # Header
    header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    header.get_style_context().add_class("mixer-header")
    title_lbl = Gtk.Label(label="󰕾  Volume Mixer")
    title_lbl.set_xalign(0.0)
    title_lbl.get_style_context().add_class("title-lbl")
    header.pack_start(title_lbl, True, True, 0)
    outer.pack_start(header, False, False, 0)

    # Master Controls Box
    master_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    master_box.get_style_context().add_class("card-box")

    # Output Device Selector
    sink_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    sink_lbl = Gtk.Label(label="Output:")
    sink_lbl.set_xalign(0.0)
    sink_lbl.get_style_context().add_class("section-title")
    sink_row.pack_start(sink_lbl, False, False, 0)

    sink_combo = Gtk.ComboBoxText()
    sink_combo.get_style_context().add_class("sink-combo")
    sink_row.pack_start(sink_combo, True, True, 0)
    master_box.pack_start(sink_row, False, False, 2)

    # Master Output Volume Row
    out_vol_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    out_mute_btn = Gtk.Button()
    out_mute_btn.get_style_context().add_class("icon-btn")
    out_mute_lbl = Gtk.Label(label="󰕾")
    out_mute_btn.add(out_mute_lbl)
    out_vol_row.pack_start(out_mute_btn, False, False, 0)

    out_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
    out_scale.set_draw_value(False)
    out_vol_row.pack_start(out_scale, True, True, 0)

    out_pct_lbl = Gtk.Label(label="100%")
    out_pct_lbl.get_style_context().add_class("vol-pct")
    out_vol_row.pack_end(out_pct_lbl, False, False, 0)
    master_box.pack_start(out_vol_row, False, False, 0)

    # Master Input (Mic) Volume Row
    in_vol_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    in_mute_btn = Gtk.Button()
    in_mute_btn.get_style_context().add_class("icon-btn")
    in_mute_lbl = Gtk.Label(label="󰍬")
    in_mute_btn.add(in_mute_lbl)
    in_vol_row.pack_start(in_mute_btn, False, False, 0)

    in_scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
    in_scale.set_draw_value(False)
    in_vol_row.pack_start(in_scale, True, True, 0)

    in_pct_lbl = Gtk.Label(label="100%")
    in_pct_lbl.get_style_context().add_class("vol-pct")
    in_vol_row.pack_end(in_pct_lbl, False, False, 0)
    master_box.pack_start(in_vol_row, False, False, 0)

    outer.pack_start(master_box, False, False, 0)

    # Applications Section Label
    app_sec_lbl = Gtk.Label(label="APPLICATIONS")
    app_sec_lbl.set_xalign(0.0)
    app_sec_lbl.get_style_context().add_class("section-title")
    outer.pack_start(app_sec_lbl, False, False, 4)

    # Application Streams List
    scroller = Gtk.ScrolledWindow()
    scroller.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    app_list_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    scroller.add(app_list_box)
    outer.pack_start(scroller, True, True, 0)

    # Footer: Advanced Pavucontrol Link
    footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
    pavu_btn = Gtk.Button(label="Open Advanced Volume Control (pavucontrol)…")
    pavu_btn.get_style_context().add_class("pavu-link")
    footer.pack_start(pavu_btn, False, False, 0)
    outer.pack_start(footer, False, False, 0)

    win.add(outer)

    # State variables
    updating_out_slider = False
    updating_in_slider = False
    sink_map = []  # List of (name, desc)

    def cleanup(*args):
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

    pavu_btn.connect("clicked", lambda _b: (subprocess.Popen(["pavucontrol"]), cleanup()))

    # --- Master Output Events ---
    def on_out_scale_changed(scale):
        nonlocal updating_out_slider
        if updating_out_slider:
            return
        vol = int(scale.get_value())
        set_master_output_volume(vol)
        out_pct_lbl.set_text(f"{vol}%")
        out_mute_lbl.set_text(get_vol_icon(vol, False))
        out_mute_lbl.get_style_context().remove_class("muted")

    out_scale.connect("value-changed", on_out_scale_changed)

    def on_out_mute_clicked(_btn):
        toggle_master_output_mute()
        refresh_master_controls()

    out_mute_btn.connect("clicked", on_out_mute_clicked)

    # --- Master Input Events ---
    def on_in_scale_changed(scale):
        nonlocal updating_in_slider
        if updating_in_slider:
            return
        vol = int(scale.get_value())
        set_master_input_volume(vol)
        in_pct_lbl.set_text(f"{vol}%")
        in_mute_lbl.set_text(get_mic_icon(False))
        in_mute_lbl.get_style_context().remove_class("muted")

    in_scale.connect("value-changed", on_in_scale_changed)

    def on_in_mute_clicked(_btn):
        toggle_master_input_mute()
        refresh_master_controls()

    in_mute_btn.connect("clicked", on_in_mute_clicked)

    # --- Output Switcher Event ---
    def on_sink_combo_changed(combo):
        idx = combo.get_active()
        if idx >= 0 and idx < len(sink_map):
            sink_name = sink_map[idx][0]
            set_default_sink(sink_name)
            time.sleep(0.1)
            refresh_master_controls()

    sink_combo.connect("changed", on_sink_combo_changed)

    def refresh_sinks():
        nonlocal sink_map
        sinks, default_sink = get_sinks()
        sink_combo.handler_block_by_func(on_sink_combo_changed)
        sink_combo.remove_all()
        sink_map = []
        active_idx = 0
        for i, s in enumerate(sinks):
            display_name = s["desc"] if s["desc"] else s["name"]
            # Shorten very long names cleanly
            if "DisplayPort" in display_name:
                display_name = "HDMI / DP Output"
            elif "Speaker" in display_name:
                display_name = "Built-in Speaker"
            sink_map.append((s["name"], display_name))
            sink_combo.append_text(display_name)
            if s["name"] == default_sink:
                active_idx = i
        if sink_map:
            sink_combo.set_active(active_idx)
        sink_combo.handler_unblock_by_func(on_sink_combo_changed)

    def refresh_master_controls():
        nonlocal updating_out_slider, updating_in_slider
        out_vol, out_muted = get_master_output_state()
        updating_out_slider = True
        out_scale.set_value(out_vol)
        updating_out_slider = False
        out_pct_lbl.set_text(f"{out_vol}%")
        out_mute_lbl.set_text(get_vol_icon(out_vol, out_muted))
        if out_muted:
            out_mute_lbl.get_style_context().add_class("muted")
        else:
            out_mute_lbl.get_style_context().remove_class("muted")

        in_vol, in_muted = get_master_input_state()
        updating_in_slider = True
        in_scale.set_value(in_vol)
        updating_in_slider = False
        in_pct_lbl.set_text(f"{in_vol}%")
        in_mute_lbl.set_text(get_mic_icon(in_muted))
        if in_muted:
            in_mute_lbl.get_style_context().add_class("muted")
        else:
            in_mute_lbl.get_style_context().remove_class("muted")

    def make_app_row(app):
        row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        row.get_style_context().add_class("app-row")

        # Top line: Name
        name_lbl = Gtk.Label(label=app["name"])
        name_lbl.set_xalign(0.0)
        name_lbl.get_style_context().add_class("app-name")
        row.pack_start(name_lbl, False, False, 0)

        # Bottom line: Mute btn, slider, pct
        ctrl_line = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        mute_btn = Gtk.Button()
        mute_btn.get_style_context().add_class("icon-btn")
        mute_lbl = Gtk.Label(label=get_vol_icon(app["vol"], app["muted"]))
        if app["muted"]:
            mute_lbl.get_style_context().add_class("muted")
        mute_btn.add(mute_lbl)
        ctrl_line.pack_start(mute_btn, False, False, 0)

        scale = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        scale.set_draw_value(False)
        scale.set_value(app["vol"])
        ctrl_line.pack_start(scale, True, True, 0)

        pct_lbl = Gtk.Label(label=f"{app['vol']}%")
        pct_lbl.get_style_context().add_class("vol-pct")
        ctrl_line.pack_end(pct_lbl, False, False, 0)
        row.pack_start(ctrl_line, False, False, 0)

        stream_id = app["id"]
        updating_local = False

        def on_app_scale_changed(sc):
            nonlocal updating_local
            if updating_local:
                return
            v = int(sc.get_value())
            set_sink_input_volume(stream_id, v)
            pct_lbl.set_text(f"{v}%")
            mute_lbl.set_text(get_vol_icon(v, False))
            mute_lbl.get_style_context().remove_class("muted")

        scale.connect("value-changed", on_app_scale_changed)

        def on_app_mute(_b):
            toggle_sink_input_mute(stream_id)
            time.sleep(0.08)
            refresh_apps()

        mute_btn.connect("clicked", on_app_mute)
        return row

    def refresh_apps():
        for child in app_list_box.get_children():
            app_list_box.remove(child)

        apps = get_sink_inputs()
        if not apps:
            empty = Gtk.Label(label="No applications playing audio.")
            empty.get_style_context().add_class("empty-lbl")
            app_list_box.pack_start(empty, True, True, 10)
        else:
            for app in apps:
                app_list_box.pack_start(make_app_row(app), False, False, 0)
        app_list_box.show_all()

    refresh_sinks()
    refresh_master_controls()
    refresh_apps()

    win.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
