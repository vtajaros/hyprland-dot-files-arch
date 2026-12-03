pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Shared true-stereo PipeWire Cava audio spectrum service.
// Runs a single 160-bar stereo `cava` instance (80 bins L + 80 bins R) and feeds
// independent Bar (including Split Left/Right flanks) and MediaCard visualizers.
Singleton {
    id: root

    readonly property int stereoBins: 80
    readonly property string homeDir: Quickshell.env("HOME") || (Quickshell.env("USER") ? ("/home/" + Quickshell.env("USER")) : "")
    readonly property string dataDir: homeDir + "/.config/quickshell/data"
    readonly property string settingsPath: dataDir + "/cava-settings.json"
    readonly property string cacheDir: homeDir + "/.cache/quickshell"

    // Player (MediaCard) settings
    property bool cardEnabled: true
    property string cardStyle: "wave"       // "wave" | "bars" | "mirror" | "peaks" | "led" | "line"
    property string cardAlign: "bottom"     // "bottom" | "top" | "center"
    property string cardChannel: "stereo"   // "stereo" | "mono" | "left" | "right"
    property bool cardReverse: false
    property bool cardInvert: false
    property int cardBars: 40               // 16 .. 96 (step 4)
    property real cardOpacity: 0.24         // 0.05 .. 0.60
    property int cardSensitivity: 100       // 50 .. 200 (%)

    // Top Bar global/both settings
    property bool barEnabled: true
    property string barStyle: "mirror"      // "wave" | "bars" | "mirror" | "peaks" | "led" | "line"
    property string barAlign: "bottom"      // "bottom" | "top" | "center"
    property string barZone: "full"         // "full" | "left" | "right" | "split"
    property string barChannel: "stereo"    // "stereo" | "mono" | "left" | "right"
    property bool barReverse: false
    property bool barInvert: false
    property int barBars: 72                // 16 .. 160 (step 4)
    property real barOpacity: 0.18          // 0.05 .. 0.45

    // Top Bar Split Left flank independent settings
    property bool barLeftEnabled: true
    property string barLeftStyle: "mirror"
    property string barLeftAlign: "bottom"
    property string barLeftChannel: "left"
    property bool barLeftReverse: true
    property bool barLeftInvert: false
    property int barLeftBars: 36            // 8 .. 96 (step 4)
    property real barLeftOpacity: 0.18      // 0.05 .. 0.45

    // Top Bar Split Right flank independent settings
    property bool barRightEnabled: true
    property string barRightStyle: "mirror"
    property string barRightAlign: "bottom"
    property string barRightChannel: "right"
    property bool barRightReverse: false
    property bool barRightInvert: false
    property int barRightBars: 36           // 8 .. 96 (step 4)
    property real barRightOpacity: 0.18     // 0.05 .. 0.45

    // Global audio engine settings
    property bool allAudio: false           // false = Media Only, true = All PipeWire Audio
    property int sensitivity: 100           // 50 .. 200 (%)
    property bool smooth: true
    property int framerate: 30              // 15 .. 60 FPS (30 default saves CPU/GPU on low-end PCs)

    // Runtime state
    property bool mediaPopupOpen: false
    readonly property bool barWantsRun: (barZone === "split")
        ? (barEnabled && (barLeftEnabled || barRightEnabled) && (allAudio || Media.isPlaying))
        : (barEnabled && (allAudio || Media.isPlaying))
    readonly property bool cardWantsRun: cardEnabled && mediaPopupOpen
    readonly property bool shouldRun: barWantsRun || cardWantsRun

    property var leftValues: []
    property var rightValues: []
    property real leftLevel: 0.0
    property real rightLevel: 0.0
    property int frameTick: 0
    property bool hasSignal: false

    property bool _savingInternally: false
    property int _cavaBackoffMs: 250

    Timer {
        id: saveCooldownTimer
        interval: 250
        repeat: false
        onTriggered: root._savingInternally = false
    }

    Timer {
        id: persistTimer
        interval: 200
        repeat: false
        onTriggered: root._writePersist()
    }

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
        persistTimer.restart();
    }

    function _writePersist() {
        var payload = {
            cardEnabled: root.cardEnabled,
            cardStyle: root.cardStyle,
            cardAlign: root.cardAlign,
            cardChannel: root.cardChannel,
            cardReverse: root.cardReverse,
            cardInvert: root.cardInvert,
            cardBars: root.cardBars,
            cardOpacity: Math.round(root.cardOpacity * 100) / 100,
            cardSensitivity: root.cardSensitivity,

            barEnabled: root.barEnabled,
            barStyle: root.barStyle,
            barAlign: root.barAlign,
            barZone: root.barZone,
            barChannel: root.barChannel,
            barReverse: root.barReverse,
            barInvert: root.barInvert,
            barBars: root.barBars,
            barOpacity: Math.round(root.barOpacity * 100) / 100,

            barLeftEnabled: root.barLeftEnabled,
            barLeftStyle: root.barLeftStyle,
            barLeftAlign: root.barLeftAlign,
            barLeftChannel: root.barLeftChannel,
            barLeftReverse: root.barLeftReverse,
            barLeftInvert: root.barLeftInvert,
            barLeftBars: root.barLeftBars,
            barLeftOpacity: Math.round(root.barLeftOpacity * 100) / 100,

            barRightEnabled: root.barRightEnabled,
            barRightStyle: root.barRightStyle,
            barRightAlign: root.barRightAlign,
            barRightChannel: root.barRightChannel,
            barRightReverse: root.barRightReverse,
            barRightInvert: root.barRightInvert,
            barRightBars: root.barRightBars,
            barRightOpacity: Math.round(root.barRightOpacity * 100) / 100,

            allAudio: root.allAudio,
            sensitivity: root.sensitivity,
            smooth: root.smooth,
            framerate: root.framerate
        };
        _savingInternally = true;
        settingsFile.setText(JSON.stringify(payload, null, 2) + "\n");
        saveCooldownTimer.restart();
    }

    function _applyLoaded(raw) {
        if (!raw || !raw.trim()) return;
        try {
            var d = JSON.parse(raw);
            if (!d || typeof d !== "object") return;
            var needRestart = false;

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
            if (typeof d.cardInvert === "boolean") root.cardInvert = d.cardInvert;
            if (typeof d.cardBars === "number") root.cardBars = _snapBars(d.cardBars, 16, 96);
            if (typeof d.cardOpacity === "number") root.cardOpacity = _clamp(d.cardOpacity, 0.05, 0.60);

            if (typeof d.barEnabled === "boolean") root.barEnabled = d.barEnabled;
            if (_validStyle(d.barStyle)) root.barStyle = d.barStyle;
            if (_validAlign(d.barAlign)) root.barAlign = d.barAlign;
            if (_validZone(d.barZone)) root.barZone = d.barZone;
            if (_validChannel(d.barChannel)) root.barChannel = d.barChannel;
            if (typeof d.barReverse === "boolean") root.barReverse = d.barReverse;
            if (typeof d.barInvert === "boolean") root.barInvert = d.barInvert;
            if (typeof d.barBars === "number") root.barBars = _snapBars(d.barBars, 16, 160);
            if (typeof d.barOpacity === "number") root.barOpacity = _clamp(d.barOpacity, 0.05, 0.45);

            // Seed Split Left/Right flanks from global bar* settings if upgrading from older config
            root.barLeftEnabled = (typeof d.barLeftEnabled === "boolean") ? d.barLeftEnabled : true;
            root.barLeftStyle = _validStyle(d.barLeftStyle) ? d.barLeftStyle : root.barStyle;
            root.barLeftAlign = _validAlign(d.barLeftAlign) ? d.barLeftAlign : root.barAlign;
            root.barLeftChannel = _validChannel(d.barLeftChannel) ? d.barLeftChannel : (root.barChannel === "stereo" ? "left" : root.barChannel);
            root.barLeftReverse = (typeof d.barLeftReverse === "boolean") ? d.barLeftReverse : !root.barReverse;
            root.barLeftInvert = (typeof d.barLeftInvert === "boolean") ? d.barLeftInvert : root.barInvert;
            root.barLeftBars = (typeof d.barLeftBars === "number") ? _snapBars(d.barLeftBars, 8, 96) : _snapBars(root.barBars * 0.5, 8, 96);
            root.barLeftOpacity = (typeof d.barLeftOpacity === "number") ? _clamp(d.barLeftOpacity, 0.05, 0.45) : root.barOpacity;

            root.barRightEnabled = (typeof d.barRightEnabled === "boolean") ? d.barRightEnabled : true;
            root.barRightStyle = _validStyle(d.barRightStyle) ? d.barRightStyle : root.barStyle;
            root.barRightAlign = _validAlign(d.barRightAlign) ? d.barRightAlign : root.barAlign;
            root.barRightChannel = _validChannel(d.barRightChannel) ? d.barRightChannel : (root.barChannel === "stereo" ? "right" : root.barChannel);
            root.barRightReverse = (typeof d.barRightReverse === "boolean") ? d.barRightReverse : root.barReverse;
            root.barRightInvert = (typeof d.barRightInvert === "boolean") ? d.barRightInvert : root.barInvert;
            root.barRightBars = (typeof d.barRightBars === "number") ? _snapBars(d.barRightBars, 8, 96) : _snapBars(root.barBars * 0.5, 8, 96);
            root.barRightOpacity = (typeof d.barRightOpacity === "number") ? _clamp(d.barRightOpacity, 0.05, 0.45) : root.barOpacity;

            if (typeof d.allAudio === "boolean") root.allAudio = d.allAudio;
            if (typeof d.sensitivity === "number") root.sensitivity = Math.round(_clamp(d.sensitivity, 50, 200));
            root.cardSensitivity = (typeof d.cardSensitivity === "number")
                ? Math.round(_clamp(d.cardSensitivity, 50, 200))
                : root.sensitivity;
            if (typeof d.smooth === "boolean" && root.smooth !== d.smooth) {
                root.smooth = d.smooth;
                needRestart = true;
            }
            if (typeof d.framerate === "number") {
                const nextFps = Math.round(_clamp(d.framerate, 15, 60));
                if (root.framerate !== nextFps) {
                    root.framerate = nextFps;
                    needRestart = true;
                }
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
    function setCardInvert(v) { root.cardInvert = Boolean(v); root.frameTick++; _persist(); }
    function setCardBars(v) { var n = _snapBars(v, 16, 96); if (root.cardBars === n) return; root.cardBars = n; root.frameTick++; _persist(); }
    function setCardOpacity(v) { root.cardOpacity = _clamp(v, 0.05, 0.60); root.frameTick++; _persist(); }
    function setCardSensitivity(pct) { var n = Math.round(_clamp(pct, 50, 200)); if (root.cardSensitivity === n) return; root.cardSensitivity = n; root.frameTick++; _persist(); }

    // Top Bar global/Both setters (also keep Split L/R synced cleanly)
    function setBarEnabled(v) { root.barEnabled = Boolean(v); _persist(); }
    function setBarZone(z) { if (!_validZone(z) || root.barZone === z) return; root.barZone = z; root.frameTick++; _persist(); }
    function setBarStyle(s) {
        if (!_validStyle(s)) return;
        root.barStyle = s;
        root.barLeftStyle = s;
        root.barRightStyle = s;
        root.frameTick++;
        _persist();
    }
    function setBarAlign(a) {
        if (!_validAlign(a)) return;
        root.barAlign = a;
        root.barLeftAlign = a;
        root.barRightAlign = a;
        root.frameTick++;
        _persist();
    }
    function setBarChannel(c) {
        if (!_validChannel(c)) return;
        root.barChannel = c;
        root.barLeftChannel = (c === "stereo") ? "left" : c;
        root.barRightChannel = (c === "stereo") ? "right" : c;
        root.frameTick++;
        _persist();
    }
    function setBarReverse(v) {
        var b = Boolean(v);
        root.barReverse = b;
        root.barLeftReverse = !b;
        root.barRightReverse = b;
        root.frameTick++;
        _persist();
    }
    function setBarInvert(v) {
        var b = Boolean(v);
        root.barInvert = b;
        root.barLeftInvert = b;
        root.barRightInvert = b;
        root.frameTick++;
        _persist();
    }
    function setBarBars(v) {
        var n = _snapBars(v, 16, 160);
        var half = _snapBars(n * 0.5, 8, 96);
        root.barBars = n;
        root.barLeftBars = half;
        root.barRightBars = half;
        root.frameTick++;
        _persist();
    }
    function setBarOpacity(v) {
        var o = _clamp(v, 0.05, 0.45);
        root.barOpacity = o;
        root.barLeftOpacity = o;
        root.barRightOpacity = o;
        root.frameTick++;
        _persist();
    }

    // Top Bar Split Left setters
    function setBarLeftEnabled(v) { root.barLeftEnabled = Boolean(v); _persist(); }
    function setBarLeftStyle(s) { if (!_validStyle(s) || root.barLeftStyle === s) return; root.barLeftStyle = s; root.frameTick++; _persist(); }
    function setBarLeftAlign(a) { if (!_validAlign(a) || root.barLeftAlign === a) return; root.barLeftAlign = a; root.frameTick++; _persist(); }
    function setBarLeftChannel(c) { if (!_validChannel(c) || root.barLeftChannel === c) return; root.barLeftChannel = c; root.frameTick++; _persist(); }
    function setBarLeftReverse(v) { root.barLeftReverse = Boolean(v); root.frameTick++; _persist(); }
    function setBarLeftInvert(v) { root.barLeftInvert = Boolean(v); root.frameTick++; _persist(); }
    function setBarLeftBars(v) { var n = _snapBars(v, 8, 96); if (root.barLeftBars === n) return; root.barLeftBars = n; root.frameTick++; _persist(); }
    function setBarLeftOpacity(v) { root.barLeftOpacity = _clamp(v, 0.05, 0.45); root.frameTick++; _persist(); }

    // Top Bar Split Right setters
    function setBarRightEnabled(v) { root.barRightEnabled = Boolean(v); _persist(); }
    function setBarRightStyle(s) { if (!_validStyle(s) || root.barRightStyle === s) return; root.barRightStyle = s; root.frameTick++; _persist(); }
    function setBarRightAlign(a) { if (!_validAlign(a) || root.barRightAlign === a) return; root.barRightAlign = a; root.frameTick++; _persist(); }
    function setBarRightChannel(c) { if (!_validChannel(c) || root.barRightChannel === c) return; root.barRightChannel = c; root.frameTick++; _persist(); }
    function setBarRightReverse(v) { root.barRightReverse = Boolean(v); root.frameTick++; _persist(); }
    function setBarRightInvert(v) { root.barRightInvert = Boolean(v); root.frameTick++; _persist(); }
    function setBarRightBars(v) { var n = _snapBars(v, 8, 96); if (root.barRightBars === n) return; root.barRightBars = n; root.frameTick++; _persist(); }
    function setBarRightOpacity(v) { root.barRightOpacity = _clamp(v, 0.05, 0.45); root.frameTick++; _persist(); }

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
    function setFramerate(fps) {
        const next = Math.round(_clamp(fps, 15, 60));
        if (root.framerate === next) return;
        root.framerate = next;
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
        root.cardInvert = false;
        root.cardBars = 40;
        root.cardOpacity = 0.24;
        root.cardSensitivity = 100;

        root.barEnabled = true;
        root.barStyle = "mirror";
        root.barAlign = "bottom";
        root.barZone = "full";
        root.barChannel = "stereo";
        root.barReverse = false;
        root.barInvert = false;
        root.barBars = 72;
        root.barOpacity = 0.18;

        root.barLeftEnabled = true;
        root.barLeftStyle = "mirror";
        root.barLeftAlign = "bottom";
        root.barLeftChannel = "left";
        root.barLeftReverse = true;
        root.barLeftInvert = false;
        root.barLeftBars = 36;
        root.barLeftOpacity = 0.18;

        root.barRightEnabled = true;
        root.barRightStyle = "mirror";
        root.barRightAlign = "bottom";
        root.barRightChannel = "right";
        root.barRightReverse = false;
        root.barRightInvert = false;
        root.barRightBars = 36;
        root.barRightOpacity = 0.18;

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
            "framerate = " + root.framerate,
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
        id: cavaBackoffTimer
        interval: root._cavaBackoffMs
        repeat: false
        onTriggered: {
            root._cavaBackoffMs = Math.min(10000, root._cavaBackoffMs * 2);
        }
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
        running: root.shouldRun && !restartTimer.running && !cavaBackoffTimer.running
        command: [
            "bash", "-c",
            "cd_dir=\"$1\"; mkdir -p \"$cd_dir\" && tmp=\"$cd_dir/cava.conf.tmp.$$\" && cat > \"$tmp\" <<'EOF'\n"
            + root.buildConfig()
            + "\nEOF\nmv -f \"$tmp\" \"$cd_dir/cava.conf\" && exec cava -p \"$cd_dir/cava.conf\"",
            "qs-cava",
            root.cacheDir
        ]

        stdout: SplitParser {
            onRead: function(line) {
                root._cavaBackoffMs = 250;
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

                if (!any && !root.hasSignal) {
                    return;
                }

                root.leftValues = nextL;
                root.rightValues = nextR;
                root.leftLevel = Math.min(1.0, (peakL * 0.55) + (sumL / bins) * 0.65);
                root.rightLevel = Math.min(1.0, (peakR * 0.55) + (sumR / bins) * 0.65);
                root.hasSignal = any;
                root.frameTick++;
            }
        }
        onExited: {
            if (root.shouldRun && !restartTimer.running && !cavaBackoffTimer.running) {
                cavaBackoffTimer.restart();
            }
        }
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        watchChanges: true
        atomicWrites: true
        onSaved: saveCooldownTimer.restart()
        onLoaded: root._applyLoaded(settingsFile.text())
        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound) {
                root._writePersist();
            }
        }
        onFileChanged: {
            if (!root._savingInternally) {
                settingsFile.reload();
            }
        }
    }
}
