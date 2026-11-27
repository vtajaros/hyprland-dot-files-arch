pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Shared true-stereo PipeWire Cava audio spectrum service.
// Runs a single 160-bar stereo `cava` instance (80 bins L + 80 bins R) and feeds
// independent Bar and MediaCard visualizers with zero restart on style/bar/channel changes.
Singleton {
    id: root

    readonly property int stereoBins: 80
    readonly property string dataDir: (Quickshell.env("HOME") || "/home/delata") + "/.config/quickshell/data"
    readonly property string settingsPath: dataDir + "/cava-settings.json"
    readonly property string cacheDir: (Quickshell.env("HOME") || "/home/delata") + "/.cache/quickshell"

    // Player (MediaCard) settings
    property bool cardEnabled: true
    property string cardStyle: "wave"       // "wave" | "bars" | "mirror" | "peaks" | "led" | "line"
    property string cardAlign: "bottom"     // "bottom" | "top" | "center"
    property string cardChannel: "stereo"   // "stereo" | "mono" | "left" | "right"
    property bool cardReverse: false
    property int cardBars: 40               // 16 .. 96 (step 4)
    property real cardOpacity: 0.24         // 0.05 .. 0.60

    // Top Bar settings
    property bool barEnabled: true
    property string barStyle: "mirror"      // "wave" | "bars" | "mirror" | "peaks" | "led" | "line"
    property string barAlign: "bottom"      // "bottom" | "top" | "center"
    property string barZone: "full"         // "full" | "left" | "right" | "split"
    property string barChannel: "stereo"    // "stereo" | "mono" | "left" | "right"
    property bool barReverse: false
    property int barBars: 72                // 16 .. 160 (step 4)
    property real barOpacity: 0.18          // 0.05 .. 0.45

    // Global audio engine settings
    property bool allAudio: false           // false = Media Only, true = All PipeWire Audio
    property int sensitivity: 100           // 50 .. 200 (%)
    property bool smooth: true

    // Runtime state
    property bool mediaPopupOpen: false
    readonly property bool barWantsRun: barEnabled && (allAudio || Media.isPlaying)
    readonly property bool cardWantsRun: cardEnabled && mediaPopupOpen
    readonly property bool shouldRun: barWantsRun || cardWantsRun

    property var leftValues: []
    property var rightValues: []
    property real leftLevel: 0.0
    property real rightLevel: 0.0
    property int frameTick: 0
    property bool hasSignal: false

    property bool _savingInternally: false

    Component.onCompleted: {
        Quickshell.execDetached(["mkdir", "-p", root.dataDir, root.cacheDir]);
        _resetValues();
    }

    function _zeroBins() {
        var arr = [];
        for (var i = 0; i < root.stereoBins; i++) arr.push(0.0);
        return arr;
    }

    function _resetValues() {
        root.leftValues = _zeroBins();
        root.rightValues = _zeroBins();
        root.leftLevel = 0.0;
        root.rightLevel = 0.0;
        root.hasSignal = false;
        root.frameTick++;
    }

    function _clamp(v, lo, hi) {
        return Math.max(lo, Math.min(hi, v));
    }

    function _validStyle(s) {
        return s === "wave" || s === "bars" || s === "mirror" || s === "peaks" || s === "led" || s === "line";
    }

    function _validAlign(a) {
        return a === "bottom" || a === "top" || a === "center";
    }

    function _validChannel(c) {
        return c === "stereo" || c === "mono" || c === "left" || c === "right";
    }

    function _validZone(z) {
        return z === "full" || z === "left" || z === "right" || z === "split";
    }

    function _snapBars(v, lo, hi) {
        var snapped = Math.round(v / 4) * 4;
        return Math.round(_clamp(snapped, lo, hi));
    }

    function _persist() {
        var payload = {
            cardEnabled: root.cardEnabled,
            cardStyle: root.cardStyle,
            cardAlign: root.cardAlign,
            cardChannel: root.cardChannel,
            cardReverse: root.cardReverse,
            cardBars: root.cardBars,
            cardOpacity: Math.round(root.cardOpacity * 100) / 100,

            barEnabled: root.barEnabled,
            barStyle: root.barStyle,
            barAlign: root.barAlign,
            barZone: root.barZone,
            barChannel: root.barChannel,
            barReverse: root.barReverse,
            barBars: root.barBars,
            barOpacity: Math.round(root.barOpacity * 100) / 100,

            allAudio: root.allAudio,
            sensitivity: root.sensitivity,
            smooth: root.smooth
        };
        _savingInternally = true;
        settingsFile.setText(JSON.stringify(payload, null, 2) + "\n");
        _savingInternally = false;
    }

    function _applyLoaded(raw) {
        if (!raw || !raw.trim()) return;
        try {
            var d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            var needRestart = false;

            // Migrate legacy flat keys gracefully if present
            if (_validStyle(d.style) && d.cardStyle === undefined && d.barStyle === undefined) {
                root.cardStyle = d.style;
                root.barStyle = d.style;
            }
            if (typeof d.bars === "number" && d.cardBars === undefined && d.barBars === undefined) {
                root.cardBars = _snapBars(d.bars, 16, 96);
                root.barBars = _snapBars(d.bars, 16, 160);
            }

            if (typeof d.cardEnabled === "boolean") root.cardEnabled = d.cardEnabled;
            if (_validStyle(d.cardStyle)) root.cardStyle = d.cardStyle;
            if (_validAlign(d.cardAlign)) root.cardAlign = d.cardAlign;
            if (_validChannel(d.cardChannel)) root.cardChannel = d.cardChannel;
            if (typeof d.cardReverse === "boolean") root.cardReverse = d.cardReverse;
            if (typeof d.cardBars === "number") root.cardBars = _snapBars(d.cardBars, 16, 96);
            if (typeof d.cardOpacity === "number") root.cardOpacity = _clamp(d.cardOpacity, 0.05, 0.60);

            if (typeof d.barEnabled === "boolean") root.barEnabled = d.barEnabled;
            if (_validStyle(d.barStyle)) root.barStyle = d.barStyle;
            if (_validAlign(d.barAlign)) root.barAlign = d.barAlign;
            if (_validZone(d.barZone)) root.barZone = d.barZone;
            if (_validChannel(d.barChannel)) root.barChannel = d.barChannel;
            if (typeof d.barReverse === "boolean") root.barReverse = d.barReverse;
            if (typeof d.barBars === "number") root.barBars = _snapBars(d.barBars, 16, 160);
            if (typeof d.barOpacity === "number") root.barOpacity = _clamp(d.barOpacity, 0.05, 0.45);

            if (typeof d.allAudio === "boolean") root.allAudio = d.allAudio;
            if (typeof d.sensitivity === "number") root.sensitivity = Math.round(_clamp(d.sensitivity, 50, 200));
            if (typeof d.smooth === "boolean" && root.smooth !== d.smooth) {
                root.smooth = d.smooth;
                needRestart = true;
            }

            root.frameTick++;
            if (needRestart) restartCava();
        } catch (e) {
            console.warn("[Cava] Failed to parse cava-settings.json:", e);
        }
    }

    // Player setters
    function setCardEnabled(v) { root.cardEnabled = Boolean(v); _persist(); }
    function setCardStyle(s) { if (!_validStyle(s) || root.cardStyle === s) return; root.cardStyle = s; root.frameTick++; _persist(); }
    function setCardAlign(a) { if (!_validAlign(a) || root.cardAlign === a) return; root.cardAlign = a; root.frameTick++; _persist(); }
    function setCardChannel(c) { if (!_validChannel(c) || root.cardChannel === c) return; root.cardChannel = c; root.frameTick++; _persist(); }
    function setCardReverse(v) { root.cardReverse = Boolean(v); root.frameTick++; _persist(); }
    function setCardBars(v) { var n = _snapBars(v, 16, 96); if (root.cardBars === n) return; root.cardBars = n; root.frameTick++; _persist(); }
    function setCardOpacity(v) { root.cardOpacity = _clamp(v, 0.05, 0.60); root.frameTick++; _persist(); }

    // Top Bar setters
    function setBarEnabled(v) { root.barEnabled = Boolean(v); _persist(); }
    function setBarStyle(s) { if (!_validStyle(s) || root.barStyle === s) return; root.barStyle = s; root.frameTick++; _persist(); }
    function setBarAlign(a) { if (!_validAlign(a) || root.barAlign === a) return; root.barAlign = a; root.frameTick++; _persist(); }
    function setBarZone(z) { if (!_validZone(z) || root.barZone === z) return; root.barZone = z; root.frameTick++; _persist(); }
    function setBarChannel(c) { if (!_validChannel(c) || root.barChannel === c) return; root.barChannel = c; root.frameTick++; _persist(); }
    function setBarReverse(v) { root.barReverse = Boolean(v); root.frameTick++; _persist(); }
    function setBarBars(v) { var n = _snapBars(v, 16, 160); if (root.barBars === n) return; root.barBars = n; root.frameTick++; _persist(); }
    function setBarOpacity(v) { root.barOpacity = _clamp(v, 0.05, 0.45); root.frameTick++; _persist(); }

    // Global audio setters
    function setAllAudio(v) { root.allAudio = Boolean(v); _persist(); }
    function setSensitivity(pct) { root.sensitivity = Math.round(_clamp(pct, 50, 200)); root.frameTick++; _persist(); }
    function setSmooth(v) {
        var next = Boolean(v);
        if (root.smooth === next) return;
        root.smooth = next;
        _persist();
        restartCava();
    }

    function resetDefaults() {
        var needRestart = !root.smooth;
        root.cardEnabled = true;
        root.cardStyle = "wave";
        root.cardAlign = "bottom";
        root.cardChannel = "stereo";
        root.cardReverse = false;
        root.cardBars = 40;
        root.cardOpacity = 0.24;

        root.barEnabled = true;
        root.barStyle = "mirror";
        root.barAlign = "bottom";
        root.barZone = "full";
        root.barChannel = "stereo";
        root.barReverse = false;
        root.barBars = 72;
        root.barOpacity = 0.18;

        root.allAudio = false;
        root.sensitivity = 100;
        root.smooth = true;

        root.frameTick++;
        _persist();
        if (needRestart) restartCava();
    }

    function buildConfig() {
        return [
            "[general]",
            "framerate = 60",
            "bars = " + (root.stereoBins * 2),
            "sleep_timer = 1",
            "[input]",
            "method = pipewire",
            "source = auto",
            "[output]",
            "method = raw",
            "raw_target = /dev/stdout",
            "data_format = ascii",
            "ascii_max_range = 100",
            "bar_delimiter = 59",
            "channels = stereo",
            "[smoothing]",
            "monstercat = " + (root.smooth ? "1" : "0"),
            "noise_reduction = " + (root.smooth ? "77" : "45")
        ].join("\n");
    }

    function restartCava() {
        if (root.shouldRun) {
            restartTimer.restart();
        }
    }

    Timer {
        id: restartTimer
        interval: 60
        repeat: false
    }

    Timer {
        id: decayTimer
        interval: 33
        repeat: true
        running: !root.shouldRun && root.hasSignal
        onTriggered: {
            var n = root.stereoBins;
            var nextL = new Array(n);
            var nextR = new Array(n);
            var any = false;
            var maxL = 0.0;
            var maxR = 0.0;

            for (var i = 0; i < n; i++) {
                var vl = (root.leftValues[i] || 0) * 0.78;
                var vr = (root.rightValues[i] || 0) * 0.78;
                if (vl > 0.005) { any = true; if (vl > maxL) maxL = vl; } else vl = 0.0;
                if (vr > 0.005) { any = true; if (vr > maxR) maxR = vr; } else vr = 0.0;
                nextL[i] = vl;
                nextR[i] = vr;
            }
            root.leftValues = nextL;
            root.rightValues = nextR;
            root.leftLevel = maxL;
            root.rightLevel = maxR;
            root.hasSignal = any;
            root.frameTick++;
        }
    }

    Process {
        id: cavaProc
        running: root.shouldRun && !restartTimer.running
        command: [
            "bash", "-c",
            "mkdir -p \"$HOME/.cache/quickshell\" && cat > \"$HOME/.cache/quickshell/cava.conf\" <<'EOF'\n"
            + root.buildConfig()
            + "\nEOF\nexec cava -p \"$HOME/.cache/quickshell/cava.conf\""
        ]

        stdout: SplitParser {
            onRead: function(line) {
                if (!line) return;
                var parts = line.split(";");
                var bins = root.stereoBins;
                var nextL = new Array(bins);
                var nextR = new Array(bins);
                var any = false;
                var sumL = 0.0;
                var sumR = 0.0;
                var peakL = 0.0;
                var peakR = 0.0;

                // Cava stereo raw output emits Left (high->low) in [0..bins-1] and Right (low->high) in [bins..2*bins-1].
                for (var i = 0; i < bins; i++) {
                    var rawL = ((bins - 1 - i) < parts.length) ? parseInt(parts[bins - 1 - i], 10) : 0;
                    if (isNaN(rawL) || rawL < 0) rawL = 0;
                    else if (rawL > 100) rawL = 100;
                    var vl = rawL / 100.0;
                    if (vl > 0.005) any = true;
                    if (vl > peakL) peakL = vl;
                    sumL += vl;
                    nextL[i] = vl;

                    var rawR = ((bins + i) < parts.length) ? parseInt(parts[bins + i], 10) : 0;
                    if (isNaN(rawR) || rawR < 0) rawR = 0;
                    else if (rawR > 100) rawR = 100;
                    var vr = rawR / 100.0;
                    if (vr > 0.005) any = true;
                    if (vr > peakR) peakR = vr;
                    sumR += vr;
                    nextR[i] = vr;
                }

                root.leftValues = nextL;
                root.rightValues = nextR;
                root.leftLevel = Math.min(1.0, (peakL * 0.55) + (sumL / bins) * 0.65);
                root.rightLevel = Math.min(1.0, (peakR * 0.55) + (sumR / bins) * 0.65);
                root.hasSignal = any;
                root.frameTick++;
            }
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        watchChanges: true
        atomicWrites: true
        onLoaded: root._applyLoaded(settingsFile.text())
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound) {
                root._persist();
            }
        }
        onFileChanged: {
            if (!root._savingInternally) {
                settingsFile.reload();
            }
        }
    }
}
