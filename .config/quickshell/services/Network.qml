pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Reactive NetworkManager service using `nmcli monitor` + non-blocking `Process` calls
// for Wi-Fi radio control, AP scanning, saved profile detection, and inline password connect.
Singleton {
    id: root

    property string kind: "disconnected" // "wifi" | "ethernet" | "linked" | "disconnected"
    property string interfaceName: ""
    property string ssid: ""
    property int signalStrength: 0

    property bool wifiEnabled: true
    property var networks: []
    property var savedSsids: ({})
    property string connectingSsid: ""
    property string statusMessage: ""
    readonly property bool scanning: rescanProc.running

    readonly property bool connected: kind === "wifi" || kind === "ethernet"
    readonly property bool dimmed: !connected

    readonly property var wifiIcons: [
        "\uDB82\uDD2F", // 󰤯
        "\uDB82\uDD1F", // 󰤟
        "\uDB82\uDD22", // 󰤢
        "\uDB82\uDD25", // 󰤥
        "\uDB82\uDD28"  // 󰤨
    ]

    function wifiIconFor(strength) {
        var idx = Math.max(0, Math.min(4, Math.ceil(Math.max(1, strength) / 20) - 1));
        return wifiIcons[idx];
    }

    // Matches Waybar network module formats
    readonly property string icon: {
        if (kind === "wifi") return wifiIconFor(signalStrength);
        if (kind === "ethernet") return "\uDB80\uDE00"; // 󰈀
        if (kind === "linked") return "\uDB80\uDE00 (No IP)";
        return "\uDB82\uDD2E Disconnected";             // 󰤮 Disconnected
    }

    readonly property string tooltip: {
        if (kind === "wifi") return (ssid || interfaceName) + " (" + signalStrength + "%)";
        if (kind === "ethernet") return "Ethernet (" + interfaceName + ")";
        if (kind === "linked") return interfaceName + " (No IP)";
        return "Disconnected";
    }

    function refresh() {
        if (!statusProc.running) {
            statusProc.running = true;
        }
    }

    function parseWifiList(wifiLines, savedMap) {
        var seen = {};
        var list = [];

        for (var i = 0; i < wifiLines.length; i++) {
            var line = wifiLines[i].trim();
            if (!line) continue;
            var parts = line.split(":");
            if (parts.length < 5) continue;

            var inUse = parts[0] === "*";
            var secRaw = parts[1] ? parts[1].trim() : "";
            var sec = secRaw !== "" && secRaw !== "--" ? secRaw : "Open";
            var secured = sec !== "Open";
            var apSsid = parts.slice(2, parts.length - 2).join(":").replace(/\\:/g, ":");
            var bars = parts[parts.length - 2] || "";
            var sig = parseInt(parts[parts.length - 1], 10);
            if (isNaN(sig)) sig = 0;

            if (!apSsid || apSsid === "--") continue;
            if (seen[apSsid]) {
                // Keep active or stronger AP entry
                if (inUse && !seen[apSsid].inUse) {
                    seen[apSsid].inUse = true;
                    seen[apSsid].signal = sig;
                    seen[apSsid].icon = root.wifiIconFor(sig);
                }
                continue;
            }

            var item = {
                ssid: apSsid,
                security: sec.indexOf("WPA") !== -1 ? "WPA" : sec,
                secured: secured,
                bars: bars,
                signal: sig,
                inUse: inUse,
                saved: !!savedMap[apSsid],
                icon: root.wifiIconFor(sig)
            };
            seen[apSsid] = item;
            list.push(item);
        }

        list.sort(function(a, b) {
            if (a.inUse !== b.inUse) return a.inUse ? -1 : 1;
            if (a.saved !== b.saved) return a.saved ? -1 : 1;
            return b.signal - a.signal;
        });

        return list;
    }

    // Single lightweight probe reading radio state, device status, saved profiles, and cached Wi-Fi APs
    Process {
        id: statusProc
        command: [
            "bash", "-c",
            "nmcli radio wifi; echo '---DEV---'; " +
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status; echo '---SAVED---'; " +
            "nmcli -t -f NAME,TYPE connection show 2>/dev/null || true; echo '---WIFI---'; " +
            "nmcli -t -c no --fields IN-USE,SECURITY,SSID,BARS,SIGNAL device wifi list --rescan no 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "");
                var s1 = raw.split("---DEV---");
                var radioStr = (s1[0] || "").trim().toLowerCase();
                var s2 = (s1[1] || "").split("---SAVED---");
                var devLines = (s2[0] || "").trim().split("\n");
                var s3 = (s2[1] || "").split("---WIFI---");
                var savedLines = (s3[0] || "").trim().split("\n");
                var wifiLines = (s3[1] || "").trim().split("\n");

                root.wifiEnabled = radioStr.indexOf("disabled") === -1;

                var savedMap = {};
                for (var s = 0; s < savedLines.length; s++) {
                    var sline = savedLines[s].trim();
                    if (!sline) continue;
                    var sparts = sline.split(":");
                    if (sparts.length >= 2) {
                        var cname = sparts.slice(0, sparts.length - 1).join(":").replace(/\\:/g, ":");
                        savedMap[cname] = true;
                    }
                }
                root.savedSsids = savedMap;

                var foundKind = "disconnected";
                var foundIf = "";
                var foundConn = "";

                for (var i = 0; i < devLines.length; i++) {
                    var line = devLines[i].trim();
                    if (!line) continue;
                    var fields = line.split(":");
                    var dev = fields[0] || "";
                    var type = fields[1] || "";
                    var state = fields[2] || "";
                    var conn = fields.slice(3).join(":");

                    if (type === "ethernet" && state === "connected") {
                        foundKind = "ethernet";
                        foundIf = dev;
                        foundConn = conn;
                        break;
                    } else if (type === "wifi" && state === "connected") {
                        foundKind = "wifi";
                        foundIf = dev;
                        foundConn = conn;
                    } else if ((type === "ethernet" || type === "wifi") && state.indexOf("connecting") === 0 && foundKind === "disconnected") {
                        foundKind = "linked";
                        foundIf = dev;
                        foundConn = conn;
                    } else if (type === "wifi" && !foundIf) {
                        foundIf = dev;
                    }
                }

                var parsedList = root.parseWifiList(wifiLines, savedMap);
                root.networks = parsedList;

                var sig = root.signalStrength > 0 ? root.signalStrength : 80;
                for (var j = 0; j < parsedList.length; j++) {
                    if (parsedList[j].inUse) {
                        sig = parsedList[j].signal;
                        if (!foundConn) foundConn = parsedList[j].ssid;
                        break;
                    }
                }

                root.kind = foundKind;
                root.interfaceName = foundIf;
                root.ssid = foundConn;
                root.signalStrength = foundKind === "wifi" ? sig : 0;
            }
        }
    }

    // ---------------- Actions ----------------
    function toggleWifiRadio() {
        var nextState = !wifiEnabled;
        wifiEnabled = nextState;
        radioProc.targetArg = nextState ? "on" : "off";
        if (!radioProc.running) radioProc.running = true;
    }

    Process {
        id: radioProc
        property string targetArg: "on"
        command: ["nmcli", "radio", "wifi", radioProc.targetArg]
        onExited: root.refresh()
    }

    function rescanWifi() {
        if (!wifiEnabled || rescanProc.running) return;
        statusMessage = "Scanning for networks…";
        rescanProc.running = true;
    }

    Process {
        id: rescanProc
        command: [
            "bash", "-c",
            "nmcli device wifi rescan 2>/dev/null || true; sleep 1.4; " +
            "nmcli -t -c no --fields IN-USE,SECURITY,SSID,BARS,SIGNAL device wifi list --rescan no 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var lines = String(text || "").trim().split("\n");
                root.networks = root.parseWifiList(lines, root.savedSsids);
                root.statusMessage = "";
                root.refresh();
            }
        }
    }

    function isSavedSsid(targetSsid) {
        return !!(targetSsid && savedSsids[targetSsid]);
    }

    function connectToSsid(targetSsid, password) {
        if (!targetSsid || connectProc.running) return;
        connectingSsid = targetSsid;
        statusMessage = "Connecting to " + targetSsid + "…";
        connectProc.targetSsid = targetSsid;
        connectProc.targetPwd = password ? String(password) : "";
        connectProc.running = true;
    }

    Process {
        id: connectProc
        property string targetSsid: ""
        property string targetPwd: ""
        command: connectProc.targetPwd !== ""
            ? ["nmcli", "dev", "wifi", "connect", connectProc.targetSsid, "password", connectProc.targetPwd]
            : ["nmcli", "dev", "wifi", "connect", connectProc.targetSsid]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var out = String(text || "").trim();
                root.connectingSsid = "";
                if (out.indexOf("successfully activated") !== -1) {
                    root.statusMessage = "Connected to " + connectProc.targetSsid;
                } else if (out !== "") {
                    root.statusMessage = out.split("\n")[0];
                } else {
                    root.statusMessage = "";
                }
                clearMsgTimer.restart();
                root.refresh();
            }
        }
        stderr: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var err = String(text || "").trim();
                if (err !== "") {
                    root.connectingSsid = "";
                    root.statusMessage = "Failed: " + err.split("\n")[0];
                    clearMsgTimer.restart();
                }
            }
        }
    }

    function disconnectWifi() {
        if (!interfaceName) return;
        statusMessage = "Disconnecting…";
        Quickshell.execDetached(["nmcli", "device", "disconnect", interfaceName]);
        clearMsgTimer.restart();
    }

    Timer {
        id: clearMsgTimer
        interval: 4000
        repeat: false
        onTriggered: root.statusMessage = ""
    }

    // Event-driven listener on NetworkManager state changes
    Process {
        id: monitorProc
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: function(_line) {
                debounceTimer.restart();
            }
        }
    }

    Timer {
        id: debounceTimer
        interval: 200
        onTriggered: root.refresh()
    }

    // Low-frequency signal strength refresh (every 15s while on Wi-Fi, no rescan)
    Timer {
        interval: 15000
        running: root.kind === "wifi"
        repeat: true
        onTriggered: root.refresh()
    }

    Component.onCompleted: root.refresh()
}
