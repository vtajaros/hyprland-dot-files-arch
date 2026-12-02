pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland as QSH

import "../theme"

// Reactive wrapper around Quickshell.Hyprland
Singleton {
    id: root

    // Number of persistent workspaces shown in the bar (reactive via ShellConfig)
    readonly property int workspaceCount: ShellConfig.workspaceCount

    // Focused workspace ID (-1 until Hyprland reports one)
    readonly property int activeWorkspaceId: {
        if (!QSH.Hyprland.focusedWorkspace) return -1;
        var wid = QSH.Hyprland.focusedWorkspace.id;
        if (wid > 0) return wid;
        var nid = parseInt(QSH.Hyprland.focusedWorkspace.name);
        return isNaN(nid) ? -1 : nid;
    }

    // IDs of workspaces that currently contain at least one window
    property var occupiedWorkspaces: []

    // IDs of workspaces flagged urgent
    property var urgentWorkspaces: []

    function isOccupied(id) { return occupiedWorkspaces.indexOf(id) !== -1; }
    function isUrgent(id) { return urgentWorkspaces.indexOf(id) !== -1; }

    function dispatch(command) {
        QSH.Hyprland.dispatch(command);
    }

    function focusWorkspace(id) {
        var targetId = parseInt(id, 10);
        if (isNaN(targetId) || targetId <= 0) return;
        // Try activating through existing workspace object first
        if (QSH.Hyprland.workspaces && QSH.Hyprland.workspaces.values) {
            var list = QSH.Hyprland.workspaces.values;
            for (var i = 0; i < list.length; i++) {
                var ws = list[i];
                var wid = ws.id > 0 ? ws.id : parseInt(ws.name, 10);
                if (wid === targetId) {
                    try {
                        ws.activate();
                        return;
                    } catch (e) {}
                    break;
                }
            }
        }
        // For uncreated workspaces on Hyprland 0.57+ Lua config
        dispatch("hl.dsp.focus({ workspace = " + targetId + " })");
    }

    // Cycle the focused workspace by delta within 1..workspaceCount (wraps around)
    function cycleWorkspace(delta) {
        if (workspaceCount <= 0) return;
        var cur = activeWorkspaceId > 0 ? activeWorkspaceId : 1;
        var next = ((cur - 1 + delta) % workspaceCount + workspaceCount) % workspaceCount + 1;
        focusWorkspace(next);
    }

    function recompute() {
        var occ = [];
        var urg = [];
        if (QSH.Hyprland.workspaces && QSH.Hyprland.workspaces.values) {
            var list = QSH.Hyprland.workspaces.values;
            for (var i = 0; i < list.length; i++) {
                var ws = list[i];
                var wid = ws.id > 0 ? ws.id : parseInt(ws.name);
                if (isNaN(wid) || wid <= 0) continue;
                if (ws.toplevels && ws.toplevels.values && ws.toplevels.values.length > 0) occ.push(wid);
                if (ws.urgent) urg.push(wid);
            }
        }
        occupiedWorkspaces = occ;
        urgentWorkspaces = urg;
    }

    Timer {
        id: debounce
        interval: 30
        onTriggered: root.recompute()
    }

    Connections {
        target: QSH.Hyprland
        function onRawEvent(event) { debounce.restart(); }
        function onFocusedWorkspaceChanged() { debounce.restart(); }
    }

    Connections {
        target: QSH.Hyprland.workspaces
        function onValuesChanged() { debounce.restart(); }
    }

    Connections {
        target: QSH.Hyprland.toplevels
        function onValuesChanged() { debounce.restart(); }
    }

    Component.onCompleted: {
        QSH.Hyprland.refreshWorkspaces();
        QSH.Hyprland.refreshToplevels();
        recompute();
    }
}
