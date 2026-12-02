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
        if (ShellConfig.barPosition === "left") {
            var bxL = barWindow ? barWindow.barStripX : Metrics.barMargins.left;
            return bxL + Metrics.barHeight + 6;
        }
        if (ShellConfig.barPosition === "right") {
            var bxR = barWindow ? barWindow.barStripX : ((barWindow ? barWindow.width : 1536) - Metrics.barMargins.right - Metrics.barHeight);
            return bxR - implicitWidth - 6;
        }
        if (!targetItem || !barWindow) return 0;
        var pt = targetItem.mapToItem(barWindow.contentItem, 0, 0);
        var center = pt.x + targetItem.width / 2;
        return Math.max(8, Math.min(barWindow.width - implicitWidth - 8, Math.round(center - implicitWidth / 2)));
    }
    anchor.rect.y: {
        if (ShellConfig.isVertical) {
            if (!targetItem || !barWindow) return 0;
            var pt = targetItem.mapToItem(barWindow.contentItem, 0, 0);
            var center = pt.y + targetItem.height / 2;
            return Math.max(8, Math.min(barWindow.height - implicitHeight - 8, Math.round(center - implicitHeight / 2)));
        }
        if (ShellConfig.barPosition === "bottom") {
            var byB = barWindow ? barWindow.barStripY : ((barWindow ? barWindow.height : 960) - Metrics.barMargins.bottom - Metrics.barHeight);
            return byB - implicitHeight - 6;
        }
        var byT = barWindow ? barWindow.barStripY : Metrics.barMargins.top;
        return byT + Metrics.barHeight + 6;
    }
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
        color: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
        border.width: Metrics.borderSize > 0 ? 1 : 0
        border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
        radius: ShellConfig.popupRadius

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
