#!/usr/bin/env python3
"""
Custom Kitty Kitten: Select All
Implements Konsole-style Ctrl+Shift+A "Select All" behavior in Kitty.
Selects the entire terminal buffer (scrollback history + visible screen),
visually highlights the selection, and updates primary/clipboard selections.
"""
from typing import List
from kittens.tui.handler import result_handler
from kitty.boss import Boss


def main(args: List[str]) -> str:
    pass


@result_handler(no_ui=True)
def handle_result(args: List[str], answer: str, target_window_id: int, boss: Boss) -> None:
    w = boss.window_id_map.get(target_window_id)
    if w is None or w.destroyed:
        return

    screen = w.screen
    # If in alternate screen buffer (vim, less, htop, etc.), there is no scrollback
    if not screen.is_main_linebuf():
        start_y = 0
        end_y = max(0, screen.lines - 1)
    else:
        scrolled = screen.scrolled_by
        hist = getattr(screen.historybuf, 'count', 0)
        start_y = -hist + scrolled
        end_y = max(0, screen.lines - 1) + scrolled

    screen.start_selection(0, start_y)
    screen.update_selection(max(0, screen.columns - 1), end_y)
    w.refresh()

    # Copy to primary selection & clipboard (respects copy_on_select setting)
    boss.set_primary_selection()
