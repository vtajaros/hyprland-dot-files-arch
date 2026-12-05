//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import "theme"
import "windows"
import "services"

ShellRoot {
    id: root

    // Instantiate the floating/docked bar on every connected screen (re-creates cleanly on edge change)
    Variants {
        model: Quickshell.screens

        Loader {
            id: barLoader
            required property var modelData
            property var barScreen: modelData
            active: ShellConfig.loaded
            sourceComponent: Component {
                Item {
                    ScreenFrameSpacer {
                        screen: barLoader.barScreen
                    }
                    BarSpacer {
                        screen: barLoader.barScreen
                    }
                    Bar {
                        screen: barLoader.barScreen
                    }
                }
            }
            Connections {
                target: ShellConfig
                function onBarPositionChanged() {
                    if (!ShellConfig.loaded) return;
                    Popups.closeAll();
                    barLoader.active = false;
                    Qt.callLater(function() { barLoader.active = true; });
                }
            }
        }
    }

    // Instantiate the native OSD overlay on demand and unload after idle so it doesn't retain a GPU context
    property bool _osdMounted: false
    Timer {
        id: osdUnloadTimer
        interval: 30000
        repeat: false
        onTriggered: {
            if (!Osd.visible) root._osdMounted = false;
        }
    }
    Connections {
        target: Osd
        function onVisibleChanged() {
            if (Osd.visible) {
                osdUnloadTimer.stop();
                root._osdMounted = true;
            } else {
                osdUnloadTimer.restart();
            }
        }
    }
    Variants {
        model: root._osdMounted ? Quickshell.screens : []

        OsdOverlay {
            required property var modelData
            screen: modelData
        }
    }

    // Android-style screenshot shutter flash + shrinking thumbnail overlay (mounted only during capture)
    property bool _flashMounted: false
    Timer {
        id: flashUnloadTimer
        interval: 2000
        repeat: false
        onTriggered: root._flashMounted = false
    }
    Connections {
        target: Screenshots
        function onCaptureSeqChanged() {
            if (!Screenshots.latestItem || !Screenshots.latestItem.path) return;
            root._flashMounted = true;
            flashUnloadTimer.restart();
        }
    }
    Variants {
        model: root._flashMounted ? Quickshell.screens : []

        ScreenshotFlashOverlay {
            required property var modelData
            screen: modelData
        }
    }

    // Bottom-right screenshot preview chip + Super+F1 screenshot drawer (primary screen)
    Loader {
        id: screenshotChipLoader
        asynchronous: false
        active: false
        source: "windows/ScreenshotChip.qml"
    }
    Binding {
        target: screenshotChipLoader.item
        property: "screen"
        value: Quickshell.screens[0] || null
        when: screenshotChipLoader.item !== null
    }
    Timer {
        id: screenshotChipUnloadTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (!Screenshots.chipVisible && (!screenshotChipLoader.item || !screenshotChipLoader.item.visible)) {
                screenshotChipLoader.active = false;
            }
        }
    }
    Connections {
        target: Screenshots
        function onChipVisibleChanged() {
            if (Screenshots.chipVisible) {
                screenshotChipUnloadTimer.stop();
                screenshotChipLoader.active = true;
            } else {
                screenshotChipUnloadTimer.restart();
            }
        }
    }
    Connections {
        target: screenshotChipLoader.item
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            if (!Screenshots.chipVisible && screenshotChipLoader.item && !screenshotChipLoader.item.visible) {
                screenshotChipUnloadTimer.restart();
            } else {
                screenshotChipUnloadTimer.stop();
            }
        }
    }

    Loader {
        id: screenshotDrawerLoader
        asynchronous: false
        active: false
        source: "windows/ScreenshotDrawer.qml"
    }

    Binding {
        target: screenshotDrawerLoader.item
        property: "screen"
        value: Quickshell.screens[0] || null
        when: screenshotDrawerLoader.item !== null
    }

    Timer {
        id: screenshotDrawerUnloadTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (!Clipboard.drawerOpen && (!screenshotDrawerLoader.item || !screenshotDrawerLoader.item.visible)) {
                screenshotDrawerLoader.active = false;
            }
        }
    }

    Connections {
        target: Clipboard
        function onDrawerOpenChanged() {
            if (Clipboard.drawerOpen) {
                screenshotDrawerUnloadTimer.stop();
                screenshotDrawerLoader.active = true;
            } else if (!screenshotDrawerLoader.item || !screenshotDrawerLoader.item.visible) {
                screenshotDrawerUnloadTimer.restart();
            }
        }
    }

    Connections {
        target: screenshotDrawerLoader.item
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            if (!Clipboard.drawerOpen && screenshotDrawerLoader.item && !screenshotDrawerLoader.item.visible) {
                screenshotDrawerUnloadTimer.restart();
            } else {
                screenshotDrawerUnloadTimer.stop();
            }
        }
    }

    Loader {
        id: notificationPopupLoader
        asynchronous: false
        active: false
        source: "windows/NotificationPopup.qml"
    }
    Binding {
        target: notificationPopupLoader.item
        property: "screen"
        value: Quickshell.screens[0] || null
        when: notificationPopupLoader.item !== null
    }
    Timer {
        id: notificationPopupUnloadTimer
        interval: 15000
        repeat: false
        onTriggered: {
            if ((Notifications.model.count === 0 || Notifications.drawerOpen)
                    && (!notificationPopupLoader.item || !notificationPopupLoader.item.visible)) {
                notificationPopupLoader.active = false;
            }
        }
    }
    Connections {
        target: Notifications.model
        function onCountChanged() {
            if (Notifications.model.count > 0 && !Notifications.drawerOpen) {
                notificationPopupUnloadTimer.stop();
                notificationPopupLoader.active = true;
            } else if (Notifications.model.count === 0) {
                notificationPopupUnloadTimer.restart();
            }
        }
    }
    Connections {
        target: Notifications
        function onDrawerOpenChanged() {
            if (!Notifications.drawerOpen && Notifications.model.count > 0) {
                notificationPopupUnloadTimer.stop();
                notificationPopupLoader.active = true;
            } else if (Notifications.drawerOpen) {
                notificationPopupUnloadTimer.restart();
            }
        }
    }

    Loader {
        id: notificationDrawerLoader
        asynchronous: false
        active: false
        source: "windows/NotificationDrawer.qml"
    }

    Binding {
        target: notificationDrawerLoader.item
        property: "screen"
        value: Quickshell.screens[0] || null
        when: notificationDrawerLoader.item !== null
    }

    Timer {
        id: notificationDrawerUnloadTimer
        interval: 10000
        repeat: false
        onTriggered: {
            if (!Notifications.drawerOpen && (!notificationDrawerLoader.item || !notificationDrawerLoader.item.visible)) {
                notificationDrawerLoader.active = false;
            }
        }
    }

    Connections {
        target: Notifications
        function onDrawerOpenChanged() {
            if (Notifications.drawerOpen) {
                notificationDrawerUnloadTimer.stop();
                notificationDrawerLoader.active = true;
            } else if (!notificationDrawerLoader.item || !notificationDrawerLoader.item.visible) {
                notificationDrawerUnloadTimer.restart();
            }
        }
    }

    Connections {
        target: notificationDrawerLoader.item
        ignoreUnknownSignals: true
        function onVisibleChanged() {
            if (!Notifications.drawerOpen && notificationDrawerLoader.item && !notificationDrawerLoader.item.visible) {
                notificationDrawerUnloadTimer.restart();
            } else {
                notificationDrawerUnloadTimer.stop();
            }
        }
    }

    // Shader-based wallpaper transitions (WlrLayer.Bottom, directly above awww-daemon)
    WallpaperFx {}

    // Native right-side hardware popup cards (AudioCard, BluetoothCard, NetworkCard)
    // are instantiated inside Bar.qml directly anchored to their respective bar icon slots.

    // IPC bridge referencing the standalone wallpaper-carousel configuration
    // (~/.config/quickshell/wallpaper-carousel/ is invoked via -p ~/.config/quickshell/wallpaper-carousel)
    IpcHandler {
        target: "wallpaper"
        function toggle() {
            Quickshell.execDetached(["/home/delata/.local/bin/wallpaper-carousel"]);
        }
    }

    IpcHandler {
        target: "theme"
        function dump(): string {
            return JSON.stringify({
                bg: Colors.bg.toString(),
                surface: Colors.surface.toString(),
                elevated: Colors.elevated.toString(),
                fg: Colors.fg.toString(),
                muted: Colors.muted.toString(),
                accent: Colors.accent.toString(),
                secondary: Colors.secondary.toString(),
                warning: Colors.warning.toString(),
                critical: Colors.critical.toString()
            });
        }
    }

    IpcHandler {
        target: "hypr"
        function state(): string {
            return JSON.stringify({
                active: Hyprland.activeWorkspaceId,
                occupied: Hyprland.occupiedWorkspaces,
                urgent: Hyprland.urgentWorkspaces
            });
        }
        function cycle(delta: int): void { Hyprland.cycleWorkspace(delta); }
        function goto(id: int): void { Hyprland.focusWorkspace(id); }
    }

    IpcHandler {
        target: "popups"
        function toggle(name: string): string {
            var isOpen = Popups.toggle(name);
            return JSON.stringify({ activeName: Popups.activeName, open: isOpen });
        }
        function closeAll(): string {
            Popups.closeAll();
            return JSON.stringify({ activeName: Popups.activeName });
        }
        function status(): string {
            return JSON.stringify({ activeName: Popups.activeName });
        }
    }

    IpcHandler {
        target: "calendar"
        function toggleSettings(): string {
            var target = Popups._resolvePanel("calendar");
            if (target) {
                if (!target.open) target.open = true;
                target.settingsOpen = !target.settingsOpen;
                return JSON.stringify({ open: target.open, settingsOpen: target.settingsOpen });
            }
            return JSON.stringify({ error: "panel not found" });
        }
        function setShowWeekNumbers(show: bool): void {
            Holidays.setShowWeekNumbers(show);
        }
        function setTimeFormat(fmt: string): void {
            Holidays.setClockTimeFormat(fmt);
        }
        function setDateFormat(fmt: string): void {
            Holidays.setClockDateFormat(fmt);
        }
    }

    IpcHandler {
        target: "media"
        function status(): string {
            return JSON.stringify({
                hasPlayer: Media.hasPlayer,
                playerCount: Media.playerCount,
                playerName: Media.playerName,
                playerIcon: Media.playerIcon,
                barIcon: Media.barIcon,
                barText: Media.barText,
                switcherLabel: Media.switcherLabel,
                statusText: Media.statusText,
                isPlaying: Media.isPlaying,
                isPaused: Media.isPaused,
                title: Media.title,
                artist: Media.artist,
                displayArtist: Media.displayArtist,
                album: Media.album,
                artUrl: Media.artUrl,
                pageUrl: Media.pageUrl,
                position: Math.round(Media.position),
                length: Math.round(Media.length),
                canSeek: Media.canSeek
            });
        }
        function playPause(): string {
            Media.togglePlaying();
            return status();
        }
        function next(): string {
            Media.next();
            return status();
        }
        function previous(): string {
            Media.previous();
            return status();
        }
        function cyclePlayer(): string {
            Media.cyclePlayer();
            return status();
        }
    }

    IpcHandler {
        target: "reminders"
        function dump(): string {
            return JSON.stringify({
                dataPath: Reminders.dataPath,
                events: Reminders.events
            });
        }
        function add(dateKey: string, text: string): string {
            Reminders.addReminder(dateKey, text);
            return JSON.stringify(Reminders.getReminders(dateKey));
        }
        function remove(dateKey: string, index: int): string {
            Reminders.removeReminder(dateKey, index);
            return JSON.stringify(Reminders.getReminders(dateKey));
        }
    }

    IpcHandler {
        target: "holidays"
        function status(): string {
            return JSON.stringify({
                region: Holidays.currentRegion,
                regionName: Holidays.currentRegionName,
                autoAddReminders: Holidays.autoAddReminders,
                statusMessage: Holidays.statusMessage,
                holidayDaysCount: Object.keys(Holidays.holidayDays).length
            });
        }
        function setRegion(code: string, name: string): string {
            Holidays.setRegion(code, name);
            return status();
        }
        function sync(): string {
            Holidays.syncHolidays(Holidays.loadedYear);
            return status();
        }
        function clear(): string {
            Holidays.removeHolidays();
            return status();
        }
    }

    IpcHandler {
        target: "hardware"
        function status(): string {
            return JSON.stringify({
                audio: {
                    sink: Audio.description,
                    volume: Audio.volume,
                    muted: Audio.muted,
                    icon: Audio.icon,
                    tooltip: Audio.tooltip,
                    source: Audio.sourceDescription,
                    sourceVolume: Audio.sourceVolume,
                    sourceMuted: Audio.sourceMuted,
                    sinksCount: Audio.sinks.length,
                    sourcesCount: Audio.sources.length,
                    streamsCount: Audio.streams.length,
                    streams: Audio.streams
                },
                power: {
                    present: Power.isPresent,
                    percentage: Power.percentage,
                    discharging: Power.discharging,
                    charging: Power.charging,
                    fullyCharged: Power.fullyCharged,
                    chargeThresholdActive: Power.chargeThresholdActive,
                    visibleInBar: Power.visibleInBar,
                    warning: Power.isWarning,
                    critical: Power.isCritical,
                    label: Power.label,
                    tooltip: Power.tooltip
                },
                bluetooth: {
                    enabled: Bluetooth.enabled,
                    discovering: Bluetooth.discovering,
                    connected: Bluetooth.connected,
                    state: Bluetooth.state,
                    devices: Bluetooth.connectedNames,
                    connectedCount: Bluetooth.connectedList.length,
                    pairedCount: Bluetooth.pairedList.length,
                    availableCount: Bluetooth.availableList.length,
                    icon: Bluetooth.icon,
                    tooltip: Bluetooth.tooltip
                },
                network: {
                    kind: Network.kind,
                    connectivity: Network.connectivity,
                    hasInternet: Network.hasInternet,
                    isLimited: Network.isLimited,
                    latencyMs: Network.latencyMs,
                    wifiEnabled: Network.wifiEnabled,
                    interfaceName: Network.interfaceName,
                    ssid: Network.ssid,
                    signalStrength: Network.signalStrength,
                    networksCount: Network.networks.length,
                    icon: Network.icon,
                    iconSource: Network.iconSource.toString(),
                    tooltip: Network.tooltip
                },
                tray: {
                    count: Tray.count
                },
                popups: {
                    activeName: Popups.activeName
                }
            });
        }
        function checkNetwork(): string {
            Network.checkConnectivity(true);
            return status();
        }
        function stepVolume(delta: int): string {
            Audio.stepVolume(delta);
            return JSON.stringify({ volume: Audio.volume, muted: Audio.muted });
        }
        function toggleMute(): string {
            Audio.toggleMute();
            return JSON.stringify({ volume: Audio.volume, muted: Audio.muted });
        }
    }

    IpcHandler {
        target: "osd"
        function volumeUp(step: int): string { return Osd.volumeUp(step); }
        function volumeDown(step: int): string { return Osd.volumeDown(step); }
        function toggleMute(): string { return Osd.toggleMute(); }
        function micMute(): string { return Osd.micMute(); }
        function brightnessUp(step: int): string { return Osd.brightnessUp(step); }
        function brightnessDown(step: int): string { return Osd.brightnessDown(step); }
        function toggle(kind: string): string { return Osd.toggle(kind); }
        function status(): string { return Osd.statusJson(); }
        function hide(): string { Osd.hide(); return Osd.statusJson(); }
    }

    IpcHandler {
        target: "screenshots"
        function capture(path: string, mode: string, savedPath: string): string {
            return Screenshots.capture(path, mode, savedPath);
        }
        function toggle(): string {
            Screenshots.toggleDrawer();
            return Screenshots.statusJson();
        }
        function open(): string {
            Screenshots.openDrawer();
            return Screenshots.statusJson();
        }
        function close(): string {
            Screenshots.closeDrawer();
            return Screenshots.statusJson();
        }
        function status(): string {
            return Screenshots.statusJson();
        }
    }

    IpcHandler {
        target: "notifications"
        function toggle(): string {
            Notifications.toggleDrawer();
            return Notifications.statusJson();
        }
        function open(): string {
            Notifications.openDrawer();
            return Notifications.statusJson();
        }
        function close(): string {
            Notifications.closeDrawer();
            return Notifications.statusJson();
        }
        function toggleDnd(): string {
            Notifications.toggleDnd();
            return Notifications.statusJson();
        }
        function clearHistory(): string {
            Notifications.clearHistory();
            return Notifications.statusJson();
        }
        function status(): string {
            return Notifications.statusJson();
        }
        function dismissAll(): string {
            Notifications.dismissAll();
            return JSON.stringify({ count: Notifications.model.count });
        }
        function historyPop(): string {
            var ok = Notifications.popHistory();
            return JSON.stringify({ popped: ok, count: Notifications.model.count });
        }
        function count(): string {
            return JSON.stringify({ count: Notifications.model.count });
        }
    }

    // Pre-warm HKS window only when explicitly opted-in (saves ~86 MB PSS on low-end PCs)
    Timer {
        id: hksPrewarmTimer
        interval: 1500
        running: Quickshell.env("QS_PREWARM_HKS") === "1"
        repeat: false
        onTriggered: {
            Quickshell.execDetached([Quickshell.env("HOME") + "/Shared/Projects/hyprdeck/scripts/hyprdeck-window", "--daemon"]);
        }
    }
}
