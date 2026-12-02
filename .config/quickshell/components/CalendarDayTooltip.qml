import QtQuick
import QtQuick.Layouts
import "../theme"
import "../services"

// Floating hover tooltip revealing holidays and reminders for a hovered calendar cell.
Item {
    id: root

    property bool settingsOpen: false
    property real maxParentWidth: 410

    z: 100
    visible: opacity > 0
    opacity: shown ? 1.0 : 0.0
    Behavior on opacity { NumberAnimation { duration: 120 } }

    property bool shown: false
    property Item currentTarget: null
    property var tooltipData: null
    property bool warmActive: false
    property real targetCenterX: 0
    property real targetTopY: 0
    property real targetBottomY: 0

    implicitWidth: Math.max(176, Math.min(290, tooltipInnerCol.implicitWidth + 20))
    implicitHeight: tooltipInnerCol.implicitHeight + 16
    width: implicitWidth
    height: implicitHeight
    x: Math.max(8, Math.min((parent ? parent.width : root.maxParentWidth) - implicitWidth - 8, Math.round(targetCenterX - implicitWidth / 2)))
    y: (targetTopY > implicitHeight + 10) ? Math.round(targetTopY - implicitHeight - 6) : Math.round(targetBottomY + 6)

    function _getDayHoverData(year, month0, day, dateKey) {
        var rawReminders = Reminders.getReminders(dateKey);
        var holidayList = Holidays.getHolidays(dateKey);

        var holidays = [];
        var reminders = [];

        for (var h = 0; h < holidayList.length; h++) {
            var hName = holidayList[h];
            if (holidays.indexOf(hName) === -1) {
                holidays.push(hName);
            }
        }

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
        return {
            dateLabel: Qt.formatDate(dateObj, "ddd, MMM dd"),
            holidays: holidays,
            reminders: reminders
        };
    }

    Timer {
        id: tooltipDelayTimer
        interval: 160
        onTriggered: {
            if (root.currentTarget) {
                root.shown = true;
            }
        }
    }

    Timer {
        id: tooltipWarmTimer
        interval: 300
        onTriggered: root.warmActive = false
    }

    function showForDay(target, modelData) {
        if (root.settingsOpen) return;
        var data = _getDayHoverData(modelData.year, modelData.month, modelData.day, modelData.dateKey);
        if (!data) {
            hideImmediately();
            return;
        }
        tooltipDelayTimer.stop();
        tooltipWarmTimer.stop();
        currentTarget = target;
        tooltipData = data;

        var pt = target.mapToItem(root.parent, 0, 0);
        targetCenterX = pt.x + target.width / 2;
        targetTopY = pt.y;
        targetBottomY = pt.y + target.height;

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
        anchors.fill: parent
        radius: Math.min(8, ShellConfig.popupRadius)
        color: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
        border.width: Metrics.borderSize > 0 ? 1 : 0
        border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"

        ColumnLayout {
            id: tooltipInnerCol
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: 9
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "\uDB80\uDCED"
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Colors.accent
                }

                Text {
                    Layout.fillWidth: true
                    text: root.tooltipData ? root.tooltipData.dateLabel : ""
                    textFormat: Text.PlainText
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.Bold
                    color: Colors.accent
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Colors.alpha(Colors.accent, 0.25)
            }

            Repeater {
                model: (root.tooltipData && root.tooltipData.holidays) ? root.tooltipData.holidays : []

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
                            font.pixelSize: 11
                            color: Colors.warning
                        }

                        Text {
                            id: hRowText
                            Layout.fillWidth: true
                            text: hRow.modelData
                            textFormat: Text.PlainText
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Colors.warning
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }

            Repeater {
                model: (root.tooltipData && root.tooltipData.reminders) ? root.tooltipData.reminders : []

                Rectangle {
                    id: rRow
                    required property string modelData
                    Layout.fillWidth: true
                    implicitHeight: Math.max(22, rRowText.implicitHeight + 6)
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
                            textFormat: Text.PlainText
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            color: Colors.fg
                            wrapMode: Text.Wrap
                        }
                    }
                }
            }
        }
    }
}
