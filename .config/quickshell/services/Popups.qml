pragma Singleton
import QtQuick
import Quickshell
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
        next[name] = panel;
        root._panels = next;
    }

    function unregisterPanel(name, panel) {
        if (!name) return;
        if (root._panels[name] === panel) {
            var next = Object.assign({}, root._panels);
            delete next[name];
            root._panels = next;
        }
    }

    function toggle(name) {
        var target = root._panels[name];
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
        var target = root._panels[name];
        if (!target) return false;
        target.open = true;
        return true;
    }

    function close(name) {
        var target = root._panels[name];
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
