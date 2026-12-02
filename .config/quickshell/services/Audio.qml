pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Native PipeWire controller managing default sink, default source, device lists,
// and per-application playback streams (`PwNode` sink inputs).
Singleton {
    id: root

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var nodes: (Pipewire.nodes && Pipewire.nodes.values) ? Pipewire.nodes.values : []

    // ---------------- Master Output (Sink) ----------------
    readonly property bool hasAudio: !!(sink && sink.audio)
    readonly property bool muted: hasAudio ? !!sink.audio.muted : false
    readonly property real rawVolume: hasAudio ? Number(sink.audio.volume || 0) : 0
    readonly property int volume: hasAudio ? Math.round(rawVolume * 100) : 0
    readonly property string description: sink ? friendlyNodeLabel(sink) : "No Audio"

    // Matches Waybar pulseaudio module icons: muted "󰝟", default ["󰕿", "󰖀", "󰕾"]
    readonly property string icon: volumeIconFor(volume, !hasAudio || muted)

    readonly property string tooltip: {
        if (!hasAudio) return "No audio output";
        var stateStr = muted ? ("Muted (" + volume + "%)") : (volume + "%");
        return description ? (stateStr + " — " + description) : stateStr;
    }

    // ---------------- Master Input (Source / Microphone) ----------------
    readonly property bool hasSource: !!(source && source.audio)
    readonly property bool sourceMuted: hasSource ? !!source.audio.muted : false
    readonly property real rawSourceVolume: hasSource ? Number(source.audio.volume || 0) : 0
    readonly property int sourceVolume: hasSource ? Math.round(rawSourceVolume * 100) : 0
    readonly property string sourceDescription: source ? friendlyNodeLabel(source) : "No Input"
    readonly property string sourceIcon: (!hasSource || sourceMuted) ? "\uDB80\uDF6D" : "\uDB80\uDF6C" // 󰍭 / 󰍬

    // ---------------- Tracked PipeWire Nodes ----------------
    readonly property var trackedObjects: {
        var list = [];
        if (sink) list.push(sink);
        if (source && list.indexOf(source) < 0) list.push(source);
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (!n) continue;
            if (list.indexOf(n) < 0) list.push(n);
        }
        return list;
    }

    PwObjectTracker {
        objects: root.trackedObjects || []
    }

    function volumeIconFor(vol, isMuted) {
        if (isMuted || vol <= 0) return "\uDB81\uDF5F"; // 󰝟
        if (vol < 34) return "\uDB81\uDD7F";            // 󰕿
        if (vol < 67) return "\uDB81\uDD80";            // 󰖀
        return "\uDB81\uDD7E";                          // 󰕾
    }

    function nodeProps(node) {
        return (node && node.ready && node.properties) ? node.properties : {};
    }

    function friendlyNodeLabel(node) {
        if (!node) return "Unknown";
        var p = nodeProps(node);
        var raw = String(
            node.nickname || node.nick || p["node.nick"] || p["device.profile.description"]
            || node.description || p["node.description"] || node.name || "Unknown"
        ).trim();
        if (raw.indexOf("DisplayPort") !== -1 || raw.indexOf("HDMI") !== -1) {
            return "HDMI / DisplayPort";
        }
        raw = raw.replace(/^sof-soundwire\s+/i, "");
        raw = raw.replace(/^Built-?in Audio\s+/i, "Built-in ");
        return raw || "Audio Device";
    }

    function sinkGlyphFor(node) {
        if (!node) return "󰓃";
        var p = nodeProps(node);
        var blob = String([
            node.name || "", node.description || "", node.nickname || "",
            p["device.icon-name"] || "", p["device.product.name"] || ""
        ].join(" ")).toLowerCase();
        if (blob.indexOf("headphone") !== -1 || blob.indexOf("headset") !== -1 || blob.indexOf("earbud") !== -1) {
            return "󰋋";
        }
        if (blob.indexOf("bluetooth") !== -1 || blob.indexOf("bluez") !== -1) {
            return "󰂯";
        }
        if (blob.indexOf("hdmi") !== -1 || blob.indexOf("display") !== -1) {
            return "󰍹";
        }
        return "󰓃";
    }

    function sourceGlyphFor(node) {
        if (!node) return "󰍬";
        var p = nodeProps(node);
        var blob = String([
            node.name || "", node.description || "", node.nickname || "",
            p["device.icon-name"] || ""
        ].join(" ")).toLowerCase();
        if (blob.indexOf("headset") !== -1) return "󰋋";
        if (blob.indexOf("bluetooth") !== -1 || blob.indexOf("bluez") !== -1) return "󰂯";
        if (blob.indexOf("webcam") !== -1 || blob.indexOf("camera") !== -1) return "󰄀";
        return "󰍬";
    }

    function isPlaybackStream(node) {
        if (!node || !node.isStream) return false;
        if (node.isSink === true) return true;
        var t = String(node.type || "");
        return t.indexOf("Stream/Output/Audio") !== -1
            || t.indexOf("AudioOutStream") !== -1
            || t.indexOf("Output") !== -1;
    }

    function isAudioSourceNode(node) {
        if (!node || node.isSink || node.isStream) return false;
        if (!node.audio) return false;
        var name = String(node.name || "");
        if (name === "quickshell" || name.indexOf(".monitor") !== -1) return false;
        return true;
    }

    // ---------------- Primitive Device & Stream Lists ----------------
    readonly property var sinks: {
        var list = [];
        var defId = sink ? sink.id : -1;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (!n || !n.isSink || n.isStream || !n.audio) continue;
            var vol = Math.round(Number(n.audio.volume || 0) * 100);
            var isMuted = !!n.audio.muted;
            list.push({
                id: n.id,
                name: String(n.name || ""),
                description: friendlyNodeLabel(n),
                glyph: sinkGlyphFor(n),
                volume: vol,
                muted: isMuted,
                isDefault: n.id === defId
            });
        }
        return list;
    }

    readonly property var sources: {
        var list = [];
        var defId = source ? source.id : -1;
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (!isAudioSourceNode(n)) continue;
            var vol = Math.round(Number(n.audio.volume || 0) * 100);
            var isMuted = !!n.audio.muted;
            list.push({
                id: n.id,
                name: String(n.name || ""),
                description: friendlyNodeLabel(n),
                glyph: sourceGlyphFor(n),
                volume: vol,
                muted: isMuted,
                isDefault: n.id === defId
            });
        }
        return list;
    }

    readonly property var streams: {
        var list = [];
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (!isPlaybackStream(n) || !n.audio) continue;
            var rawName = String(n.name || "");
            if (rawName === "quickshell" || rawName.indexOf("omarchy_") === 0) continue;
            var p = nodeProps(n);
            var appName = String(p["application.name"] || n.description || p["node.name"] || rawName || "Application").trim();
            var mediaName = String(p["media.name"] || "").trim();
            var vol = Math.max(0, Math.min(150, Math.round(Number(n.audio.volume || 0) * 100)));
            var isMuted = !!n.audio.muted;
            list.push({
                id: n.id,
                name: rawName,
                appName: appName,
                mediaName: (mediaName && mediaName !== appName) ? mediaName : "",
                volume: vol,
                muted: isMuted,
                icon: volumeIconFor(vol, isMuted)
            });
        }
        return list;
    }

    function findNodeById(nodeId) {
        for (var i = 0; i < nodes.length; i++) {
            var n = nodes[i];
            if (n && n.id === nodeId) return n;
        }
        return null;
    }

    // ---------------- Actions ----------------
    property double lastMuteToggle: 0

    function toggleMute() {
        if (!hasAudio) return;
        var now = Date.now();
        if (now - lastMuteToggle < 150) return;
        lastMuteToggle = now;
        sink.audio.muted = !sink.audio.muted;
    }

    function setVolume(percent) {
        if (!hasAudio) return;
        var clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
        if (clamped > volume && sink.audio.muted) {
            sink.audio.muted = false;
        }
        sink.audio.volume = clamped / 100.0;
    }

    // Waybar scroll-step: 2 (±2% per wheel step)
    function stepVolume(delta) {
        var d = Number(delta);
        if (!hasAudio || !d) return;
        var step = (d > 0 ? 1 : -1) * 2;
        setVolume(volume + step);
    }

    function toggleSourceMute() {
        if (!hasSource) return;
        source.audio.muted = !source.audio.muted;
    }

    function setSourceVolume(percent) {
        if (!hasSource) return;
        var clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
        if (clamped > sourceVolume && source.audio.muted) {
            source.audio.muted = false;
        }
        source.audio.volume = clamped / 100.0;
    }

    function setDefaultSink(nodeId, nodeName) {
        var n = findNodeById(nodeId);
        if (n) {
            Pipewire.preferredDefaultAudioSink = n;
        }
        var numId = Number(nodeId);
        if (nodeId !== undefined && nodeId !== null && isFinite(numId) && Math.floor(numId) === numId && numId >= 0) {
            Quickshell.execDetached(["wpctl", "set-default", String(numId)]);
        } else if (nodeName) {
            Quickshell.execDetached(["pactl", "set-default-sink", "--", String(nodeName)]);
        }
    }

    function setDefaultSource(nodeId, nodeName) {
        var n = findNodeById(nodeId);
        if (n && n.audio) {
            Pipewire.preferredDefaultAudioSource = n;
        }
        var numId = Number(nodeId);
        if (nodeId !== undefined && nodeId !== null && isFinite(numId) && Math.floor(numId) === numId && numId >= 0) {
            Quickshell.execDetached(["wpctl", "set-default", String(numId)]);
        } else if (nodeName) {
            Quickshell.execDetached(["pactl", "set-default-source", "--", String(nodeName)]);
        }
    }

    function setStreamVolume(nodeId, percent) {
        var n = findNodeById(nodeId);
        if (!n || !n.audio) return;
        var clamped = Math.max(0, Math.min(100, Math.round(Number(percent) || 0)));
        if (clamped > 0 && n.audio.muted) {
            n.audio.muted = false;
        }
        n.audio.volume = clamped / 100.0;
    }

    function toggleStreamMute(nodeId) {
        var n = findNodeById(nodeId);
        if (!n || !n.audio) return;
        n.audio.muted = !n.audio.muted;
    }
}
