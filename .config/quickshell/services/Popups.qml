pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland as QSH
import "."

// One-popup-at-a-time coordinator adapted from Omarchy's requestPopout/releasePopout pattern.
Singleton {
    id: root

    property var activePopout: null
    property string activeName: ""
    property var _panels: ({})

    function registerPanel(name, panel) {
        if (!name || !panel) return;
        var next = Object.assign({}, root._panels);
        var list = Array.isArray(next[name]) ? next[name].slice(0) : [];
        if (list.indexOf(panel) === -1) {
            list.push(panel);
        }
        next[name] = list;
        root._panels = next;
    }

    function unregisterPanel(name, panel) {
        if (!name) return;
        var list = root._panels[name];
        if (!Array.isArray(list)) return;
        var filtered = [];
        for (var i = 0; i < list.length; i++) {
            if (list[i] && list[i] !== panel) filtered.push(list[i]);
        }
        var next = Object.assign({}, root._panels);
        if (filtered.length > 0) next[name] = filtered;
        else delete next[name];
        root._panels = next;
    }

    function _resolvePanel(name) {
        var list = root._panels[name];
        if (!Array.isArray(list) || list.length === 0) return null;
        if (list.length === 1) return list[0];
        if (root.activeName === name && root.activePopout && list.indexOf(root.activePopout) !== -1) {
            return root.activePopout;
        }
        var mon = QSH.Hyprland.focusedMonitor;
        var monName = mon ? String(mon.name || "") : "";
        if (monName !== "") {
            for (var i = 0; i < list.length; i++) {
                var p = list[i];
                if (p && p.barWindow && p.barWindow.screen && String(p.barWindow.screen.name || "") === monName) {
                    return p;
                }
            }
        }
        return list[0];
    }

    function toggle(name) {
        var target = _resolvePanel(name);
        if (!target) {
            console.warn("[Popups] Panel not registered:", name);
            return false;
        }
        if (typeof target.toggle === "function") {
            target.toggle();
        } else {
            target.open = !target.open;
        }
        return Boolean(target.open);
    }

    function open(name) {
        var target = _resolvePanel(name);
        if (!target) return false;
        target.open = true;
        return true;
    }

    function close(name) {
        var target = _resolvePanel(name);
        if (!target) return false;
        target.open = false;
        return true;
    }

    function requestPopout(owner, name) {
        var nextName = String(name || "");
        if (activePopout === owner) {
            activeName = nextName;
            return;
        }
        var prev = activePopout;
        activePopout = owner;
        activeName = nextName;
        if (prev) {
            if (typeof prev.closeForPopoutSwitch === "function") {
                prev.closeForPopoutSwitch();
            } else if (typeof prev.close === "function") {
                prev.close();
            } else if ("open" in prev) {
                prev.open = false;
            }
        }
    }

    function releasePopout(owner) {
        if (activePopout === owner) {
            activePopout = null;
            activeName = "";
        }
    }

    function closeAll() {
        if (!activePopout) return;
        var cur = activePopout;
        activePopout = null;
        activeName = "";
        if (typeof cur.close === "function") {
            cur.close();
        } else if ("open" in cur) {
            cur.open = false;
        }
    }

    // Automatically dismiss any open popup when the user switches workspaces
    Connections {
        target: Hyprland
        function onActiveWorkspaceIdChanged() {
            root.closeAll();
        }
    }
}
