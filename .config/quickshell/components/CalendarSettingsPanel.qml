import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// Inline Calendar Settings view (Display & Clock + Holidays) inside CalendarCard.
Rectangle {
    id: root

    property int viewYear: new Date().getFullYear()
    property date nowDate: new Date()
    property string settingsTab: "display"

    signal closeRequested()

    implicitHeight: settingsCol.implicitHeight + 20
    radius: 8
    color: Metrics.popupSurface
    border.width: 1
    border.color: Colors.alpha(Colors.accent, 0.30)

    component ChipBtn: Rectangle {
        id: chipBtn
        property string label: ""
        property bool active: false
        property int labelSize: 11
        property int btnHeight: 24
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredHeight: chipBtn.btnHeight
        radius: 5
        color: chipBtn.active
            ? Colors.accent
            : (chipMouse.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
        border.width: 1
        border.color: chipBtn.active ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

        Behavior on color { ColorAnimation { duration: 100 } }

        Text {
            anchors.centerIn: parent
            text: chipBtn.label
            textFormat: Text.PlainText
            font.family: Metrics.fontMain
            font.pixelSize: chipBtn.labelSize
            font.weight: chipBtn.active ? Font.Bold : Font.Normal
            color: chipBtn.active ? Colors.bg : Colors.fg
        }

        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chipBtn.clicked()
        }
    }

    component CheckOption: RowLayout {
        id: checkRow
        property bool checked: false
        property string label: ""
        signal toggled()

        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 18
            radius: 4
            color: checkRow.checked ? Colors.accent : Colors.surface
            border.width: 1
            border.color: Colors.accent

            Text {
                anchors.centerIn: parent
                text: checkRow.checked ? "\u2713" : ""
                font.family: Metrics.fontMain
                font.pixelSize: 11
                font.weight: Font.Bold
                color: Colors.bg
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: checkRow.toggled()
            }
        }

        Text {
            Layout.fillWidth: true
            text: checkRow.label
            textFormat: Text.PlainText
            font.family: Metrics.fontMain
            font.pixelSize: 12
            color: Colors.fg

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: checkRow.toggled()
            }
        }
    }

    ColumnLayout {
        id: settingsCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.margins: 10
        spacing: 8

        // Header Row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: "\uf013  Calendar Settings"
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
            }

            Rectangle {
                Layout.preferredWidth: 24
                Layout.preferredHeight: 22
                radius: 4
                color: closeSettingsMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "\u2715"
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    color: closeSettingsMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.fg, 0.60)
                }

                MouseArea {
                    id: closeSettingsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.closeRequested()
                }
            }
        }

        // Tab Switcher Row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            ChipBtn {
                label: "Display & Clock"
                active: root.settingsTab === "display"
                btnHeight: 26
                labelSize: 11
                onClicked: root.settingsTab = "display"
            }

            ChipBtn {
                label: "Holidays"
                active: root.settingsTab === "holidays"
                btnHeight: 26
                labelSize: 11
                onClicked: root.settingsTab = "holidays"
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.alpha(Colors.accent, 0.25)
        }

        // ================= TAB 1: Display & Clock =================
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.settingsTab === "display"
            spacing: 8

            Text {
                text: "CALENDAR DISPLAY"
                font.family: Metrics.fontMain
                font.pixelSize: 10
                font.weight: Font.Bold
                color: Colors.accent
            }

            CheckOption {
                checked: Holidays.showWeekNumbers
                label: "Show week numbers (CW)"
                onToggled: Holidays.setShowWeekNumbers(!Holidays.showWeekNumbers)
            }

            CheckOption {
                checked: Holidays.calendarPopup12h
                label: "Use 12h clock in Calendar header"
                onToggled: Holidays.setCalendarPopup12h(!Holidays.calendarPopup12h)
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Colors.alpha(Colors.accent, 0.20)
            }

            Text {
                text: "TOP BAR CLOCK"
                font.family: Metrics.fontMain
                font.pixelSize: 10
                font.weight: Font.Bold
                color: Colors.accent
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Time:"
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    color: Colors.muted
                    Layout.preferredWidth: 42
                }

                ChipBtn {
                    label: "24h (Military)"
                    active: Holidays.clockTimeFormat === "24h"
                    labelSize: 11
                    onClicked: Holidays.setClockTimeFormat("24h")
                }

                ChipBtn {
                    label: "12h (AM / PM)"
                    active: Holidays.clockTimeFormat === "12h"
                    labelSize: 11
                    onClicked: Holidays.setClockTimeFormat("12h")
                }
            }

            Text {
                text: "Date Presets:"
                font.family: Metrics.fontMain
                font.pixelSize: 11
                color: Colors.muted
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 6
                rowSpacing: 6

                readonly property var presets: [
                    { label: "Sun, Nov 08", fmt: "ddd, MMM dd" },
                    { label: "Sunday, November 08", fmt: "dddd, MMMM dd" },
                    { label: "November 08, 2026", fmt: "MMMM dd, yyyy" },
                    { label: "11/08/2026", fmt: "MM/dd/yyyy" }
                ]

                Repeater {
                    model: parent.presets

                    ChipBtn {
                        required property var modelData
                        label: modelData.label
                        active: Holidays.clockDateFormat === modelData.fmt
                        labelSize: 10
                        onClicked: {
                            Holidays.setClockDateFormat(modelData.fmt);
                            customFormatInput.text = modelData.fmt;
                        }
                    }
                }
            }

            Text {
                text: "Custom format (e.g. MM DDD YYY, YYYY-MM-DD):"
                font.family: Metrics.fontMain
                font.pixelSize: 10
                color: Colors.muted
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 5
                color: Colors.surface
                border.width: 1
                border.color: customFormatInput.activeFocus ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                TextInput {
                    id: customFormatInput
                    anchors.fill: parent
                    leftPadding: 8
                    rightPadding: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    color: Colors.fg
                    selectionColor: Colors.accent
                    selectedTextColor: Colors.bg
                    text: Holidays.clockDateFormat

                    onTextEdited: Holidays.setClockDateFormat(text)

                    Connections {
                        target: Holidays
                        function onClockDateFormatChanged() {
                            if (!customFormatInput.activeFocus && customFormatInput.text !== Holidays.clockDateFormat) {
                                customFormatInput.text = Holidays.clockDateFormat;
                            }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "Bar Preview:"
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    color: Colors.muted
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    radius: 6
                    color: Colors.alpha(Colors.accent, 0.15)
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.40)

                    Text {
                        anchors.centerIn: parent
                        text: Holidays.formatClock(root.nowDate)
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Colors.accent
                    }
                }
            }
        }

        // ================= TAB 2: Holidays =================
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.settingsTab === "holidays"
            spacing: 8

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                radius: 5
                color: Colors.alpha(Colors.bg, 0.65)
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.35)

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 6

                    Text {
                        text: "\uDB80\uDCED"
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        color: Colors.warning
                    }

                    Text {
                        Layout.fillWidth: true
                        text: Holidays.currentRegionName
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Colors.fg
                        elide: Text.ElideRight
                    }

                    Text {
                        text: "(" + Holidays.currentRegion + ")"
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        color: Colors.alpha(Colors.fg, 0.5)
                    }
                }
            }

            Text {
                text: "Select Country:"
                font.family: Metrics.fontMain
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: Colors.alpha(Colors.fg, 0.70)
            }

            RowLayout {
                id: presetsRow
                Layout.fillWidth: true
                spacing: 6

                readonly property var presets: [
                    { label: "Philippines", code: "ph_en" },
                    { label: "US", code: "us_en-us" },
                    { label: "Japan", code: "jp_en-us" },
                    { label: "UK", code: "gb-eaw_en-gb" }
                ]

                Repeater {
                    model: presetsRow.presets

                    ChipBtn {
                        required property var modelData
                        label: modelData.label
                        active: Holidays.currentRegion === modelData.code
                        labelSize: 11
                        onClicked: Holidays.setRegion(modelData.code, modelData.label)
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 28
                radius: 5
                color: Colors.surface
                border.width: 1
                border.color: countrySearchInput.activeFocus ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                TextInput {
                    id: countrySearchInput
                    anchors.fill: parent
                    leftPadding: 8
                    rightPadding: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    color: Colors.fg
                    selectionColor: Colors.accent
                    selectedTextColor: Colors.bg

                    Text {
                        anchors.fill: parent
                        leftPadding: 8
                        verticalAlignment: Text.AlignVCenter
                        visible: !countrySearchInput.text && !countrySearchInput.activeFocus
                        text: "Search 170+ countries / regions..."
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        color: Colors.alpha(Colors.fg, 0.4)
                    }
                }
            }

            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: searchCol.implicitHeight > 0 ? Math.min(84, searchCol.implicitHeight) : 0
                visible: countrySearchInput.text.trim().length > 0
                contentWidth: width
                contentHeight: searchCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: searchCol
                    width: parent.width
                    spacing: 3

                    readonly property var matches: {
                        var q = countrySearchInput.text.trim().toLowerCase();
                        if (!q) return [];
                        var list = Holidays.availableRegions;
                        var res = [];
                        for (var i = 0; i < list.length; i++) {
                            var it = list[i];
                            if ((it.name && it.name.toLowerCase().indexOf(q) !== -1) ||
                                (it.code && it.code.toLowerCase().indexOf(q) !== -1) ||
                                (it.countryCode && it.countryCode.toLowerCase().indexOf(q) !== -1)) {
                                res.push(it);
                                if (res.length >= 6) break;
                            }
                        }
                        return res;
                    }

                    Repeater {
                        model: searchCol.matches

                        Rectangle {
                            id: matchRow
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 4
                            color: rm.containsMouse ? Colors.alpha(Colors.accent, 0.25) : Colors.alpha(Colors.bg, 0.45)
                            border.width: 1
                            border.color: Colors.alpha(Colors.accent, 0.2)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6

                                Text {
                                    Layout.fillWidth: true
                                    text: matchRow.modelData.name + " (" + matchRow.modelData.code + ")"
                                    textFormat: Text.PlainText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: Colors.fg
                                    elide: Text.ElideRight
                                }

                                Text {
                                    text: matchRow.modelData.countryCode
                                    textFormat: Text.PlainText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    color: Colors.accent
                                }
                            }

                            MouseArea {
                                id: rm
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    Holidays.setRegion(matchRow.modelData.code, matchRow.modelData.name);
                                    countrySearchInput.text = "";
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Colors.alpha(Colors.accent, 0.25)
            }

            CheckOption {
                checked: Holidays.autoAddReminders
                label: "Auto-add holidays to reminders"
                onToggled: Holidays.setAutoAddReminders(!Holidays.autoAddReminders)
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    radius: 5
                    color: syncHolidaysMouse.containsMouse ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.accent

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uDB81\uDD54  Sync to Reminders"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: syncHolidaysMouse.containsMouse ? Colors.bg : Colors.accent
                    }

                    MouseArea {
                        id: syncHolidaysMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Holidays.syncHolidays(root.viewYear)
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 84
                    Layout.preferredHeight: 28
                    radius: 5
                    color: clearHolidaysMouse.containsMouse ? Colors.critical : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.critical, 0.5)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\u2715 Clear"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: clearHolidaysMouse.containsMouse ? Colors.bg : Colors.critical
                    }

                    MouseArea {
                        id: clearHolidaysMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Holidays.removeHolidays()
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                visible: Holidays.statusMessage.length > 0
                text: Holidays.statusMessage
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: 10
                font.italic: true
                color: Colors.accent
                horizontalAlignment: Text.AlignHCenter
            }
        }
    }
}
