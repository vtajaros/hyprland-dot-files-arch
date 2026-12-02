import QtQuick
import QtQuick.Layouts
import Quickshell
import "../theme"
import "../components"
import "../services"

// Native PipeWire Audio Mixer Card replacing volume-mixer-popup.py.
// Built on PopupPanel.qml with Output device selector + slider, Input (Mic) selector + slider,
// per-application stream mixer sliders, and Pavucontrol launcher button.
PopupPanel {
    id: root

    panelName: "audio"
    rightAligned: true
    rightMargin: 14
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 360
    cardHeight: 450
    cardRadius: ShellConfig.popupRadius
    cardPadding: 14
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    property bool showSinkSelector: false
    property bool showSourceSelector: false

    onOpenChanged: {
        if (!open) {
            showSinkSelector = false;
            showSourceSelector = false;
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // ---------------- Header: Title + Pavucontrol Action Button ----------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: "󰕾  Volume Mixer"
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
                Layout.fillWidth: true
            }

            Rectangle {
                id: pavuBtn
                implicitWidth: pavuRow.implicitWidth + 16
                implicitHeight: 24
                radius: 6
                color: pavuMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Row {
                    id: pavuRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: "󰒓"
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        color: pavuMouse.containsMouse ? Colors.bg : Colors.accent
                    }

                    Text {
                        text: "Pavucontrol"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: pavuMouse.containsMouse ? Colors.bg : Colors.accent
                    }
                }

                MouseArea {
                    id: pavuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached(["pavucontrol"]);
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.alpha(Colors.accent, 0.35)
        }

        // ---------------- Master Output & Input Box ----------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: masterCol.implicitHeight + 16
            radius: 8
            color: Metrics.popupSurface
            border.width: 1
            border.color: Colors.alpha(Colors.accent, 0.18)

            ColumnLayout {
                id: masterCol
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6

                // Output Device Selector Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "OUTPUT"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Colors.alpha(Colors.accent, 0.85)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 6
                        color: sinkSelMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : Colors.elevated
                        border.width: 1
                        border.color: root.showSinkSelector ? Colors.accent : Colors.alpha(Colors.accent, 0.35)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: Audio.description
                                textFormat: Text.PlainText
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                font.weight: Font.DemiBold
                                color: Colors.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                text: root.showSinkSelector ? "󰅃" : "󰅀"
                                font.family: Metrics.fontMain
                                font.pixelSize: 12
                                color: Colors.accent
                            }
                        }

                        MouseArea {
                            id: sinkSelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.showSinkSelector = !root.showSinkSelector
                        }
                    }
                }

                // Expandable Output Sinks List
                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(130, sinkListCol.implicitHeight)
                    visible: root.showSinkSelector && Audio.sinks.length > 0
                    contentWidth: width
                    contentHeight: sinkListCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: sinkListCol
                        width: parent.width
                        spacing: 3

                        Repeater {
                            model: Audio.sinks

                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: 5
                                color: modelData.isDefault
                                    ? Colors.alpha(Colors.accent, 0.22)
                                    : (sinkItemMouse.containsMouse ? Colors.elevated : Colors.alpha(Colors.bg, 0.5))
                                border.width: modelData.isDefault ? 1 : 0
                                border.color: Colors.accent

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: modelData.glyph
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 12
                                        color: Colors.accent
                                    }

                                    Text {
                                        text: modelData.description
                                        textFormat: Text.PlainText
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        font.weight: modelData.isDefault ? Font.Bold : Font.Normal
                                        color: Colors.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        visible: modelData.isDefault
                                        text: "󰄬"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        color: Colors.accent
                                    }
                                }

                                MouseArea {
                                    id: sinkItemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Audio.setDefaultSink(modelData.id, modelData.name);
                                        root.showSinkSelector = false;
                                    }
                                }
                            }
                        }
                    }
                }

                // Master Output Slider Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: 6
                        color: outMuteMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: Audio.icon
                            font.family: Metrics.fontMain
                            font.pixelSize: 16
                            color: Audio.muted ? Colors.critical : Colors.accent
                        }

                        MouseArea {
                            id: outMuteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Audio.toggleMute()
                        }
                    }

                    Item {
                        id: outSliderTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 6
                            radius: 3
                            color: Colors.elevated

                            Rectangle {
                                width: Math.round(parent.width * Math.max(0, Math.min(1, Audio.volume / 100.0)))
                                height: parent.height
                                radius: 3
                                color: Audio.muted ? Colors.muted : Colors.accent
                            }
                        }

                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.round((parent.width - width) * Math.max(0, Math.min(1, Audio.volume / 100.0)))
                            color: outSliderMouse.containsMouse || outSliderMouse.pressed ? Colors.fg : Colors.accent
                        }

                        MouseArea {
                            id: outSliderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            function applyPos(mx) {
                                var pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100);
                                Audio.setVolume(pct);
                            }
                            onPressed: function(mouse) { applyPos(mouse.x); }
                            onPositionChanged: function(mouse) { if (pressed) applyPos(mouse.x); }
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y === 0) return;
                                Audio.stepVolume(wheel.angleDelta.y > 0 ? 1 : -1);
                            }
                        }
                    }

                    Text {
                        text: Audio.volume + "%"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Colors.alpha(Colors.fg, 0.85)
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 36
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 1
                    color: Colors.alpha(Colors.elevated, 0.8)
                }

                // Input (Microphone) Selector Row (if multiple sources) + Slider Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "INPUT"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Colors.alpha(Colors.accent, 0.85)
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22
                        radius: 6
                        color: srcSelMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : Colors.elevated
                        border.width: 1
                        border.color: root.showSourceSelector ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 8
                            spacing: 6

                            Text {
                                text: Audio.sourceDescription
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: Colors.fg
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Text {
                                visible: Audio.sources.length > 1
                                text: root.showSourceSelector ? "󰅃" : "󰅀"
                                font.family: Metrics.fontMain
                                font.pixelSize: 12
                                color: Colors.accent
                            }
                        }

                        MouseArea {
                            id: srcSelMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: Audio.sources.length > 1
                            cursorShape: Audio.sources.length > 1 ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: root.showSourceSelector = !root.showSourceSelector
                        }
                    }
                }

                Flickable {
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(130, srcListCol.implicitHeight)
                    visible: root.showSourceSelector && Audio.sources.length > 1
                    contentWidth: width
                    contentHeight: srcListCol.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: srcListCol
                        width: parent.width
                        spacing: 3

                        Repeater {
                            model: Audio.sources

                            Rectangle {
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: 5
                                color: modelData.isDefault
                                    ? Colors.alpha(Colors.accent, 0.22)
                                    : (srcItemMouse.containsMouse ? Colors.elevated : Colors.alpha(Colors.bg, 0.5))
                                border.width: modelData.isDefault ? 1 : 0
                                border.color: Colors.accent

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 8
                                    anchors.rightMargin: 8
                                    spacing: 6

                                    Text {
                                        text: modelData.glyph
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 12
                                        color: Colors.accent
                                    }

                                    Text {
                                        text: modelData.description
                                        textFormat: Text.PlainText
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        font.weight: modelData.isDefault ? Font.Bold : Font.Normal
                                        color: Colors.fg
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }
                                }

                                MouseArea {
                                    id: srcItemMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Audio.setDefaultSource(modelData.id, modelData.name);
                                        root.showSourceSelector = false;
                                    }
                                }
                            }
                        }
                    }
                }

                // Master Input (Mic) Slider Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 26
                        Layout.preferredHeight: 26
                        radius: 6
                        color: inMuteMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: Audio.sourceIcon
                            font.family: Metrics.fontMain
                            font.pixelSize: 15
                            color: Audio.sourceMuted ? Colors.critical : Colors.accent
                        }

                        MouseArea {
                            id: inMuteMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Audio.toggleSourceMute()
                        }
                    }

                    Item {
                        id: inSliderTrack
                        Layout.fillWidth: true
                        Layout.preferredHeight: 22

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width
                            height: 6
                            radius: 3
                            color: Colors.elevated

                            Rectangle {
                                width: Math.round(parent.width * Math.max(0, Math.min(1, Audio.sourceVolume / 100.0)))
                                height: parent.height
                                radius: 3
                                color: Audio.sourceMuted ? Colors.muted : Colors.accent
                            }
                        }

                        Rectangle {
                            width: 12
                            height: 12
                            radius: 6
                            anchors.verticalCenter: parent.verticalCenter
                            x: Math.round((parent.width - width) * Math.max(0, Math.min(1, Audio.sourceVolume / 100.0)))
                            color: inSliderMouse.containsMouse || inSliderMouse.pressed ? Colors.fg : Colors.accent
                        }

                        MouseArea {
                            id: inSliderMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            function applyPos(mx) {
                                var pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100);
                                Audio.setSourceVolume(pct);
                            }
                            onPressed: function(mouse) { applyPos(mouse.x); }
                            onPositionChanged: function(mouse) { if (pressed) applyPos(mouse.x); }
                            onWheel: function(wheel) {
                                if (wheel.angleDelta.y === 0) return;
                                var step = (wheel.angleDelta.y > 0 ? 1 : -1) * 2;
                                Audio.setSourceVolume(Audio.sourceVolume + step);
                            }
                        }
                    }

                    Text {
                        text: Audio.sourceVolume + "%"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Colors.alpha(Colors.fg, 0.85)
                        horizontalAlignment: Text.AlignRight
                        Layout.preferredWidth: 36
                    }
                }
            }
        }

        // ---------------- Application Mixer Section ----------------
        Text {
            text: "APPLICATIONS (" + Audio.streams.length + ")"
            font.family: Metrics.fontMain
            font.pixelSize: 10
            font.weight: Font.Bold
            color: Colors.alpha(Colors.accent, 0.85)
        }

        Flickable {
            id: streamsFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: streamsCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: streamsCol
                width: streamsFlick.width
                spacing: 6

                Text {
                    visible: Audio.streams.length === 0
                    text: "No applications playing audio."
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.italic: true
                    color: Colors.muted
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 24
                }

                Repeater {
                    model: Audio.streams

                    Rectangle {
                        id: streamCard
                        required property var modelData
                        Layout.fillWidth: true
                        implicitHeight: streamInner.implicitHeight + 12
                        radius: 8
                        color: Metrics.popupSurface
                        border.width: 1
                        border.color: Colors.alpha(Colors.accent, 0.15)

                        ColumnLayout {
                            id: streamInner
                            anchors.fill: parent
                            anchors.margins: 6
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 4

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 6

                                Text {
                                    text: streamCard.modelData.appName
                                    textFormat: Text.PlainText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    color: Colors.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: streamCard.modelData.mediaName !== ""
                                    text: streamCard.modelData.mediaName
                                    textFormat: Text.PlainText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    color: Colors.muted
                                    elide: Text.ElideRight
                                    Layout.maximumWidth: 140
                                }
                            }

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Rectangle {
                                    Layout.preferredWidth: 24
                                    Layout.preferredHeight: 24
                                    radius: 5
                                    color: streamMuteMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: streamCard.modelData.icon
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 14
                                        color: streamCard.modelData.muted ? Colors.critical : Colors.accent
                                    }

                                    MouseArea {
                                        id: streamMuteMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: Audio.toggleStreamMute(streamCard.modelData.id)
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 20

                                    Rectangle {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width
                                        height: 6
                                        radius: 3
                                        color: Colors.elevated

                                        Rectangle {
                                            width: Math.round(parent.width * Math.max(0, Math.min(1, streamCard.modelData.volume / 100.0)))
                                            height: parent.height
                                            radius: 3
                                            color: streamCard.modelData.muted ? Colors.muted : Colors.accent
                                        }
                                    }

                                    Rectangle {
                                        width: 12
                                        height: 12
                                        radius: 6
                                        anchors.verticalCenter: parent.verticalCenter
                                        x: Math.round((parent.width - width) * Math.max(0, Math.min(1, streamCard.modelData.volume / 100.0)))
                                        color: streamSliderMouse.containsMouse || streamSliderMouse.pressed ? Colors.fg : Colors.accent
                                    }

                                    MouseArea {
                                        id: streamSliderMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        function applyPos(mx) {
                                            var pct = Math.round(Math.max(0, Math.min(1, mx / Math.max(1, width))) * 100);
                                            Audio.setStreamVolume(streamCard.modelData.id, pct);
                                        }
                                        onPressed: function(mouse) { applyPos(mouse.x); }
                                        onPositionChanged: function(mouse) { if (pressed) applyPos(mouse.x); }
                                        onWheel: function(wheel) {
                                            if (wheel.angleDelta.y === 0) return;
                                            var step = (wheel.angleDelta.y > 0 ? 1 : -1) * 2;
                                            Audio.setStreamVolume(streamCard.modelData.id, streamCard.modelData.volume + step);
                                        }
                                    }
                                }

                                Text {
                                    text: streamCard.modelData.volume + "%"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    font.weight: Font.Bold
                                    color: Colors.alpha(Colors.fg, 0.85)
                                    horizontalAlignment: Text.AlignRight
                                    Layout.preferredWidth: 36
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
