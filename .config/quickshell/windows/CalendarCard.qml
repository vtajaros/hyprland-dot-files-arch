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
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    property date todayDate: new Date()
    property int viewYear: todayDate.getFullYear()
    property int viewMonth: todayDate.getMonth() // 0-indexed (0 = Jan .. 11 = Dec)
    property int selectedYear: todayDate.getFullYear()
    property int selectedMonth: todayDate.getMonth()
    property int selectedDay: todayDate.getDate()
    property bool userExpanded: false
    property bool settingsOpen: false
    property string settingsTab: "display"

    onViewYearChanged: Holidays.loadHolidaysForYear(viewYear)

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
        dateTooltip.hideImmediately();
    }

    function getDayHoverData(year, month0, day, dateKey) {
        var rawReminders = Reminders.getReminders(dateKey);
        var holidayList = Holidays.getHolidays(dateKey);

        var holidays = [];
        var reminders = [];

        // Add holidays from Holidays service
        for (var h = 0; h < holidayList.length; h++) {
            var hName = holidayList[h];
            if (holidays.indexOf(hName) === -1) {
                holidays.push(hName);
            }
        }

        // Process reminders from Reminders service
        for (var r = 0; r < rawReminders.length; r++) {
            var rem = rawReminders[r];
            if (rem.indexOf("[Holiday] ") === 0) {
                var nameFromRem = rem.substring(10).trim();
                if (holidays.indexOf(nameFromRem) === -1) {
                    holidays.push(nameFromRem);
                }
            } else {
                reminders.push(rem);
            }
        }

        if (holidays.length === 0 && reminders.length === 0) {
            return null;
        }

        var dateObj = new Date(year, month0, day);
        var dateLabel = Qt.formatDate(dateObj, "ddd, MMM dd");

        return {
            dateLabel: dateLabel,
            holidays: holidays,
            reminders: reminders
        };
    }

    function jumpToToday() {
        dateTooltip.hideImmediately();
        var now = new Date();
        todayDate = now;
        viewYear = now.getFullYear();
        viewMonth = now.getMonth();
        selectedYear = now.getFullYear();
        selectedMonth = now.getMonth();
        selectedDay = now.getDate();
        userExpanded = false;
        settingsOpen = false;
    }

    function stepMonth(delta) {
        dateTooltip.hideImmediately();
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
        dateTooltip.hideImmediately();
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
                text: "\uDB80\uDCED  " + Qt.formatDate(root.todayDate, "dddd, MMM dd yyyy")
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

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

                // Settings Button ()
                Rectangle {
                    height: 22
                    width: 24
                    radius: 6
                    color: (root.settingsOpen || settingsMouse.containsMouse) ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf013"
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        color: (root.settingsOpen || settingsMouse.containsMouse) ? Colors.bg : Colors.accent
                    }

                    MouseArea {
                        id: settingsMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            root.settingsOpen = !root.settingsOpen;
                            if (root.settingsOpen) {
                                root.userExpanded = false;
                            }
                        }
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
            visible: !root.settingsOpen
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
                        visible: Holidays.showWeekNumbers
                        Layout.preferredWidth: Holidays.showWeekNumbers ? 30 : 0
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
                            visible: Holidays.showWeekNumbers
                            Layout.preferredWidth: Holidays.showWeekNumbers ? 30 : 0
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
                                readonly property bool isHoliday: {
                                    void(Holidays.revision);
                                    return Holidays.isHoliday(modelData.dateKey);
                                }

                                color: isSelected
                                    ? Colors.accent
                                    : (dayMouse.containsMouse ? Colors.alpha(Colors.accent, 0.22) : "transparent")
                                border.width: (!isSelected && isToday) ? 1 : 0
                                border.color: Colors.accent

                                Text {
                                    anchors.centerIn: parent
                                    anchors.verticalCenterOffset: (dayCell.hasEvent || dayCell.isHoliday) ? -2 : 0
                                    text: String(dayCell.modelData.day)
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    font.weight: (dayCell.isSelected || dayCell.isToday || dayCell.isHoliday) ? Font.Bold : Font.Normal
                                    font.underline: dayCell.isToday && !dayCell.isSelected
                                    color: {
                                        if (dayCell.isSelected) return Colors.bg;
                                        if (dayCell.isToday) return Colors.accent;
                                        if (!dayCell.modelData.inMonth) return Colors.alpha(Colors.fg, 0.40);
                                        if (dayCell.isHoliday && !dayCell.hasEvent) return Colors.warning;
                                        return Colors.fg;
                                    }
                                }

                                // Reminder indicator dot
                                Rectangle {
                                    visible: dayCell.hasEvent || dayCell.isHoliday
                                    width: 4
                                    height: 4
                                    radius: 2
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 2
                                    color: dayCell.isSelected
                                        ? Colors.bg
                                        : (dayCell.hasEvent ? Colors.accent : Colors.warning)
                                }

                                MouseArea {
                                    id: dayMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        if (dayCell.hasEvent || dayCell.isHoliday) {
                                            dateTooltip.showForDay(dayCell, dayCell.modelData);
                                        }
                                    }
                                    onExited: {
                                        dateTooltip.hideForDay(dayCell);
                                    }
                                    onClicked: {
                                        dateTooltip.hideImmediately();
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
                                        dateTooltip.hideImmediately();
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
            id: promptBox
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            visible: !root.settingsOpen && !root.drawerExpanded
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

            readonly property bool hasHolidayOnDate: Holidays.isHoliday(root.selectedDateKey)
            readonly property var dayHolidays: Holidays.getHolidays(root.selectedDateKey)

            Text {
                anchors.centerIn: parent
                text: promptBox.hasHolidayOnDate
                    ? ("\uDB80\uDCED " + promptBox.dayHolidays[0] + " \u2014 Add reminder")
                    : ("\uDB81\uDD54  + Add reminder for " + root.selectedDateDisplay)
                font.family: Metrics.fontMain
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: promptMouse.containsMouse ? Colors.accent : (promptBox.hasHolidayOnDate ? Colors.warning : Colors.alpha(Colors.fg, 0.85))
                elide: Text.ElideRight
                width: Math.min(implicitWidth, parent.width - 20)
                horizontalAlignment: Text.AlignHCenter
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
            visible: !root.settingsOpen && root.drawerExpanded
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
                            border.color: isHolidayItem ? Colors.alpha(Colors.warning, 0.4) : Colors.alpha(Colors.accent, 0.25)

                            readonly property bool isHolidayItem: remRow.modelData.indexOf("[Holiday] ") === 0
                            readonly property string displayText: isHolidayItem ? remRow.modelData.substring(10) : remRow.modelData

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 6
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
                                    wrapMode: Text.Wrap
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: Colors.fg
                                }

                                Rectangle {
                                    visible: remRow.isHolidayItem
                                    Layout.preferredHeight: 16
                                    Layout.preferredWidth: holidayTag.implicitWidth + 8
                                    radius: 3
                                    color: Colors.alpha(Colors.warning, 0.2)
                                    border.width: 1
                                    border.color: Colors.alpha(Colors.warning, 0.45)
                                    Text {
                                        id: holidayTag
                                        anchors.centerIn: parent
                                        text: "Holiday"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        color: Colors.warning
                                    }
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
                        leftPadding: 6
                        rightPadding: 6
                        verticalAlignment: TextInput.AlignVCenter
                        clip: true
                        selectByMouse: true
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
                            leftPadding: 6
                            rightPadding: 6
                            verticalAlignment: Text.AlignVCenter
                            visible: !reminderInput.text && !reminderInput.activeFocus
                            text: "Add reminder (press Enter)..."
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.alpha(Colors.fg, 0.45)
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

        // ---------------- 4. Calendar Settings View (Shown when settingsOpen is true) ----------------
        Rectangle {
            id: settingsContainer
            Layout.fillWidth: true
            visible: root.settingsOpen
            implicitHeight: settingsCol.implicitHeight + 20
            radius: 8
            color: Colors.surface
            border.width: 1
            border.color: Colors.alpha(Colors.accent, 0.30)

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
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    Rectangle {
                        width: 22
                        height: 20
                        radius: 4
                        color: closeSettingsMouse.containsMouse ? Colors.alpha(Colors.accent, 0.15) : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\u2715"
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: closeSettingsMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.fg, 0.60)
                        }

                        MouseArea {
                            id: closeSettingsMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.settingsOpen = false
                        }
                    }
                }

                // Tab Switcher Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 4

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 4
                        readonly property bool isSelected: root.settingsTab === "display"
                        color: isSelected ? Colors.accent : (displayTabMouse.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                        border.width: 1
                        border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "Display & Clock"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: parent.isSelected ? Font.Bold : Font.Normal
                            color: parent.isSelected ? Colors.bg : Colors.fg
                        }

                        MouseArea {
                            id: displayTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.settingsTab = "display"
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 24
                        radius: 4
                        readonly property bool isSelected: root.settingsTab === "holidays"
                        color: isSelected ? Colors.accent : (holidaysTabMouse.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                        border.width: 1
                        border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                        Behavior on color { ColorAnimation { duration: 100 } }

                        Text {
                            anchors.centerIn: parent
                            text: "Holidays"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            font.weight: parent.isSelected ? Font.Bold : Font.Normal
                            color: parent.isSelected ? Colors.bg : Colors.fg
                        }

                        MouseArea {
                            id: holidaysTabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.settingsTab = "holidays"
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Colors.alpha(Colors.accent, 0.25)
                }

                // ================= TAB 1: Display & Clock =================
                ColumnLayout {
                    Layout.fillWidth: true
                    visible: root.settingsTab === "display"
                    spacing: 8

                    // 1. Calendar View Options
                    Text {
                        text: "CALENDAR DISPLAY"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            width: 16
                            height: 16
                            radius: 3
                            color: Holidays.showWeekNumbers ? Colors.accent : Colors.surface
                            border.width: 1
                            border.color: Colors.accent

                            Text {
                                anchors.centerIn: parent
                                text: Holidays.showWeekNumbers ? "\u2713" : ""
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Colors.bg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Holidays.setShowWeekNumbers(!Holidays.showWeekNumbers)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Show week numbers (CW)"
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.fg

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Holidays.setShowWeekNumbers(!Holidays.showWeekNumbers)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        height: 1
                        color: Colors.alpha(Colors.accent, 0.20)
                    }

                    // 2. Bar Clock Customization
                    Text {
                        text: "TOP BAR CLOCK"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    // Time Format Row
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "Time:"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            color: Colors.muted
                            Layout.preferredWidth: 38
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: 4
                            readonly property bool isSelected: Holidays.clockTimeFormat === "24h"
                            color: isSelected ? Colors.accent : (milMouse.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                            border.width: 1
                            border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                            Text {
                                anchors.centerIn: parent
                                text: "24h (Military)"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: parent.isSelected ? Font.Bold : Font.Normal
                                color: parent.isSelected ? Colors.bg : Colors.fg
                            }

                            MouseArea {
                                id: milMouse
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Holidays.setClockTimeFormat("24h")
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 22
                            radius: 4
                            readonly property bool isSelected: Holidays.clockTimeFormat === "12h"
                            color: isSelected ? Colors.accent : (ampmMouse.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                            border.width: 1
                            border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                            Text {
                                anchors.centerIn: parent
                                text: "12h (AM / PM)"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: parent.isSelected ? Font.Bold : Font.Normal
                                color: parent.isSelected ? Colors.bg : Colors.fg
                            }

                            MouseArea {
                                id: ampmMouse
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Holidays.setClockTimeFormat("12h")
                            }
                        }
                    }

                    // Date Format Presets
                    Text {
                        text: "Date Presets:"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        color: Colors.muted
                    }

                    GridLayout {
                        Layout.fillWidth: true
                        columns: 2
                        columnSpacing: 4
                        rowSpacing: 4

                        readonly property var presets: [
                            { label: "Sun, Nov 08", fmt: "ddd, MMM dd" },
                            { label: "Sunday, Nov 08", fmt: "dddd, MMM dd" },
                            { label: "Nov 08, 2026", fmt: "MMM dd, yyyy" },
                            { label: "11/08/2026", fmt: "MM/dd/yyyy" }
                        ]

                        Repeater {
                            model: parent.presets

                            Rectangle {
                                id: datePresetBtn
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 22
                                radius: 4
                                readonly property bool isSelected: Holidays.clockDateFormat === modelData.fmt
                                color: isSelected ? Colors.accent : (dpm.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                                border.width: 1
                                border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                                Text {
                                    anchors.centerIn: parent
                                    text: datePresetBtn.modelData.label
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 9
                                    font.weight: datePresetBtn.isSelected ? Font.Bold : Font.Normal
                                    color: datePresetBtn.isSelected ? Colors.bg : Colors.fg
                                }

                                MouseArea {
                                    id: dpm
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        Holidays.setClockDateFormat(datePresetBtn.modelData.fmt);
                                        customFormatInput.text = datePresetBtn.modelData.fmt;
                                    }
                                }
                            }
                        }
                    }

                    // Custom Date Format input
                    Text {
                        text: "Custom format (e.g. MM DDD YYY, YYYY-MM-DD):"
                        font.family: Metrics.fontMain
                        font.pixelSize: 9
                        color: Colors.muted
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        radius: 5
                        color: Colors.surface
                        border.width: 1
                        border.color: customFormatInput.activeFocus ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                        TextInput {
                            id: customFormatInput
                            anchors.fill: parent
                            leftPadding: 6
                            rightPadding: 6
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.fg
                            selectionColor: Colors.accent
                            selectedTextColor: Colors.bg
                            text: Holidays.clockDateFormat

                            onTextEdited: {
                                Holidays.setClockDateFormat(text);
                            }
                        }
                    }

                    // Live Bar Preview
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Text {
                            text: "Preview:"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            color: Colors.muted
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            radius: 6
                            color: Colors.alpha(Colors.accent, 0.15)
                            border.width: 1
                            border.color: Colors.alpha(Colors.accent, 0.40)

                            Text {
                                anchors.centerIn: parent
                                text: Holidays.formatClock(root.todayDate)
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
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

                    // Current Region Card
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 30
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
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Colors.fg
                                elide: Text.ElideRight
                            }

                            Text {
                                text: "(" + Holidays.currentRegion + ")"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                color: Colors.alpha(Colors.fg, 0.5)
                            }
                        }
                    }

                    // Presets Title
                    Text {
                        text: "Select Country:"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                        color: Colors.alpha(Colors.fg, 0.70)
                    }

                    // Quick Presets Row
                    RowLayout {
                        id: presetsRow
                        Layout.fillWidth: true
                        spacing: 4

                        readonly property var presets: [
                            { label: "Philippines", code: "ph_en" },
                            { label: "US", code: "us_en-us" },
                            { label: "Japan", code: "jp_en-us" },
                            { label: "UK", code: "gb-eaw_en-gb" }
                        ]

                        Repeater {
                            model: presetsRow.presets

                            Rectangle {
                                id: presetBtn
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 24
                                radius: 4
                                readonly property bool isSelected: Holidays.currentRegion === modelData.code
                                color: isSelected
                                    ? Colors.accent
                                    : (pm.containsMouse ? Colors.alpha(Colors.accent, 0.2) : Colors.alpha(Colors.bg, 0.5))
                                border.width: 1
                                border.color: isSelected ? Colors.accent : Colors.alpha(Colors.accent, 0.3)

                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: presetBtn.modelData.label
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: presetBtn.isSelected ? Font.Bold : Font.Normal
                                    color: presetBtn.isSelected ? Colors.bg : Colors.fg
                                }

                                MouseArea {
                                    id: pm
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Holidays.setRegion(presetBtn.modelData.code, presetBtn.modelData.label)
                                }
                            }
                        }
                    }

                    // Search Box
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 26
                        radius: 5
                        color: Colors.surface
                        border.width: 1
                        border.color: countrySearchInput.activeFocus ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                        TextInput {
                            id: countrySearchInput
                            anchors.fill: parent
                            leftPadding: 6
                            rightPadding: 6
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            selectByMouse: true
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.fg
                            selectionColor: Colors.accent
                            selectedTextColor: Colors.bg

                            Text {
                                anchors.fill: parent
                                leftPadding: 6
                                verticalAlignment: Text.AlignVCenter
                                visible: !countrySearchInput.text && !countrySearchInput.activeFocus
                                text: "Search 170+ countries / regions..."
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                color: Colors.alpha(Colors.fg, 0.4)
                            }
                        }
                    }

                    // Filtered Search Results
                    Flickable {
                        id: searchFlick
                        Layout.fillWidth: true
                        Layout.preferredHeight: searchCol.implicitHeight > 0 ? Math.min(76, searchCol.implicitHeight) : 0
                        visible: countrySearchInput.text.trim().length > 0
                        contentWidth: width
                        contentHeight: searchCol.implicitHeight
                        clip: true

                        ColumnLayout {
                            id: searchCol
                            width: parent.width
                            spacing: 2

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
                                    Layout.preferredHeight: 22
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
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 10
                                            color: Colors.fg
                                            elide: Text.ElideRight
                                        }

                                        Text {
                                            text: matchRow.modelData.countryCode
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 9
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
                        height: 1
                        color: Colors.alpha(Colors.accent, 0.25)
                    }

                    // Auto-add toggle
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Rectangle {
                            width: 16
                            height: 16
                            radius: 3
                            color: Holidays.autoAddReminders ? Colors.accent : Colors.surface
                            border.width: 1
                            border.color: Colors.accent

                            Text {
                                anchors.centerIn: parent
                                text: Holidays.autoAddReminders ? "\u2713" : ""
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: Font.Bold
                                color: Colors.bg
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Holidays.setAutoAddReminders(!Holidays.autoAddReminders)
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Auto-add holidays to reminders"
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.fg
                        }
                    }

                    // Action Buttons: [Sync to Reminders] [Clear]
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 26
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
                            Layout.preferredWidth: 80
                            Layout.preferredHeight: 26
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

                    // Status Text
                    Text {
                        Layout.fillWidth: true
                        visible: Holidays.statusMessage.length > 0
                        text: Holidays.statusMessage
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.italic: true
                        color: Colors.accent
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
        }
    }

    // ---------------- 5. Date Hover Tooltip (reveals reminders & holidays) ----------------
    Item {
        id: dateTooltip
        z: 100
        visible: opacity > 0
        opacity: shown ? 1.0 : 0.0
        Behavior on opacity { NumberAnimation { duration: 120 } }

        property bool shown: false
        property Item currentTarget: null
        property var tooltipData: null
        property bool warmActive: false

        implicitWidth: Math.max(160, Math.min(270, tooltipInnerCol.implicitWidth + 18))
        implicitHeight: tooltipInnerCol.implicitHeight + 16
        width: implicitWidth
        height: implicitHeight

        Timer {
            id: tooltipDelayTimer
            interval: 160
            onTriggered: {
                if (dateTooltip.currentTarget) {
                    dateTooltip.shown = true;
                }
            }
        }

        Timer {
            id: tooltipWarmTimer
            interval: 300
            onTriggered: dateTooltip.warmActive = false
        }

        function showForDay(target, modelData) {
            if (root.settingsOpen) return;
            var data = root.getDayHoverData(modelData.year, modelData.month, modelData.day, modelData.dateKey);
            if (!data) {
                hideImmediately();
                return;
            }
            tooltipDelayTimer.stop();
            tooltipWarmTimer.stop();
            currentTarget = target;
            tooltipData = data;

            var pt = target.mapToItem(dateTooltip.parent, 0, 0);
            var centerX = pt.x + target.width / 2;
            var w = dateTooltip.implicitWidth;
            var h = dateTooltip.implicitHeight;
            dateTooltip.x = Math.max(6, Math.min(dateTooltip.parent.width - w - 6, Math.round(centerX - w / 2)));
            if (pt.y > h + 10) {
                dateTooltip.y = Math.round(pt.y - h - 6);
            } else {
                dateTooltip.y = Math.round(pt.y + target.height + 6);
            }

            if (shown || warmActive) {
                shown = true;
            } else {
                tooltipDelayTimer.restart();
            }
        }

        function hideForDay(target) {
            if (target && currentTarget !== target) return;
            tooltipDelayTimer.stop();
            if (shown) {
                warmActive = true;
                tooltipWarmTimer.restart();
            }
            shown = false;
            currentTarget = null;
        }

        function hideImmediately() {
            tooltipDelayTimer.stop();
            tooltipWarmTimer.stop();
            warmActive = false;
            shown = false;
            currentTarget = null;
            tooltipData = null;
        }

        Rectangle {
            id: tooltipCard
            anchors.fill: parent
            radius: 8
            color: Colors.alpha(Colors.bg, 0.96)
            border.width: 1
            border.color: Colors.alpha(Colors.accent, 0.6)

            ColumnLayout {
                id: tooltipInnerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 4

                // Header: Date
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        text: "\uDB80\uDCED"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    Text {
                        Layout.fillWidth: true
                        text: dateTooltip.tooltipData ? dateTooltip.tooltipData.dateLabel : ""
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        color: Colors.accent
                        elide: Text.ElideRight
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Colors.alpha(Colors.accent, 0.25)
                }

                // Holidays
                Repeater {
                    model: (dateTooltip.tooltipData && dateTooltip.tooltipData.holidays) ? dateTooltip.tooltipData.holidays : []

                    Rectangle {
                        id: hRow
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: Math.max(22, hRowText.implicitHeight + 6)
                        radius: 5
                        color: Colors.alpha(Colors.warning, 0.12)
                        border.width: 1
                        border.color: Colors.alpha(Colors.warning, 0.35)

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            spacing: 6

                            Text {
                                text: "\uDB80\uDCED"
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                color: Colors.warning
                            }

                            Text {
                                id: hRowText
                                Layout.fillWidth: true
                                text: hRow.modelData
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                font.weight: Font.DemiBold
                                color: Colors.warning
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }

                // Reminders
                Repeater {
                    model: (dateTooltip.tooltipData && dateTooltip.tooltipData.reminders) ? dateTooltip.tooltipData.reminders : []

                    Rectangle {
                        id: rRow
                        required property string modelData
                        Layout.fillWidth: true
                        implicitHeight: Math.max(20, rRowText.implicitHeight + 6)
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
                                id: rRowText
                                Layout.fillWidth: true
                                text: rRow.modelData
                                font.family: Metrics.fontMain
                                font.pixelSize: 10
                                color: Colors.fg
                                wrapMode: Text.Wrap
                            }
                        }
                    }
                }
            }
        }
    }
}
