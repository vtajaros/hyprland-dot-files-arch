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

    readonly property real startW: Math.round(root.width * 0.62)
    readonly property real startH: Math.round(root.height * 0.62)
    readonly property real startX: Math.round((root.width - startW) / 2)
    readonly property real startY: Math.round((root.height - startH) / 2)

    // Matches ScreenshotChip (width 220, margin 20, card height 172, padding 12)
    readonly property real targetW: 196
    readonly property real targetH: 112
    readonly property real targetX: Math.max(0, root.width - 220 - 20 + 12)
    readonly property real targetY: Math.max(0, root.height - 172 - 20 + 12)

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

    Connections {
        target: Screenshots
        function onCaptureSeqChanged() {
            if (!Screenshots.latestItem || !Screenshots.latestItem.path) return;
            root.activePath = "file://" + Screenshots.latestItem.path;
            captureAnim.restart();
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
            script: root.animActive = false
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
            asynchronous: false
            cache: false
            fillMode: Image.PreserveAspectCrop
            smooth: true
        }
    }
}
