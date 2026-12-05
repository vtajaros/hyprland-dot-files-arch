import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../theme"
import "../services"

// GPU-accelerated wallpaper transition overlay coordinated with awww-daemon.
// Sits on WlrLayer.Bottom (above awww-daemon on Background, below all windows,
// bars, and overlays) with click-through mask and zero keyboard focus.
Scope {
    id: root

    // Optional test hooks for isolated verification on a specific output
    readonly property string onlyScreen: Quickshell.env("WALLFX_ONLY") || ""
    readonly property bool dry: Quickshell.env("WALLFX_DRY") === "1"
    readonly property string shaderOverride: Quickshell.env("WALLFX_SHADER") || ""

    readonly property var targetScreens: Quickshell.screens.filter(function(s) {
        return !root.onlyScreen || s.name === root.onlyScreen;
    })

    // Transition state: "idle" | "loading" | "ready" | "running" | "held" | "fadeout" | "done"
    property string phase: "idle"
    readonly property bool active: phase !== "idle"
    property string oldPath: ""
    property string newPath: ""
    property string kind: "colony"      // "colony" | "outline"
    property string fieldPath: ""
    property string linePath: ""
    property bool autoGo: true

    property real t: 0.0
    property real fade: 0.0
    property bool swapped: false
    property bool _swapTriggered: false
    property int _warmupFrames: 0
    property real _elapsedMs: 0.0
    property real _runDurationMs: 1650.0
    property bool _animDone: false
    property int gen: 0
    property int swapGen: -1
    property bool _pendingSwap: false
    property real seed: 0.0
    property int readyCount: 0
    property string lastError: ""

    // Frame pacing telemetry (inspectable via `qs ipc call wallfx stats`)
    property int statFrames: 0
    property real statWorst: 0.0
    property string lastStats: ""

    // Matugen-derived colors with safe fallback and smooth update if Matugen
    // finishes generating colors.json shortly after the transition starts.
    property color ember: "#d8b48a"
    property color ink: "#f0eadc"

    Behavior on ember {
        enabled: root.active
        ColorAnimation { duration: 180; easing.type: Easing.OutQuad }
    }
    Behavior on ink {
        enabled: root.active
        ColorAnimation { duration: 180; easing.type: Easing.OutQuad }
    }

    function _encodeFileUrl(p) {
        if (!p) return "";
        return "file://" + String(p).split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    function _liftedEmber(c) {
        var col = Qt.color(c || "#c4bca6");
        return Qt.hsla(
            col.hslHue,
            Math.max(col.hslSaturation, 0.55),
            Math.min(Math.max(col.hslLightness, 0.60), 0.80),
            1.0
        );
    }

    function _chroma(c) {
        var col = Qt.color(c || "#000000");
        return col.hslSaturation * (1.0 - Math.abs(2.0 * col.hslLightness - 1.0));
    }

    function _syncPaletteColors() {
        var acc = Colors.accent || Qt.color("#c4bca6");
        var sec = Colors.secondary || Qt.color("#85867c");
        var best = (_chroma(sec) > _chroma(acc) * 1.1) ? sec : acc;
        root.ember = _liftedEmber(best);
        root.ink = Colors.fg || Qt.color("#e0dacc");
    }

    Connections {
        target: Colors
        function onAccentChanged() { if (root.active) root._syncPaletteColors(); }
        function onSecondaryChanged() { if (root.active) root._syncPaletteColors(); }
        function onFgChanged() { if (root.active) root._syncPaletteColors(); }
    }

    function _awwwArgs(path, extra) {
        var args = ["awww", "img", path];
        if (root.onlyScreen) {
            args.push("--outputs");
            args.push(root.onlyScreen);
        }
        return args.concat(extra || []);
    }

    function _fallbackAwww(targetPath) {
        if (root.dry || !targetPath) return;
        Quickshell.execDetached(_awwwArgs(targetPath, ["--transition-type", "fade", "--transition-duration", "0.45"]));
    }

    function prepare(o, n, k, f, l, go) {
        if (root.active) {
            // Cleanly supersede an in-flight transition without firing its fallback
            fadeInAnim.stop();
            fadeOutAnim.stop();
            watchdogTimer.stop();
            settleTimer.stop();
        }
        root.lastError = "";
        root.oldPath = o || "";
        root.newPath = n || "";
        root.kind = (k === "outline" || k === "perfil") ? "outline" : "colony";
        root.fieldPath = f || "";
        root.linePath = l || f || "";
        root.autoGo = !!go;
        root.t = 0.0;
        root.fade = 0.0;
        root.readyCount = 0;
        root.swapped = false;
        root.gen += 1;

        if (!root.oldPath || !root.newPath || !root.fieldPath || !root.linePath) {
            root.abortToFallback("Missing transition image or map path");
            return false;
        }
        if (root.targetScreens.length === 0) {
            root.abortToFallback("No active screens");
            return false;
        }

        root.phase = "loading";
        watchdogTimer.restart();
        return true;
    }

    function screenReady() {
        if (root.phase !== "loading") return;
        root.readyCount += 1;
        if (root.readyCount < root.targetScreens.length) return;
        watchdogTimer.stop();
        if (root.dry) {
            root.fade = 1.0;
            root.phase = "ready";
            if (root.autoGo) root.go();
            return;
        }
        root.go();
    }

    function abortToFallback(reason) {
        var target = root.newPath;
        root.lastError = reason || "fallback";
        console.warn("[WallpaperFx] Falling back to awww:", root.lastError);
        root.finish();
        root._fallbackAwww(target);
    }

    function go() {
        if (root.phase !== "ready" && root.phase !== "loading") return;
        root._syncPaletteColors();
        root.seed = Math.random() * 100.0;
        root._runDurationMs = Math.max(100, (root.kind === "outline")
            ? WallpaperFxConfig.outlineDurationMs
            : WallpaperFxConfig.colonyDurationMs);
        root._warmupFrames = 2;
        root._elapsedMs = 0.0;
        root._animDone = false;
        root._swapTriggered = false;
        root.t = 0.0;
        root.phase = "running";
        if (!root.dry) {
            fadeInAnim.restart();
        }
    }

    function swapUnderlying() {
        if (!root.active || !root.newPath) return;
        if (awwwProc.running) {
            // Serialize swaps if an older awww process hasn't exited yet
            root._pendingSwap = true;
            return;
        }
        root._pendingSwap = false;
        root._swapTriggered = true;
        root.swapGen = root.gen;
        awwwProc.command = ["nice", "-n", "10"].concat(root._awwwArgs(root.newPath, ["--transition-type", "none"]));
        awwwProc.running = true;
    }

    function maybeFinish() {
        if (root.dry) {
            if (root._animDone) root.phase = "done";
            return;
        }
        if (!root._animDone) return;
        if (!root._swapTriggered && root.fade >= 0.999) {
            root.swapUnderlying();
        }
        if (!root.swapped) {
            root.phase = "held";
            watchdogTimer.restart();
            return;
        }
        watchdogTimer.stop();
        root.phase = "fadeout";
        fadeOutAnim.restart();
    }

    function finish() {
        fadeInAnim.stop();
        fadeOutAnim.stop();
        watchdogTimer.stop();
        settleTimer.stop();
        root.phase = "idle";
        root.fade = 0.0;
        root.t = 0.0;
        root._warmupFrames = 0;
        root._elapsedMs = 0.0;
        root._animDone = false;
        root._swapTriggered = false;
        root.readyCount = 0;
        root.swapped = false;
        root._pendingSwap = false;
        root.oldPath = "";
        root.newPath = "";
        root.fieldPath = "";
        root.linePath = "";
    }

    NumberAnimation {
        id: fadeInAnim
        target: root
        property: "fade"
        from: 0.0
        to: 1.0
        duration: WallpaperFxConfig.fadeDurationMs
        easing.type: Easing.OutQuad
        onFinished: {
            if (root.phase === "running" && root.t >= 0.72 && !root._swapTriggered) {
                root.swapUnderlying();
            } else if (root.phase === "held" && !root._swapTriggered) {
                root.swapUnderlying();
            }
        }
    }

    NumberAnimation {
        id: fadeOutAnim
        target: root
        property: "fade"
        from: 1.0
        to: 0.0
        duration: WallpaperFxConfig.fadeDurationMs
        easing.type: Easing.OutQuad
        onFinished: root.finish()
    }

    FrameAnimation {
        running: root.phase === "running"
        onRunningChanged: {
            if (running) {
                root.statFrames = 0;
                root.statWorst = 0.0;
            } else if (root.statFrames > 0) {
                var dur = Math.max(1, root._runDurationMs);
                root.lastStats = root.kind
                    + ": " + root.statFrames + " frames in " + dur + " ms ("
                    + Math.round(root.statFrames * 1000 / dur) + " fps, worst frame "
                    + Math.round(root.statWorst * 1000) + " ms)";
            }
        }
        onTriggered: {
            // Render 2 warm-up frames at t=0 (100% oldTex) so GPU texture upload & shader bind
            // complete before motion begins, eliminating startup stutter/jump.
            if (root._warmupFrames > 0) {
                root._warmupFrames -= 1;
                return;
            }
            root.statFrames += 1;
            if (root.statFrames > 2) {
                root.statWorst = Math.max(root.statWorst, frameTime);
            }
            // Clamp dt to 40ms so a single compositor hiccup never causes a visible jump
            var dtMs = Math.min(Math.max(frameTime * 1000.0, 1.0), 40.0);
            root._elapsedMs += dtMs;
            root.t = Math.min(1.0, root._elapsedMs / root._runDurationMs);
            // Defer awww underlying swap until late in the transition so CPU decode doesn't
            // compete with the opening frames of the blot animation.
            if (!root.dry && !root._swapTriggered && root.fade >= 0.999 && root.t >= 0.72) {
                root.swapUnderlying();
            }
            if (root.t >= 1.0) {
                root._animDone = true;
                root.maybeFinish();
            }
        }
    }

    Process {
        id: awwwProc
        onExited: function(code) {
            if (root._pendingSwap && root.active && root.newPath) {
                root._pendingSwap = false;
                root.swapUnderlying();
                return;
            }
            if (root.swapGen !== root.gen) return;
            if (code === 0) {
                settleTimer.restart();
                return;
            }
            root.abortToFallback("awww exited with code " + code);
        }
    }

    // Give awww-daemon ~3 frames to present the new image before uncovering
    Timer {
        id: settleTimer
        interval: 50
        repeat: false
        onTriggered: {
            if (!root.active) return;
            root.swapped = true;
            root.maybeFinish();
        }
    }

    Timer {
        id: watchdogTimer
        interval: 3000
        repeat: false
        onTriggered: {
            if (!root.active) return;
            var target = root.newPath;
            var needAwww = (root.phase === "loading" || !root.swapped);
            root.lastError = "watchdog timeout in phase " + root.phase;
            console.warn("[WallpaperFx]", root.lastError);
            root.finish();
            if (needAwww && target) {
                root._fallbackAwww(target);
            }
        }
    }

    // Startup reconciliation: if Quickshell restarted mid-transition before
    // awww was switched, sync awww to ~/.cache/current_wallpaper_path.
    Process {
        id: reconcileProc
        command: ["bash", "-c",
            "target=$(cat \"$HOME/.cache/current_wallpaper_path\" 2>/dev/null); " +
            "[ -n \"$target\" ] && [ -f \"$target\" ] || exit 0; " +
            "cur=$(awww query 2>/dev/null | sed -n 's/.*currently displaying: image: //p' | head -n1); " +
            "if [ -n \"$cur\" ] && [ \"$cur\" != \"$target\" ]; then " +
            "  awww img \"$target\" --transition-type fade --transition-duration 0.4 >/dev/null 2>&1; " +
            "fi"
        ]
        running: !root.dry && !root.onlyScreen
    }

    IpcHandler {
        target: "wallfx"
        function play(oldImg: string, newImg: string, kind: string, field: string, line: string): string {
            if (!WallpaperFxConfig.enabled) return "disabled";
            return root.prepare(oldImg, newImg, kind, field, line, true) ? "ok" : "error";
        }
        function prepare(oldImg: string, newImg: string, kind: string, field: string, line: string): string {
            return root.prepare(oldImg, newImg, kind, field, line, false) ? "ok" : "error";
        }
        function go(): string { root.go(); return root.phase; }
        function state(): string { return root.phase; }
        function stats(): string { return root.lastStats; }
        function lastError(): string { return root.lastError; }
        function stop(): string { root.finish(); return "ok"; }
        function config(): string { return JSON.stringify(WallpaperFxConfig._toPayload()); }
    }

    Variants {
        id: screenVariants
        model: root.active ? root.targetScreens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            visible: root.active
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            anchors { top: true; bottom: true; left: true; right: true }
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.namespace: "qs-wallpaper-fx"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

            readonly property real dpr: Math.max(1.0, (modelData && modelData.devicePixelRatio) ? modelData.devicePixelRatio : 1.0)
            readonly property real physW: Math.max(1.0, Math.round(win.width * dpr))
            readonly property real physH: Math.max(1.0, Math.round(win.height * dpr))
            readonly property int decodeMax: Math.min(3840, Math.max(Math.round(physW), Math.round(physH)))

            property int reportedReadyGen: -1
            property int reportedErrorGen: -1

            readonly property bool texturesReady: oldImg.status === Image.Ready
                && newImg.status === Image.Ready
                && fieldImg.status === Image.Ready
                && lineImg.status === Image.Ready
            readonly property bool hasError: oldImg.status === Image.Error
                || newImg.status === Image.Error
                || fieldImg.status === Image.Error
                || lineImg.status === Image.Error
                || fxShader.status === ShaderEffect.Error
            readonly property bool screenLoaded: texturesReady
                && fxShader.status !== ShaderEffect.Error
                && win.width > 0 && win.height > 0

            function _checkState() {
                if (root.phase !== "loading") return;
                if (hasError && reportedErrorGen !== root.gen) {
                    reportedErrorGen = root.gen;
                    var expectedGen = root.gen;
                    var reason = fxShader.status === ShaderEffect.Error
                        ? ("Shader error: " + fxShader.log)
                        : "Image or map failed to load";
                    Qt.callLater(function() {
                        if (root.phase === "loading" && root.gen === expectedGen) {
                            root.abortToFallback(reason);
                        }
                    });
                    return;
                }
                if (screenLoaded && reportedReadyGen !== root.gen) {
                    reportedReadyGen = root.gen;
                    var readyGen = root.gen;
                    Qt.callLater(function() {
                        if (root.phase === "loading" && root.gen === readyGen) {
                            root.screenReady();
                        }
                    });
                }
            }

            onScreenLoadedChanged: _checkState()
            onHasErrorChanged: _checkState()
            onWidthChanged: _checkState()
            onHeightChanged: _checkState()

            Connections {
                target: root
                function onPhaseChanged() {
                    if (root.phase === "loading") {
                        win._checkState();
                    }
                }
            }

            // Matches awww's centered cover crop on physical monitor dimensions
            function cropRect(img) {
                var iw = Math.max(img.implicitWidth, 1);
                var ih = Math.max(img.implicitHeight, 1);
                var s = Math.max(win.physW / iw, win.physH / ih);
                var w = win.physW / (iw * s);
                var h = win.physH / (ih * s);
                return Qt.vector4d((1.0 - w) * 0.5, (1.0 - h) * 0.5, w, h);
            }

            Image {
                id: oldImg
                visible: false
                asynchronous: true
                cache: false
                source: root.active ? root._encodeFileUrl(root.oldPath) : ""
                sourceSize: Qt.size(win.decodeMax, win.decodeMax)
                fillMode: Image.PreserveAspectCrop
            }

            Image {
                id: newImg
                visible: false
                asynchronous: true
                cache: false
                source: root.active ? root._encodeFileUrl(root.newPath) : ""
                sourceSize: Qt.size(win.decodeMax, win.decodeMax)
                fillMode: Image.PreserveAspectCrop
            }

            // Colony field encodes 16-bit R/G bytes (must NOT interpolate);
            // Outline field stores continuous distance fields (bilinear is desired).
            Image {
                id: fieldImg
                visible: false
                asynchronous: true
                cache: false
                smooth: root.kind === "outline"
                source: root.active ? root._encodeFileUrl(root.fieldPath) : ""
            }

            Image {
                id: lineImg
                visible: false
                asynchronous: true
                cache: false
                smooth: false
                source: root.active ? root._encodeFileUrl(root.linePath) : ""
            }

            ShaderEffect {
                id: fxShader
                anchors.fill: parent
                visible: win.texturesReady
                opacity: root.fade

                property var oldTex: oldImg
                property var newTex: newImg
                property var fieldTex: fieldImg
                property var lineTex: lineImg

                property real t: root.t
                property real mode: root.kind === "outline" ? 1.0 : 0.0
                property real sw: win.physW
                property real sh: win.physH
                property real fw: Math.max(fieldImg.implicitWidth, 1)
                property real fh: Math.max(fieldImg.implicitHeight, 1)
                property real lw: Math.max(lineImg.implicitWidth, 1)
                property real lh: Math.max(lineImg.implicitHeight, 1)
                property real cellPx: Math.max(2.0, WallpaperFxConfig.cellSizePx * win.dpr)
                property real glow: WallpaperFxConfig.glowIntensity
                property real lineW: Math.max(0.5, WallpaperFxConfig.outlineThickness * win.dpr)
                property real drawFrac: WallpaperFxConfig.outlineDrawFraction
                property real sdRange: 16.0
                property real seed: root.seed
                property real _pad0: 0.0

                property vector4d cropOld: win.cropRect(oldImg)
                property vector4d cropNew: win.cropRect(newImg)
                property color ember: root.ember
                property color ink: root.ink

                fragmentShader: root.shaderOverride
                    ? root._encodeFileUrl(root.shaderOverride)
                    : Qt.resolvedUrl("../shaders/wallpaper-fx.v1.frag.qsb")
            }
        }
    }
}
