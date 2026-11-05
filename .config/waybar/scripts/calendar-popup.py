#!/usr/bin/env python3
"""
Standalone GTK3 Calendar & Reminder Popup for Waybar Clock
Theme: Sumi Ink & Washi Parchment (#161618 charcoal, #c4bca6 parchment, #85867c sage)
Toggles open/closed when invoked from Waybar clock on-click.
Includes lightweight local reminder management stored in calendar-events.json.
"""
import atexit
import datetime
import json
import os
import signal
import socket
import sys
import threading
import time

PID_FILE = f"/run/user/{os.getuid()}/waybar-calendar-popup.pid"
EVENTS_FILE = os.path.expanduser("~/.config/waybar/scripts/calendar-events.json")


def load_events():
    if os.path.exists(EVENTS_FILE):
        try:
            with open(EVENTS_FILE, "r", encoding="utf-8") as f:
                data = json.load(f)
                if isinstance(data, dict):
                    return data
        except Exception:
            pass
    return {}


def save_events(events):
    os.makedirs(os.path.dirname(EVENTS_FILE), exist_ok=True)
    temp_file = EVENTS_FILE + ".tmp"
    try:
        with open(temp_file, "w", encoding="utf-8") as f:
            json.dump(events, f, indent=2, ensure_ascii=False)
        os.replace(temp_file, EVENTS_FILE)
    except Exception:
        if os.path.exists(temp_file):
            try:
                os.remove(temp_file)
            except OSError:
                pass


def start_hyprland_ipc_listener(on_lost_focus):
    """
    Listens to Hyprland's socket2 IPC stream.
    Closes the popup immediately if the active window changes away from the popup,
    or if the user changes workspaces or monitors.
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
        time.sleep(0.2)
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
                        if cls != "waybar-calendar-popup":
                            import gi
                            gi.require_version("Gtk", "3.0")
                            from gi.repository import GLib
                            GLib.idle_add(on_lost_focus)
                            return
                    elif line.startswith("workspace>>") or line.startswith("focusedmon>>"):
                        import gi
                        gi.require_version("Gtk", "3.0")
                        from gi.repository import GLib
                        GLib.idle_add(on_lost_focus)
                        return
        except Exception:
            pass

    t = threading.Thread(target=listener, daemon=True)
    t.start()


def toggle_existing():
    if os.path.exists(PID_FILE):
        try:
            with open(PID_FILE, "r", encoding="utf-8") as f:
                old_pid = int(f.read().strip())
            if old_pid != os.getpid():
                os.kill(old_pid, signal.SIGTERM)
                try:
                    os.remove(PID_FILE)
                except OSError:
                    pass
                sys.exit(0)
        except (ValueError, ProcessLookupError, PermissionError, OSError):
            try:
                os.remove(PID_FILE)
            except OSError:
                pass


def cleanup_pid():
    try:
        if os.path.exists(PID_FILE):
            with open(PID_FILE, "r", encoding="utf-8") as f:
                content = f.read().strip()
            if content == str(os.getpid()):
                os.remove(PID_FILE)
    except Exception:
        pass


atexit.register(cleanup_pid)


def cleanup(*_args):
    cleanup_pid()
    try:
        import gi
        gi.require_version("Gtk", "3.0")
        from gi.repository import Gtk
        if Gtk.main_level() > 0:
            Gtk.main_quit()
    except Exception:
        pass
    sys.exit(0)


def main():
    toggle_existing()

    with open(PID_FILE, "w", encoding="utf-8") as f:
        f.write(str(os.getpid()))

    signal.signal(signal.SIGTERM, cleanup)
    signal.signal(signal.SIGINT, cleanup)

    import gi
    gi.require_version("Gtk", "3.0")
    gi.require_version("Gdk", "3.0")
    from gi.repository import Gdk, GLib, Gtk

    GLib.set_prgname("waybar-calendar-popup")
    GLib.set_application_name("Waybar Calendar")

    css = b"""
    @import url("file:///home/delata/.config/waybar/colors.css");
    @define-color foreground @fg;

    * {
        font-family: "JetBrainsMono Nerd Font", "JetBrainsMonoNL Nerd Font", monospace;
    }
    window, window.csd, decoration {
        background-color: @bg;
        color: @foreground;
        border: 2px solid alpha(@accent, 0.6);
        border-radius: 10px;
        box-shadow: none;
        margin: 0;
    }
    decoration {
        border: none;
    }
    .cal-container {
        padding: 10px 12px;
        background-color: @bg;
        border-radius: 10px;
    }
    .cal-header {
        color: @accent;
        font-weight: 700;
        font-size: 13px;
        padding-bottom: 4px;
        border-bottom: 1px solid alpha(@accent, 0.35);
        margin-bottom: 4px;
    }
    .cal-btn {
        background-color: @surface;
        color: @accent;
        border: 1px solid alpha(@accent, 0.45);
        border-radius: 6px;
        padding: 2px 8px;
        font-size: 11px;
        font-weight: 600;
    }
    .cal-btn:hover {
        background-color: @accent;
        color: @bg;
    }
    calendar {
        background-color: @surface;
        color: @foreground;
        border: 1px solid alpha(@accent, 0.3);
        border-radius: 8px;
        padding: 4px 6px;
        font-size: 12px;
    }
    calendar.header {
        background-color: transparent;
        color: @accent;
        font-weight: 700;
        border: none;
        border-bottom: 1px solid alpha(@accent, 0.25);
        padding: 4px 6px;
        margin-bottom: 6px;
        font-size: 13px;
    }
    calendar.button {
        color: @accent;
        background-color: transparent;
        border-radius: 4px;
        padding: 2px 6px;
    }
    calendar.button:hover {
        color: @bg;
        background-color: @accent;
    }
    calendar:active {
        color: @accent;
        font-weight: 800;
        text-decoration: underline;
    }
    calendar:selected,
    calendar:selected:active {
        background-color: @accent;
        color: @bg;
        font-weight: 700;
        border-radius: 4px;
        text-decoration: none;
    }
    calendar.highlight {
        color: @accent;
        font-weight: 700;
    }
    calendar:indeterminate {
        color: alpha(@foreground, 0.45);
    }

    /* Reminders Section */
    .rem-header-box {
        border-top: 1px solid alpha(@accent, 0.35);
        padding-top: 6px;
        margin-top: 4px;
    }
    .rem-header-title {
        color: @accent;
        font-size: 12px;
        font-weight: 700;
    }
    .rem-collapse-btn {
        background-color: transparent;
        color: alpha(@foreground, 0.60);
        border: none;
        padding: 1px 6px;
        font-size: 11px;
        border-radius: 4px;
    }
    .rem-collapse-btn:hover {
        color: @accent;
        background-color: alpha(@accent, 0.15);
    }
    .rem-prompt-btn {
        background-color: alpha(@surface, 0.65);
        color: alpha(@foreground, 0.85);
        border: 1px dashed alpha(@accent, 0.40);
        border-radius: 6px;
        padding: 6px 10px;
        font-size: 11.5px;
        font-weight: 600;
        margin-top: 4px;
        transition: all 0.2s ease;
    }
    .rem-prompt-btn:hover {
        background-color: alpha(@accent, 0.18);
        border-color: @accent;
        color: @accent;
    }
    .rem-scroll {
        background-color: transparent;
        border: none;
    }
    .rem-item {
        background-color: alpha(@surface, 0.65);
        border: 1px solid alpha(@accent, 0.25);
        border-radius: 5px;
        padding: 3px 6px;
    }
    .rem-bullet {
        color: @accent;
        font-size: 11px;
    }
    .rem-text {
        color: @foreground;
        font-size: 11px;
    }
    .rem-del-btn {
        background-color: transparent;
        color: alpha(@foreground, 0.55);
        border: none;
        padding: 1px 4px;
        font-size: 11px;
        border-radius: 4px;
    }
    .rem-del-btn:hover {
        color: @critical;
        background-color: alpha(@critical, 0.15);
    }
    .rem-empty {
        color: alpha(@foreground, 0.5);
        font-size: 11px;
        font-style: italic;
        padding: 6px 0;
    }
    .rem-entry {
        background-color: @surface;
        color: @foreground;
        border: 1px solid alpha(@accent, 0.45);
        border-radius: 5px;
        padding: 3px 6px;
        font-size: 11px;
    }
    .rem-entry:focus {
        border-color: @accent;
        box-shadow: none;
    }
    .rem-add-btn {
        background-color: @surface;
        color: @accent;
        border: 1px solid alpha(@accent, 0.45);
        border-radius: 5px;
        padding: 2px 8px;
        font-size: 11px;
        font-weight: 700;
    }
    .rem-add-btn:hover {
        background-color: @accent;
        color: @bg;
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
    win.set_title("Waybar Calendar")
    win.set_role("waybar-calendar-popup")
    win.set_default_size(348, 1)
    win.set_decorated(False)
    win.set_skip_taskbar_hint(True)
    win.set_skip_pager_hint(True)

    events = load_events()
    user_expanded = False

    outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
    outer.get_style_context().add_class("cal-container")

    # Top Header Box
    header_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    header_box.get_style_context().add_class("cal-header")

    now = datetime.date.today()
    title_lbl = Gtk.Label(label=now.strftime("󰃭  %a, %b %d %Y"))
    title_lbl.set_xalign(0.0)
    header_box.pack_start(title_lbl, True, True, 0)

    cal = Gtk.Calendar()
    cal.set_display_options(
        Gtk.CalendarDisplayOptions.SHOW_HEADING
        | Gtk.CalendarDisplayOptions.SHOW_DAY_NAMES
        | Gtk.CalendarDisplayOptions.SHOW_WEEK_NUMBERS
    )

    def on_today_clicked(_btn):
        today = datetime.date.today()
        cal.select_month(today.month - 1, today.year)
        cal.select_day(today.day)

    today_btn = Gtk.Button(label="Today")
    today_btn.get_style_context().add_class("cal-btn")
    today_btn.connect("clicked", on_today_clicked)
    header_box.pack_end(today_btn, False, False, 0)

    # Reminders Toggle Badge in Header
    rem_badge = Gtk.Button(label="󰥔")
    rem_badge.get_style_context().add_class("cal-btn")
    rem_badge.set_tooltip_text("Toggle reminders panel")
    header_box.pack_end(rem_badge, False, False, 0)

    outer.pack_start(header_box, False, False, 0)

    # Calendar Grid (pack False, False so it keeps natural height and centered numbers)
    outer.pack_start(cal, False, False, 0)

    # Collapsible Reminders Section Container
    rem_container = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)

    # Reminders Header Box
    rem_header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    rem_header.get_style_context().add_class("rem-header-box")
    rem_title = Gtk.Label(label="󰥔  Reminders")
    rem_title.get_style_context().add_class("rem-header-title")
    rem_title.set_xalign(0.0)
    rem_header.pack_start(rem_title, True, True, 0)

    collapse_btn = Gtk.Button(label="▲")
    collapse_btn.get_style_context().add_class("rem-collapse-btn")
    collapse_btn.set_tooltip_text("Collapse reminders")
    rem_header.pack_end(collapse_btn, False, False, 0)
    rem_container.pack_start(rem_header, False, False, 0)

    # Reminders Scrolled List
    scroll = Gtk.ScrolledWindow()
    scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
    scroll.set_min_content_height(45)
    scroll.set_max_content_height(75)
    scroll.get_style_context().add_class("rem-scroll")

    rem_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
    scroll.add(rem_box)
    rem_container.pack_start(scroll, False, False, 0)

    # Add Reminder Entry & Button
    input_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
    entry = Gtk.Entry()
    entry.set_placeholder_text("Add reminder (press Enter)...")
    entry.get_style_context().add_class("rem-entry")
    input_box.pack_start(entry, True, True, 0)

    add_btn = Gtk.Button(label="Add")
    add_btn.get_style_context().add_class("rem-add-btn")
    input_box.pack_end(add_btn, False, False, 0)
    rem_container.pack_start(input_box, False, False, 0)

    outer.pack_start(rem_container, False, False, 0)

    # Compact prompt button (shown when selected date has no reminders)
    prompt_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
    prompt_btn = Gtk.Button(label="󰥔  + Add reminder")
    prompt_btn.get_style_context().add_class("rem-prompt-btn")
    prompt_btn.set_hexpand(True)
    prompt_box.pack_start(prompt_btn, True, True, 0)
    outer.pack_start(prompt_box, False, False, 0)

    win.add(outer)

    def on_prompt_clicked(_btn):
        nonlocal user_expanded
        user_expanded = True
        refresh_reminders()
        entry.grab_focus()

    prompt_btn.connect("clicked", on_prompt_clicked)

    def on_collapse_clicked(_btn):
        nonlocal user_expanded
        user_expanded = False
        refresh_reminders()

    collapse_btn.connect("clicked", on_collapse_clicked)

    def on_toggle_badge(_btn):
        nonlocal user_expanded
        user_expanded = not user_expanded
        refresh_reminders()
        if user_expanded:
            entry.grab_focus()

    rem_badge.connect("clicked", on_toggle_badge)

    def get_selected_date_str():
        year, month_0, day = cal.get_date()
        month = month_0 + 1
        return f"{year:04d}-{month:02d}-{day:02d}", year, month, day

    def update_calendar_marks():
        year, month_0, _ = cal.get_date()
        month = month_0 + 1
        cal.clear_marks()
        prefix = f"{year:04d}-{month:02d}-"
        for date_key, rem_list in events.items():
            if date_key.startswith(prefix) and rem_list:
                try:
                    d = int(date_key.split("-")[2])
                    cal.mark_day(d)
                except ValueError:
                    pass

    def refresh_reminders():
        date_key, year, month, day = get_selected_date_str()
        d_obj = datetime.date(year, month, day)
        date_disp = d_obj.strftime("%b %d")
        day_reminders = events.get(date_key, [])
        count = len(day_reminders)

        if count > 0:
            rem_badge.set_label(f"󰥔 {count}")
            rem_title.set_text(f"󰥔  Reminders — {date_disp} ({count})")
        else:
            rem_badge.set_label("󰥔 +")
            rem_title.set_text(f"󰥔  Reminders — {date_disp}")

        prompt_btn.set_label(f"󰥔  + Add reminder for {date_disp}")

        for child in rem_box.get_children():
            rem_box.remove(child)

        for idx, text in enumerate(day_reminders):
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
            row.get_style_context().add_class("rem-item")

            bul = Gtk.Label(label="•")
            bul.get_style_context().add_class("rem-bullet")
            row.pack_start(bul, False, False, 0)

            lbl = Gtk.Label(label=text)
            lbl.get_style_context().add_class("rem-text")
            lbl.set_xalign(0.0)
            lbl.set_line_wrap(True)
            row.pack_start(lbl, True, True, 0)

            del_btn = Gtk.Button(label="✕")
            del_btn.get_style_context().add_class("rem-del-btn")

            def make_delete_handler(curr_idx):
                def on_delete(_btn):
                    current_date_key, _, _, _ = get_selected_date_str()
                    rem_list = events.get(current_date_key, [])
                    if 0 <= curr_idx < len(rem_list):
                        rem_list.pop(curr_idx)
                        if not rem_list:
                            events.pop(current_date_key, None)
                        save_events(events)
                        refresh_reminders()
                        update_calendar_marks()
                return on_delete

            del_btn.connect("clicked", make_delete_handler(idx))
            row.pack_end(del_btn, False, False, 0)
            rem_box.pack_start(row, False, False, 0)

        if count > 0 or user_expanded:
            prompt_box.hide()
            rem_container.show_all()
            if count == 0:
                scroll.hide()
            else:
                scroll.show_all()
        else:
            rem_container.hide()
            prompt_box.show_all()

        win.resize(348, 1)

    def on_add_reminder(_widget):
        text = entry.get_text().strip()
        if not text:
            return
        date_key, _, _, _ = get_selected_date_str()
        if date_key not in events:
            events[date_key] = []
        events[date_key].append(text)
        save_events(events)
        entry.set_text("")
        refresh_reminders()
        update_calendar_marks()

    entry.connect("activate", on_add_reminder)
    add_btn.connect("clicked", on_add_reminder)

    def on_day_selected(_cal):
        nonlocal user_expanded
        user_expanded = False
        refresh_reminders()

    def on_day_double_clicked(_cal):
        nonlocal user_expanded
        user_expanded = True
        refresh_reminders()
        entry.grab_focus()

    def on_month_changed(_cal):
        update_calendar_marks()
        refresh_reminders()

    cal.connect("day-selected", on_day_selected)
    cal.connect("day-selected-double-click", on_day_double_clicked)
    cal.connect("month-changed", on_month_changed)

    # Initial state
    update_calendar_marks()

    # Auto-close when clicking outside or focusing another window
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

    win.show_all()
    refresh_reminders()
    Gtk.main()


if __name__ == "__main__":
    main()
