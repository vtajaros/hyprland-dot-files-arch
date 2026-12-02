pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string helperPath: homeDir + "/.config/quickshell/scripts/calendar-holidays"
    readonly property string settingsPath: homeDir + "/.config/quickshell/data/calendar-settings.json"
    readonly property string eventsPath: homeDir + "/.config/quickshell/data/calendar-events.json"
    readonly property string plasmaHolidayPath: homeDir + "/.config/plasma_calendar_holiday_regions"

    property string currentRegion: "ph_en"
    property string currentRegionName: "Philippines"
    property bool autoAddReminders: true
    property bool showWeekNumbers: true
    property string clockDateFormat: "ddd, MMM dd"
    property string clockTimeFormat: "24h"
    property bool calendarPopup12h: true
    property var availableRegions: []
    property var holidayDays: ({})
    property int loadedYear: new Date().getFullYear()
    property string statusMessage: ""
    property bool busy: false
    property int revision: 0

    property bool _savingInternally: false
    property int _pendingHolidayYear: 0
    property string _loadedHolidaysRegion: ""

    Timer {
        id: saveCooldownTimer
        interval: 250
        repeat: false
        onTriggered: root._savingInternally = false
    }

    Component.onCompleted: {
        loadSettings();
        fetchRegions();
        loadHolidaysForYear(loadedYear);
    }

    function isHoliday(dateKey) {
        void(root.revision);
        var list = root.holidayDays[dateKey];
        return Boolean(list && list.length > 0);
    }

    function getHolidays(dateKey) {
        void(root.revision);
        var list = root.holidayDays[dateKey];
        return Array.isArray(list) ? list : [];
    }

    function loadSettings() {
        var raw = settingsFile.text();
        if (raw && raw.trim()) {
            try {
                var parsed = JSON.parse(raw);
                if (parsed.region) root.currentRegion = parsed.region;
                if (parsed.regionName) root.currentRegionName = parsed.regionName;
                if (typeof parsed.autoAddReminders === "boolean") root.autoAddReminders = parsed.autoAddReminders;
                if (typeof parsed.showWeekNumbers === "boolean") root.showWeekNumbers = parsed.showWeekNumbers;
                if (parsed.clockDateFormat !== undefined) root.clockDateFormat = String(parsed.clockDateFormat);
                if (parsed.clockTimeFormat) root.clockTimeFormat = parsed.clockTimeFormat;
                if (typeof parsed.calendarPopup12h === "boolean") root.calendarPopup12h = parsed.calendarPopup12h;
                return;
            } catch (e) {
                console.warn("[Holidays] Failed to parse settings:", e);
            }
        }

        // Fallback: Check plasma_calendar_holiday_regions if available
        var plasmaRaw = plasmaFile.text();
        if (plasmaRaw && plasmaRaw.indexOf("selectedRegions=") !== -1) {
            var match = plasmaRaw.match(/selectedRegions=([^\r\n]+)/);
            if (match && match[1]) {
                var first = match[1].split(",")[0].trim();
                if (first) {
                    root.currentRegion = first;
                    if (first === "ph_en") root.currentRegionName = "Philippines";
                }
            }
        }
    }

    function saveSettings() {
        var data = {
            region: root.currentRegion,
            regionName: root.currentRegionName,
            autoAddReminders: root.autoAddReminders,
            showWeekNumbers: root.showWeekNumbers,
            clockDateFormat: root.clockDateFormat,
            clockTimeFormat: root.clockTimeFormat,
            calendarPopup12h: root.calendarPopup12h
        };
        _savingInternally = true;
        settingsFile.setText(JSON.stringify(data, null, 2) + "\n");
        saveCooldownTimer.restart();
        revision++;
    }

    function setShowWeekNumbers(val) {
        root.showWeekNumbers = Boolean(val);
        saveSettings();
    }

    function setClockDateFormat(fmt) {
        root.clockDateFormat = String(fmt !== undefined ? fmt : "");
        saveSettings();
    }

    function setClockTimeFormat(fmt) {
        root.clockTimeFormat = (fmt === "12h") ? "12h" : "24h";
        saveSettings();
    }

    function setCalendarPopup12h(val) {
        root.calendarPopup12h = Boolean(val);
        saveSettings();
    }

    function formatCalendarHeader(dateObj) {
        var d = dateObj || new Date();
        return Qt.formatDateTime(d, root.calendarPopup12h ? "h:mm AP  MM/dd/yy" : "HH:mm  MM/dd/yy");
    }

    function normalizeDateFormat(fmt) {
        if (fmt === undefined || fmt === null) return "ddd, MMM dd";
        var s = String(fmt).trim();
        if (s === "" || s === "none") return "";
        s = s.replace(/Y{3,4}/g, "yyyy");
        s = s.replace(/Y{2}/g, "yy");
        s = s.replace(/D{4}/g, "dddd");
        s = s.replace(/D{3}/g, "ddd");
        s = s.replace(/D{2}/g, "dd");
        return s;
    }

    function formatClock(dateObj) {
        var d = dateObj || new Date();
        var timeFmt = (root.clockTimeFormat === "12h") ? "hh:mm AP" : "HH:mm";
        var dateFmt = normalizeDateFormat(root.clockDateFormat).trim();
        var fullFmt = dateFmt ? (dateFmt + " " + timeFmt) : timeFmt;
        return Qt.formatDateTime(d, fullFmt);
    }

    function setRegion(code, name) {
        if (!code) return;
        root.currentRegion = code;
        root.currentRegionName = name || code;
        saveSettings();
        loadHolidaysForYear(root.loadedYear);
        if (root.autoAddReminders) {
            syncHolidays(root.loadedYear);
        } else {
            root.statusMessage = "Region set to " + root.currentRegionName;
        }
    }

    function setAutoAddReminders(val) {
        root.autoAddReminders = val;
        saveSettings();
        if (val) {
            syncHolidays(root.loadedYear);
        }
    }

    function fetchRegions() {
        if (regionsProc.running) return;
        regionsProc.command = [root.helperPath, "regions"];
        regionsProc.running = true;
    }

    function loadHolidaysForYear(year) {
        if (!year) year = new Date().getFullYear();
        root.loadedYear = year;
        if (getProc.running) {
            root._pendingHolidayYear = year;
            return;
        }
        root._pendingHolidayYear = 0;
        root._loadedHolidaysRegion = root.currentRegion;
        getProc.command = [root.helperPath, "get", root.currentRegion, String(year - 1), String(year + 1)];
        getProc.running = true;
    }

    function syncHolidays(year) {
        if (!year) year = root.loadedYear || new Date().getFullYear();
        if (syncProc.running) return;
        root.busy = true;
        root.statusMessage = "Syncing holidays for " + root.currentRegionName + "…";
        syncProc.command = [
            root.helperPath,
            "sync",
            root.currentRegion,
            String(year),
            String(year + 1),
            root.eventsPath
        ];
        syncProc.running = true;
    }

    function removeHolidays() {
        if (removeProc.running) return;
        root.busy = true;
        root.statusMessage = "Clearing holiday reminders…";
        removeProc.command = [root.helperPath, "remove", root.eventsPath];
        removeProc.running = true;
    }

    // Process: fetch regions
    Process {
        id: regionsProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (!raw) return;
                try {
                    var parsed = JSON.parse(raw);
                    if (Array.isArray(parsed)) {
                        root.availableRegions = parsed;
                        // If regionName not set properly, resolve it
                        for (var i = 0; i < parsed.length; i++) {
                            if (parsed[i].code === root.currentRegion) {
                                root.currentRegionName = parsed[i].name;
                                break;
                            }
                        }
                    }
                } catch (e) {
                    console.warn("[Holidays] Failed to parse regions:", e);
                }
            }
        }
    }

    // Process: get holidays for display
    Process {
        id: getProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (!raw) return;
                try {
                    var parsed = JSON.parse(raw);
                    if (parsed && parsed.days) {
                        root.holidayDays = parsed.days;
                        root.revision++;
                    }
                } catch (e) {
                    console.warn("[Holidays] Failed to parse holidays json:", e);
                }
            }
        }
        onExited: {
            if (root._pendingHolidayYear > 0) {
                var nxtYear = root._pendingHolidayYear;
                root._pendingHolidayYear = 0;
                root.loadHolidaysForYear(nxtYear);
            }
        }
    }

    // Process: sync holidays to reminders file
    Process {
        id: syncProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (!raw) return;
                try {
                    var res = JSON.parse(raw);
                    if (res && res.status === "ok") {
                        root.statusMessage = "Added " + res.added + " holidays for " + root.currentRegionName;
                        loadHolidaysForYear(root.loadedYear);
                    } else {
                        root.statusMessage = "Sync finished";
                    }
                } catch (e) {
                    root.statusMessage = "Holidays synced successfully";
                }
            }
        }
        onExited: (code) => {
            root.busy = false;
            if (code !== 0) {
                root.statusMessage = "Failed to sync holidays";
            }
        }
    }

    // Process: remove holidays from reminders file
    Process {
        id: removeProc
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                if (!raw) return;
                try {
                    var res = JSON.parse(raw);
                    if (res && res.status === "ok") {
                        root.statusMessage = "Removed " + res.removed + " holiday reminders";
                    } else {
                        root.statusMessage = "Cleared holiday reminders";
                    }
                } catch (e) {
                    root.statusMessage = "Cleared holiday reminders";
                }
            }
        }
        onExited: (code) => {
            root.busy = false;
            if (code !== 0) {
                root.statusMessage = "Failed to remove holidays";
            }
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        blockLoading: true
        watchChanges: true
        atomicWrites: true
        onSaved: saveCooldownTimer.restart()
        onLoaded: {
            if (!root._savingInternally) {
                var prevReg = root.currentRegion;
                root.loadSettings();
                if (root.currentRegion !== prevReg || root._loadedHolidaysRegion !== root.currentRegion) {
                    root.loadHolidaysForYear(root.loadedYear);
                }
            }
        }
        onFileChanged: {
            if (!root._savingInternally) {
                settingsFile.reload();
            }
        }
    }

    FileView {
        id: plasmaFile
        path: root.plasmaHolidayPath
        blockLoading: true
        watchChanges: false
    }
}
