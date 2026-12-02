pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Native in-process Quickshell OSD service replacing osd-notify.sh + GTK popup scripts.
Singleton {
    id: root

    property bool visible: false
    property string kind: "volume"
    property string icon: "\uDB81\uDD7E" // 󰕾
    property string label: "0%"
    property int value: 0                // 0..100 for progress bar, -1 for boolean toggles
    property bool muted: false
    property bool disabled: false
    property int timeoutMs: 1500

    // Cached brightness (1..100) so OSD updates are instantaneous
    property int brightness: 100
    property string pendingBriArg: ""

    // Track default audio source (microphone) alongside Audio.qml's default sink
    readonly property var audioSource: Pipewire.defaultAudioSource
    readonly property bool hasMic: !!(audioSource && audioSource.audio)

    PwObjectTracker {
        objects: root.audioSource ? [root.audioSource] : []
    }

    Timer {
        id: hideTimer
        interval: root.timeoutMs
        repeat: false
        onTriggered: root.visible = false
    }

    function volumeIconFor(vol, isMuted) {
        if (isMuted || vol <= 0) return "\uDB81\uDF5F"; // 󰝟
        if (vol < 34) return "\uDB81\uDD7F";            // 󰕿
        if (vol < 67) return "\uDB81\uDD80";            // 󰖀
        return "\uDB81\uDD7E";                          // 󰕾
    }

    function brightnessIconFor(bri) {
        if (bri < 34) return "\uDB80\uDCDE";            // 󰃞
        if (bri < 67) return "\uDB80\uDCDF";            // 󰃟
        return "\uDB80\uDCE0";                          // 󰃠
    }

    function triggerShow(osdKind, osdIcon, osdLabel, osdValue, isMutedOrDisabled) {
        // Update state properties before setting visible=true so a fresh OSD opens
        // at its target value while subsequent updates smoothly animate the bar.
        root.kind = osdKind;
        root.icon = osdIcon;
        root.label = osdLabel;
        root.value = osdValue;
        root.muted = !!isMutedOrDisabled;
        root.disabled = !!isMutedOrDisabled;
        root.visible = true;
        hideTimer.restart();
    }

    function hide() {
        hideTimer.stop();
        root.visible = false;
    }

    function statusJson() {
        return JSON.stringify({
            visible: root.visible,
            kind: root.kind,
            icon: root.icon,
            label: root.label,
            value: root.value,
            muted: root.muted,
            disabled: root.disabled
        });
    }

    // ---------------- Volume Actions (zero wpctl spawn overhead) ----------------
    function showVolumeState(vol, isMuted) {
        var clamped = Math.max(0, Math.min(100, Math.round(Number(vol) || 0)));
        var lbl = isMuted ? ("Muted (" + clamped + "%)") : (clamped + "%");
        triggerShow("volume", volumeIconFor(clamped, isMuted), lbl, clamped, isMuted);
    }

    function volumeUp(step) {
        var s = Math.max(1, Math.round(Number(step) || 5));
        var current = Audio.volume;
        var target = Math.max(0, Math.min(100, current + s));
        if (Audio.hasAudio) {
            if (Audio.sink.audio.muted) {
                Audio.sink.audio.muted = false;
            }
            Audio.setVolume(target);
        }
        showVolumeState(target, false);
        return statusJson();
    }

    function volumeDown(step) {
        var s = Math.max(1, Math.round(Number(step) || 5));
        var current = Audio.volume;
        var target = Math.max(0, Math.min(100, current - s));
        var isMuted = Audio.muted;
        if (Audio.hasAudio) {
            Audio.setVolume(target);
        }
        showVolumeState(target, isMuted);
        return statusJson();
    }

    function toggleMute() {
        var nextMuted = Audio.hasAudio ? !Audio.sink.audio.muted : !root.muted;
        var currentVol = Audio.volume;
        if (Audio.hasAudio) {
            Audio.sink.audio.muted = nextMuted;
        }
        showVolumeState(currentVol, nextMuted);
        return statusJson();
    }

    // ---------------- Microphone Mute Action ----------------
    function micMute() {
        if (hasMic) {
            var nextMuted = !audioSource.audio.muted;
            audioSource.audio.muted = nextMuted;
            var micVol = Math.round(Number(audioSource.audio.volume || 0) * 100);
            var ic = nextMuted ? "\uDB80\uDF6D" : "\uDB80\uDF6C"; // 󰍭 / 󰍬
            var lbl = nextMuted ? "Microphone — Muted" : ("Microphone — Active (" + micVol + "%)");
            triggerShow("mic", ic, lbl, -1, nextMuted);
            return statusJson();
        }
        if (!micProc.running) {
            micProc.running = true;
        }
        return statusJson();
    }

    Process {
        id: micProc
        command: [
            "bash", "-c",
            "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle && wpctl get-volume @DEFAULT_AUDIO_SOURCE@"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var raw = String(text || "").trim();
                var isMuted = raw.indexOf("[MUTED]") !== -1;
                var parts = raw.split(/\s+/);
                var vol = parts.length >= 2 ? Math.round( parseFloat(parts[1]) * 100 ) : 0;
                if (isNaN(vol)) vol = 0;
                var ic = isMuted ? "\uDB80\uDF6D" : "\uDB80\uDF6C"; // 󰍭 / 󰍬
                var lbl = isMuted ? "Microphone — Muted" : ("Microphone — Active (" + vol + "%)");
                root.triggerShow("mic", ic, lbl, -1, isMuted);
            }
        }
    }

    // ---------------- Brightness Actions ----------------
    function parseBrightnessOutput(raw) {
        var line = String(raw || "").trim().split("\n")[0] || "";
        var fields = line.split(",");
        if (fields.length >= 4) {
            var pct = parseInt(fields[3].replace("%", ""), 10);
            if (!isNaN(pct)) {
                return Math.max(1, Math.min(100, pct));
            }
        }
        return -1;
    }

    function applyBrightnessStep(targetPct) {
        root.brightness = targetPct;
        triggerShow("brightness", brightnessIconFor(targetPct), targetPct + "%", targetPct, false);
        var arg = targetPct + "%";
        if (briProc.running) {
            root.pendingBriArg = arg;
        } else {
            briProc.stepArg = arg;
            briProc.running = true;
        }
    }

    function brightnessUp(step) {
        var s = Math.max(1, Math.round(Number(step) || 5));
        var target = Math.max(1, Math.min(100, root.brightness + s));
        applyBrightnessStep(target);
        return statusJson();
    }

    function brightnessDown(step) {
        var s = Math.max(1, Math.round(Number(step) || 5));
        var target = Math.max(1, Math.min(100, root.brightness - s));
        applyBrightnessStep(target);
        return statusJson();
    }

    Process {
        id: briInitProc
        running: true
        command: ["brightnessctl", "-m"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var pct = root.parseBrightnessOutput(text);
                if (pct > 0) root.brightness = pct;
            }
        }
    }

    Process {
        id: briProc
        property string stepArg: "50%"
        command: ["brightnessctl", "-m", "set", briProc.stepArg]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                if (root.pendingBriArg !== "") return;
                var pct = root.parseBrightnessOutput(text);
                if (pct > 0) {
                    root.brightness = pct;
                    if (root.visible && root.kind === "brightness") {
                        root.icon = root.brightnessIconFor(pct);
                        root.label = pct + "%";
                        root.value = pct;
                    }
                }
            }
        }
        onExited: {
            if (root.pendingBriArg !== "") {
                var nextArg = root.pendingBriArg;
                root.pendingBriArg = "";
                briProc.stepArg = nextArg;
                briProc.running = true;
            }
        }
    }

    // ---------------- Hardware Toggles (airplane, touchpad, screen, custom) ----------------
    function toggle(kindName) {
        var k = String(kindName || "").trim().toLowerCase();
        if (k === "mic" || k === "mic_mute") {
            return micMute();
        }
        if (k === "volume_mute" || k === "vol_mute" || k === "mute") {
            return toggleMute();
        }
        if (k === "airplane" || k === "airplane_toggle" || k === "rfkill") {
            if (!airplaneProc.running) airplaneProc.running = true;
            return statusJson();
        }
        if (k === "touchpad" || k === "touchpad_toggle") {
            if (!touchpadProc.running) touchpadProc.running = true;
            return statusJson();
        }
        if (k === "screen" || k === "screen_toggle" || k === "dpms") {
            triggerShow("screen", "\uDB81\uDDA0", "Display — Turning Off", -1, true); // 󰶐
            dpmsTimer.restart();
            return statusJson();
        }
        // Custom status notification fallback
        triggerShow("custom", "\uDB80\uDF0C", String(kindName || "Status"), -1, false); // 󰌌
        return statusJson();
    }

    Timer {
        id: dpmsTimer
        interval: 350
        repeat: false
        onTriggered: Quickshell.execDetached(["hyprctl", "dispatch", "dpms", "off"])
    }

    Process {
        id: airplaneProc
        command: [
            "bash", "-c",
            "if rfkill list wifi | grep -q 'Soft blocked: yes'; then rfkill unblock all; echo 'DISABLED'; else rfkill block all; echo 'ENABLED'; fi"
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var enabled = String(text || "").trim().indexOf("ENABLED") !== -1;
                var lbl = enabled ? "Airplane Mode — Enabled" : "Airplane Mode — Disabled";
                root.triggerShow("airplane", "\uDB80\uDC1D", lbl, -1, enabled); // 󰀝
            }
        }
    }

    Process {
        id: touchpadProc
        command: [
            "bash", "-c",
            "STATE_DIR=\"${XDG_RUNTIME_DIR:-$HOME/.cache}\"; " +
            "mkdir -p \"$STATE_DIR\"; " +
            "STATE_FILE=\"$STATE_DIR/quickshell-touchpad-disabled\"; " +
            "if [ -f \"$STATE_FILE\" ]; then rm -f \"$STATE_FILE\"; EN=true; else : > \"$STATE_FILE\"; EN=false; fi; " +
            "hyprctl devices -j 2>/dev/null | jq -r --arg en \"$EN\" '.mice[]?.name | select(ascii_downcase | contains(\"touchpad\")) | \"hl.device({ name = \" + (gsub(\"\\\\\\\\\"; \"\\\\\\\\\\\\\\\\\") | gsub(\"\\\"\"; \"\\\\\\\"\") | gsub(\"[\\r\\n]\"; \"\") | \"\\\"\" + . + \"\\\"\") + \", enabled = \" + $en + \" })\"' | while IFS= read -r cmd; do [ -n \"$cmd\" ] && printf '%s\\n' \"$cmd\" | hyprctl repl >/dev/null 2>&1; done; " +
            "echo \"$EN\""
        ]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                var enabled = String(text || "").trim().indexOf("true") !== -1;
                var ic = enabled ? "\uDB81\uDFC9" : "\uDB81\uDFCA"; // 󰟉 / 󰟊
                var lbl = enabled ? "Touchpad — Enabled" : "Touchpad — Disabled";
                root.triggerShow("touchpad", ic, lbl, -1, !enabled);
            }
        }
    }
}
