import QtQuick
import Quickshell
import "../theme"
import "../services"

// Shared floating bar tooltip adapted from Omarchy's showTooltip/hideTooltip warm-hover pattern.
PopupWindow {
    id: root

    property var barWindow: null
    property Item targetItem: null
    property string text: ""
    property bool shown: false

    anchor.window: barWindow
    anchor.rect.x: {
        if (!targetItem || !barWindow) return 0;
        var pt = targetItem.mapToItem(barWindow.contentItem, 0, 0);
        var center = pt.x + targetItem.width / 2;
        return Math.max(8, Math.min(barWindow.width - implicitWidth - 8, Math.round(center - implicitWidth / 2)));
    }
    anchor.rect.y: Metrics.barHeight + 6
    anchor.rect.width: 1
    anchor.rect.height: 1

    visible: shown && text !== "" && targetItem !== null && Popups.activePopout === null
    color: "transparent"

    implicitWidth: tooltipBg.implicitWidth
    implicitHeight: tooltipBg.implicitHeight

    Connections {
        target: Popups
        function onActivePopoutChanged() {
            if (Popups.activePopout !== null) {
                root.hideImmediately();
            }
        }
    }

    function show(target, tooltipText) {
        if (!target || !tooltipText || Popups.activePopout !== null) {
            hideImmediately();
            return;
        }
        warmTimer.stop();
        targetItem = target;
        text = tooltipText;
        if (shown || warmActive) {
            shown = true;
        } else {
            delayTimer.restart();
        }
    }

    function hide(target) {
        if (target && targetItem !== target) return;
        delayTimer.stop();
        if (shown) {
            warmActive = true;
            warmTimer.restart();
        }
        shown = false;
        targetItem = null;
    }

    function hideImmediately() {
        delayTimer.stop();
        warmTimer.stop();
        warmActive = false;
        shown = false;
        targetItem = null;
    }

    property bool warmActive: false

    Timer {
        id: delayTimer
        interval: 250
        onTriggered: if (root.targetItem && root.text !== "" && Popups.activePopout === null) root.shown = true
    }

    Timer {
        id: warmTimer
        interval: 300
        onTriggered: root.warmActive = false
    }

    Rectangle {
        id: tooltipBg
        implicitWidth: tooltipLabel.implicitWidth + 24
        implicitHeight: tooltipLabel.implicitHeight + 14
        color: Colors.alpha(Colors.bg, 0.95)
        border.width: 1
        border.color: Colors.alpha(Colors.accent, 0.5)
        radius: 10

        Text {
            id: tooltipLabel
            anchors.centerIn: parent
            text: root.text
            textFormat: Text.PlainText
            font.family: Metrics.fontMain
            font.pixelSize: 12
            font.weight: Font.DemiBold
            color: Colors.fg
        }
    }
}
