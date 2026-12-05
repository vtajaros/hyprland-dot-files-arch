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

    property string connectivity: "unknown" // "full" | "limited" | "portal" | "none" | "unknown"
    property int latencyMs: -1
    property string _lastConnectedKind: "ethernet"
    property string _lastLinkedKind: "ethernet"
    property int _consecutiveFailures: 0
    property bool _manualCheckPending: false
    property string _lastNotifiedState: ""
    property bool _hasBeenOnline: false

    property bool wifiEnabled: true
    property var networks: []
    property var savedSsids: ({})
    property string connectingSsid: ""
    property string statusMessage: ""
    readonly property bool scanning: rescanProc.running
    readonly property bool checkingConnectivity: connectivityProc.running

    readonly property bool connected: kind === "wifi" || kind === "ethernet"
    readonly property bool isLimited: connected && (connectivity === "limited" || connectivity === "portal" || connectivity === "none")
    readonly property bool hasInternet: connected && !isLimited
    readonly property bool isAlert: isLimited
    readonly property bool dimmed: !connected

    readonly property var wifiIcons: [
        "\uDB82\uDD2F", // 󰤯
        "\uDB82\uDD1F", // 󰤟
        "\uDB82\uDD22", // 󰤢
        "\uDB82\uDD25", // 󰤥
        "\uDB82\uDD28"  // 󰤨
    ]

    readonly property var wifiAlertIcons: [
        "\uDB82\uDD2C", // 󰤬
        "\uDB82\uDD20", // 󰤠
        "\uDB82\uDD23", // 󰤣
        "\uDB82\uDD26", // 󰤦
        "\uDB82\uDD29"  // 󰤩
    ]

    function wifiIconFor(strength) {
        var idx = Math.max(0, Math.min(4, Math.ceil(Math.max(1, strength) / 20) - 1));
        return wifiIcons[idx];
    }

    function wifiAlertIconFor(strength) {
        var idx = Math.max(0, Math.min(4, Math.ceil(Math.max(1, strength) / 20) - 1));
        return wifiAlertIcons[idx];
    }

    readonly property url iconSource: {
        if (kind === "ethernet") {
            return Qt.resolvedUrl(isLimited
                ? "../assets/network/ethernet-limited.svg"
                : "../assets/network/ethernet-connected.svg");
        }
        if (kind === "linked" && _lastLinkedKind === "ethernet") {
            return Qt.resolvedUrl("../assets/network/ethernet-limited.svg");
        }
        if (kind === "disconnected" && (!wifiEnabled || _lastConnectedKind === "ethernet")) {
            return Qt.resolvedUrl("../assets/network/ethernet-disconnected.svg");
        }
        return "";
    }

    // Always icon-only in the bar
    readonly property string icon: {
        if (kind === "wifi") return isLimited ? wifiAlertIconFor(signalStrength) : wifiIconFor(signalStrength);
        if (kind === "ethernet") return "\uDB80\uDE00"; // 󰈀
        if (kind === "linked") return "\uDB82\uDD2C";   // 󰤬
        return "\uDB82\uDD2E";                          // 󰤮
    }

    readonly property string statusDetail: {
        if (!connected) return kind === "linked" ? "No IP address" : "Disconnected";
        if (checkingConnectivity && _manualCheckPending) return "Checking connectivity…";
        if (connectivity === "portal") return "Captive portal (login required)";
        if (isLimited) return "No internet access";
        if (connectivity === "unknown") return "Checking…";
        return latencyMs >= 0 ? ("Online (" + latencyMs + " ms)") : "Online";
    }

    readonly property string tooltip: {
        if (kind === "ethernet") return "Ethernet (" + interfaceName + ") • " + statusDetail;
        if (kind === "wifi") return (ssid || interfaceName) + " (" + signalStrength + "%) • " + statusDetail;
        if (kind === "linked") return (interfaceName || "Network") + " • No IP address";
        return "Disconnected";
    }

    function refresh() {
        if (!statusProc.running) {
            statusProc.running = true;
        }
    }

    function checkConnectivity(manual) {
        if (!connected) {
            retryProbeTimer.stop();
            _consecutiveFailures = 0;
            _manualCheckPending = false;
            latencyMs = -1;
            connectivity = "none";
            return;
        }
        if (manual) _manualCheckPending = true;
        if (!connectivityProc.running) {
            if (!manual) _manualCheckPending = false;
            connectivityProc.running = true;
        }
    }

    function _handleNotificationTransition(newState) {
        if (_lastNotifiedState === "") {
            _lastNotifiedState = newState;
            return;
        }
        if (_lastNotifiedState === newState) return;

        var title = "";
        var body = "";
        var iconName = "network-wired";
        var ifaceLabel = kind === "ethernet"
            ? ("Ethernet (" + interfaceName + ")")
            : (ssid || "Wi-Fi");

        if (newState === "online") {
            if (_hasBeenOnline) {
                iconName = kind === "ethernet" ? "network-wired" : "network-wireless";
                title = "Internet Restored";
                body = ifaceLabel + (latencyMs >= 0 ? (" • " + latencyMs + " ms") : " • Online");
            }
            _hasBeenOnline = true;
        } else if (newState === "limited") {
            iconName = "network-error";
            title = "No Internet Access";
            body = ifaceLabel + " — Limited connectivity";
        } else if (newState === "portal") {
            iconName = "network-error";
            title = "Captive Portal Detected";
            body = ifaceLabel + " — Sign-in required";
        } else if (newState === "disconnected" && _lastNotifiedState === "online") {
            iconName = "network-offline";
            title = "Network Disconnected";
            body = "No active internet connection";
        }

        _lastNotifiedState = newState;

        if (title !== "") {
            var safeTitle = String(title).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            var safeBody = String(body).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
            Quickshell.execDetached([
                "notify-send",
                "-u", "normal",
                "-a", "Network",
                "-h", "string:x-dunst-stack-tag:qs-network",
                "-i", iconName,
                "--",
                safeTitle,
                safeBody
            ]);
        }
    }

    function _splitNmcliLine(line) {
        var out = [];
        var cur = "";
        for (var i = 0; i < line.length; i++) {
            var ch = line.charAt(i);
            if (ch === "\\" && i + 1 < line.length) {
                cur += line.charAt(i + 1);
                i++;
            } else if (ch === ":") {
                out.push(cur);
                cur = "";
            } else {
                cur += ch;
            }
        }
        out.push(cur);
        return out;
    }

    function parseWifiList(wifiLines, savedMap) {
        var seen = {};
        var list = [];

        for (var i = 0; i < wifiLines.length; i++) {
            var line = wifiLines[i].trim();
            if (!line) continue;
            var parts = _splitNmcliLine(line);
            if (parts.length < 5) continue;

            var inUse = parts[0] === "*";
            var secRaw = parts[1] ? parts[1].trim() : "";
            var sec = secRaw !== "" && secRaw !== "--" ? secRaw : "Open";
            var secured = sec !== "Open";
            var apSsid = parts.slice(2, parts.length - 2).join(":");
            var bars = parts[parts.length - 2] || "";
            var sig = parseInt(parts[parts.length - 1], 10);
            if (isNaN(sig)) sig = 0;

            if (!apSsid || apSsid === "--") continue;
            var normSec = sec.indexOf("WPA") !== -1 ? "WPA" : sec;
            if (seen[apSsid]) {
                // Keep active or stronger BSSID AP entry
                var existing = seen[apSsid];
                if ((inUse && !existing.inUse) || (inUse === existing.inUse && sig > existing.signal)) {
                    existing.inUse = inUse;
                    existing.signal = sig;
                    existing.bars = bars;
                    existing.security = normSec;
                    existing.secured = secured;
                    existing.icon = root.wifiIconFor(sig);
                }
                continue;
            }

            var item = {
                ssid: apSsid,
                security: normSec,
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
            "nmcli radio wifi; printf '\\036'; " +
            "nmcli -t -f DEVICE,TYPE,STATE,CONNECTION device status; printf '\\036'; " +
            "nmcli -t -f NAME,TYPE connection show 2>/dev/null || true; printf '\\036'; " +
            "nmcli -t -c no --fields IN-USE,SECURITY,SSID,BARS,SIGNAL device wifi list --rescan no 2>/dev/null || true"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "");
                var secs = raw.split("\x1e");
                var radioStr = (secs[0] || "").trim().toLowerCase();
                var devLines = (secs[1] || "").trim().split("\n");
                var savedLines = (secs[2] || "").trim().split("\n");
                var wifiLines = (secs[3] || "").trim().split("\n");

                root.wifiEnabled = radioStr.indexOf("disabled") === -1;

                var savedMap = {};
                for (var s = 0; s < savedLines.length; s++) {
                    var sline = savedLines[s].trim();
                    if (!sline) continue;
                    var sparts = root._splitNmcliLine(sline);
                    if (sparts.length >= 2) {
                        var cname = sparts.slice(0, sparts.length - 1).join(":");
                        savedMap[cname] = true;
                    }
                }
                root.savedSsids = savedMap;

                var foundKind = "disconnected";
                var foundIf = "";
                var foundConn = "";
                var foundLinkedKind = "";

                for (var i = 0; i < devLines.length; i++) {
                    var line = devLines[i].trim();
                    if (!line) continue;
                    var fields = root._splitNmcliLine(line);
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
                        foundLinkedKind = type;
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

                var prevConnected = root.connected;
                var prevKind = root.kind;

                if (foundKind === "ethernet" || foundKind === "wifi") {
                    root._lastConnectedKind = foundKind;
                } else if (foundKind === "linked" && foundLinkedKind !== "") {
                    root._lastLinkedKind = foundLinkedKind;
                }

                root.kind = foundKind;
                root.interfaceName = foundIf;
                root.ssid = foundConn;
                root.signalStrength = foundKind === "wifi" ? sig : 0;

                if (!root.connected) {
                    retryProbeTimer.stop();
                    root._consecutiveFailures = 0;
                    root._manualCheckPending = false;
                    root.latencyMs = -1;
                    root.connectivity = "none";
                    root._handleNotificationTransition("disconnected");
                } else if (!prevConnected || prevKind !== foundKind || root.connectivity === "unknown") {
                    root.checkConnectivity(false);
                }
            }
        }
    }

    // Fast internet reachability + latency + captive-portal probe
    Process {
        id: connectivityProc
        command: [
            "bash", "-c",
            "latency=-1\n" +
            "for host in 1.1.1.1 8.8.8.8; do\n" +
            "  out=$(ping -c 1 -W 2 \"$host\" 2>/dev/null)\n" +
            "  if [ $? -eq 0 ]; then\n" +
            "    ms=$(printf '%s' \"$out\" | awk -F'time=' 'NF>1 {split($2,a,\" \"); printf \"%d\", int(a[1]+0.5); exit}')\n" +
            "    if [ -n \"$ms\" ]; then latency=\"$ms\"; fi\n" +
            "    break\n" +
            "  fi\n" +
            "done\n" +
            "http_code=$(curl -sS --max-time 2 -o /dev/null -w '%{http_code}' http://connectivitycheck.gstatic.com/generate_204 2>/dev/null || echo 000)\n" +
            "if [ \"$http_code\" = \"204\" ]; then\n" +
            "  echo \"full:$latency\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "if [ \"$http_code\" = \"301\" ] || [ \"$http_code\" = \"302\" ] || [ \"$http_code\" = \"303\" ] || [ \"$http_code\" = \"307\" ] || [ \"$http_code\" = \"308\" ] || [ \"$http_code\" = \"200\" ]; then\n" +
            "  echo \"portal:$latency\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "arch_body=$(curl -sS --max-time 2 -w '|%{http_code}' http://ping.archlinux.org/nm-check.txt 2>/dev/null || echo '|000')\n" +
            "arch_code=${arch_body##*|}\n" +
            "arch_text=${arch_body%|*}\n" +
            "if [ \"$arch_code\" = \"200\" ] && printf '%s' \"$arch_text\" | grep -q \"NetworkManager is online\"; then\n" +
            "  echo \"full:$latency\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "if [ \"$arch_code\" = \"301\" ] || [ \"$arch_code\" = \"302\" ] || [ \"$arch_code\" = \"303\" ] || [ \"$arch_code\" = \"307\" ] || [ \"$arch_code\" = \"308\" ]; then\n" +
            "  echo \"portal:$latency\"\n" +
            "  exit 0\n" +
            "fi\n" +
            "echo \"limited:$latency\""
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var wasManual = root._manualCheckPending;
                root._manualCheckPending = false;

                if (!root.connected) {
                    retryProbeTimer.stop();
                    root._consecutiveFailures = 0;
                    root.latencyMs = -1;
                    root.connectivity = "none";
                    return;
                }

                var raw = String(text || "").trim();
                var parts = raw.split(":");
                var state = parts[0] || "limited";
                var lat = parts.length > 1 ? parseInt(parts[1], 10) : -1;
                if (isNaN(lat)) lat = -1;

                if (state === "full") {
                    retryProbeTimer.stop();
                    root._consecutiveFailures = 0;
                    root.latencyMs = lat;
                    root.connectivity = "full";
                    root._handleNotificationTransition("online");
                } else {
                    if (state !== "portal") state = "limited";
                    root._consecutiveFailures += 1;
                    if (wasManual || root.isLimited || root._consecutiveFailures >= 2) {
                        retryProbeTimer.stop();
                        root.latencyMs = -1;
                        root.connectivity = state;
                        root._handleNotificationTransition(state);
                    } else {
                        retryProbeTimer.restart();
                    }
                }
            }
        }
    }

    // ---------------- Actions ----------------
    function toggleWifiRadio() {
        var nextState = !wifiEnabled;
        wifiEnabled = nextState;
        var arg = nextState ? "on" : "off";
        if (radioProc.running) {
            radioProc.pendingArg = arg;
            return;
        }
        radioProc.pendingArg = "";
        radioProc.targetArg = arg;
        radioProc.running = true;
    }

    Process {
        id: radioProc
        property string targetArg: "on"
        property string pendingArg: ""
        command: ["nmcli", "radio", "wifi", radioProc.targetArg]
        onExited: {
            if (radioProc.pendingArg !== "") {
                var nxt = radioProc.pendingArg;
                radioProc.pendingArg = "";
                radioProc.targetArg = nxt;
                radioProc.running = true;
                return;
            }
            root.refresh();
        }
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
        var s = String(targetSsid || "");
        if (!s || s.charAt(0) === "-" || /[\r\n\0]/.test(s) || connectProc.running) return;
        connectingSsid = s;
        statusMessage = "Connecting to " + s + "…";
        connectProc.targetSsid = s;
        connectProc.targetPwd = password ? String(password) : "";
        connectProc.stdinEnabled = true;
        connectProc.running = true;
    }

    Process {
        id: connectProc
        property string targetSsid: ""
        property string targetPwd: ""
        stdinEnabled: true
        command: [
            "python3", "-c",
            "import os, shutil, subprocess, sys, tempfile\n" +
            "ssid = sys.argv[1]\n" +
            "pw = sys.stdin.read()\n" +
            "if pw.endswith('\\n'): pw = pw[:-1]\n" +
            "if pw.endswith('\\r'): pw = pw[:-1]\n" +
            "tmp_dir = None\n" +
            "try:\n" +
            "    argv = ['nmcli', 'device', 'wifi', 'connect', ssid]\n" +
            "    if pw:\n" +
            "        tmp_dir = tempfile.mkdtemp(prefix='qs_nm_')\n" +
            "        os.chmod(tmp_dir, 0o700)\n" +
            "        pw_path = os.path.join(tmp_dir, 'passwd')\n" +
            "        fd = os.open(pw_path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)\n" +
            "        try:\n" +
            "            os.write(fd, f'802-11-wireless-security.psk:{pw}\\n'.encode('utf-8'))\n" +
            "        finally:\n" +
            "            os.close(fd)\n" +
            "        argv.extend(['passwd-file', pw_path])\n" +
            "    res = subprocess.run(argv, stdin=subprocess.DEVNULL)\n" +
            "    sys.exit(res.returncode)\n" +
            "finally:\n" +
            "    if tmp_dir:\n" +
            "        shutil.rmtree(tmp_dir, ignore_errors=True)\n",
            connectProc.targetSsid
        ]
        onStarted: {
            var pw = connectProc.targetPwd || "";
            connectProc.targetPwd = "";
            if (pw.length > 0) {
                connectProc.write(pw + "\n");
            }
            connectProc.stdinEnabled = false;
        }
        stdout: StdioCollector { id: connOut; waitForEnd: true }
        stderr: StdioCollector { id: connErr; waitForEnd: true }
        onExited: (code) => {
            connectProc.targetPwd = "";
            connectProc.stdinEnabled = true;
            root.connectingSsid = "";
            var out = String(connOut.text || "").trim();
            var err = String(connErr.text || "").trim();
            if (code === 0 && out.indexOf("successfully activated") !== -1) {
                root.statusMessage = "Connected to " + connectProc.targetSsid;
            } else if (code === 0 && out !== "") {
                root.statusMessage = out.split("\n")[0];
            } else if (err !== "") {
                root.statusMessage = "Failed: " + err.split("\n")[0];
            } else if (code !== 0) {
                root.statusMessage = "Failed to connect (exit " + code + ")";
            } else {
                root.statusMessage = "";
            }
            clearMsgTimer.restart();
            root.refresh();
        }
    }

    function disconnectWifi() {
        if (kind !== "wifi" || !interfaceName || interfaceName.charAt(0) === "-" || /[\r\n\0]/.test(interfaceName)) return;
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

    property int _monitorBackoffMs: 1000

    Timer {
        id: monitorRestartTimer
        interval: root._monitorBackoffMs
        repeat: false
        onTriggered: {
            root._monitorBackoffMs = Math.min(30000, root._monitorBackoffMs * 2);
            monitorProc.running = true;
        }
    }

    // Event-driven listener on NetworkManager state changes
    Process {
        id: monitorProc
        command: ["nmcli", "monitor"]
        running: true
        stdout: SplitParser {
            onRead: function(_line) {
                root._monitorBackoffMs = 1000;
                debounceTimer.restart();
            }
        }
        onExited: {
            if (!monitorRestartTimer.running) {
                monitorRestartTimer.restart();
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

    // Periodic internet reachability probe (10s online, 5s while limited)
    Timer {
        id: connectivityTimer
        interval: root.isLimited ? 5000 : 10000
        running: root.connected
        repeat: true
        onTriggered: root.checkConnectivity(false)
    }

    // 2-strike retry timer on transient probe failure
    Timer {
        id: retryProbeTimer
        interval: 2000
        repeat: false
        onTriggered: if (root.connected) root.checkConnectivity(false)
    }

    Component.onCompleted: root.refresh()
}
