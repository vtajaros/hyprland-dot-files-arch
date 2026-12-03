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
    property var _lazyPanels: ({})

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

    function registerLazyPanel(name, barWindow, ensureFn) {
        if (!name || !ensureFn) return;
        const next = Object.assign({}, root._lazyPanels);
        const list = Array.isArray(next[name]) ? next[name].slice(0) : [];
        let found = false;
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].barWindow === barWindow) {
                list[i] = { barWindow: barWindow, ensureFn: ensureFn };
                found = true;
                break;
            }
        }
        if (!found) {
            list.push({ barWindow: barWindow, ensureFn: ensureFn });
        }
        next[name] = list;
        root._lazyPanels = next;
    }

    function unregisterLazyPanel(name, barWindow) {
        if (!name) return;
        const list = root._lazyPanels[name];
        if (!Array.isArray(list)) return;
        const filtered = [];
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].barWindow !== barWindow) filtered.push(list[i]);
        }
        const next = Object.assign({}, root._lazyPanels);
        if (filtered.length > 0) next[name] = filtered;
        else delete next[name];
        root._lazyPanels = next;
    }

    function _resolvePanel(name) {
        const list = root._panels[name];
        const mon = QSH.Hyprland.focusedMonitor;
        const monName = mon ? String(mon.name || "") : "";
        if (Array.isArray(list) && list.length > 0) {
            if (list.length === 1) return list[0];
            if (root.activeName === name && root.activePopout && list.indexOf(root.activePopout) !== -1) {
                return root.activePopout;
            }
            if (monName !== "") {
                for (let i = 0; i < list.length; i++) {
                    const p = list[i];
                    if (p && p.barWindow && p.barWindow.screen && String(p.barWindow.screen.name || "") === monName) {
                        return p;
                    }
                }
            }
            return list[0];
        }
        const lazyList = root._lazyPanels[name];
        if (!Array.isArray(lazyList) || lazyList.length === 0) return null;
        let chosen = lazyList[0];
        if (lazyList.length > 1 && monName !== "") {
            for (let j = 0; j < lazyList.length; j++) {
                const e = lazyList[j];
                if (e && e.barWindow && e.barWindow.screen && String(e.barWindow.screen.name || "") === monName) {
                    chosen = e;
                    break;
                }
            }
        }
        return (chosen && chosen.ensureFn) ? chosen.ensureFn() : null;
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
