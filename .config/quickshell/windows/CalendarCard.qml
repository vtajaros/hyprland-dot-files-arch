import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../theme"
import "../components"
import "../services"

PopupPanel {
    id: root

    panelName: "calendar"
    centerOnBar: true
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 348
    cardHeight: mainCol.implicitHeight + 20
    cardRadius: 10
    cardPadding: 0

    // Keep exclusive keyboard focus when reminder input is focused so typing works seamlessly
    WlrLayershell.keyboardFocus: open
        ? ((reminderInput.activeFocus || !focusPrimed) ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand)
        : WlrKeyboardFocus.None

    property date todayDate: new Date()
    property int viewYear: todayDate.getFullYear()
    property int viewMonth: todayDate.getMonth() // 0-indexed (0 = Jan .. 11 = Dec)
    property int selectedYear: todayDate.getFullYear()
    property int selectedMonth: todayDate.getMonth()
    property int selectedDay: todayDate.getDate()
    property bool userExpanded: false

    readonly property var monthShortNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property var dayHeaders: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    readonly property string selectedDateKey: Reminders.formatDateKey(selectedYear, selectedMonth + 1, selectedDay)
    readonly property string selectedDateDisplay: monthShortNames[selectedMonth] + " " + String(selectedDay).padStart(2, "0")
    readonly property var selectedReminders: {
        void(Reminders.revision);
        return Reminders.getReminders(selectedDateKey);
    }
    readonly property int selectedReminderCount: selectedReminders.length
    readonly property bool drawerExpanded: selectedReminderCount > 0 || userExpanded

    onOpenChanged: {
        if (open) {
            todayDate = new Date();
        }
    }

    function jumpToToday() {
        var now = new Date();
        todayDate = now;
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
        selectedYear = now.getFullYear();
        selectedMonth = now.getMonth();
        selectedDay = now.getDate();
        userExpanded = false;
    }

    function stepMonth(delta) {
        var m = viewMonth + delta;
        var y = viewYear;
        while (m < 0) {
            m += 12;
            y -= 1;
        }
        while (m > 11) {
            m -= 12;
            y += 1;
        }
        viewYear = y;
        viewMonth = m;
        var maxDay = new Date(y, m + 1, 0).getDate();
        selectedYear = y;
        selectedMonth = m;
        selectedDay = Math.min(selectedDay, maxDay);
    }

    function stepYear(delta) {
        var y = viewYear + delta;
        viewYear = y;
        var maxDay = new Date(y, viewMonth + 1, 0).getDate();
        selectedYear = y;
        selectedMonth = viewMonth;
        selectedDay = Math.min(selectedDay, maxDay);
    }

    // ISO-8601 week number calculation (Monday = start of week)
    function isoWeekNumber(year, month0, day) {
        var d = new Date(Date.UTC(year, month0, day));
        var dayNum = d.getUTCDay() || 7;
        d.setUTCDate(d.getUTCDate() + 4 - dayNum);
        var yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
        return Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
    }

    // Build 6 rows x 7 columns of day cells for viewYear/viewMonth (Monday-first)
    readonly property var calendarWeeks: {
        var firstOfMonth = new Date(viewYear, viewMonth, 1);
        var startDow = (firstOfMonth.getDay() + 6) % 7; // Monday = 0 .. Sunday = 6
        var daysInCurr = new Date(viewYear, viewMonth + 1, 0).getDate();
        var prevMonthDate = new Date(viewYear, viewMonth, 0);
        var daysInPrev = prevMonthDate.getDate();

        var weeks = [];
        for (var r = 0; r < 6; r++) {
            var cells = [];
            for (var c = 0; c < 7; c++) {
                var idx = r * 7 + c;
                var cellYear = viewYear;
                var cellMonth = viewMonth;
                var cellDay = 1;
                var inMonth = true;

                if (idx < startDow) {
                    inMonth = false;
                    cellDay = daysInPrev - startDow + 1 + idx;
                    if (viewMonth === 0) {
                        cellMonth = 11;
                        cellYear = viewYear - 1;
                    } else {
                        cellMonth = viewMonth - 1;
                    }
                } else if (idx >= startDow + daysInCurr) {
                    inMonth = false;
                    cellDay = idx - (startDow + daysInCurr) + 1;
                    if (viewMonth === 11) {
                        cellMonth = 0;
                        cellYear = viewYear + 1;
                    } else {
                        cellMonth = viewMonth + 1;
                    }
                } else {
                    cellDay = idx - startDow + 1;
                }

                var key = Reminders.formatDateKey(cellYear, cellMonth + 1, cellDay);
                cells.push({
                    year: cellYear,
                    month: cellMonth,
                    day: cellDay,
                    inMonth: inMonth,
                    dateKey: key
                });
            }
            var thu = cells[3]; // Thursday of the row determines ISO-8601 week
            weeks.push({
                weekNum: isoWeekNumber(thu.year, thu.month, thu.day),
                days: cells
            });
        }
        return weeks;
    }

    function submitReminder() {
        var txt = reminderInput.text.trim();
        if (!txt) return;
        Reminders.addReminder(root.selectedDateKey, txt);
        reminderInput.text = "";
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        anchors.topMargin: 10
        spacing: 6

        // ---------------- 1. Header Bar ----------------
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            Text {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                text: "\uDB80\uDCED  " + Qt.formatDate(root.todayDate, "ddd, MMM dd yyyy")
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // Reminder Count Badge (󰥔 N or 󰥔 +)
                Rectangle {
                    height: 22
                    width: badgeLabel.implicitWidth + 16
                    radius: 6
                    color: badgeMouse.containsMouse ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: badgeLabel
                        anchors.centerIn: parent
                        text: root.selectedReminderCount > 0
                            ? ("\uDB81\uDD54 " + root.selectedReminderCount)
                            : "\uDB81\uDD54 +"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: badgeMouse.containsMouse ? Colors.bg : Colors.accent
                    }

                    MouseArea {
                        id: badgeMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.userExpanded = !root.userExpanded;
                            if (root.userExpanded) {
                                Qt.callLater(function() { reminderInput.forceActiveFocus(); });
                            }
                        }
                    }
                }

                // Today Pill Button
                Rectangle {
                    height: 22
                    width: todayLabel.implicitWidth + 16
                    radius: 6
                    color: todayMouse.containsMouse ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: todayLabel
                        anchors.centerIn: parent
                        text: "Today"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: todayMouse.containsMouse ? Colors.bg : Colors.accent
                    }

                    MouseArea {
                        id: todayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.jumpToToday()
                    }
                }
            }

            Rectangle {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: 1
                color: Colors.alpha(Colors.accent, 0.35)
            }
        }

        // ---------------- 2. Calendar Container (Month/Year Nav + 6x7 Grid with ISO Week Column) ----------------
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: calInnerCol.implicitHeight + 12
            radius: 8
            color: Colors.surface
            border.width: 1
            border.color: Colors.alpha(Colors.accent, 0.30)

            ColumnLayout {
                id: calInnerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 4

                // Month & Year Navigation Row
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26

                    // Left: < Month >
                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 4
                            color: prevMonthMouse.containsMouse ? Colors.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "\u25C0"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: prevMonthMouse.containsMouse ? Colors.bg : Colors.accent
                            }
                            MouseArea {
                                id: prevMonthMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepMonth(-1)
                            }
                        }

                        Text {
                            width: 44
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: root.monthShortNames[root.viewMonth]
                            font.family: Metrics.fontMain
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 4
                            color: nextMonthMouse.containsMouse ? Colors.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "\u25B6"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: nextMonthMouse.containsMouse ? Colors.bg : Colors.accent
                            }
                            MouseArea {
                                id: nextMonthMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepMonth(1)
                            }
                        }
                    }

                    // Right: < Year >
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 4
                            color: prevYearMouse.containsMouse ? Colors.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "\u25C0"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: prevYearMouse.containsMouse ? Colors.bg : Colors.accent
                            }
                            MouseArea {
                                id: prevYearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepYear(-1)
                            }
                        }

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: String(root.viewYear)
                            font.family: Metrics.fontMain
                            font.pixelSize: 13
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        Rectangle {
                            width: 22
                            height: 22
                            radius: 4
                            color: nextYearMouse.containsMouse ? Colors.accent : "transparent"
                            Text {
                                anchors.centerIn: parent
                                text: "\u25B6"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: nextYearMouse.containsMouse ? Colors.bg : Colors.accent
                            }
                            MouseArea {
                                id: nextYearMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.stepYear(1)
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

                // Weekday Header Row (ISO week column + Mo Tu We Th Fr Sa Su)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.preferredWidth: 30
                        horizontalAlignment: Text.AlignHCenter
                        text: "CW"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Colors.alpha(Colors.accent, 0.65)
                    }

                    Repeater {
                        model: root.dayHeaders
                        Text {
                            required property string modelData
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Colors.accent
                        }
                    }
                }

                // 6-row x 7-day Grid with ISO-8601 week numbers column on left
                Repeater {
                    model: root.calendarWeeks

                    RowLayout {
                        id: weekRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 2

                        // ISO-8601 Week Number Cell
                        Text {
                            Layout.preferredWidth: 30
                            Layout.preferredHeight: 24
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: String(weekRow.modelData.weekNum)
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Colors.alpha(Colors.accent, 0.75)
                        }

                        // 7 Day Cells
                        Repeater {
                            model: weekRow.modelData.days

                            Rectangle {
                                id: dayCell
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: 4

                                readonly property bool isSelected: (
                                    modelData.year === root.selectedYear &&
                                    modelData.month === root.selectedMonth &&
                                    modelData.day === root.selectedDay
                                )
                                readonly property bool isToday: (
                                    modelData.year === root.todayDate.getFullYear() &&
                                    modelData.month === root.todayDate.getMonth() &&
                                    modelData.day === root.todayDate.getDate()
                                )
                                readonly property bool hasEvent: {
                                    void(Reminders.revision);
                                    return Reminders.hasReminders(modelData.dateKey);
                                }

                                color: isSelected
                                    ? Colors.accent
                                    : (dayMouse.containsMouse ? Colors.alpha(Colors.accent, 0.22) : "transparent")
                                border.width: (!isSelected && isToday) ? 1 : 0
                                border.color: Colors.accent

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: dayCell.hasEvent ? -2 : 0
                                    text: String(dayCell.modelData.day)
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    font.weight: (dayCell.isSelected || dayCell.isToday) ? Font.Bold : Font.Normal
                                    font.underline: dayCell.isToday && !dayCell.isSelected
                                    color: {
                                        if (dayCell.isSelected) return Colors.bg;
                                        if (dayCell.isToday) return Colors.accent;
                                        if (!dayCell.modelData.inMonth) return Colors.alpha(Colors.fg, 0.40);
                                        return Colors.fg;
                                    }
                                }

                                // Reminder indicator dot
                                Rectangle {
                                    visible: dayCell.hasEvent
                                    width: 4
                                    height: 4
                                    radius: 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2
                                    color: dayCell.isSelected ? Colors.bg : Colors.accent
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        root.selectedYear = dayCell.modelData.year;
                                        root.selectedMonth = dayCell.modelData.month;
                                        root.selectedDay = dayCell.modelData.day;
                                        if (!dayCell.modelData.inMonth) {
                                            root.viewYear = dayCell.modelData.year;
                                            root.viewMonth = dayCell.modelData.month;
                                        }
                                        root.userExpanded = false;
                                    }
                                    onDoubleClicked: {
                                        root.userExpanded = true;
                                        Qt.callLater(function() { reminderInput.forceActiveFocus(); });
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------- 3A. Collapsed Prompt Button (+ Add reminder for <Date>) ----------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            visible: !root.drawerExpanded
            radius: 6
            color: promptMouse.containsMouse
                ? Colors.alpha(Colors.accent, 0.18)
                : Colors.alpha(Colors.surface, 0.65)
            border.width: 1
            border.color: promptMouse.containsMouse
                ? Colors.accent
                : Colors.alpha(Colors.accent, 0.40)

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            Text {
                anchors.centerIn: parent
                text: "\uDB81\uDD54  + Add reminder for " + root.selectedDateDisplay
                font.family: Metrics.fontMain
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: promptMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.fg, 0.85)
            }

            MouseArea {
                id: promptMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.userExpanded = true;
                    Qt.callLater(function() { reminderInput.forceActiveFocus(); });
                }
            }
        }

        // ---------------- 3B. Expanded Reminder Drawer ----------------
        ColumnLayout {
            Layout.fillWidth: true
            visible: root.drawerExpanded
            spacing: 4

            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: Colors.alpha(Colors.accent, 0.35)
            }

            // Drawer Header Row
            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    Layout.fillWidth: true
                    text: root.selectedReminderCount > 0
                        ? ("\uDB81\uDD54  Reminders \u2014 " + root.selectedDateDisplay + " (" + root.selectedReminderCount + ")")
                        : ("\uDB81\uDD54  Reminders \u2014 " + root.selectedDateDisplay)
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Colors.accent
                }

                Rectangle {
                    width: 22
                    height: 20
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

            // Reminder Items List (scrollable when multiple items exist)
            Flickable {
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(84, remListCol.implicitHeight)
                visible: root.selectedReminderCount > 0
                contentWidth: width
                contentHeight: remListCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: remListCol
                    width: parent.width
                    spacing: 3

                    Repeater {
                        model: root.selectedReminders

                        Rectangle {
                            id: remRow
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            implicitHeight: Math.max(24, remItemText.implicitHeight + 8)
                            radius: 5
                            color: Colors.alpha(Colors.surface, 0.65)
                            border.width: 1
                            border.color: Colors.alpha(Colors.accent, 0.25)

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                spacing: 6

                                Text {
                                    text: "\u2022"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: Colors.accent
                                }

                                Text {
                                    id: remItemText
                                    Layout.fillWidth: true
                                    text: remRow.modelData
                                    wrapMode: Text.Wrap
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: Colors.fg
                                }

                                // Delete button ('✕' turning Colors.critical on hover)
                                Rectangle {
                                    width: 20
                                    height: 20
                                    radius: 4
                                    color: delMouse.containsMouse
                                        ? Colors.alpha(Colors.critical, 0.15)
                                        : "transparent"

                                    Text {
                                        anchors.centerIn: parent
                                        text: "\u2715"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        color: delMouse.containsMouse
                                            ? Colors.critical
                                            : Colors.alpha(Colors.fg, 0.55)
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
                    Layout.preferredHeight: 26
                    radius: 5
                    color: Colors.surface
                    border.width: 1
                    border.color: reminderInput.activeFocus
                        ? Colors.accent
                        : Colors.alpha(Colors.accent, 0.45)

                    TextInput {
                        id: reminderInput
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        color: Colors.fg
                        selectionColor: Colors.accent
                        selectedTextColor: Colors.bg
                        onAccepted: root.submitReminder()
                        Keys.onEscapePressed: function(event) {
                            root.close();
                            event.accepted = true;
                        }

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            visible: !reminderInput.text && !reminderInput.activeFocus
                            text: "Add reminder (press Enter)..."
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.alpha(Colors.fg, 0.45)
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onPressed: function(mouse) {
                            reminderInput.forceActiveFocus();
                            mouse.accepted = false;
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: addBtnLabel.implicitWidth + 16
                    Layout.preferredHeight: 26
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
                        font.pixelSize: 11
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
}
