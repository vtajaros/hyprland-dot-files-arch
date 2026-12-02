pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower

// Native UPower battery service on BAT1 incorporating Omarchy's dual-signal
// (UPower.onBattery + device.state + chargeThresholdActive) logic and Waybar's state rules.
Singleton {
    id: root

    readonly property var devices: (UPower.devices && UPower.devices.values) ? UPower.devices.values : []
    readonly property var displayDev: UPower.displayDevice
    readonly property bool sysOnBattery: UPower.onBattery

    // Prefer laptop battery device, falling back to UPower.displayDevice
    readonly property var device: {
        for (var i = 0; i < devices.length; i++) {
            var d = devices[i];
            if (d && d.isLaptopBattery) return d;
        }
        return displayDev;
    }

    readonly property bool isPresent: !!(device && device.isPresent)
    readonly property real fraction: isPresent ? Math.max(0, Math.min(1, Number(device.percentage || 0))) : 0
    readonly property int percentage: isPresent ? Math.round(fraction * 100) : 0
    readonly property int state: isPresent ? device.state : UPowerDeviceState.Unknown
    readonly property real changeRate: isPresent ? Number(device.changeRate || 0) : 0
    readonly property int timeToEmpty: isPresent ? Number(device.timeToEmpty || 0) : 0
    readonly property int timeToFull: isPresent ? Number(device.timeToFull || 0) : 0

    // Dual-signal discharging detection (handles USB-C PD psy line_power quirks where
    // UPower.onBattery may lag or differ from BAT1's own UPowerDeviceState.Discharging)
    readonly property bool discharging: {
        if (!isPresent) return false;
        if (state === UPowerDeviceState.Discharging || state === UPowerDeviceState.PendingDischarge) return true;
        if (state === UPowerDeviceState.Charging || state === UPowerDeviceState.FullyCharged || state === UPowerDeviceState.PendingCharge) return false;
        return sysOnBattery;
    }

    // Adapted from Omarchy's Model.chargeThresholdActive
    readonly property bool chargeThresholdActive: {
        if (!isPresent || discharging) return false;
        if (state === UPowerDeviceState.PendingCharge) return true;
        if (state === UPowerDeviceState.FullyCharged && fraction < 0.99) return true;
        if (state !== UPowerDeviceState.Charging || fraction >= 0.99) return false;
        return changeRate <= 0.2 || timeToFull >= 8 * 60 * 60;
    }

    readonly property bool fullyCharged: {
        if (!isPresent) return false;
        return (state === UPowerDeviceState.FullyCharged && !chargeThresholdActive)
            || (!discharging && percentage >= 100);
    }

    readonly property bool charging: {
        if (!isPresent) return false;
        return !discharging && !fullyCharged && !chargeThresholdActive
            && (state === UPowerDeviceState.Charging || !sysOnBattery);
    }

    // Waybar style.css: #battery.full, #battery.plugged, #battery.empty are hidden; keep visible while discharging
    readonly property bool visibleInBar: isPresent && (discharging || (!fullyCharged && !chargeThresholdActive && percentage < 100))

    readonly property bool isCritical: discharging && percentage <= 15
    readonly property bool isWarning: discharging && percentage <= 30 && percentage > 15

    readonly property var levelIcons: [
        "\uDB80\uDC7A", // 󰁺
        "\uDB80\uDC7B", // 󰁻
        "\uDB80\uDC7C", // 󰁼
        "\uDB80\uDC7D", // 󰁽
        "\uDB80\uDC7E", // 󰁾
        "\uDB80\uDC7F", // 󰁿
        "\uDB80\uDC80", // 󰂀
        "\uDB80\uDC81", // 󰂁
        "\uDB80\uDC82", // 󰂂
        "\uDB80\uDC79"  // 󰁹
    ]

    readonly property string icon: {
        if (!isPresent) return "";
        if (charging) return "\uDB80\uDC84"; // 󰂄
        var idx = Math.max(0, Math.min(9, Math.floor(fraction * 10)));
        if (percentage >= 95) idx = 9;
        return levelIcons[idx];
    }

    readonly property string label: isPresent ? (icon + " " + percentage + "%") : ""

    function formatDuration(sec) {
        var s = Math.max(0, Math.round(Number(sec) || 0));
        if (s <= 0) return "";
        var h = Math.floor(s / 3600);
        var m = Math.floor((s % 3600) / 60);
        if (h > 0) return h + "h " + m + "m";
        return m + "m";
    }

    // Waybar tooltip-format: "{timeTo}\n{power}W"
    readonly property string tooltip: {
        if (!isPresent) return "No battery";
        var timeStr = "";
        if (discharging && timeToEmpty > 0) {
            timeStr = formatDuration(timeToEmpty) + " remaining";
        } else if (charging && timeToFull > 0) {
            timeStr = formatDuration(timeToFull) + " until full";
        } else if (fullyCharged) {
            timeStr = "Fully charged";
        } else if (chargeThresholdActive) {
            timeStr = "Charge threshold (" + percentage + "%)";
        } else {
            timeStr = discharging ? "Discharging" : "Plugged in";
        }
        var powerStr = changeRate.toFixed(1) + "W";
        return timeStr + "\n" + powerStr;
    }
}
