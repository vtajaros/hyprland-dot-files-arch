import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Full-screen click-through Android-style shutter flash + shrinking thumbnail flight
// toward the bottom-right ScreenshotChip preview slot.
PanelWindow {
    id: root

    property bool animActive: false
    property string activePath: ""
    property real flashOpacity: 0.0
    property real borderOpacity: 0.0
    property real thumbOpacity: 0.0
    property real thumbX: 0
    property real thumbY: 0
    property real thumbW: 196
    property real thumbH: 112

    readonly property real screenW: root.width > 0 ? root.width : (root.screen ? root.screen.width : 1920)
    readonly property real screenH: root.height > 0 ? root.height : (root.screen ? root.screen.height : 1080)
    readonly property real startW: Math.round(screenW * 0.62)
    readonly property real startH: Math.round(screenH * 0.62)
    readonly property real startX: Math.round((screenW - startW) / 2)
    readonly property real startY: Math.round((screenH - startH) / 2)

    // Matches ScreenshotChip (width 220, margin 20 + reservedStrip, card height 172, padding 12)
    readonly property real _rightMargin: (ShellConfig.barPosition === "right") ? (Metrics.reservedStrip + 20) : 20
    readonly property real _bottomMargin: (ShellConfig.barPosition === "bottom") ? (Metrics.reservedStrip + 20) : 20
    readonly property real targetW: 196
    readonly property real targetH: 112
    readonly property real targetX: Math.max(0, screenW - 220 - _rightMargin + 12)
    readonly property real targetY: Math.max(0, screenH - 172 - _bottomMargin + 12)

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    visible: animActive
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-screenshot-flash"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    mask: Region {}

    function startCaptureAnim() {
        if (!Screenshots.latestItem || !Screenshots.latestItem.path) return;
        root.activePath = root._encodeFileUrl(Screenshots.latestItem.path);
        captureAnim.restart();
    }

    Component.onCompleted: {
        if (Screenshots.captureSeq > 0) startCaptureAnim();
    }

    Connections {
        target: Screenshots
        function onCaptureSeqChanged() {
            root.startCaptureAnim();
        }
    }

    SequentialAnimation {
        id: captureAnim

        ScriptAction {
            script: {
                root.animActive = true;
                root.flashOpacity = 0.40;
                root.borderOpacity = 0.85;
                root.thumbOpacity = 0.96;
                root.thumbX = root.startX;
                root.thumbY = root.startY;
                root.thumbW = root.startW;
                root.thumbH = root.startH;
            }
        }

        ParallelAnimation {
            NumberAnimation {
                target: root
                property: "flashOpacity"
                from: 0.40
                to: 0.0
                duration: 180
                easing.type: Easing.OutQuad
            }

            NumberAnimation {
                target: root
                property: "borderOpacity"
                from: 0.85
                to: 0.0
                duration: 220
                easing.type: Easing.OutQuad
            }

            SequentialAnimation {
                PauseAnimation { duration: 35 }

                ParallelAnimation {
                    NumberAnimation {
                        target: root
                        property: "thumbX"
                        to: root.targetX
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "thumbY"
                        to: root.targetY
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "thumbW"
                        to: root.targetW
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                    NumberAnimation {
                        target: root
                        property: "thumbH"
                        to: root.targetH
                        duration: 320
                        easing.type: Easing.OutCubic
                    }
                    SequentialAnimation {
                        PauseAnimation { duration: 220 }
                        NumberAnimation {
                            target: root
                            property: "thumbOpacity"
                            to: 0.0
                            duration: 100
                            easing.type: Easing.InQuad
                        }
                    }
                }
            }
        }

        ScriptAction {
            script: {
                root.animActive = false;
                root.activePath = "";
            }
        }
    }

    // Brief white/fg shutter flash
    Rectangle {
        anchors.fill: parent
        color: Colors.fg
        opacity: root.flashOpacity
    }

    // Crisp accent edge flash
    Rectangle {
        anchors.fill: parent
        color: "transparent"
        border.width: 2
        border.color: Colors.accent
        opacity: root.borderOpacity
    }

    // Shrinking thumbnail preview flying to bottom-right corner chip
    Rectangle {
        x: root.thumbX
        y: root.thumbY
        width: root.thumbW
        height: root.thumbH
        radius: 10
        color: Colors.bg
        border.width: 2
        border.color: Colors.accent
        clip: true
        opacity: root.thumbOpacity
        visible: root.activePath !== "" && root.thumbOpacity > 0.01

        Image {
            anchors.fill: parent
            anchors.margins: 2
            source: root.activePath
            asynchronous: true
            cache: false
            sourceSize.width: Math.max(196, Math.round(root.startW))
            sourceSize.height: Math.max(112, Math.round(root.startH))
            fillMode: Image.PreserveAspectCrop
            smooth: true
        }
    }
}
