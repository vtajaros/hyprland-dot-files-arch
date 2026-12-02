import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../services"

// Native LayerShell OSD HUD overlay (WlrLayer.Overlay, WlrKeyboardFocus.None, namespace "qs-osd").
// Uses Omarchy's measured-column layout & smooth progress bar animation while matching
// our Matugen dynamic theme (`Colors.alpha(Colors.bg, 0.92)`, 2px border `Colors.alpha(Colors.accent, 0.55)`, radius 10).
PanelWindow {
    id: root

    readonly property bool hasProgress: Osd.value >= 0
    readonly property real progressRatio: hasProgress ? Math.max(0, Math.min(1, Osd.value / 100.0)) : 0

    readonly property int padX: 16
    readonly property int padY: 12
    readonly property int gap: 14
    readonly property int barWidth: 148
    readonly property int barHeight: 6
    readonly property int iconColWidth: 28

    TextMetrics {
        id: pctMaxMetrics
        font.family: Metrics.fontMain
        font.pixelSize: Metrics.fontSize
        font.weight: Font.Bold
        text: "Muted (100%)"
    }

    TextMetrics {
        id: labelMetrics
        font.family: Metrics.fontMain
        font.pixelSize: Metrics.fontSize
        font.weight: Font.Bold
        text: Osd.label
    }

    readonly property int labelColWidth: hasProgress
        ? Math.max(Math.ceil(labelMetrics.advanceWidth), 42)
        : Math.min(280, Math.ceil(labelMetrics.advanceWidth) + 4)

    readonly property int contentWidth: hasProgress
        ? (iconColWidth + gap + barWidth + gap + labelColWidth)
        : (iconColWidth + gap + labelColWidth)

    visible: Osd.visible || card.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-osd"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    anchors {
        bottom: true
    }

    margins {
        bottom: (ShellConfig.barPosition === "bottom") ? (Metrics.reservedStrip + 60) : 60
    }

    implicitWidth: card.width
    implicitHeight: card.height

    // Visual-only surface: empty input region so OSD never blocks pointer events
    mask: Region {}

    Rectangle {
        id: card
        width: root.padX * 2 + root.contentWidth
        height: root.padY * 2 + 24
        radius: ShellConfig.popupRadius
        color: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
        border.width: Metrics.borderSize
        border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
        opacity: Osd.visible ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }

        Behavior on width {
            enabled: Osd.visible
            NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
        }

        Row {
            anchors.fill: parent
            anchors.leftMargin: root.padX
            anchors.rightMargin: root.padX
            anchors.topMargin: root.padY
            anchors.bottomMargin: root.padY
            spacing: root.gap

            // 1. Nerd Font Icon
            Item {
                width: root.iconColWidth
                height: parent.height

                Text {
                    anchors.centerIn: parent
                    text: Osd.icon
                    textFormat: Text.PlainText
                    font.family: Metrics.fontMain
                    font.pixelSize: 20
                    color: Osd.muted ? Colors.critical : Colors.accent

                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }
            }

            // 2. Smooth Progress Bar (visible when Osd.value >= 0)
            Rectangle {
                visible: root.hasProgress
                width: root.barWidth
                height: root.barHeight
                radius: root.barHeight / 2
                anchors.verticalCenter: parent.verticalCenter
                color: Colors.alpha(Colors.surface, 0.95)
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.28)

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    radius: parent.radius
                    width: Math.round(parent.width * root.progressRatio)
                    color: Osd.muted ? Colors.alpha(Colors.muted, 0.6) : Colors.accent

                    Behavior on width {
                        enabled: Osd.visible
                        NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                    }

                    Behavior on color {
                        ColorAnimation { duration: 140 }
                    }
                }
            }

            // 3. Percentage / Status Label
            Text {
                width: root.labelColWidth
                anchors.verticalCenter: parent.verticalCenter
                horizontalAlignment: root.hasProgress ? Text.AlignRight : Text.AlignLeft
                text: Osd.label
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: Metrics.fontSize
                font.weight: Font.Bold
                color: Osd.muted ? Colors.muted : Colors.fg
                elide: Text.ElideRight
                maximumLineCount: 1
            }
        }
    }
}
