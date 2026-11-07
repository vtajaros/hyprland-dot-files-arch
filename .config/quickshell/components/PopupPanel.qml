import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../theme"
import "../services"

// Layer-shell popup card adapted from Omarchy's KeyboardPanel.qml.
// Provides:
// - One-popup-at-a-time coordination via Popups.requestPopout / releasePopout
// - 75ms WlrKeyboardFocus.Exclusive prime -> WlrKeyboardFocus.OnDemand for immediate Escape key focus
// - Outside-click dismissal (with top bar strip pass-through) + HyprlandFocusGrab
// - Automatic dismissal on workspace switch
PanelWindow {
    id: root

    property Item anchorItem: null
    property var barWindow: anchorItem ? anchorItem.QsWindow.window : null
    property string panelName: "popup"
    property bool open: false
    property bool centerOnBar: false
    property bool rightAligned: false
    property int rightMargin: Metrics.barMargins.right
    property int cardWidth: 348
    property int cardHeight: 220
    property int cardRadius: Metrics.radius
    property int cardPadding: 12
    property int topOffset: Metrics.reservedStrip + 8 // 54px matching Hyprland popup placement

    property bool focusPrimed: false
    default property alias contentItem: cardContent.data

    Component.onCompleted: {
        if (panelName) {
            Popups.registerPanel(panelName, root);
        }
    }

    Component.onDestruction: {
        if (panelName) {
            Popups.unregisterPanel(panelName, root);
        }
    }

    function show() {
        open = true;
    }

    function close() {
        open = false;
    }

    function closeForPopoutSwitch() {
        open = false;
    }

    function toggle() {
        open = !open;
    }

    onOpenChanged: {
        if (open) {
            focusPrimed = false;
            focusPrimeTimer.restart();
            Popups.requestPopout(root, panelName);
            Qt.callLater(function() {
                if (root.open) keyCatcher.forceActiveFocus();
            });
        } else {
            focusPrimeTimer.stop();
            focusPrimed = false;
            Popups.releasePopout(root);
        }
    }

    Timer {
        id: focusPrimeTimer
        interval: 75
        onTriggered: if (root.open) root.focusPrimed = true
    }

    screen: barWindow ? barWindow.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: open || cardRect.opacity > 0
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-" + panelName
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open
        ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
        : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    // Subtract the top bar strip so clicking another bar icon passes straight through to the bar
    mask: Region {
        x: 0
        y: Metrics.reservedStrip
        width: root.width
        height: Math.max(0, root.height - Metrics.reservedStrip)
    }

    HyprlandFocusGrab {
        active: root.open
        windows: root.barWindow ? [root, root.barWindow] : [root]
        onCleared: root.close()
    }

    // Outside-click backdrop catcher
    MouseArea {
        anchors.fill: parent
        enabled: root.open
        acceptedButtons: Qt.AllButtons
        onPressed: root.close()
    }

    readonly property real cardX: {
        var sw = width > 0 ? width : 1536;
        if (rightAligned) {
            return Math.max(Metrics.barMargins.left, sw - rightMargin - cardWidth);
        }
        if (centerOnBar || !anchorItem || !barWindow) {
            return Math.round((sw - cardWidth) / 2);
        }
        var mapped = anchorItem.mapToItem(barWindow.contentItem, 0, 0);
        var anchorCenterX = Metrics.barMargins.left + mapped.x + anchorItem.width / 2;
        var desiredX = Math.round(anchorCenterX - cardWidth / 2);
        var minX = Metrics.barMargins.left;
        var maxX = sw - Metrics.barMargins.right - cardWidth;
        return Math.max(minX, Math.min(maxX, desiredX));
    }

    Rectangle {
        id: cardRect
        x: root.cardX
        y: root.topOffset
        width: root.cardWidth
        height: root.cardHeight
        radius: root.cardRadius
        color: Colors.bg
        border.width: Metrics.borderSize
        border.color: Colors.alpha(Colors.accent, 0.6)
        opacity: root.open ? 1.0 : 0.0

        Behavior on opacity {
            NumberAnimation { duration: 150; easing.type: Easing.OutCubic }
        }

        // Prevent clicks inside the card from reaching the dismissal MouseArea
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: keyCatcher
            anchors.fill: parent
            focus: true
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    root.close();
                    event.accepted = true;
                }
            }

            Item {
                id: cardContent
                anchors.fill: parent
                anchors.margins: root.cardPadding
            }
        }
    }
}
