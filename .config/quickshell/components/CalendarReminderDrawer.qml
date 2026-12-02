import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// Expandable reminder prompt and per-date reminder list/editor inside CalendarCard.
ColumnLayout {
    id: root

    property string selectedDateKey: ""
    property string selectedDateDisplay: ""
    property bool userExpanded: false

    signal closePopupRequested()

    readonly property var selectedReminders: {
        void(Reminders.revision);
        return Reminders.getReminders(root.selectedDateKey);
    }
    readonly property int selectedReminderCount: selectedReminders.length
    readonly property bool expanded: selectedReminderCount > 0 || userExpanded

    spacing: 6

    function expandAndFocus() {
        root.userExpanded = true;
        Qt.callLater(function() { reminderInput.forceActiveFocus(); });
    }

    function submitReminder() {
        var txt = reminderInput.text.trim();
        if (!txt) return;
        Reminders.addReminder(root.selectedDateKey, txt);
        reminderInput.text = "";
    }

    // Collapsed Prompt Button (+ Add reminder for <Date>)
    Rectangle {
        id: promptBox
        Layout.fillWidth: true
        Layout.preferredHeight: 32
        visible: !root.expanded
        radius: 6
        color: promptMouse.containsMouse
            ? Colors.alpha(Colors.accent, 0.18)
            : Colors.alpha(Colors.surface, 0.65)
        border.width: 1
        border.color: promptMouse.containsMouse
            ? Colors.accent
            : (promptBox.hasHolidayOnDate ? Colors.warning : Colors.alpha(Colors.accent, 0.40))

        Behavior on color { ColorAnimation { duration: 150 } }
        Behavior on border.color { ColorAnimation { duration: 150 } }

        readonly property bool hasHolidayOnDate: {
            void(Holidays.revision);
            return Holidays.isHoliday(root.selectedDateKey);
        }
        readonly property var dayHolidays: {
            void(Holidays.revision);
            return Holidays.getHolidays(root.selectedDateKey);
        }

        Text {
            anchors.centerIn: parent
            text: promptBox.hasHolidayOnDate
                ? ("\uDB80\uDCED " + promptBox.dayHolidays[0] + " \u2014 Add reminder")
                : ("\uDB81\uDD54  + Add reminder for " + root.selectedDateDisplay)
            textFormat: Text.PlainText
            font.family: Metrics.fontMain
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: promptMouse.containsMouse
                ? Colors.accent
                : (promptBox.hasHolidayOnDate ? Colors.warning : Colors.alpha(Colors.fg, 0.85))
            elide: Text.ElideRight
            width: Math.min(implicitWidth, parent.width - 20)
            horizontalAlignment: Text.AlignHCenter
        }

        MouseArea {
            id: promptMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expandAndFocus()
        }
    }

    // Expanded Reminder Drawer
    ColumnLayout {
        Layout.fillWidth: true
        visible: root.expanded
        spacing: 6

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.alpha(Colors.accent, 0.35)
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                Layout.fillWidth: true
                text: root.selectedReminderCount > 0
                    ? ("\uDB81\uDD54  Reminders \u2014 " + root.selectedDateDisplay + " (" + root.selectedReminderCount + ")")
                    : ("\uDB81\uDD54  Reminders \u2014 " + root.selectedDateDisplay)
                textFormat: Text.PlainText
                font.family: Metrics.fontMain
                font.pixelSize: 12
                font.weight: Font.Bold
                color: Colors.accent
            }

            Rectangle {
                visible: root.selectedReminderCount === 0
                Layout.preferredWidth: 24
                Layout.preferredHeight: 22
                radius: 4
                color: collapseMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "\u25B2"
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    color: collapseMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.fg, 0.60)
                }

                MouseArea {
                    id: collapseMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.userExpanded = false;
                        reminderInput.focus = false;
                    }
                }
            }
        }

        Flickable {
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(96, remListCol.implicitHeight)
            visible: root.selectedReminderCount > 0
            contentWidth: width
            contentHeight: remListCol.implicitHeight
            clip: true

            ColumnLayout {
                id: remListCol
                width: parent.width
                spacing: 4

                Repeater {
                    model: root.selectedReminders

                    Rectangle {
                        id: remRow
                        required property string modelData
                        required property int index
                        Layout.fillWidth: true
                        implicitHeight: Math.max(26, remItemText.implicitHeight + 10)
                        radius: 5
                        color: Colors.alpha(Colors.surface, 0.65)
                        border.width: 1
                        border.color: isHolidayItem ? Colors.alpha(Colors.warning, 0.4) : Colors.alpha(Colors.accent, 0.25)

                        readonly property bool isHolidayItem: remRow.modelData.indexOf("[Holiday] ") === 0
                        readonly property string displayText: isHolidayItem ? remRow.modelData.substring(10) : remRow.modelData

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 8
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                text: remRow.isHolidayItem ? "\uDB80\uDCED" : "\u2022"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: remRow.isHolidayItem ? Colors.warning : Colors.accent
                            }

                            Text {
                                id: remItemText
                                Layout.fillWidth: true
                                text: remRow.displayText
                                textFormat: Text.PlainText
                                wrapMode: Text.Wrap
                                font.family: Metrics.fontMain
                                font.pixelSize: 12
                                color: Colors.fg
                            }

                            Rectangle {
                                visible: remRow.isHolidayItem
                                Layout.preferredHeight: 18
                                Layout.preferredWidth: holidayTag.implicitWidth + 10
                                radius: 4
                                color: Colors.alpha(Colors.warning, 0.2)
                                border.width: 1
                                border.color: Colors.alpha(Colors.warning, 0.45)

                                Text {
                                    id: holidayTag
                                    anchors.centerIn: parent
                                    text: "Holiday"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: Colors.warning
                                }
                            }

                            Rectangle {
                                Layout.preferredWidth: 22
                                Layout.preferredHeight: 22
                                radius: 4
                                color: delMouse.containsMouse ? Colors.alpha(Colors.critical, 0.15) : "transparent"

                                Text {
                                    anchors.centerIn: parent
                                    text: "\u2715"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: delMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.fg, 0.55)
                                }

                                MouseArea {
                                    id: delMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Reminders.removeReminder(root.selectedDateKey, remRow.index)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Add Reminder Input + Button Row
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 5
                color: Colors.surface
                border.width: 1
                border.color: reminderInput.activeFocus
                    ? Colors.accent
                    : Colors.alpha(Colors.accent, 0.45)

                TextInput {
                    id: reminderInput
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
                    onAccepted: root.submitReminder()
                    Keys.onEscapePressed: function(event) {
                        root.closePopupRequested();
                        event.accepted = true;
                    }

                    Text {
                        anchors.fill: parent
                        leftPadding: 8
                        rightPadding: 8
                        verticalAlignment: Text.AlignVCenter
                        visible: !reminderInput.text && !reminderInput.activeFocus
                        text: "Add reminder (press Enter)..."
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        color: Colors.alpha(Colors.fg, 0.45)
                    }
                }
            }

            Rectangle {
                Layout.preferredWidth: addBtnLabel.implicitWidth + 18
                Layout.preferredHeight: 30
                radius: 5
                color: addBtnMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    id: addBtnLabel
                    anchors.centerIn: parent
                    text: "Add"
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: addBtnMouse.containsMouse ? Colors.bg : Colors.accent
                }

                MouseArea {
                    id: addBtnMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.submitReminder()
                }
            }
        }
    }
}
