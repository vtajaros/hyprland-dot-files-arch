pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live-reloaded Quickshell appearance, layout, and module configuration.
// Edited from HyprDeck's Quickshell tab via ~/.config/quickshell/data/quickshell-settings.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string dataDir: homeDir + "/.config/quickshell/data"
    readonly property string settingsPath: dataDir + "/quickshell-settings.json"

    // Shell look preset: "default" | "caelestia" | "omarchy" | "ryoku" | "custom"
    property string preset: "default"

    // Bar & Dock
    property string barPosition: "top"      // "top" | "bottom" | "left" | "right"
    readonly property bool isVertical: barPosition === "left" || barPosition === "right"
    property string barStyle: "floating"    // "floating" | "flush" | "islands"
    property int barHeight: 38              // 28 .. 52 (thickness: height for H, width for V)
    property int barEdgeMargin: 8           // 0 .. 24
    property int barSideMargin: 14          // 0 .. 48
    property int barRadius: 10              // 0 .. 24 (also concave frame corner radius in flush mode)
    property bool barConcaveCorners: false  // Caelestia-style concave screen-frame corners in flush mode
    property bool screenFrame: false        // Caelestia-style enclosing frame on all 4 screen edges
    property int screenFrameThickness: 10   // 4 .. 18 (frame rail thickness on non-bar edges)
    property int barBorderWidth: 2          // 0 .. 4
    property bool barShadow: true           // Hyprland-style drop shadow behind bar & popups
    property int barShadowRange: 18         // 4 .. 36 (matches Hyprland decoration.shadow.range)
    property real barOpacity: 0.88          // 0.40 .. 1.00
    property int barFontSize: 13            // 11 .. 16
    property int popupRadius: 10            // 0 .. 20
    property bool popupFuse: true

    // Effective computed bar geometry
    readonly property int effectiveEdgeMargin: (barStyle === "flush") ? 0 : barEdgeMargin
    readonly property int effectiveSideMargin: (barStyle === "flush") ? 0 : barSideMargin
    readonly property int effectiveBarRadius: barRadius
    readonly property bool effectivePopupFuse: (barStyle === "islands") ? false : popupFuse
    readonly property int frameT: screenFrame ? screenFrameThickness : 0
    readonly property bool frameFusesBar: screenFrame && barStyle === "flush"
    readonly property int frameInsetTop: (frameFusesBar && barPosition === "top") ? barHeight : frameT
    readonly property int frameInsetBottom: (frameFusesBar && barPosition === "bottom") ? barHeight : frameT
    readonly property int frameInsetLeft: (frameFusesBar && barPosition === "left") ? barHeight : frameT
    readonly property int frameInsetRight: (frameFusesBar && barPosition === "right") ? barHeight : frameT

    // Workspaces
    property bool showWorkspaces: true
    property string workspaceStyle: "numbers" // "numbers" | "dots" | "pills" | "roman"
    property int workspaceCount: 5            // 3 .. 10
    property bool workspaceShowEmpty: true
    property int workspaceRadius: 6           // 0 .. 16

    // Clock
    property bool showClock: true

    // Media
    property bool showMediaPill: true
    property int mediaMarqueeWidth: 220       // 120 .. 360
    property int mediaArtRadius: 0            // 0 .. 16

    // System Tray
    property bool showTray: true
    property string trayStyle: "tinted"       // "monochrome" | "tinted" | "original"
    property int trayIconSize: 18             // 14 .. 24
    property int traySpacing: 0               // 0 .. 10
    property string powerButtonStyle: "theme" // "theme" | "red"

    // Clipboard Drawer
    property string clipboardPosition: "bottom-center" // "bottom-left" | "bottom-center" | "bottom-right" | "top-center" | "left-center" | "right-center"
    property string clipboardStyle: "morph"            // "morph" | "floating"
    property int clipboardWidth: 440                   // 340 .. 560
    property int clipboardHeight: 540                  // 360 .. 680
    property int clipboardMaxItems: 50                 // 15 .. 100

    // Native Notifications
    property string notifOrigin: "bottom-left"         // "top-left" | "top-center" | "top-right" | "bottom-left" | "bottom-center" | "bottom-right"
    property int notifOffsetX: 0                       // 0 .. 60
    property int notifOffsetY: 60                      // 0 .. 80
    property bool notifFlushEdge: true
    property int notifTimeout: 8                       // 2 .. 15
    property int notifRadius: 8                        // 0 .. 20
    property int notifFrameWidth: 2                    // 0 .. 4
    property int notifTransparency: 8                  // 0 .. 40
    property int notifWidth: 400                       // 260 .. 520
    property string notifDrawerPosition: "bottom-left" // "bottom-left" | "bottom-center" | "bottom-right" | "top-center" | "left-center" | "right-center"
    property string notifDrawerStyle: "morph"          // "morph" | "floating"
    property int notifDrawerWidth: 440                 // 340 .. 560
    property int notifDrawerHeight: 540                // 360 .. 680
    property int notifMaxHistory: 50                   // 15 .. 100

    property bool loaded: false
    property bool _savingInternally: false

    Timer {
        id: saveCooldownTimer
        interval: 250
        repeat: false
        onTriggered: root._savingInternally = false
    }

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.dataDir]);
    }

    function _clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function _toPayload() {
        return {
            preset: root.preset,
            barPosition: root.barPosition,
            barStyle: root.barStyle,
            barHeight: root.barHeight,
            barEdgeMargin: root.barEdgeMargin,
            barSideMargin: root.barSideMargin,
            barRadius: root.barRadius,
            barConcaveCorners: root.barConcaveCorners,
            screenFrame: root.screenFrame,
            screenFrameThickness: root.screenFrameThickness,
            barBorderWidth: root.barBorderWidth,
            barShadow: root.barShadow,
            barShadowRange: root.barShadowRange,
            barOpacity: Math.round(root.barOpacity * 100) / 100,
            barFontSize: root.barFontSize,
            popupRadius: root.popupRadius,
            popupFuse: root.popupFuse,
            showWorkspaces: root.showWorkspaces,
            workspaceStyle: root.workspaceStyle,
            workspaceCount: root.workspaceCount,
            workspaceShowEmpty: root.workspaceShowEmpty,
            workspaceRadius: root.workspaceRadius,
            showClock: root.showClock,
            showMediaPill: root.showMediaPill,
            mediaMarqueeWidth: root.mediaMarqueeWidth,
            mediaArtRadius: root.mediaArtRadius,
            showTray: root.showTray,
            trayStyle: root.trayStyle,
            trayIconSize: root.trayIconSize,
            traySpacing: root.traySpacing,
            powerButtonStyle: root.powerButtonStyle,
            clipboardPosition: root.clipboardPosition,
            clipboardStyle: root.clipboardStyle,
            clipboardWidth: root.clipboardWidth,
            clipboardHeight: root.clipboardHeight,
            clipboardMaxItems: root.clipboardMaxItems,
            notifOrigin: root.notifOrigin,
            notifOffsetX: root.notifOffsetX,
            notifOffsetY: root.notifOffsetY,
            notifFlushEdge: root.notifFlushEdge,
            notifTimeout: root.notifTimeout,
            notifRadius: root.notifRadius,
            notifFrameWidth: root.notifFrameWidth,
            notifTransparency: root.notifTransparency,
            notifWidth: root.notifWidth,
            notifDrawerPosition: root.notifDrawerPosition,
            notifDrawerStyle: root.notifDrawerStyle,
            notifDrawerWidth: root.notifDrawerWidth,
            notifDrawerHeight: root.notifDrawerHeight,
            notifMaxHistory: root.notifMaxHistory
        };
    }

    function _persist() {
        _savingInternally = true;
        settingsFile.setText(JSON.stringify(_toPayload(), null, 2) + "\n");
        saveCooldownTimer.restart();
    }

    function _applyLoaded(raw) {
        if (!raw || !raw.trim()) return;
        try {
            var d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;

            if (typeof d.preset === "string" && d.preset.length > 0) {
                root.preset = d.preset;
            }
            if (["top", "bottom", "left", "right"].indexOf(d.barPosition) !== -1) root.barPosition = d.barPosition;
            if (d.barStyle === "floating" || d.barStyle === "flush" || d.barStyle === "islands") root.barStyle = d.barStyle;
            if (typeof d.barHeight === "number") root.barHeight = Math.round(_clamp(d.barHeight, 28, 52));
            if (typeof d.barEdgeMargin === "number") root.barEdgeMargin = Math.round(_clamp(d.barEdgeMargin, 0, 24));
            if (typeof d.barSideMargin === "number") root.barSideMargin = Math.round(_clamp(d.barSideMargin, 0, 48));
            if (typeof d.barRadius === "number") root.barRadius = Math.round(_clamp(d.barRadius, 0, 24));
            if (typeof d.barConcaveCorners === "boolean") root.barConcaveCorners = d.barConcaveCorners;
            if (typeof d.screenFrame === "boolean") root.screenFrame = d.screenFrame;
            if (typeof d.screenFrameThickness === "number") root.screenFrameThickness = Math.round(_clamp(d.screenFrameThickness, 4, 18));
            if (typeof d.barBorderWidth === "number") root.barBorderWidth = Math.round(_clamp(d.barBorderWidth, 0, 4));
            if (typeof d.barShadow === "boolean") root.barShadow = d.barShadow;
            if (typeof d.barShadowRange === "number") root.barShadowRange = Math.round(_clamp(d.barShadowRange, 4, 36));
            if (typeof d.barOpacity === "number") root.barOpacity = _clamp(d.barOpacity, 0.40, 1.00);
            if (typeof d.barFontSize === "number") root.barFontSize = Math.round(_clamp(d.barFontSize, 11, 16));
            if (typeof d.popupRadius === "number") root.popupRadius = Math.round(_clamp(d.popupRadius, 0, 20));
            if (typeof d.popupFuse === "boolean") root.popupFuse = d.popupFuse;

            if (typeof d.showWorkspaces === "boolean") root.showWorkspaces = d.showWorkspaces;
            if (["numbers", "dots", "pills", "roman"].indexOf(d.workspaceStyle) !== -1) root.workspaceStyle = d.workspaceStyle;
            if (typeof d.workspaceCount === "number") root.workspaceCount = Math.round(_clamp(d.workspaceCount, 3, 10));
            if (typeof d.workspaceShowEmpty === "boolean") root.workspaceShowEmpty = d.workspaceShowEmpty;
            if (typeof d.workspaceRadius === "number") root.workspaceRadius = Math.round(_clamp(d.workspaceRadius, 0, 16));

            if (typeof d.showClock === "boolean") root.showClock = d.showClock;

            if (typeof d.showMediaPill === "boolean") root.showMediaPill = d.showMediaPill;
            if (typeof d.mediaMarqueeWidth === "number") root.mediaMarqueeWidth = Math.round(_clamp(d.mediaMarqueeWidth, 120, 360));
            if (typeof d.mediaArtRadius === "number") root.mediaArtRadius = Math.round(_clamp(d.mediaArtRadius, 0, 16));

            if (typeof d.showTray === "boolean") root.showTray = d.showTray;
            if (["monochrome", "tinted", "original"].indexOf(d.trayStyle) !== -1) root.trayStyle = d.trayStyle;
            if (typeof d.trayIconSize === "number") root.trayIconSize = Math.round(_clamp(d.trayIconSize, 14, 24));
            if (typeof d.traySpacing === "number") root.traySpacing = Math.round(_clamp(d.traySpacing, 0, 10));
            if (d.powerButtonStyle === "theme" || d.powerButtonStyle === "red") root.powerButtonStyle = d.powerButtonStyle;

            if (["bottom-left", "bottom-center", "bottom-right", "top-center", "left-center", "right-center"].indexOf(d.clipboardPosition) !== -1) root.clipboardPosition = d.clipboardPosition;
            if (d.clipboardStyle === "morph" || d.clipboardStyle === "floating") root.clipboardStyle = d.clipboardStyle;
            if (typeof d.clipboardWidth === "number") root.clipboardWidth = Math.round(_clamp(d.clipboardWidth, 340, 560));
            if (typeof d.clipboardHeight === "number") root.clipboardHeight = Math.round(_clamp(d.clipboardHeight, 360, 680));
            if (typeof d.clipboardMaxItems === "number") root.clipboardMaxItems = Math.round(_clamp(d.clipboardMaxItems, 15, 100));

            if (["top-left", "top-center", "top-right", "bottom-left", "bottom-center", "bottom-right"].indexOf(d.notifOrigin) !== -1) root.notifOrigin = d.notifOrigin;
            if (typeof d.notifOffsetX === "number") root.notifOffsetX = Math.round(_clamp(d.notifOffsetX, 0, 60));
            if (typeof d.notifOffsetY === "number") root.notifOffsetY = Math.round(_clamp(d.notifOffsetY, 0, 80));
            if (typeof d.notifFlushEdge === "boolean") root.notifFlushEdge = d.notifFlushEdge;
            if (typeof d.notifTimeout === "number") root.notifTimeout = Math.round(_clamp(d.notifTimeout, 2, 15));
            if (typeof d.notifRadius === "number") root.notifRadius = Math.round(_clamp(d.notifRadius, 0, 20));
            if (typeof d.notifFrameWidth === "number") root.notifFrameWidth = Math.round(_clamp(d.notifFrameWidth, 0, 4));
            if (typeof d.notifTransparency === "number") root.notifTransparency = Math.round(_clamp(d.notifTransparency, 0, 40));
            if (typeof d.notifWidth === "number") root.notifWidth = Math.round(_clamp(d.notifWidth, 260, 520));
            if (["bottom-left", "bottom-center", "bottom-right", "top-center", "left-center", "right-center"].indexOf(d.notifDrawerPosition) !== -1) root.notifDrawerPosition = d.notifDrawerPosition;
            if (d.notifDrawerStyle === "morph" || d.notifDrawerStyle === "floating") root.notifDrawerStyle = d.notifDrawerStyle;
            if (typeof d.notifDrawerWidth === "number") root.notifDrawerWidth = Math.round(_clamp(d.notifDrawerWidth, 340, 560));
            if (typeof d.notifDrawerHeight === "number") root.notifDrawerHeight = Math.round(_clamp(d.notifDrawerHeight, 360, 680));
            if (typeof d.notifMaxHistory === "number") root.notifMaxHistory = Math.round(_clamp(d.notifMaxHistory, 15, 100));
        } catch (e) {
            console.warn("[ShellConfig] Failed to parse quickshell-settings.json:", e);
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
            root._applyLoaded(settingsFile.text());
            root.loaded = true;
        }
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound) {
                root._persist();
            }
            root.loaded = true;
        }
        onFileChanged: {
            if (!root._savingInternally) {
                settingsFile.reload();
            }
        }
    }
}
