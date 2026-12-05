pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// Native BlueZ service wrapping Quickshell.Bluetooth with adapter power control,
// discovery scanning, and sorted Connected / Paired / Available device lists.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: (Bluetooth.devices && Bluetooth.devices.values) ? Bluetooth.devices.values : []
    readonly property bool enabled: !!(adapter && adapter.enabled)
    readonly property bool discovering: !!(adapter && adapter.discovering)

    property var pendingAddresses: ({})
    property var _prevConnectedMap: null

    function _notifyConnection(connected, deviceName) {
        var title = connected ? "Bluetooth Connected" : "Bluetooth Disconnected";
        var body = String(deviceName || "Device");
        var iconName = connected ? "bluetooth-active" : "bluetooth-disabled";
        var safeTitle = title.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        var safeBody = body.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");
        Quickshell.execDetached([
            "notify-send",
            "-u", "normal",
            "-a", "Bluetooth",
            "-h", "string:x-dunst-stack-tag:qs-bluetooth",
            "-i", iconName,
            "--",
            safeTitle,
            safeBody
        ]);
    }

    function _syncConnectedNotifications() {
        var curr = {};
        for (var i = 0; i < connectedDevices.length; i++) {
            var d = connectedDevices[i];
            var addr = String(d.address || "");
            if (addr) curr[addr] = deviceNameFor(d) || addr;
        }
        if (_prevConnectedMap !== null) {
            for (var addr in curr) {
                if (!_prevConnectedMap.hasOwnProperty(addr)) {
                    _notifyConnection(true, curr[addr]);
                }
            }
            for (var prevAddr in _prevConnectedMap) {
                if (!curr.hasOwnProperty(prevAddr)) {
                    _notifyConnection(false, _prevConnectedMap[prevAddr]);
                }
            }
        }
        _prevConnectedMap = curr;
    }

    Component.onCompleted: _syncConnectedNotifications()
    onConnectedDevicesChanged: _syncConnectedNotifications()

    function deviceNameFor(d) {
        if (!d) return "";
        return String(d.name || d.deviceName || d.address || "").trim();
    }

    function isUuidOrAddress(text) {
        var s = String(text || "").trim();
        if (!s) return true;
        if (/^([0-9a-f]{2}[:-]){5}[0-9a-f]{2}$/i.test(s)) return true;
        if (/^[0-9a-f]{8}-[0-9a-f]{4}-/i.test(s)) return true;
        return false;
    }

    function iconForDevice(d) {
        if (!d) return "";
        var raw = String([d.icon || "", d.name || "", d.deviceName || ""].join(" ")).toLowerCase();
        if (raw.indexOf("headset") !== -1 || raw.indexOf("headphone") !== -1 || raw.indexOf("earbud") !== -1 || raw.indexOf("airpod") !== -1 || raw.indexOf("buds") !== -1) {
            return "󰋋";
        }
        if (raw.indexOf("audio") !== -1 || raw.indexOf("speaker") !== -1) {
            return "󰓃";
        }
        if (raw.indexOf("phone") !== -1) {
            return "󰏲";
        }
        if (raw.indexOf("keyboard") !== -1) {
            return "󰌌";
        }
        if (raw.indexOf("mouse") !== -1) {
            return "󰍽";
        }
        if (raw.indexOf("gamepad") !== -1 || raw.indexOf("controller") !== -1 || raw.indexOf("joy") !== -1) {
            return "󰊗";
        }
        return "";
    }

    function toRow(d) {
        var addr = String(d.address || "");
        var batAvail = !!d.batteryAvailable;
        var batRaw = Number(d.battery || 0);
        // Quickshell BluetoothDevice.battery is 0..1 or 0..100 depending on build
        var batPct = batRaw > 0 && batRaw <= 1 ? Math.round(batRaw * 100) : Math.round(batRaw);
        return {
            address: addr,
            name: deviceNameFor(d),
            icon: iconForDevice(d),
            connected: !!d.connected,
            paired: !!(d.paired || d.bonded || d.trusted),
            batteryAvailable: batAvail && batPct > 0,
            battery: batPct,
            pending: root.pendingAddresses[addr] || ""
        };
    }

    readonly property var connectedDevices: {
        var list = [];
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (d && d.connected) list.push(d);
        }
        return list;
    }

    readonly property int connectedCount: connectedDevices.length
    readonly property bool connected: enabled && connectedCount > 0

    readonly property var connectedNames: {
        var names = [];
        for (var i = 0; i < connectedDevices.length; i++) {
            var d = connectedDevices[i];
            names.push(d.name || d.deviceName || d.address || "Device");
        }
        return names;
    }

    // Sorted primitive lists for BluetoothCard.qml
    readonly property var connectedList: {
        var list = [];
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (d && d.connected) list.push(toRow(d));
        }
        list.sort(function(a, b) { return a.name.localeCompare(b.name); });
        return list;
    }

    readonly property var pairedList: {
        var list = [];
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (!d || d.connected) continue;
            if (d.paired || d.bonded || d.trusted) {
                list.push(toRow(d));
            }
        }
        list.sort(function(a, b) { return a.name.localeCompare(b.name); });
        return list;
    }

    readonly property var availableList: {
        var list = [];
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (!d || d.connected || d.paired || d.bonded || d.trusted) continue;
            var nm = deviceNameFor(d);
            if (isUuidOrAddress(nm)) continue;
            list.push(toRow(d));
        }
        list.sort(function(a, b) { return a.name.localeCompare(b.name); });
        return list;
    }

    readonly property string state: !enabled ? "off" : (connected ? "connected" : "on")

    // Matches Waybar bluetooth module: format "", format-connected "󰂱", format-disabled "󰂲"
    readonly property string icon: {
        if (!enabled) return "󰂲";
        if (connected) return "󰂱";
        return "";
    }

    readonly property bool dimmed: !enabled

    readonly property string tooltip: {
        if (!adapter) return "No Bluetooth adapter";
        if (!enabled) return "Bluetooth disabled";
        if (connected) return "Connected: " + connectedNames.join(", ");
        return "Bluetooth enabled";
    }

    // ---------------- Actions ----------------
    Timer {
        id: scanStopTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if (root.adapter && root.adapter.discovering) {
                root.adapter.discovering = false;
            }
        }
    }

    Timer {
        id: clearPendingTimer
        interval: 6000
        repeat: false
        onTriggered: root.pendingAddresses = ({})
    }

    function setPower(on) {
        if (adapter) {
            adapter.enabled = !!on;
        } else {
            Quickshell.execDetached(["bluetoothctl", "power", on ? "on" : "off"]);
        }
    }

    function togglePower() {
        setPower(!enabled);
    }

    function toggleScan() {
        if (!enabled || !adapter) return;
        if (adapter.discovering) {
            scanStopTimer.stop();
            adapter.discovering = false;
        } else {
            adapter.discovering = true;
            scanStopTimer.restart();
        }
    }

    function stopScan() {
        scanStopTimer.stop();
        if (adapter && adapter.discovering) {
            adapter.discovering = false;
        }
    }

    function findDevice(address) {
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (d && String(d.address || "") === String(address || "")) return d;
        }
        return null;
    }

    function markPending(address, status) {
        var next = {};
        for (var k in pendingAddresses) next[k] = pendingAddresses[k];
        if (status) {
            next[address] = status;
            clearPendingTimer.restart();
        } else {
            delete next[address];
        }
        pendingAddresses = next;
    }

    function _isValidMac(address) {
        return /^([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}$/.test(String(address || ""));
    }

    function connectDevice(address) {
        var addr = String(address || "");
        if (!addr) return;
        markPending(addr, "Connecting…");
        var d = findDevice(addr);
        if (d && typeof d.connect === "function") {
            d.connect();
        } else if (_isValidMac(addr)) {
            Quickshell.execDetached(["bluetoothctl", "connect", "--", addr]);
        }
    }

    function disconnectDevice(address) {
        var addr = String(address || "");
        if (!addr) return;
        markPending(addr, "Disconnecting…");
        var d = findDevice(addr);
        if (d && typeof d.disconnect === "function") {
            d.disconnect();
        } else if (_isValidMac(addr)) {
            Quickshell.execDetached(["bluetoothctl", "disconnect", "--", addr]);
        }
    }
}
