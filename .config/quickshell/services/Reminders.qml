pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string dataPath: homeDir + "/.config/quickshell/data/calendar-events.json"

    property var events: ({})
    property int revision: 0
    property bool _savingInternally: false

    Timer {
        id: saveCooldownTimer
        interval: 250
        repeat: false
        onTriggered: root._savingInternally = false
    }

    function _parseEvents(raw) {
        if (!raw || !raw.trim()) {
            root.events = ({});
            root.revision++;
            return;
        }
        try {
            var parsed = JSON.parse(raw);
            if (parsed && typeof parsed === "object" && !Array.isArray(parsed)) {
                root.events = parsed;
                root.revision++;
            }
        } catch (e) {
            console.warn("[Reminders] Failed to parse calendar-events.json:", e);
        }
    }

    function _persist() {
        var serialized = JSON.stringify(root.events, null, 2) + "\n";
        _savingInternally = true;
        eventsFile.setText(serialized);
        saveCooldownTimer.restart();
        root.revision++;
    }

    function formatDateKey(year, month1Based, day) {
        var y = String(year).padStart(4, "0");
        var m = String(month1Based).padStart(2, "0");
        var d = String(day).padStart(2, "0");
        return y + "-" + m + "-" + d;
    }

    function getReminders(dateKey) {
        void(root.revision);
        var list = root.events[dateKey];
        return Array.isArray(list) ? list : [];
    }

    function countForDate(dateKey) {
        return getReminders(dateKey).length;
    }

    function hasReminders(dateKey) {
        return countForDate(dateKey) > 0;
    }

    function addReminder(dateKey, text) {
        var trimmed = String(text || "").trim();
        if (!dateKey || !trimmed) return false;
        var next = Object.assign({}, root.events);
        var list = Array.isArray(next[dateKey]) ? next[dateKey].slice() : [];
        list.push(trimmed);
        next[dateKey] = list;
        root.events = next;
        _persist();
        return true;
    }

    function removeReminder(dateKey, index) {
        if (!dateKey) return false;
        var next = Object.assign({}, root.events);
        var list = Array.isArray(next[dateKey]) ? next[dateKey].slice() : [];
        if (index < 0 || index >= list.length) return false;
        list.splice(index, 1);
        if (list.length === 0) {
            delete next[dateKey];
        } else {
            next[dateKey] = list;
        }
        root.events = next;
        _persist();
        return true;
    }

    FileView {
        id: eventsFile
        path: root.dataPath
        watchChanges: true
        atomicWrites: true
        onSaved: saveCooldownTimer.restart()
        onLoaded: root._parseEvents(eventsFile.text())
        onFileChanged: {
            if (!root._savingInternally) {
                eventsFile.reload();
            }
        }
    }
}
