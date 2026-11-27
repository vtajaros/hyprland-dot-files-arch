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
    cardHeight: root.settingsOpen ? Math.round(228 + settingsContainer.Layout.preferredHeight) : 225
    cardRadius: 10
    cardPadding: 0
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    property bool settingsOpen: false
    property string settingsTab: "card" // "card" | "bar" | "audio"
    property string barEditTarget: "both" // "both" | "left" | "right" when Zone === "split"
    readonly property string activeBarTarget: (Cava.barZone === "split") ? root.barEditTarget : "both"
    property bool draggingSlider: false
    property real dragValue: 0

    Behavior on cardHeight {
        NumberAnimation {
            duration: 190
            easing.type: Easing.OutCubic
        }
    }

    onOpenChanged: {
        Cava.mediaPopupOpen = open;
        if (!open) settingsOpen = false;
    }

    // Native equal-width segmented control matching CalendarCard's tab/option bars
    component SegmentedBar: Rectangle {
        id: sbRoot
        property var model: []
        property string currentValue: ""
        signal selected(string value)

        Layout.fillWidth: true
        Layout.preferredHeight: 26
        radius: 6
        color: Colors.alpha(Colors.bg, 0.55)
        border.width: 1
        border.color: Colors.alpha(Colors.accent, 0.18)

        RowLayout {
            anchors.fill: parent
            anchors.margins: 2
            spacing: 2

            Repeater {
                model: sbRoot.model

                Rectangle {
                    required property var modelData
                    readonly property bool isSelected: sbRoot.currentValue === modelData.id
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    radius: 4
                    color: isSelected
                        ? Colors.accent
                        : (segMouse.containsMouse ? Colors.alpha(Colors.accent, 0.14) : "transparent")

                    Behavior on color { ColorAnimation { duration: 100 } }

                    Text {
                        anchors.centerIn: parent
                        text: modelData.label
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: parent.isSelected ? Font.Bold : Font.Medium
                        color: parent.isSelected ? Colors.bg : Colors.alpha(Colors.fg, 0.85)
                    }

                    MouseArea {
                        id: segMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: sbRoot.selected(modelData.id)
                    }
                }
            }
        }
    }

    // Two-column aligned label matching 54px control column
    component SettingLabel: Text {
        Layout.preferredWidth: 54
        font.family: Metrics.fontMain
        font.pixelSize: 10
        font.weight: Font.Medium
        color: Colors.muted
    }

    // Compact sliding switch for enable/disable states
    component MiniSwitch: Rectangle {
        id: msRoot
        property bool checked: false
        signal toggled()

        width: 32
        height: 18
        radius: 9
        color: checked ? Colors.accent : Colors.alpha(Colors.muted, 0.25)
        border.width: 1
        border.color: checked ? Colors.accent : Colors.alpha(Colors.muted, 0.35)

        Behavior on color { ColorAnimation { duration: 130 } }
        Behavior on border.color { ColorAnimation { duration: 130 } }

        Rectangle {
            width: 12
            height: 12
            radius: 6
            anchors.verticalCenter: parent.verticalCenter
            x: msRoot.checked ? (parent.width - width - 3) : 3
            color: msRoot.checked ? Colors.bg : Colors.fg

            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: msRoot.toggled()
        }
    }

    // Compact toggle button matching SegmentedBar's 26px height (used for Flip & Inv)
    component SmallToggle: Rectangle {
        id: stRoot
        property string label: ""
        property bool checked: false
        signal toggled()

        Layout.preferredWidth: stLbl.implicitWidth + 14
        Layout.preferredHeight: 26
        radius: 6
        color: checked
            ? Colors.alpha(Colors.accent, 0.22)
            : (stMouse.containsMouse ? Colors.alpha(Colors.accent, 0.12) : Colors.alpha(Colors.bg, 0.55))
        border.width: 1
        border.color: checked ? Colors.accent : Colors.alpha(Colors.accent, 0.18)

        Behavior on color { ColorAnimation { duration: 110 } }
        Behavior on border.color { ColorAnimation { duration: 110 } }

        Text {
            id: stLbl
            anchors.centerIn: parent
            text: stRoot.label
            font.family: Metrics.fontMain
            font.pixelSize: 10
            font.weight: stRoot.checked ? Font.Bold : Font.Medium
            color: stRoot.checked ? Colors.accent : Colors.alpha(Colors.fg, 0.85)
        }

        MouseArea {
            id: stMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: stRoot.toggled()
        }
    }

    // Reusable compact slider aligned with SettingLabel's 54px column
    component VisSlider: RowLayout {
        id: vsRoot
        property string label: ""
        property real value: 0.2
        property real minVal: 0.05
        property real maxVal: 0.60
        property string displayValue: Math.round(value * 100) + "%"
        signal edited(real nextVal)

        Layout.fillWidth: true
        spacing: 8

        Text {
            Layout.preferredWidth: 54
            text: vsRoot.label
            font.family: Metrics.fontMain
            font.pixelSize: 10
            font.weight: Font.Medium
            color: Colors.muted
        }

        Item {
            id: vsTrackArea
            Layout.fillWidth: true
            Layout.preferredHeight: 16

            readonly property real ratio: Math.max(0, Math.min(1, (vsRoot.value - vsRoot.minVal) / Math.max(0.001, vsRoot.maxVal - vsRoot.minVal)))

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                height: 4
                radius: 3
                color: Colors.alpha(Colors.secondary, 0.30)

                Rectangle {
                    width: Math.round(parent.width * vsTrackArea.ratio)
                    height: parent.height
                    radius: 3
                    color: Colors.accent
                }
            }

            Rectangle {
                width: (vsMouse.containsMouse || vsMouse.pressed) ? 11 : 9
                height: width
                radius: width / 2
                anchors.verticalCenter: parent.verticalCenter
                x: Math.round((vsTrackArea.width - width) * vsTrackArea.ratio)
                color: (vsMouse.containsMouse || vsMouse.pressed) ? Colors.fg : Colors.accent
                Behavior on width { NumberAnimation { duration: 90 } }
            }

            MouseArea {
                id: vsMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                function _applyX(mx) {
                    var r = Math.max(0, Math.min(1, mx / Math.max(1, vsTrackArea.width)));
                    vsRoot.edited(vsRoot.minVal + r * (vsRoot.maxVal - vsRoot.minVal));
                }

                onPressed: function(mouse) { _applyX(mouse.x); }
                onPositionChanged: function(mouse) { if (pressed) _applyX(mouse.x); }
            }
        }

        Text {
            Layout.preferredWidth: 34
            horizontalAlignment: Text.AlignRight
            text: vsRoot.displayValue
            font.family: Metrics.fontMain
            font.pixelSize: 10
            font.weight: Font.DemiBold
            color: Colors.accent
        }
    }

    readonly property real effectiveLength: Media.length > 0 ? Media.length : Math.max(100, Media.position * 1.5)
    readonly property real currentSliderSeconds: draggingSlider ? dragValue : Media.position
    readonly property real progressRatio: {
        if (!Media.hasPlayer || (!Media.canSeek && Media.length <= 0)) return 0;
        if (effectiveLength <= 0) return 0;
        return Math.max(0, Math.min(1, currentSliderSeconds / effectiveLength));
    }

    ClippingRectangle {
        id: cardVisualizerClip
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Metrics.borderSize
        anchors.rightMargin: Metrics.borderSize
        height: Math.max(0, Math.min(parent.height - Metrics.borderSize, 224))
        radius: root.settingsOpen ? 0 : Math.max(0, root.cardRadius - Metrics.borderSize)
        topLeftRadius: 0
        topRightRadius: 0
        color: "transparent"
        visible: Cava.cardEnabled && (Cava.hasSignal || cardVisualizer.opacity > 0.01)

        AudioVisualizer {
            id: cardVisualizer
            anchors.left: parent.left
            anchors.right: parent.right
            y: (Cava.cardAlign === "top" || Cava.cardAlign === "center") ? 38 : (parent.height - height)
            height: (Cava.cardAlign === "center") ? Math.max(80, parent.height - 42) : 110
            style: Cava.cardStyle
            align: Cava.cardAlign
            channel: Cava.cardChannel
            reverseFreq: Cava.cardReverse
            invert: Cava.cardInvert
            barCount: Cava.cardBars
            fillOpacity: Cava.cardOpacity
            maxHeightRatio: 0.88
            opacity: (Cava.cardEnabled && (Cava.cardWantsRun || Cava.hasSignal)) ? 1.0 : 0.0
        }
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

                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: switcherPill.verticalCenter
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Media.statusText
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: Colors.accent
                    }

                    Rectangle {
                        id: visSettingsBtn
                        width: 24
                        height: 22
                        radius: 6
                        color: root.settingsOpen
                            ? Colors.accent
                            : (visBtnMouse.containsMouse ? Colors.alpha(Colors.accent, 0.22) : Colors.surface)
                        border.width: 1
                        border.color: (root.settingsOpen || visBtnMouse.containsMouse)
                            ? Colors.accent
                            : Colors.alpha(Colors.accent, 0.45)

                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        Text {
                            anchors.centerIn: parent
                            text: "\uf1de" // nf-fa-sliders
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: root.settingsOpen ? Colors.bg : Colors.accent
                        }

                        MouseArea {
                            id: visBtnMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.settingsOpen = !root.settingsOpen
                        }
                    }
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
                Layout.preferredHeight: 162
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
                            property bool _reloading: false
                            anchors.fill: parent
                            source: _reloading ? "" : Media.artUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            smooth: true
                            visible: status === Image.Ready && Media.artUrl !== ""

                            onStatusChanged: {
                                if (status === Image.Error && source !== "") {
                                    Media.reportArtError(String(source));
                                }
                            }

                            Connections {
                                target: Media
                                function onArtRevisionChanged() {
                                    if (Media.artUrl !== "") {
                                        artImage._reloading = true;
                                        Qt.callLater(function() {
                                            artImage._reloading = false;
                                        });
                                    }
                                }
                            }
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

            // ---------------- Framed Visualizer Settings Panel (matches CalendarCard) ----------------
            Rectangle {
                id: settingsContainer
                visible: root.settingsOpen
                Layout.fillWidth: true
                Layout.preferredHeight: settingsCol.implicitHeight + 20
                radius: 8
                color: Colors.alpha(Colors.surface, 0.94)
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.28)

                ColumnLayout {
                    id: settingsCol
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.top: parent.top
                    anchors.margins: 10
                    spacing: 8

                    // Header Row: Title + Contextual Switch/Reset + Close Button
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            Layout.fillWidth: true
                            text: "\uf1de  Visualizer"
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        Row {
                            visible: root.settingsTab !== "audio"
                            spacing: 6
                            Layout.alignment: Qt.AlignVCenter

                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: "Active"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: Colors.muted
                            }

                            MiniSwitch {
                                anchors.verticalCenter: parent.verticalCenter
                                checked: {
                                    if (root.settingsTab === "card") return Cava.cardEnabled;
                                    if (root.activeBarTarget === "left") return Cava.barLeftEnabled;
                                    if (root.activeBarTarget === "right") return Cava.barRightEnabled;
                                    return Cava.barEnabled;
                                }
                                onToggled: {
                                    if (root.settingsTab === "card") Cava.setCardEnabled(!Cava.cardEnabled);
                                    else if (root.activeBarTarget === "left") Cava.setBarLeftEnabled(!Cava.barLeftEnabled);
                                    else if (root.activeBarTarget === "right") Cava.setBarRightEnabled(!Cava.barRightEnabled);
                                    else Cava.setBarEnabled(!Cava.barEnabled);
                                }
                            }
                        }

                        Rectangle {
                            visible: root.settingsTab === "audio"
                            width: resetLbl.implicitWidth + 14
                            height: 20
                            radius: 5
                            color: resetMouse.containsMouse ? Colors.alpha(Colors.accent, 0.18) : Colors.alpha(Colors.bg, 0.55)
                            border.width: 1
                            border.color: Colors.alpha(Colors.accent, 0.25)

                            Text {
                                id: resetLbl
                                anchors.centerIn: parent
                                text: "Reset"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: Font.Medium
                                color: resetMouse.containsMouse ? Colors.accent : Colors.fg
                            }

                            MouseArea {
                                id: resetMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Cava.resetDefaults()
                            }
                        }

                        Rectangle {
                            width: 22
                            height: 20
                            radius: 4
                            color: closeVisMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "\u2715"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: closeVisMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.fg, 0.60)
                            }

                            MouseArea {
                                id: closeVisMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.settingsOpen = false
                            }
                        }
                    }

                    // 3-Tab Segmented Switcher
                    SegmentedBar {
                        currentValue: root.settingsTab
                        model: [
                            { id: "card",  label: "Player" },
                            { id: "bar",   label: "Top Bar" },
                            { id: "audio", label: "Audio" }
                        ]
                        onSelected: function(v) { root.settingsTab = v; }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Colors.alpha(Colors.accent, 0.16)
                    }

                    // -------- Tab 1: Player (MediaCard) Settings --------
                    ColumnLayout {
                        visible: root.settingsTab === "card"
                        Layout.fillWidth: true
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Style" }
                            SegmentedBar {
                                currentValue: Cava.cardStyle
                                model: [
                                    { id: "wave",   label: "Wave" },
                                    { id: "bars",   label: "Bars" },
                                    { id: "mirror", label: "Mirror" },
                                    { id: "peaks",  label: "Peaks" },
                                    { id: "led",    label: "LED" },
                                    { id: "line",   label: "Line" }
                                ]
                                onSelected: function(v) { Cava.setCardStyle(v); }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Align" }
                            SegmentedBar {
                                currentValue: Cava.cardAlign
                                model: [
                                    { id: "bottom", label: "Bottom" },
                                    { id: "top",    label: "Top" },
                                    { id: "center", label: "Center" }
                                ]
                                onSelected: function(v) { Cava.setCardAlign(v); }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Channel" }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                SegmentedBar {
                                    currentValue: Cava.cardChannel
                                    model: [
                                        { id: "stereo", label: "Stereo" },
                                        { id: "mono",   label: "Mono" },
                                        { id: "left",   label: "Left" },
                                        { id: "right",  label: "Right" }
                                    ]
                                    onSelected: function(v) { Cava.setCardChannel(v); }
                                }
                                SmallToggle {
                                    label: "Flip"
                                    checked: Cava.cardReverse
                                    onToggled: Cava.setCardReverse(!Cava.cardReverse)
                                }
                                SmallToggle {
                                    label: "Inv"
                                    checked: Cava.cardInvert
                                    onToggled: Cava.setCardInvert(!Cava.cardInvert)
                                }
                            }
                        }

                        VisSlider {
                            label: "Bars"
                            value: Cava.cardBars
                            minVal: 16
                            maxVal: 96
                            displayValue: String(Cava.cardBars)
                            onEdited: function(v) { Cava.setCardBars(v); }
                        }

                        VisSlider {
                            label: "Opacity"
                            value: Cava.cardOpacity
                            minVal: 0.05
                            maxVal: 0.60
                            onEdited: function(v) { Cava.setCardOpacity(v); }
                        }
                    }

                    // -------- Tab 2: Top Bar Settings --------
                    ColumnLayout {
                        visible: root.settingsTab === "bar"
                        Layout.fillWidth: true
                        spacing: 7

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Zone" }
                            SegmentedBar {
                                currentValue: Cava.barZone
                                model: [
                                    { id: "full",  label: "Full" },
                                    { id: "left",  label: "Left" },
                                    { id: "right", label: "Right" },
                                    { id: "split", label: "Split" }
                                ]
                                onSelected: function(v) { Cava.setBarZone(v); }
                            }
                        }

                        RowLayout {
                            visible: Cava.barZone === "split"
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Side" }
                            SegmentedBar {
                                currentValue: root.barEditTarget
                                model: [
                                    { id: "both",  label: "Both" },
                                    { id: "left",  label: "Left" },
                                    { id: "right", label: "Right" }
                                ]
                                onSelected: function(v) { root.barEditTarget = v; }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Style" }
                            SegmentedBar {
                                currentValue: (root.activeBarTarget === "left") ? Cava.barLeftStyle : ((root.activeBarTarget === "right") ? Cava.barRightStyle : Cava.barStyle)
                                model: [
                                    { id: "wave",   label: "Wave" },
                                    { id: "bars",   label: "Bars" },
                                    { id: "mirror", label: "Mirror" },
                                    { id: "peaks",  label: "Peaks" },
                                    { id: "led",    label: "LED" },
                                    { id: "line",   label: "Line" }
                                ]
                                onSelected: function(v) {
                                    if (root.activeBarTarget === "left") Cava.setBarLeftStyle(v);
                                    else if (root.activeBarTarget === "right") Cava.setBarRightStyle(v);
                                    else Cava.setBarStyle(v);
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Align" }
                            SegmentedBar {
                                currentValue: (root.activeBarTarget === "left") ? Cava.barLeftAlign : ((root.activeBarTarget === "right") ? Cava.barRightAlign : Cava.barAlign)
                                model: [
                                    { id: "bottom", label: "Bottom" },
                                    { id: "top",    label: "Top" },
                                    { id: "center", label: "Center" }
                                ]
                                onSelected: function(v) {
                                    if (root.activeBarTarget === "left") Cava.setBarLeftAlign(v);
                                    else if (root.activeBarTarget === "right") Cava.setBarRightAlign(v);
                                    else Cava.setBarAlign(v);
                                }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Channel" }
                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 4
                                SegmentedBar {
                                    currentValue: (root.activeBarTarget === "left") ? Cava.barLeftChannel : ((root.activeBarTarget === "right") ? Cava.barRightChannel : Cava.barChannel)
                                    model: [
                                        { id: "stereo", label: "Stereo" },
                                        { id: "mono",   label: "Mono" },
                                        { id: "left",   label: "Left" },
                                        { id: "right",  label: "Right" }
                                    ]
                                    onSelected: function(v) {
                                        if (root.activeBarTarget === "left") Cava.setBarLeftChannel(v);
                                        else if (root.activeBarTarget === "right") Cava.setBarRightChannel(v);
                                        else Cava.setBarChannel(v);
                                    }
                                }
                                SmallToggle {
                                    label: "Flip"
                                    checked: (root.activeBarTarget === "left") ? Cava.barLeftReverse : ((root.activeBarTarget === "right") ? Cava.barRightReverse : Cava.barReverse)
                                    onToggled: {
                                        if (root.activeBarTarget === "left") Cava.setBarLeftReverse(!Cava.barLeftReverse);
                                        else if (root.activeBarTarget === "right") Cava.setBarRightReverse(!Cava.barRightReverse);
                                        else Cava.setBarReverse(!Cava.barReverse);
                                    }
                                }
                                SmallToggle {
                                    label: "Inv"
                                    checked: (root.activeBarTarget === "left") ? Cava.barLeftInvert : ((root.activeBarTarget === "right") ? Cava.barRightInvert : Cava.barInvert)
                                    onToggled: {
                                        if (root.activeBarTarget === "left") Cava.setBarLeftInvert(!Cava.barLeftInvert);
                                        else if (root.activeBarTarget === "right") Cava.setBarRightInvert(!Cava.barRightInvert);
                                        else Cava.setBarInvert(!Cava.barInvert);
                                    }
                                }
                            }
                        }

                        VisSlider {
                            label: "Bars"
                            value: (root.activeBarTarget === "left") ? Cava.barLeftBars : ((root.activeBarTarget === "right") ? Cava.barRightBars : Cava.barBars)
                            minVal: (root.activeBarTarget === "both") ? 16 : 8
                            maxVal: (root.activeBarTarget === "both") ? 160 : 96
                            displayValue: String((root.activeBarTarget === "left") ? Cava.barLeftBars : ((root.activeBarTarget === "right") ? Cava.barRightBars : Cava.barBars))
                            onEdited: function(v) {
                                if (root.activeBarTarget === "left") Cava.setBarLeftBars(v);
                                else if (root.activeBarTarget === "right") Cava.setBarRightBars(v);
                                else Cava.setBarBars(v);
                            }
                        }

                        VisSlider {
                            label: "Opacity"
                            value: (root.activeBarTarget === "left") ? Cava.barLeftOpacity : ((root.activeBarTarget === "right") ? Cava.barRightOpacity : Cava.barOpacity)
                            minVal: 0.05
                            maxVal: 0.45
                            onEdited: function(v) {
                                if (root.activeBarTarget === "left") Cava.setBarLeftOpacity(v);
                                else if (root.activeBarTarget === "right") Cava.setBarRightOpacity(v);
                                else Cava.setBarOpacity(v);
                            }
                        }
                    }

                    // -------- Tab 3: Audio Engine & Live Stereo Monitor --------
                    ColumnLayout {
                        visible: root.settingsTab === "audio"
                        Layout.fillWidth: true
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Trigger" }
                            SegmentedBar {
                                currentValue: Cava.allAudio ? "all" : "media"
                                model: [
                                    { id: "media", label: "Media Only" },
                                    { id: "all",   label: "All Audio" }
                                ]
                                onSelected: function(v) { Cava.setAllAudio(v === "all"); }
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Response" }
                            SegmentedBar {
                                currentValue: Cava.smooth ? "smooth" : "snappy"
                                model: [
                                    { id: "smooth", label: "Smooth" },
                                    { id: "snappy", label: "Snappy" }
                                ]
                                onSelected: function(v) { Cava.setSmooth(v === "smooth"); }
                            }
                        }

                        VisSlider {
                            label: "Gain"
                            value: Cava.sensitivity
                            minVal: 50
                            maxVal: 200
                            displayValue: Math.round(Cava.sensitivity) + "%"
                            onEdited: function(v) { Cava.setSensitivity(v); }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8
                            SettingLabel { text: "Levels" }

                            Rectangle {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 38
                                radius: 6
                                color: Colors.alpha(Colors.bg, 0.45)
                                border.width: 1
                                border.color: Colors.alpha(Colors.accent, 0.16)

                                ColumnLayout {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    spacing: 4

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            Layout.preferredWidth: 10
                                            text: "L"
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: Colors.accent
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 5
                                            radius: 3
                                            color: Colors.alpha(Colors.secondary, 0.20)

                                            Rectangle {
                                                width: Math.round(parent.width * Cava.leftLevel)
                                                height: parent.height
                                                radius: 3
                                                color: Colors.accent
                                                Behavior on width { NumberAnimation { duration: 45 } }
                                            }
                                        }

                                        Text {
                                            Layout.preferredWidth: 28
                                            horizontalAlignment: Text.AlignRight
                                            text: Math.round(Cava.leftLevel * 100) + "%"
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                            color: Colors.accent
                                        }
                                    }

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: 6

                                        Text {
                                            Layout.preferredWidth: 10
                                            text: "R"
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 9
                                            font.weight: Font.Bold
                                            color: Colors.secondary
                                        }

                                        Rectangle {
                                            Layout.fillWidth: true
                                            height: 5
                                            radius: 3
                                            color: Colors.alpha(Colors.secondary, 0.20)

                                            Rectangle {
                                                width: Math.round(parent.width * Cava.rightLevel)
                                                height: parent.height
                                                radius: 3
                                                color: Colors.secondary
                                                Behavior on width { NumberAnimation { duration: 45 } }
                                            }
                                        }

                                        Text {
                                            Layout.preferredWidth: 28
                                            horizontalAlignment: Text.AlignRight
                                            text: Math.round(Cava.rightLevel * 100) + "%"
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 9
                                            font.weight: Font.DemiBold
                                            color: Colors.secondary
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
