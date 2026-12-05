pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Live-reloaded configuration for shader-based wallpaper transitions.
// Stored independently in ~/.config/quickshell/data/wallpaper-fx-settings.json.
Singleton {
    id: root

    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string dataDir: homeDir + "/.config/quickshell/data"
    readonly property string settingsPath: dataDir + "/wallpaper-fx-settings.json"

    property bool enabled: true
    property string transitionMode: "auto"      // "auto" | "colony" | "outline" | "random"
    property int colonyDurationMs: 1650         // 400 .. 5000
    property int outlineDurationMs: 1950        // 500 .. 5000
    property real outlineDrawFraction: 0.34     // 0.15 .. 0.60
    property int fadeDurationMs: 140            // 40 .. 600
    property int colonyDensity: 9               // 3 .. 24
    property int cellSizePx: 4                  // 2 .. 16
    property real glowIntensity: 0.85           // 0.0 .. 1.5
    property real outlineThickness: 1.6         // 0.5 .. 5.0
    property bool subjectExtractionEnabled: true
    property int subjectTimeoutMs: 1200         // 0 .. 5000 (0 = cache-only, never block)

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
            enabled: root.enabled,
            transitionMode: root.transitionMode,
            colonyDurationMs: root.colonyDurationMs,
            outlineDurationMs: root.outlineDurationMs,
            outlineDrawFraction: Math.round(root.outlineDrawFraction * 100) / 100,
            fadeDurationMs: root.fadeDurationMs,
            colonyDensity: root.colonyDensity,
            cellSizePx: root.cellSizePx,
            glowIntensity: Math.round(root.glowIntensity * 100) / 100,
            outlineThickness: Math.round(root.outlineThickness * 100) / 100,
            subjectExtractionEnabled: root.subjectExtractionEnabled,
            subjectTimeoutMs: root.subjectTimeoutMs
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

            if (typeof d.enabled === "boolean") root.enabled = d.enabled;
            if (["auto", "colony", "outline", "random"].indexOf(d.transitionMode) !== -1) root.transitionMode = d.transitionMode;
            if (typeof d.colonyDurationMs === "number") root.colonyDurationMs = Math.round(_clamp(d.colonyDurationMs, 400, 5000));
            if (typeof d.outlineDurationMs === "number") root.outlineDurationMs = Math.round(_clamp(d.outlineDurationMs, 500, 5000));
            if (typeof d.outlineDrawFraction === "number") root.outlineDrawFraction = _clamp(d.outlineDrawFraction, 0.15, 0.60);
            if (typeof d.fadeDurationMs === "number") root.fadeDurationMs = Math.round(_clamp(d.fadeDurationMs, 40, 600));
            if (typeof d.colonyDensity === "number") root.colonyDensity = Math.round(_clamp(d.colonyDensity, 3, 24));
            if (typeof d.cellSizePx === "number") root.cellSizePx = Math.round(_clamp(d.cellSizePx, 2, 16));
            if (typeof d.glowIntensity === "number") root.glowIntensity = _clamp(d.glowIntensity, 0.0, 1.5);
            if (typeof d.outlineThickness === "number") root.outlineThickness = _clamp(d.outlineThickness, 0.5, 5.0);
            if (typeof d.subjectExtractionEnabled === "boolean") root.subjectExtractionEnabled = d.subjectExtractionEnabled;
            if (typeof d.subjectTimeoutMs === "number") root.subjectTimeoutMs = Math.round(_clamp(d.subjectTimeoutMs, 0, 5000));
        } catch (e) {
            console.warn("[WallpaperFxConfig] Failed to parse wallpaper-fx-settings.json:", e);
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
