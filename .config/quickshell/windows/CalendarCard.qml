import QtQuick
import QtQuick.Layouts
import "../theme"
import "../components"
import "../services"

PopupPanel {
    id: root

    panelName: "calendar"
    centerOnBar: true
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 410
    cardHeight: mainCol.implicitHeight + 24
    cardRadius: ShellConfig.popupRadius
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

    readonly property date liveNow: (root.barWindow && root.barWindow.now) ? root.barWindow.now : root.todayDate
    readonly property bool isViewingToday: (
        viewYear === todayDate.getFullYear() &&
        viewMonth === todayDate.getMonth() &&
        selectedYear === todayDate.getFullYear() &&
        selectedMonth === todayDate.getMonth() &&
        selectedDay === todayDate.getDate()
    )

    onViewYearChanged: Holidays.loadHolidaysForYear(viewYear)

    readonly property var monthShortNames: ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    readonly property var dayHeaders: ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

    readonly property string selectedDateKey: Reminders.formatDateKey(selectedYear, selectedMonth + 1, selectedDay)
    readonly property string selectedDateDisplay: monthShortNames[selectedMonth] + " " + String(selectedDay).padStart(2, "0")

    onOpenChanged: {
        if (open) {
            todayDate = new Date();
        }
        dateTooltip.hideImmediately();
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
        reminderDrawer.userExpanded = false;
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

    function isoWeekNumber(year, month0, day) {
        var d = new Date(Date.UTC(year, month0, day));
        var dayNum = d.getUTCDay() || 7;
        d.setUTCDate(d.getUTCDate() + 4 - dayNum);
        var yearStart = new Date(Date.UTC(d.getUTCFullYear(), 0, 1));
        return Math.ceil((((d - yearStart) / 86400000) + 1) / 7);
    }

    readonly property var calendarWeeks: {
        var firstOfMonth = new Date(viewYear, viewMonth, 1);
        var startDow = (firstOfMonth.getDay() + 6) % 7;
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

                cells.push({
                    year: cellYear,
                    month: cellMonth,
                    day: cellDay,
                    inMonth: inMonth,
                    dateKey: Reminders.formatDateKey(cellYear, cellMonth + 1, cellDay)
                });
            }
            var thu = cells[3];
            weeks.push({
                weekNum: isoWeekNumber(thu.year, thu.month, thu.day),
                days: cells
            });
        }
        return weeks;
    }

    component NavStepBtn: Rectangle {
        id: navBtn
        property string symbol: ""
        signal triggered()

        width: 26
        height: 26
        radius: 5
        color: navMouse.containsMouse ? Colors.accent : "transparent"

        Behavior on color { ColorAnimation { duration: 100 } }

        Text {
            anchors.centerIn: parent
            text: navBtn.symbol
            font.family: Metrics.fontMain
            font.pixelSize: 12
            color: navMouse.containsMouse ? Colors.bg : Colors.accent
        }

        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: navBtn.triggered()
        }
    }

    ColumnLayout {
        id: mainCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        anchors.topMargin: 12
        spacing: 8

        // ---------------- 1. Header Bar: Live Clock & Date (click -> jump to today) + 12h/24h Chip + Gear ----------------
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 34

            Rectangle {
                id: clockHeaderBtn
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                height: 28
                width: clockHeaderRow.implicitWidth + 12
                radius: 6
                color: clockHeaderMouse.containsMouse ? Colors.alpha(Colors.accent, 0.14) : "transparent"
                border.width: !root.isViewingToday ? 1 : 0
                border.color: Colors.alpha(Colors.accent, 0.35)

                Behavior on color { ColorAnimation { duration: 120 } }

                Row {
                    id: clockHeaderRow
                    anchors.centerIn: parent
                    spacing: 8

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uDB80\uDCED"
                        font.family: Metrics.fontMain
                        font.pixelSize: 15
                        color: Colors.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDateTime(root.liveNow, Holidays.calendarPopup12h ? "h:mm AP" : "HH:mm")
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: 15
                        font.weight: Font.Bold
                        color: Colors.accent
                    }

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: Qt.formatDateTime(root.liveNow, "MM/dd/yy")
                        textFormat: Text.PlainText
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
                        font.weight: Font.Medium
                        color: Colors.alpha(Colors.fg, 0.72)
                    }
                }

                MouseArea {
                    id: clockHeaderMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.jumpToToday()
                }
            }

            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: 6

                // 12h / 24h Format Toggle Chip
                Rectangle {
                    height: 26
                    width: fmtChipLabel.implicitWidth + 14
                    radius: 6
                    color: fmtChipMouse.containsMouse ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: fmtChipLabel
                        anchors.centerIn: parent
                        text: Holidays.calendarPopup12h ? "12h" : "24h"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        font.weight: Font.DemiBold
                        color: fmtChipMouse.containsMouse ? Colors.bg : Colors.accent
                    }

                    MouseArea {
                        id: fmtChipMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Holidays.setCalendarPopup12h(!Holidays.calendarPopup12h)
                    }
                }

                // Settings Button
                Rectangle {
                    height: 26
                    width: 28
                    radius: 6
                    color: (root.settingsOpen || settingsMouse.containsMouse) ? Colors.accent : Colors.surface
                    border.width: 1
                    border.color: Colors.alpha(Colors.accent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf013"
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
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
                                reminderDrawer.userExpanded = false;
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

        // ---------------- 2. Calendar Container (Month/Year Nav + 6x7 Grid) ----------------
        Rectangle {
            Layout.fillWidth: true
            visible: !root.settingsOpen
            implicitHeight: calInnerCol.implicitHeight + 16
            radius: 8
            color: Metrics.popupSurface
            border.width: 1
            border.color: Colors.alpha(Colors.accent, 0.30)

            ColumnLayout {
                id: calInnerCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 8
                spacing: 6

                // Month & Year Navigation Row
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30

                    Row {
                        anchors.left: parent.left
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        NavStepBtn {
                            symbol: "\u25C0"
                            onTriggered: root.stepMonth(-1)
                        }

                        Text {
                            width: 48
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: root.monthShortNames[root.viewMonth]
                            font.family: Metrics.fontMain
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        NavStepBtn {
                            symbol: "\u25B6"
                            onTriggered: root.stepMonth(1)
                        }
                    }

                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        NavStepBtn {
                            symbol: "\u25C0"
                            onTriggered: root.stepYear(-1)
                        }

                        Text {
                            width: 52
                            anchors.verticalCenter: parent.verticalCenter
                            horizontalAlignment: Text.AlignHCenter
                            text: String(root.viewYear)
                            font.family: Metrics.fontMain
                            font.pixelSize: 14
                            font.weight: Font.Bold
                            color: Colors.accent
                        }

                        NavStepBtn {
                            symbol: "\u25B6"
                            onTriggered: root.stepYear(1)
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

                // Weekday Header Row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        visible: Holidays.showWeekNumbers
                        Layout.preferredWidth: Holidays.showWeekNumbers ? 32 : 0
                        horizontalAlignment: Text.AlignHCenter
                        text: "CW"
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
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
                            font.pixelSize: 12
                            font.weight: Font.Bold
                            color: Colors.accent
                        }
                    }
                }

                // 6-row x 7-day Grid
                Repeater {
                    model: root.calendarWeeks

                    RowLayout {
                        id: weekRow
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 3

                        Text {
                            visible: Holidays.showWeekNumbers
                            Layout.preferredWidth: Holidays.showWeekNumbers ? 32 : 0
                            Layout.preferredHeight: 30
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: String(weekRow.modelData.weekNum)
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.Bold
                            color: Colors.alpha(Colors.accent, 0.75)
                        }

                        Repeater {
                            model: weekRow.modelData.days

                            Rectangle {
                                id: dayCell
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 30
                                radius: 6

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
                                    font.pixelSize: 13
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

                                Rectangle {
                                    visible: dayCell.hasEvent || dayCell.isHoliday
                                    width: 5
                                    height: 5
                                    radius: 2.5
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    anchors.bottom: parent.bottom
                                    anchors.bottomMargin: 3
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
                                    onExited: dateTooltip.hideForDay(dayCell)
                                    onClicked: {
                                        dateTooltip.hideImmediately();
                                        root.selectedYear = dayCell.modelData.year;
                                        root.selectedMonth = dayCell.modelData.month;
                                        root.selectedDay = dayCell.modelData.day;
                                        if (!dayCell.modelData.inMonth) {
                                            root.viewYear = dayCell.modelData.year;
                                            root.viewMonth = dayCell.modelData.month;
                                        }
                                        reminderDrawer.userExpanded = false;
                                    }
                                    onDoubleClicked: {
                                        dateTooltip.hideImmediately();
                                        reminderDrawer.expandAndFocus();
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ---------------- 3. Expandable Reminder Prompt & List Drawer ----------------
        CalendarReminderDrawer {
            id: reminderDrawer
            Layout.fillWidth: true
            visible: !root.settingsOpen
            selectedDateKey: root.selectedDateKey
            selectedDateDisplay: root.selectedDateDisplay
            onClosePopupRequested: root.close()
        }

        // ---------------- 4. Calendar Settings Panel ----------------
        CalendarSettingsPanel {
            Layout.fillWidth: true
            visible: root.settingsOpen
            viewYear: root.viewYear
            nowDate: root.liveNow
            onCloseRequested: root.settingsOpen = false
        }
    }

    // ---------------- 5. Floating Day Hover Tooltip ----------------
    CalendarDayTooltip {
        id: dateTooltip
        settingsOpen: root.settingsOpen
        maxParentWidth: root.cardWidth
    }
}
