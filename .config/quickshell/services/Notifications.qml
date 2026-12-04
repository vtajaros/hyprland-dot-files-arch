pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland as QSH
import Quickshell.Io
import Quickshell.Services.Notifications
import "../theme"

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "/home/delata")
    readonly property string cacheDir: homeDir + "/.cache/quickshell/notifications"
    readonly property string historyPath: cacheDir + "/history.json"

    readonly property int maxVisible: 5
    readonly property int maxHistory: ShellConfig.notifMaxHistory

    property alias model: activeModel
    property var _notifByUid: ({})
    property var _connectedNotifs: []
    property var history: []
    property int _nextUid: 1

    property bool drawerOpen: false
    property bool dnd: false
    property int unreadCount: 0
    property bool _historyLoaded: false

    readonly property bool hasActive: activeModel.count > 0
    readonly property string barIcon: root.dnd ? "󰂛" : (root.unreadCount > 0 ? "󱅫" : "󰂚")
    readonly property string barTooltip: {
        if (root.dnd) {
            return "Do Not Disturb" + (root.unreadCount > 0 ? " — " + root.unreadCount + " unread" : "");
        }
        if (root.unreadCount > 0) {
            return root.unreadCount + " unread notification" + (root.unreadCount === 1 ? "" : "s");
        }
        return "Notifications" + (root.history.length > 0 ? " (" + root.history.length + ")" : " (empty)");
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.cacheDir]);
    }

    FileView {
        id: historyFile
        path: root.historyPath
        blockLoading: true
        watchChanges: false
        atomicWrites: true
        onLoaded: {
            root._applyLoadedHistory(historyFile.text());
            root._historyLoaded = true;
        }
        onLoadFailed: function(error) {
            root._historyLoaded = true;
        }
    }

    Connections {
        target: Popups
        function onActivePopoutChanged() {
            if (Popups.activePopout !== null && root.drawerOpen) {
                root.closeDrawer();
            }
        }
    }

    Connections {
        target: Hyprland
        function onActiveWorkspaceIdChanged() {
            if (root.drawerOpen) {
                root.closeDrawer();
            }
        }
    }

    ListModel {
        id: activeModel
    }

    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        actionsSupported: true
        actionIconsSupported: false
        imageSupported: true
        inlineReplySupported: false
        persistenceSupported: false
        extraHints: ["x-dunst-stack-tag", "synchronous", "value"]

        onNotification: function(notification) {
            notification.tracked = true;
            root._handleIncoming(notification);
        }
    }

    Timer {
        id: expiryTicker
        interval: 200
        repeat: true
        running: activeModel.count > 0
        onTriggered: {
            var now = Date.now();
            for (var i = activeModel.count - 1; i >= 0; i--) {
                var item = activeModel.get(i);
                if (!item || item.closing || item.paused) continue;
                if (item.durationMs > 0 && item.expiresAt > 0 && now >= item.expiresAt) {
                    root._beginClose(item.uid, true);
                }
            }
        }
    }

    function _urgencyKey(u) {
        if (u === NotificationUrgency.Critical) return "critical";
        if (u === NotificationUrgency.Low) return "low";
        return "normal";
    }

    function _computeDurationMs(notification) {
        if (!notification) return ShellConfig.notifTimeout * 1000;
        var uKey = _urgencyKey(notification.urgency);
        if (uKey === "critical") return 0; // Sticky until dismissed
        var et = Number(notification.expireTimeout);
        if (!isNaN(et) && et === 0) return 0;
        if (!isNaN(et) && et > 0) {
            return Math.round(et);
        }
        if (uKey === "low") {
            return Math.max(2, ShellConfig.notifTimeout - 3) * 1000;
        }
        return ShellConfig.notifTimeout * 1000;
    }

    function _extractActions(notification) {
        var out = [];
        if (!notification || !notification.actions) return out;
        var acts = notification.actions;
        for (var i = 0; i < acts.length; i++) {
            var a = acts[i];
            if (a && String(a.identifier || "") !== "default") {
                out.push({
                    identifier: String(a.identifier || ""),
                    text: String(a.text || a.identifier || "Action")
                });
            }
        }
        return out;
    }

    function _indexByUid(uid) {
        for (var i = 0; i < activeModel.count; i++) {
            if (activeModel.get(i).uid === uid) return i;
        }
        return -1;
    }

    function _indexByStackTag(tag, appName) {
        if (!tag) return -1;
        for (var i = 0; i < activeModel.count; i++) {
            var it = activeModel.get(i);
            if (!it.closing && it.stackTag === tag && it.appName === appName) return i;
        }
        return -1;
    }

    function _recalcUnread() {
        var n = 0;
        for (var i = 0; i < root.history.length; i++) {
            if (root.history[i] && !root.history[i].read) n++;
        }
        root.unreadCount = n;
    }

    function _persistHistory() {
        Quickshell.execDetached(["mkdir", "-p", root.cacheDir]);
        historyFile.setText(JSON.stringify({
            dnd: root.dnd,
            items: root.history
        }, null, 2) + "\n");
    }

    function _applyLoadedHistory(raw) {
        if (!raw || !raw.trim()) return;
        try {
            var d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            if (typeof d.dnd === "boolean") root.dnd = d.dnd;
            var list = Array.isArray(d.items) ? d.items : [];
            var cleaned = [];
            for (var i = 0; i < list.length && cleaned.length < root.maxHistory; i++) {
                var it = list[i];
                if (!it || typeof it !== "object") continue;
                cleaned.push({
                    id: String(it.id || ("loaded-" + String(i))),
                    uid: -1,
                    appName: String(it.appName || ""),
                    desktopEntry: String(it.desktopEntry || ""),
                    summary: String(it.summary || ""),
                    body: String(it.body || ""),
                    appIcon: String(it.appIcon || ""),
                    image: String(it.image || ""),
                    urgencyKey: String(it.urgencyKey || "normal"),
                    hasProgress: Boolean(it.hasProgress),
                    progressValue: (typeof it.progressValue === "number") ? it.progressValue : -1,
                    stackTag: String(it.stackTag || ""),
                    timestampMs: (typeof it.timestampMs === "number") ? it.timestampMs : Date.now(),
                    read: Boolean(it.read)
                });
            }
            root.history = cleaned;
            root._recalcUnread();
        } catch (e) {
            console.warn("[Notifications] Failed to parse history.json:", e);
        }
    }

    function _recordHistory(entry) {
        if (!entry) return;
        var next = [];
        for (var i = 0; i < root.history.length; i++) {
            var cur = root.history[i];
            if (!cur) continue;
            if (entry.stackTag !== "" && cur.stackTag === entry.stackTag && cur.appName === entry.appName) {
                continue;
            }
            next.push(cur);
        }
        next.unshift(entry);
        if (next.length > root.maxHistory) next = next.slice(0, root.maxHistory);
        root.history = next;
        root._recalcUnread();
        root._persistHistory();
    }

    function _isSourceAppOnActiveWorkspace(notification, tag, hasProg) {
        if (!notification) return false;
        if (notification.urgency === NotificationUrgency.Critical) return false;
        if (tag !== "" || hasProg) return false;

        var ws = QSH.Hyprland.focusedWorkspace;
        if (!ws || !ws.toplevels || !ws.toplevels.values) return false;

        var appName = String(notification.appName || "").trim().toLowerCase();
        var desktopEntry = String(notification.desktopEntry || "").trim().toLowerCase();
        if (appName === "" && desktopEntry === "") return false;

        var isAgyNotif = (appName.indexOf("antigravity") !== -1 || appName === "agy");
        var list = ws.toplevels.values;
        for (var i = 0; i < list.length; i++) {
            var tl = list[i];
            if (!tl) continue;
            var ipc = tl.lastIpcObject || ({});
            var cls = String(ipc["class"] || "").trim().toLowerCase();
            var initCls = String(ipc["initialClass"] || "").trim().toLowerCase();
            var title = String(tl.title || "").toLowerCase();

            if (desktopEntry !== "" && (cls === desktopEntry || initCls === desktopEntry)) return true;
            if (appName !== "" && (cls === appName || initCls === appName)) return true;
            if (isAgyNotif && ((cls === "kitty" && title.indexOf("agy") !== -1) || cls.indexOf("antigravity") !== -1)) return true;
        }
        return false;
    }

    function _handleIncoming(notification) {
        var hints = notification.hints || ({});
        var tag = String(hints["x-dunst-stack-tag"] || hints["synchronous"] || "");
        var rawVal = hints["value"];
        var hasProg = (rawVal !== undefined && rawVal !== null && !isNaN(Number(rawVal)));
        if (_isSourceAppOnActiveWorkspace(notification, tag, hasProg)) {
            try { notification.dismiss(); } catch (e) {}
            return;
        }
        var progVal = hasProg ? Math.max(0, Math.min(100, Number(rawVal))) : -1;
        var urgencyKey = _urgencyKey(notification.urgency);
        var durationMs = _computeDurationMs(notification);
        var expiresAt = durationMs > 0 ? (Date.now() + durationMs) : 0;
        var appName = String(notification.appName || "");
        var desktopEntry = String(notification.desktopEntry || "");
        var summary = String(notification.summary || "");
        var body = String(notification.body || "");
        var img = String(notification.image || "");
        var appIco = String(notification.appIcon || "");
        if (appName.toLowerCase().indexOf("blueman") !== -1 && appIco.indexOf("headset") !== -1) {
            var accentSvg = (Quickshell.env("HOME") || "/home/delata") + "/.config/dunst/icons/audio-headset-accent.svg";
            appIco = "file://" + accentSvg;
        }

        var suppressToast = root.drawerOpen || (root.dnd && urgencyKey !== "critical");
        var nowMs = Date.now();

        var existingIdx = _indexByStackTag(tag, appName);
        if (existingIdx !== -1) {
            var oldItem = activeModel.get(existingIdx);
            var oldUid = oldItem.uid;
            var oldNotif = _notifByUid[oldUid];
            if (oldNotif && oldNotif !== notification) {
                delete _notifByUid[oldUid];
                try { oldNotif.expire(); } catch (e) {}
            }
            _recordHistory({
                id: String(nowMs) + "-" + String(oldUid),
                uid: suppressToast ? -1 : oldUid,
                appName: appName,
                desktopEntry: desktopEntry,
                summary: summary,
                body: body,
                appIcon: appIco,
                image: img,
                urgencyKey: urgencyKey,
                hasProgress: hasProg,
                progressValue: progVal,
                stackTag: tag,
                timestampMs: nowMs,
                read: root.drawerOpen
            });
            if (suppressToast) {
                _removeImmediate(oldUid, false);
                try { notification.expire(); } catch (e) {}
                return;
            }
            _notifByUid[oldUid] = notification;
            activeModel.set(existingIdx, {
                uid: oldUid,
                summary: summary,
                body: body,
                appName: appName,
                appIcon: appIco,
                image: img,
                urgencyKey: urgencyKey,
                hasProgress: hasProg,
                progressValue: progVal,
                stackTag: tag,
                actionsJson: JSON.stringify(_extractActions(notification)),
                durationMs: durationMs,
                expiresAt: expiresAt,
                paused: false,
                closing: false
            });
            _connectClosed(oldUid, notification);
            return;
        }

        var uid = _nextUid++;
        _recordHistory({
            id: String(nowMs) + "-" + String(uid),
            uid: suppressToast ? -1 : uid,
            appName: appName,
            desktopEntry: desktopEntry,
            summary: summary,
            body: body,
            appIcon: appIco,
            image: img,
            urgencyKey: urgencyKey,
            hasProgress: hasProg,
            progressValue: progVal,
            stackTag: tag,
            timestampMs: nowMs,
            read: root.drawerOpen
        });

        if (suppressToast) {
            try { notification.expire(); } catch (e) {}
            return;
        }

        // Cap visible queue by expiring oldest non-closing entry
        _trimOverflow();

        _notifByUid[uid] = notification;
        activeModel.insert(0, {
            uid: uid,
            summary: summary,
            body: body,
            appName: appName,
            appIcon: appIco,
            image: img,
            urgencyKey: urgencyKey,
            hasProgress: hasProg,
            progressValue: progVal,
            stackTag: tag,
            actionsJson: JSON.stringify(_extractActions(notification)),
            durationMs: durationMs,
            expiresAt: expiresAt,
            paused: false,
            closing: false
        });
        _connectClosed(uid, notification);
    }

    function _trimOverflow() {
        while (activeModel.count >= maxVisible) {
            var oldest = activeModel.get(activeModel.count - 1);
            if (!oldest) break;
            _removeImmediate(oldest.uid, true);
        }
    }

    function _connectClosed(uid, notification) {
        if (!notification || root._connectedNotifs.indexOf(notification) !== -1) return;
        root._connectedNotifs.push(notification);
        notification.closed.connect(function() {
            var k = root._connectedNotifs.indexOf(notification);
            if (k !== -1) root._connectedNotifs.splice(k, 1);
            if (root._notifByUid[uid] === notification) {
                root._removeImmediate(uid, false);
            }
        });
    }

    function markUidRead(uid) {
        if (typeof uid !== "number" || uid <= 0) return;
        var changed = false;
        var next = [];
        for (var i = 0; i < root.history.length; i++) {
            var it = root.history[i];
            if (!it) continue;
            if (it.uid === uid && !it.read) {
                changed = true;
                next.push(Object.assign({}, it, { read: true }));
            } else {
                next.push(it);
            }
        }
        if (!changed) return;
        root.history = next;
        root._recalcUnread();
        root._persistHistory();
    }

    function _beginClose(uid, expired) {
        var idx = _indexByUid(uid);
        if (idx === -1) return;
        var item = activeModel.get(idx);
        if (item.closing) return;
        activeModel.setProperty(idx, "closing", true);
        if (!expired) {
            root.markUidRead(uid);
        }

        var notif = _notifByUid[uid];
        delete _notifByUid[uid];
        if (notif) {
            try {
                if (expired) notif.expire();
                else notif.dismiss();
            } catch (e) {}
        }

        var remover = removerComponent.createObject(root, { targetUid: uid });
        if (remover) remover.start();
        else _removeImmediate(uid, false);
    }

    function _removeImmediate(uid, notifyExpire) {
        var idx = _indexByUid(uid);
        if (idx !== -1) {
            activeModel.remove(idx, 1);
        }
        var notif = _notifByUid[uid];
        delete _notifByUid[uid];
        if (notifyExpire && notif) {
            try { notif.expire(); } catch (e) {}
        }
    }

    Component {
        id: removerComponent
        Timer {
            property int targetUid: -1
            interval: 210
            repeat: false
            onTriggered: {
                root._removeImmediate(targetUid, false);
                destroy();
            }
        }
    }

    function dismiss(uid) {
        _beginClose(uid, false);
    }

    function dismissAll() {
        for (var i = activeModel.count - 1; i >= 0; i--) {
            var it = activeModel.get(i);
            if (it) _beginClose(it.uid, false);
        }
    }

    function setHovered(uid, hovered) {
        var idx = _indexByUid(uid);
        if (idx === -1) return;
        var item = activeModel.get(idx);
        activeModel.setProperty(idx, "paused", Boolean(hovered));
        if (!hovered && item.durationMs > 0) {
            activeModel.setProperty(idx, "expiresAt", Date.now() + Math.min(item.durationMs, 3000));
        }
    }

    function invokeAction(uid, actionId) {
        var notif = _notifByUid[uid];
        if (notif && notif.actions) {
            for (var i = 0; i < notif.actions.length; i++) {
                var a = notif.actions[i];
                if (a && a.identifier === actionId) {
                    try { a.invoke(); } catch (e) {}
                    break;
                }
            }
        }
        if (!notif || !notif.resident) {
            dismiss(uid);
        }
    }

    function focusAppWindow(appName, desktopEntry) {
        var app = String(appName || "");
        var desk = String(desktopEntry || "");
        if (app === "" && desk === "") return;
        Quickshell.execDetached([
            "python3", "-c",
            "import json, subprocess, sys\n" +
            "app, desk = sys.argv[1].lower(), sys.argv[2].lower()\n" +
            "clients = json.loads(subprocess.check_output(['hyprctl', 'clients', '-j']))\n" +
            "best = None\n" +
            "for c in clients:\n" +
            "    cls = (c.get('class') or '').lower()\n" +
            "    icls = (c.get('initialClass') or '').lower()\n" +
            "    ttl = (c.get('title') or '').lower()\n" +
            "    if (desk and (desk == cls or desk == icls or desk in cls)) or (app and (app == cls or app == icls or app in cls or app in ttl)):\n" +
            "        best = c.get('address')\n" +
            "        break\n" +
            "if best:\n" +
            "    subprocess.run(['hyprctl', 'dispatch', 'focuswindow', f'address:{best}'])\n",
            app, desk
        ]);
    }

    function invokeDefaultOrFocus(uid) {
        var notif = _notifByUid[uid];
        if (notif && notif.actions) {
            for (var i = 0; i < notif.actions.length; i++) {
                var a = notif.actions[i];
                if (a && String(a.identifier || "") === "default") {
                    try { a.invoke(); } catch (e) {}
                    if (!notif.resident) dismiss(uid);
                    return;
                }
            }
        }
        var idx = _indexByUid(uid);
        var appName = (notif && notif.appName) ? String(notif.appName) : ((idx !== -1) ? String(activeModel.get(idx).appName || "") : "");
        var desktopEntry = (notif && notif.desktopEntry) ? String(notif.desktopEntry) : "";
        focusAppWindow(appName, desktopEntry);
        dismiss(uid);
    }

    function toggleDrawer() {
        if (root.drawerOpen) closeDrawer();
        else openDrawer();
    }

    function openDrawer() {
        Popups.closeAll();
        Clipboard.closeDrawer();
        root.drawerOpen = true;
        root.markAllRead();
    }

    function closeDrawer() {
        root.drawerOpen = false;
    }

    function toggleDnd() {
        setDnd(!root.dnd);
    }

    function setDnd(val) {
        var next = Boolean(val);
        if (root.dnd === next) return;
        root.dnd = next;
        root._persistHistory();
    }

    function markAllRead() {
        var changed = false;
        var next = [];
        for (var i = 0; i < root.history.length; i++) {
            var it = root.history[i];
            if (!it) continue;
            if (!it.read) {
                changed = true;
                var copy = Object.assign({}, it, { read: true });
                next.push(copy);
            } else {
                next.push(it);
            }
        }
        if (!changed) {
            root.unreadCount = 0;
            return;
        }
        root.history = next;
        root.unreadCount = 0;
        root._persistHistory();
    }

    function removeHistoryItem(id) {
        var targetId = String(id || "");
        var next = [];
        var removedUid = -1;
        for (var i = 0; i < root.history.length; i++) {
            var it = root.history[i];
            if (!it) continue;
            if (it.id === targetId) {
                if (typeof it.uid === "number" && it.uid > 0) removedUid = it.uid;
                continue;
            }
            next.push(it);
        }
        root.history = next;
        root._recalcUnread();
        root._persistHistory();
        if (removedUid > 0 && _indexByUid(removedUid) !== -1) {
            dismiss(removedUid);
        }
    }

    function clearHistory() {
        root.history = [];
        root.unreadCount = 0;
        dismissAll();
        root._persistHistory();
    }

    function activateHistoryItem(item) {
        if (!item) return;
        root.closeDrawer();
        if (typeof item.uid === "number" && item.uid > 0 && _notifByUid[item.uid]) {
            invokeDefaultOrFocus(item.uid);
        } else if (item.appName || item.desktopEntry) {
            focusAppWindow(item.appName, item.desktopEntry);
        }
    }

    function formatRelativeTime(timestampMs, nowMs) {
        var ts = Number(timestampMs || 0);
        var now = Number(nowMs || Date.now());
        if (isNaN(ts) || ts <= 0) return "";
        var diffSec = Math.max(0, Math.floor((now - ts) / 1000));
        if (diffSec < 60) return "Just now";
        var diffMin = Math.floor(diffSec / 60);
        if (diffMin < 60) return diffMin + "m ago";
        var diffHr = Math.floor(diffMin / 60);
        if (diffHr < 24) return diffHr + "h ago";
        var diffDay = Math.floor(diffHr / 24);
        if (diffDay < 7) return diffDay + "d ago";
        return Qt.formatDateTime(new Date(ts), "MMM d");
    }

    function statusJson() {
        return JSON.stringify({
            drawerOpen: root.drawerOpen,
            dnd: root.dnd,
            unreadCount: root.unreadCount,
            historyCount: root.history.length,
            activeCount: activeModel.count
        });
    }

    function popHistory() {
        if (root.history.length === 0) return false;
        _trimOverflow();
        var item = root.history[0];
        var uid = _nextUid++;
        var durationMs = ShellConfig.notifTimeout * 1000;
        activeModel.insert(0, {
            uid: uid,
            summary: item.summary,
            body: item.body,
            appName: item.appName,
            appIcon: item.appIcon,
            image: item.image,
            urgencyKey: item.urgencyKey,
            hasProgress: item.hasProgress,
            progressValue: item.progressValue,
            stackTag: "",
            actionsJson: "[]",
            durationMs: durationMs,
            expiresAt: Date.now() + durationMs,
            paused: false,
            closing: false
        });
        return true;
    }
}
