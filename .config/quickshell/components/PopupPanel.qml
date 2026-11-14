import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland as QSH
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
    property bool leftAligned: false
    property real leftMargin: 14
    property bool rightAligned: false
    property real rightMargin: 14
    property int cardWidth: 348
    property int cardHeight: 220
    property int cardRadius: Metrics.radius
    property int cardPadding: 12
    property int topOffset: Metrics.reservedStrip + 8 // 54px matching Hyprland popup placement

    // Morph animation properties (Caelestia-style "grow out of bar")
    property bool morphEnabled: false
    property bool fuseWithBar: true
    property bool fillets: true
    property bool filletLeft: fillets
    property bool filletRight: fillets
    property bool bridge: true
    property real animProg: 0.0
    property real contentFadeStart: 0.20
    property real contentFadeEnd: 0.85

    readonly property real dpr: {
        var m = QSH.Hyprland.monitorFor(root.screen) || QSH.Hyprland.focusedMonitor;
        if (m && m.scale > 0) return m.scale;
        if (root.devicePixelRatio > 1.0) return root.devicePixelRatio;
        if (barWindow && barWindow.devicePixelRatio > 1.0) return barWindow.devicePixelRatio;
        if (root.screen && root.screen.devicePixelRatio > 1.0) return root.screen.devicePixelRatio;
        return 1.25;
    }
    function snapPx(v) { return Math.round(v * dpr) / dpr; }

    readonly property real barLeftX: snapPx(Metrics.barMargins.left)
    readonly property real barWidth: snapPx(((root.width > 0) ? root.width : 1536) - Metrics.barMargins.left - Metrics.barMargins.right)
    readonly property real barRightX: barLeftX + barWidth
    readonly property real barTopY: snapPx(Metrics.barMargins.top)
    readonly property real barActualHeight: Math.ceil(Metrics.barHeight * dpr) / dpr
    readonly property real barBottomY: barTopY + barActualHeight
    readonly property real effectiveTopOffset: (morphEnabled && fuseWithBar) ? barBottomY : topOffset
    readonly property real snappedCardWidth: snapPx(cardWidth)
    readonly property real fullHeight: snapPx(Math.max(1, effectiveTopOffset - barBottomY + cardHeight))

    property real originWidth: cardWidth * 0.5
    property real closeEndWidth: Math.min((anchorItem && anchorItem.width > 0) ? anchorItem.width * 0.5 : 48, 56)
    property real effectiveOriginWidth: root.open ? originWidth : closeEndWidth
    Behavior on effectiveOriginWidth { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    readonly property real currentWidth: {
        if (!morphEnabled) return snappedCardWidth;
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var pw = root.open ? p : Math.pow(p, 1.65);
        var w = effectiveOriginWidth + (snappedCardWidth - effectiveOriginWidth) * pw;
        if (animProg > 1.0) {
            w = Math.min(snappedCardWidth + 12, snappedCardWidth + (snappedCardWidth - effectiveOriginWidth) * (animProg - 1.0) * 0.5);
        }
        return w;
    }
    readonly property real currentHeight: morphEnabled ? Math.max(0, fullHeight * animProg) : cardHeight

    property real liveAnchorX: 0
    function updateAnchorX() {
        if (!anchorItem || !barWindow) {
            liveAnchorX = 0;
            return;
        }
        var mapped = anchorItem.mapToItem(barWindow.contentItem, 0, 0);
        liveAnchorX = barLeftX + mapped.x + anchorItem.width / 2;
    }

    readonly property real currentX: {
        if (!morphEnabled) return cardX;
        if (leftAligned && !(fillets && filletLeft)) return cardX;
        if (rightAligned && !(fillets && filletRight)) return cardX + snappedCardWidth - currentWidth;
        return (Math.abs(animProg - 1.0) < 0.0005) ? cardX : (cardX + (snappedCardWidth - currentWidth) / 2);
    }
    readonly property real currentY: (morphEnabled && fuseWithBar) ? barBottomY : topOffset

    readonly property real morphB: snapPx(Metrics.borderSize)
    readonly property real rawFilletR: Math.min(cardRadius, 12)
    readonly property real rawCornerR: cardRadius

    // Ends of the bar's flat bottom edge
    readonly property real flatLeftX: barLeftX + Metrics.radius
    readonly property real flatRightX: barRightX - Metrics.radius

    // Safe bounds for cardX based on static fillet radius
    readonly property real minSafeX: flatLeftX + rawFilletR
    readonly property real maxSafeX: {
        var maxX = flatRightX - rawFilletR - snappedCardWidth;
        return (maxX < minSafeX) ? minSafeX : maxX;
    }

    readonly property real morphScale: Math.max(0.0, Math.min(1.0, (cardRect.height - morphB) / Math.max(1.0, rawFilletR + rawCornerR)))
    readonly property real morphFilletR: fillets ? Math.min(cardRect.width * 0.5, rawFilletR * morphScale) : 0
    readonly property real morphCornerR: Math.max(0.0, Math.min(cardRect.width * 0.5 - morphFilletR, Math.min(cardRect.width * 0.5 - morphB, rawCornerR * morphScale)))

    readonly property real morphYc: barBottomY - morphB / 2
    readonly property real morphXl: cardRect.x + morphB / 2
    readonly property real morphXr: cardRect.x + cardRect.width - morphB / 2
    readonly property real morphYb: cardRect.y + cardRect.height - morphB / 2
    readonly property real fillTopY: bridge ? (barBottomY - morphB) : morphYc

    readonly property real morphFilletLeftR: (fillets && filletLeft) ? Math.min(morphFilletR, Math.max(0, morphXl - flatLeftX)) : 0
    readonly property real morphFilletRightR: (fillets && filletRight) ? Math.min(morphFilletR, Math.max(0, flatRightX - morphXr)) : 0

    property real overshoot: 1.21
    property var openCurve: [0.38, overshoot, 0.22, 1.0, 1.0, 1.0]
    property var closeCurve: [0.4, 0.0, 0.2, 1.0, 1.0, 1.0]
    property int openDuration: 450
    property int closeDuration: 240

    readonly property bool shouldBeVisible: morphEnabled ? (open || animProg > 0.001) : open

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

    NumberAnimation {
        id: morphAnim
        target: root
        property: "animProg"
        alwaysRunToEnd: false
    }

    onOpenChanged: {
        if (open) {
            root.updateAnchorX();
            focusPrimed = false;
            focusPrimeTimer.restart();
            Popups.requestPopout(root, panelName);
            if (morphEnabled) {
                morphAnim.stop();
                morphAnim.duration = root.openDuration;
                morphAnim.easing.type = Easing.BezierSpline;
                morphAnim.easing.bezierCurve = root.openCurve;
                morphAnim.to = 1.0;
                morphAnim.start();
            } else {
                animProg = 1.0;
            }
            Qt.callLater(function() {
                if (root.open) keyCatcher.forceActiveFocus();
            });
        } else {
            focusPrimeTimer.stop();
            focusPrimed = false;
            Popups.releasePopout(root);
            if (morphEnabled) {
                morphAnim.stop();
                morphAnim.duration = Math.max(100, Math.round(root.closeDuration * Math.min(1.0, root.animProg)));
                morphAnim.easing.type = Easing.BezierSpline;
                morphAnim.easing.bezierCurve = root.closeCurve;
                morphAnim.to = 0.0;
                morphAnim.start();
            } else {
                animProg = 0.0;
            }
        }
    }

    Timer {
        id: focusPrimeTimer
        interval: 75
        repeat: false
        onTriggered: if (root.open) root.focusPrimed = true
    }

    screen: barWindow ? barWindow.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)
    visible: shouldBeVisible
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-popup-" + panelName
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

    mask: Region {
        x: 0
        y: (root.morphEnabled && root.fuseWithBar) ? (root.fillTopY - 1) : Metrics.reservedStrip
        width: root.width
        height: Math.max(0, root.height - y)
    }

    QSH.HyprlandFocusGrab {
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

    Connections {
        target: root.anchorItem ? root.anchorItem : null
        function onXChanged() { root.updateAnchorX(); }
        function onWidthChanged() { root.updateAnchorX(); }
    }

    readonly property real cardX: {
        var sw = (root.width > 0) ? root.width : 1536;
        var minMargin = barLeftX;
        var minX = (fuseWithBar && fillets && filletLeft) ? minSafeX : minMargin;
        var maxX = (fuseWithBar && fillets && filletRight) ? maxSafeX : (barRightX - snappedCardWidth);

        if (leftAligned) {
            if (!(fillets && filletLeft)) return barLeftX;
            var lm = (leftMargin > 0) ? snapPx(leftMargin) : barLeftX;
            return snapPx(Math.max(minX, Math.min(maxX, lm)));
        }
        if (rightAligned) {
            if (!(fillets && filletRight)) return barRightX - snappedCardWidth;
            var rm = (rightMargin > 0) ? snapPx(rightMargin) : (sw - barRightX);
            return snapPx(Math.max(minX, Math.min(maxX, sw - rm - snappedCardWidth)));
        }
        if (centerOnBar || !anchorItem || !barWindow) {
            return snapPx(Math.max(minX, Math.min(maxX, (sw - snappedCardWidth) / 2)));
        }
        var ax = liveAnchorX;
        if (ax <= 0) {
            var mapped = anchorItem.mapToItem(barWindow.contentItem, 0, 0);
            ax = barLeftX + mapped.x + anchorItem.width / 2;
        }
        if (ax <= 0) {
            return snapPx(Math.max(minX, Math.min(maxX, (sw - snappedCardWidth) / 2)));
        }
        var desiredX = ax - snappedCardWidth / 2;
        return snapPx(Math.max(minX, Math.min(maxX, desiredX)));
    }

    // Wrapper Item with clip: true prevents any painting above fillTopY
    Item {
        id: morphShapeWrapper
        z: 1
        x: 0
        y: root.fillTopY
        width: parent.width
        height: Math.max(0, parent.height - y)
        clip: true
        opacity: Math.max(0.0, Math.min(1.0, cardRect.height / 14.0))
        visible: (root.morphEnabled && root.fuseWithBar) && (root.open || root.animProg > 0.001)

        Shape {
            id: morphShape
            preferredRendererType: Shape.CurveRenderer
            x: 0
            y: -morphShapeWrapper.y
            width: parent.width
            height: parent.height

            // FILL PATH: opaque Colors.bg covers the bar border strip and fills the card
            ShapePath {
                strokeColor: "transparent"
                fillColor: Colors.bg

                startX: (root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl
                startY: root.fillTopY

                PathLine {
                    x: (root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr
                    y: root.fillTopY
                }

                // Concave right fillet: from (xr + r, fillTopY) to (xr, yc + r)
                PathArc {
                    x: root.morphXr
                    y: (root.morphFilletRightR > 0) ? (root.morphYc + root.morphFilletRightR) : root.fillTopY
                    radiusX: (root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (root.morphFilletRightR > 0) ? (root.morphFilletRightR + root.morphB * 0.5) : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr; y: root.morphYb - root.morphCornerR }

                // Convex bottom-right corner: to (xr - R, yb) [center (xr - R, yb - R)]
                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYb }

                // Convex bottom-left corner: to (xl, yb - R) [center (xl, yb - R)]
                PathArc {
                    x: root.morphXl
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.morphXl
                    y: (root.morphFilletLeftR > 0) ? (root.morphYc + root.morphFilletLeftR) : root.fillTopY
                }

                // Concave left fillet: from (xl, yc + r) to (xl - r, fillTopY)
                PathArc {
                    x: (root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl
                    y: root.fillTopY
                    radiusX: (root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (root.morphFilletLeftR > 0) ? (root.morphFilletLeftR + root.morphB * 0.5) : 0
                    direction: PathArc.Counterclockwise
                }
            }

            // STROKE PATH: continuous border matching the bar border color
            ShapePath {
                fillColor: "transparent"
                strokeColor: Colors.border
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl
                startY: (root.morphFilletLeftR > 0) ? root.morphYc : root.fillTopY

                // Concave left fillet: to (xl, yc + r)
                PathArc {
                    x: root.morphXl
                    y: (root.morphFilletLeftR > 0) ? (root.morphYc + root.morphFilletLeftR) : root.fillTopY
                    radiusX: (root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl; y: root.morphYb - root.morphCornerR }

                // Convex bottom-left corner: to (xl + R, yb)
                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYb }

                // Convex bottom-right corner: to (xr, yb - R)
                PathArc {
                    x: root.morphXr
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.morphXr
                    y: (root.morphFilletRightR > 0) ? (root.morphYc + root.morphFilletRightR) : root.fillTopY
                }

                // Concave right fillet: to (xr + r, yc)
                PathArc {
                    x: (root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr
                    y: (root.morphFilletRightR > 0) ? root.morphYc : root.fillTopY
                    radiusX: (root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    direction: PathArc.Clockwise
                }
            }
        }
    }

    Item {
        id: cardRect
        z: 2
        x: root.currentX
        y: root.currentY
        width: root.currentWidth
        height: root.currentHeight

        Rectangle {
            id: cardBg
            anchors.fill: parent
            radius: root.cardRadius
            color: Colors.bg
            border.width: Metrics.borderSize
            border.color: Colors.border
            visible: !(root.morphEnabled && root.fuseWithBar)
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
                    if (Boolean(root.settingsOpen)) {
                        root.settingsOpen = false;
                        event.accepted = true;
                        return;
                    }
                    root.close();
                    event.accepted = true;
                }
            }

            Item {
                id: contentClipper
                anchors.fill: parent
                clip: true
                opacity: root.morphEnabled
                    ? Math.max(0.0, Math.min(1.0, (root.animProg - root.contentFadeStart) / (root.contentFadeEnd - root.contentFadeStart)))
                    : 1.0

                Item {
                    id: cardContent
                    anchors.top: parent.top
                    anchors.topMargin: root.cardPadding
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.cardWidth - 2 * root.cardPadding
                    height: root.cardHeight - 2 * root.cardPadding
                    transform: Translate {
                        y: root.morphEnabled
                            ? (-12 * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                    }
                }
            }
        }
    }
}
