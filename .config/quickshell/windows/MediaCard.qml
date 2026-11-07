import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "../theme"
import "../components"
import "../services"

PopupPanel {
    id: root

    panelName: "media"
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 465
    cardHeight: 225
    cardRadius: 10
    cardPadding: 0
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    property bool draggingSlider: false
    property real dragValue: 0

    readonly property real effectiveLength: Media.length > 0 ? Media.length : Math.max(100, Media.position * 1.5)
    readonly property real currentSliderSeconds: draggingSlider ? dragValue : Media.position
    readonly property real progressRatio: {
        if (!Media.hasPlayer || (!Media.canSeek && Media.length <= 0)) return 0;
        if (effectiveLength <= 0) return 0;
        return Math.max(0, Math.min(1, currentSliderSeconds / effectiveLength));
    }

    Item {
        anchors.fill: parent
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 10
        anchors.bottomMargin: 12

        ColumnLayout {
            anchors.fill: parent
            spacing: 8

            // ---------------- Top Header: Player Switcher Pill + Status ----------------
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: 28

                Rectangle {
                    id: switcherPill
                    anchors.left: parent.left
                    anchors.top: parent.top
                    height: 22
                    width: switcherText.implicitWidth + 20
                    radius: 999
                    color: switcherMouse.containsMouse
                        ? Colors.alpha(Colors.accent, 0.15)
                        : Colors.surface
                    border.width: 1
                    border.color: switcherMouse.containsMouse
                        ? Colors.accent
                        : Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 150 } }
                    Behavior on border.color { ColorAnimation { duration: 150 } }

                    Text {
                        id: switcherText
                        anchors.centerIn: parent
                        text: Media.switcherLabel
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    MouseArea {
                        id: switcherMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: Media.playerCount > 0
                        cursorShape: Media.playerCount > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: Media.cyclePlayer()
                    }
                }

                Text {
                    anchors.right: parent.right
                    anchors.verticalCenter: switcherPill.verticalCenter
                    text: Media.statusText
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Colors.accent
                }

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    height: 1
                    color: Colors.alpha(Colors.accent, 0.25)
                }
            }

            // ---------------- Main Body: 148x148 Art on Left + Metadata/Controls on Right ----------------
            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 16

                // 148x148 Rounded Album Art Container
                Item {
                    Layout.preferredWidth: 148
                    Layout.preferredHeight: 148
                    Layout.alignment: Qt.AlignVCenter

                    ClippingRectangle {
                        id: artClip
                        anchors.fill: parent
                        radius: 10
                        color: Colors.surface

                        Image {
                            id: artImage
                            anchors.fill: parent
                            source: Media.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            smooth: true
                            visible: status === Image.Ready && Media.artUrl !== ""
                        }

                        // Fallback 52px Nerd Font glyph when no art is available
                        Text {
                            anchors.centerIn: parent
                            visible: !artImage.visible
                            text: "\uDB80\uDF86" // 󰎆
                            font.family: Metrics.fontMain
                            font.pixelSize: 52
                            font.weight: Font.Bold
                            color: Colors.accent
                        }
                    }

                    // Subtle inner border matching mpris-popup.py
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: "transparent"
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, 0.25)
                    }
                }

                // Right Column: Title, Artist, Album, Progress Bar, Transport Controls
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.alignment: Qt.AlignVCenter
                    spacing: 4

                    // Smooth hardware-accelerated pixel-scrolling / elided Track Title (13px Bold)
                    Item {
                        id: titleViewport
                        Layout.fillWidth: true
                        Layout.preferredHeight: 20
                        clip: true

                        readonly property string sepStr: "   \u2022   "
                        readonly property real titleTextWidth: Math.ceil(titleMeasure.implicitWidth)
                        readonly property real titleSepWidth: Math.ceil(titleSepMeasure.implicitWidth)
                        readonly property bool shouldScroll: Media.isPlaying && titleTextWidth > titleViewport.width && titleViewport.width > 0

                        // Hidden measurement labels
                        Text {
                            id: titleMeasure
                            visible: false
                            text: Media.title
                            textFormat: Text.PlainText
                            font.family: Metrics.fontMain
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }

                        Text {
                            id: titleSepMeasure
                            visible: false
                            text: titleViewport.sepStr
                            textFormat: Text.PlainText
                            font.family: Metrics.fontMain
                            font.pixelSize: 13
                            font.weight: Font.Bold
                        }

                        // Static elided label when paused or short enough to fit
                        Text {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !titleViewport.shouldScroll
                            text: Media.title
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font.family: Metrics.fontMain
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        // Seamless hardware-accelerated scrolling marquee when playing & wider than viewport
                        Row {
                            id: titleScrollRow
                            visible: titleViewport.shouldScroll
                            height: parent.height
                            x: 0

                            onVisibleChanged: {
                                if (!visible) x = 0;
                            }

                            Connections {
                                target: Media
                                function onTitleChanged() {
                                    titleScrollAnim.restart();
                                }
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Media.title
                                textFormat: Text.PlainText
                                font.family: Metrics.fontMain
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: titleViewport.sepStr
                                textFormat: Text.PlainText
                                font.family: Metrics.fontMain
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: Media.title
                                textFormat: Text.PlainText
                                font.family: Metrics.fontMain
                                font.pixelSize: 13
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            NumberAnimation on x {
                                id: titleScrollAnim
                                from: 0
                                to: -(titleViewport.titleTextWidth + titleViewport.titleSepWidth)
                                duration: Math.max(1000, Math.round(((titleViewport.titleTextWidth + titleViewport.titleSepWidth) / 38.0) * 1000))
                                loops: Animation.Infinite
                                running: root.open && titleViewport.shouldScroll
                            }
                        }
                    }

                    // Artist Label (11px DemiBold)
                    Text {
                        Layout.fillWidth: true
                        text: Media.displayArtist
                        elide: Text.ElideRight
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Colors.alpha(Colors.fg, 0.85)
                    }

                    // Album Label (10px Italic, shown when non-empty)
                    Text {
                        Layout.fillWidth: true
                        visible: Media.album !== ""
                        text: Media.album
                        elide: Text.ElideRight
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.italic: true
                        color: Colors.alpha(Colors.fg, 0.70)
                    }

                    // Scrubbable Progress Slider Row
                    RowLayout {
                        Layout.fillWidth: true
                        Layout.topMargin: 4
                        Layout.bottomMargin: 4
                        spacing: 6

                        Text {
                            Layout.minimumWidth: 36
                            text: {
                                if (!Media.hasPlayer) return "--:--";
                                if (!Media.canSeek && Media.length <= 0) {
                                    return Media.isPlaying ? "Live" : "00:00";
                                }
                                return Media.formatTime(root.currentSliderSeconds);
                            }
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Colors.accent
                        }

                        Item {
                            id: sliderTrackArea
                            Layout.fillWidth: true
                            Layout.preferredHeight: 16

                            // 4px Trough
                            Rectangle {
                                id: trough
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                height: 4
                                radius: 3
                                color: Colors.alpha(Colors.secondary, 0.35)

                                // Highlight fill
                                Rectangle {
                                    width: Math.round(parent.width * root.progressRatio)
                                    height: parent.height
                                    radius: 3
                                    color: Colors.accent
                                    visible: Media.hasPlayer && (Media.canSeek || Media.length > 0)
                                }
                            }

                            // 10px Knob (12px on hover/drag)
                            Rectangle {
                                id: sliderKnob
                                visible: Media.hasPlayer && (Media.canSeek || Media.length > 0)
                                width: (sliderMouse.containsMouse || root.draggingSlider) ? 12 : 10
                                height: width
                                radius: width / 2
                                anchors.verticalCenter: parent.verticalCenter
                                x: Math.round((sliderTrackArea.width - width) * root.progressRatio)
                                color: (sliderMouse.containsMouse || root.draggingSlider) ? Colors.fg : Colors.accent

                                Behavior on width { NumberAnimation { duration: 100 } }
                                Behavior on color { ColorAnimation { duration: 100 } }
                            }

                            MouseArea {
                                id: sliderMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Media.hasPlayer && Media.canSeek
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                                function valueForX(mouseX) {
                                    var w = Math.max(1, sliderTrackArea.width);
                                    var ratio = Math.max(0, Math.min(1, mouseX / w));
                                    return ratio * root.effectiveLength;
                                }

                                onPressed: function(mouse) {
                                    root.draggingSlider = true;
                                    root.dragValue = valueForX(mouse.x);
                                }

                                onPositionChanged: function(mouse) {
                                    if (root.draggingSlider) {
                                        root.dragValue = valueForX(mouse.x);
                                    }
                                }

                                onReleased: function(mouse) {
                                    if (root.draggingSlider) {
                                        var targetSec = valueForX(mouse.x);
                                        root.draggingSlider = false;
                                        Media.seekTo(targetSec);
                                    }
                                }

                                onCanceled: {
                                    root.draggingSlider = false;
                                }
                            }
                        }

                        Text {
                            Layout.minimumWidth: 36
                            horizontalAlignment: Text.AlignRight
                            visible: Media.hasPlayer && (Media.length > 0 || Media.canSeek)
                            text: Media.length > 0 ? Media.formatTime(Media.length) : "--:--"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            color: Colors.accent
                        }
                    }

                    // Transport Controls Row (36px prev/next, 42px primary play/pause)
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.topMargin: 2
                        spacing: 16

                        // Previous Button (36x36)
                        Rectangle {
                            width: 36
                            height: 36
                            radius: 999
                            anchors.verticalCenter: parent.verticalCenter
                            color: prevMouse.pressed
                                ? Colors.alpha(Colors.accent, 0.55)
                                : (prevMouse.containsMouse ? Colors.alpha(Colors.accent, 0.38) : Colors.alpha(Colors.accent, 0.22))
                            border.width: 2
                            border.color: prevMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.50)
                            opacity: Media.hasPlayer ? 1.0 : 0.45

                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: "\uf048" // 
                                font.family: Metrics.fontMain
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            MouseArea {
                                id: prevMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Media.hasPlayer
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: Media.previous()
                            }
                        }

                        // Play / Pause Primary Button (42x42 filled Colors.accent)
                        Rectangle {
                            width: 42
                            height: 42
                            radius: 999
                            anchors.verticalCenter: parent.verticalCenter
                            color: playMouse.pressed
                                ? Colors.alpha(Colors.accent, 0.72)
                                : (playMouse.containsMouse ? Colors.alpha(Colors.accent, 0.88) : Colors.accent)
                            opacity: Media.hasPlayer ? 1.0 : 0.45

                            Behavior on color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: Media.isPlaying ? "\uf04c" : "\uf04b" //  or 
                                font.family: Metrics.fontMain
                                font.pixelSize: 17
                                font.weight: Font.Bold
                                color: Colors.bg
                            }

                            MouseArea {
                                id: playMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Media.hasPlayer
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: Media.togglePlaying()
                            }
                        }

                        // Next Button (36x36)
                        Rectangle {
                            width: 36
                            height: 36
                            radius: 999
                            anchors.verticalCenter: parent.verticalCenter
                            color: nextMouse.pressed
                                ? Colors.alpha(Colors.accent, 0.55)
                                : (nextMouse.containsMouse ? Colors.alpha(Colors.accent, 0.38) : Colors.alpha(Colors.accent, 0.22))
                            border.width: 2
                            border.color: nextMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.50)
                            opacity: Media.hasPlayer ? 1.0 : 0.45

                            Behavior on color { ColorAnimation { duration: 150 } }
                            Behavior on border.color { ColorAnimation { duration: 150 } }

                            Text {
                                anchors.centerIn: parent
                                text: "\uf051" // 
                                font.family: Metrics.fontMain
                                font.pixelSize: 14
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            MouseArea {
                                id: nextMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: Media.hasPlayer
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: Media.next()
                            }
                        }
                    }
                }
            }
        }
    }
}
