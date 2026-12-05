import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import Quickshell.Hyprland as QSH
import "../theme"
import "../services"

// Persistent Notification History Drawer toggled via Super+N or the Bar bell icon.
// Mirrors ScreenshotDrawer's edge-morphing Shape animation with a clean chronological feed,
// DND toggle, click-to-focus source app, per-item dismiss, Clear All, and keyboard navigation.
PanelWindow {
    id: root

    property int selectedIndex: 0
    property bool focusPrimed: false
    property double nowTick: Date.now()

    // Dimensions & ShellConfig-reactive placement/morph properties
    property int cardWidth: ShellConfig.notifDrawerWidth
    readonly property int maxCardHeight: Math.min(Math.max(260, root.height - 96), ShellConfig.notifDrawerHeight)
    readonly property int emptyCardHeight: 164
    readonly property int cardHeight: (Notifications.history.length === 0)
        ? emptyCardHeight
        : Math.min(maxCardHeight, Math.max(150, Math.ceil((notifList ? notifList.contentHeight : 0) + 92)))
    property int cardRadius: ShellConfig.popupRadius
    readonly property color drawerFillColor: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)

    readonly property string pos: ShellConfig.notifDrawerPosition // "bottom-left" | "bottom-center" | "bottom-right" | "top-center" | "left-center" | "right-center"
    readonly property bool isTop: pos === "top-center"
    readonly property bool isLeft: pos === "left-center"
    readonly property bool isRight: pos === "right-center"
    readonly property bool isBottom: !isTop && !isLeft && !isRight
    readonly property bool isHorizontalMorph: isLeft || isRight
    readonly property bool isMorph: ShellConfig.notifDrawerStyle === "morph"

    readonly property real frameTopY: (ShellConfig.barPosition === "top")
        ? (ShellConfig.frameFusesBar ? Metrics.barHeight : (ShellConfig.frameT + Metrics.reservedStrip))
        : ShellConfig.frameT
    readonly property real frameBottomY: (ShellConfig.barPosition === "bottom")
        ? (root.height - (ShellConfig.frameFusesBar ? Metrics.barHeight : (ShellConfig.frameT + Metrics.reservedStrip)))
        : (root.height - ShellConfig.frameT)
    readonly property real frameLeftX: (ShellConfig.barPosition === "left")
        ? (ShellConfig.frameFusesBar ? Metrics.barHeight : (ShellConfig.frameT + Metrics.reservedStrip))
        : ShellConfig.frameT
    readonly property real frameRightX: (ShellConfig.barPosition === "right")
        ? (root.width - (ShellConfig.frameFusesBar ? Metrics.barHeight : (ShellConfig.frameT + Metrics.reservedStrip)))
        : (root.width - ShellConfig.frameT)

    readonly property bool hasTopEdge: ShellConfig.screenFrame || ShellConfig.barPosition === "top"
    readonly property bool hasBottomEdge: ShellConfig.screenFrame || ShellConfig.barPosition === "bottom"
    readonly property bool hasLeftEdge: ShellConfig.screenFrame || ShellConfig.barPosition === "left"
    readonly property bool hasRightEdge: ShellConfig.screenFrame || ShellConfig.barPosition === "right"

    readonly property real dpr: {
        var m = QSH.Hyprland.monitorFor(root.screen) || QSH.Hyprland.focusedMonitor;
        if (m && m.scale > 0) return m.scale;
        return 1.0;
    }
    function snapPx(v) { return Math.round(v * dpr) / dpr; }

    property real animProg: 0.0
    property real overshoot: 1.06
    property var openCurve: [0.38, overshoot, 0.22, 1.0, 1.0, 1.0]
    property var closeCurve: [0.4, 0.0, 0.2, 1.0, 1.0, 1.0]
    property int openDuration: 550
    property int closeDuration: 340
    property real contentFadeStart: 0.20
    property real contentFadeEnd: 0.85

    readonly property real snappedCardWidth: snapPx(cardWidth)
    property real fullHeight: snapPx(Math.max(1, cardHeight))
    Behavior on fullHeight {
        enabled: Notifications.drawerOpen && root.animProg >= 0.95
        NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
    }

    property real originWidth: cardWidth * 0.42
    property real closeEndWidth: 56
    property real effectiveOriginWidth: Notifications.drawerOpen ? originWidth : closeEndWidth
    Behavior on effectiveOriginWidth { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    property real originHeight: Math.min(fullHeight * 0.42, 200)
    property real closeEndHeight: 56
    property real effectiveOriginHeight: Notifications.drawerOpen ? originHeight : closeEndHeight
    Behavior on effectiveOriginHeight { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    readonly property real currentWidth: {
        if (!isMorph) return snappedCardWidth;
        if (isHorizontalMorph) return Math.max(0, snappedCardWidth * animProg);
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var pw = Notifications.drawerOpen ? p : Math.pow(p, 1.65);
        var w = effectiveOriginWidth + (snappedCardWidth - effectiveOriginWidth) * pw;
        if (animProg > 1.0) {
            w = Math.min(snappedCardWidth + 12, snappedCardWidth + (snappedCardWidth - effectiveOriginWidth) * (animProg - 1.0) * 0.5);
        }
        return w;
    }
    readonly property real currentHeight: {
        if (!isMorph) return fullHeight;
        if (!isHorizontalMorph) return Math.max(0, fullHeight * animProg);
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var pw = Notifications.drawerOpen ? p : Math.pow(p, 1.65);
        var h = effectiveOriginHeight + (fullHeight - effectiveOriginHeight) * pw;
        if (animProg > 1.0) {
            h = Math.min(fullHeight + 12, fullHeight + (fullHeight - effectiveOriginHeight) * (animProg - 1.0) * 0.5);
        }
        return h;
    }
    readonly property real frameCornerClear: 16
    readonly property bool isCornerHugLeft: isBottom && pos === "bottom-left" && hasLeftEdge
    readonly property bool isCornerHugRight: isBottom && pos === "bottom-right" && hasRightEdge
    readonly property real cardX: {
        if (root.pos === "bottom-left") {
            return isCornerHugLeft ? snapPx(root.frameLeftX) : snapPx(root.frameLeftX + root.frameCornerClear);
        }
        if (root.pos === "bottom-right") {
            return isCornerHugRight ? snapPx(root.frameRightX - snappedCardWidth) : snapPx(root.frameRightX - snappedCardWidth - root.frameCornerClear);
        }
        return snapPx(root.frameLeftX + ((root.frameRightX - root.frameLeftX) - snappedCardWidth) / 2);
    }
    readonly property real cardY: snapPx(root.frameTopY + ((root.frameBottomY - root.frameTopY) - fullHeight) / 2)
    readonly property real currentX: {
        if (!isMorph) {
            if (isLeft) return root.frameLeftX + 16;
            if (isRight) return root.frameRightX - 16 - snappedCardWidth;
            if (isCornerHugLeft) return root.frameLeftX + 16;
            if (isCornerHugRight) return root.frameRightX - 16 - snappedCardWidth;
            return cardX;
        }
        if (isLeft || isCornerHugLeft) return root.frameLeftX;
        if (isRight || isCornerHugRight) return root.frameRightX - currentWidth;
        return (Math.abs(animProg - 1.0) < 0.0005) ? cardX : (cardX + (snappedCardWidth - currentWidth) / 2);
    }
    readonly property real currentY: {
        if (!isMorph) {
            if (isHorizontalMorph) return cardY;
            return root.isTop ? (root.frameTopY + 16) : (root.frameBottomY - 16 - fullHeight);
        }
        if (isHorizontalMorph) {
            return (Math.abs(animProg - 1.0) < 0.0005) ? cardY : (cardY + (fullHeight - currentHeight) / 2);
        }
        return root.isTop ? root.frameTopY : (root.frameBottomY - currentHeight);
    }

    readonly property real morphB: snapPx(Metrics.borderSize)
    readonly property real rawFilletR: Math.min(cardRadius, 12)
    readonly property real rawCornerR: cardRadius
    readonly property real morphScale: Math.max(0.0, Math.min(1.0, ((root.isHorizontalMorph ? cardRect.width : cardRect.height) - morphB) / Math.max(1.0, rawFilletR + rawCornerR)))
    readonly property real _morphCrossDim: root.isHorizontalMorph ? cardRect.height : cardRect.width
    readonly property real morphFilletR: Math.min(_morphCrossDim * 0.5, rawFilletR * morphScale)
    readonly property real morphCornerR: Math.max(0.0, Math.min(_morphCrossDim * 0.5 - morphFilletR, Math.min(_morphCrossDim * 0.5 - morphB, rawCornerR * morphScale)))

    readonly property real morphXl: cardRect.x + morphB / 2
    readonly property real morphXr: cardRect.x + cardRect.width - morphB / 2
    readonly property real morphYt: cardRect.y + morphB / 2
    readonly property real morphYb: cardRect.y + cardRect.height - morphB / 2
    readonly property real morphYcTop: root.hasTopEdge ? (root.frameTopY - morphB / 2) : (root.frameTopY + morphB / 2)
    readonly property real morphYc: root.hasBottomEdge ? (root.frameBottomY + morphB / 2) : (root.frameBottomY - morphB / 2)
    readonly property real morphXcLeft: root.hasLeftEdge ? (root.frameLeftX - morphB / 2) : (root.frameLeftX + morphB / 2)
    readonly property real morphXcRight: root.hasRightEdge ? (root.frameRightX + morphB / 2) : (root.frameRightX - morphB / 2)
    readonly property real fillTopY: root.hasTopEdge ? (root.frameTopY - morphB) : root.frameTopY
    readonly property real fillBottomY: root.hasBottomEdge ? (root.frameBottomY + morphB) : root.frameBottomY
    readonly property real fillLeftX: root.hasLeftEdge ? (root.frameLeftX - morphB) : root.frameLeftX
    readonly property real fillRightX: root.hasRightEdge ? (root.frameRightX + morphB) : root.frameRightX

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    function _resolveIcon(item) {
        if (!item) return "";
        var src = item.image !== "" ? item.image : item.appIcon;
        if (!src) return "";
        if (src.indexOf("://") !== -1) return src;
        if (src.indexOf("/") === 0) return _encodeFileUrl(src);
        return Quickshell.iconPath(src, true) || ("image://icon/" + src);
    }

    visible: Notifications.drawerOpen || root.animProg > 0.001 || (!root.isMorph && floatCardBg.opacity > 0.01)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-popup-notifications-drawer"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Notifications.drawerOpen
        ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
        : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    Timer {
        id: relativeTimeTicker
        interval: 30000
        repeat: true
        running: root.visible
        onTriggered: root.nowTick = Date.now()
    }

    NumberAnimation {
        id: morphAnim
        target: root
        property: "animProg"
        alwaysRunToEnd: false
    }

    function _clampSelection() {
        var len = Notifications.history.length;
        if (len === 0) {
            root.selectedIndex = 0;
        } else if (root.selectedIndex >= len) {
            root.selectedIndex = len - 1;
        }
    }

    function _syncDrawerOpen(isOpen) {
        if (isOpen) {
            root.nowTick = Date.now();
            root.selectedIndex = 0;
            if (notifList) notifList.contentY = 0;
            root.focusPrimed = false;
            focusPrimeTimer.restart();
            morphAnim.stop();
            morphAnim.duration = root.openDuration;
            morphAnim.easing.type = Easing.BezierSpline;
            morphAnim.easing.bezierCurve = root.openCurve;
            morphAnim.to = 1.0;
            morphAnim.start();
            Qt.callLater(function() {
                if (Notifications.drawerOpen) keyCatcher.forceActiveFocus();
            });
        } else {
            focusPrimeTimer.stop();
            root.focusPrimed = false;
            morphAnim.stop();
            morphAnim.duration = Math.max(100, Math.round(root.closeDuration * Math.min(1.0, root.animProg)));
            morphAnim.easing.type = Easing.BezierSpline;
            morphAnim.easing.bezierCurve = root.closeCurve;
            morphAnim.to = 0.0;
            morphAnim.start();
        }
    }

    Connections {
        target: Notifications
        function onDrawerOpenChanged() {
            root._syncDrawerOpen(Notifications.drawerOpen);
        }
        function onHistoryChanged() {
            root._clampSelection();
        }
    }

    Component.onCompleted: {
        if (Notifications.drawerOpen) {
            root._syncDrawerOpen(true);
        }
    }

    Timer {
        id: focusPrimeTimer
        interval: 75
        repeat: false
        onTriggered: if (Notifications.drawerOpen) root.focusPrimed = true
    }

    QSH.HyprlandFocusGrab {
        active: Notifications.drawerOpen && root.focusPrimed
        windows: [root]
        onCleared: Notifications.closeDrawer()
    }

    // Click outside drawer to close
    MouseArea {
        anchors.fill: parent
        enabled: Notifications.drawerOpen
        acceptedButtons: Qt.AllButtons
        onPressed: Notifications.closeDrawer()
    }

    // Edge Caelestia-style morph shape (supports bottom, top, left, and right screen edges)
    Item {
        id: morphShapeWrapper
        z: 1
        x: root.isLeft ? Math.max(0, root.fillLeftX) : 0
        y: root.isTop ? Math.max(0, root.fillTopY) : 0
        width: root.isLeft ? Math.max(0, parent.width - x) : (root.isRight ? Math.max(0, root.fillRightX) : parent.width)
        height: root.isTop ? Math.max(0, parent.height - y) : (root.isBottom ? Math.max(0, root.fillBottomY) : parent.height)
        clip: true
        opacity: Math.max(0.0, Math.min(1.0, (root.isHorizontalMorph ? cardRect.width : cardRect.height) / 14.0))
        visible: root.isMorph && (Notifications.drawerOpen || root.animProg > 0.001)

        Shape {
            id: morphShape
            visible: root.isBottom && !root.isCornerHugLeft && !root.isCornerHugRight
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            // FILL PATH: matches barFillColor and ShellConfig.barOpacity
            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: root.fillBottomY

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: root.fillBottomY
                }

                PathArc {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXl
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                    y: root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Clockwise
                }
            }

            // STROKE PATH: continuous border along fillets, sides, and top corners
            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: (root.morphFilletR > 0) ? root.morphYc : root.fillBottomY

                PathArc {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXr
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: (root.morphFilletR > 0) ? root.morphYc : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        // Bottom-left corner-hugging Shape (fuses into BOTH bottom rail and left rail)
        Shape {
            id: morphShapeBottomLeft
            visible: root.isCornerHugLeft
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: root.fillLeftX
                startY: root.fillBottomY

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: root.fillBottomY
                }

                PathArc {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYt
                }

                PathArc {
                    x: root.fillLeftX
                    y: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.fillLeftX; y: root.fillBottomY }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? root.morphXcLeft : root.fillLeftX
                startY: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYt
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXr
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: (root.morphFilletR > 0) ? root.morphYc : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        // Bottom-right corner-hugging Shape (fuses into BOTH bottom rail and right rail)
        Shape {
            id: morphShapeBottomRight
            visible: root.isCornerHugRight
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: root.fillBottomY

                PathLine { x: root.fillRightX; y: root.fillBottomY }

                PathLine {
                    x: root.fillRightX
                    y: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYt
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXl
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                    y: root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Clockwise
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: (root.morphFilletR > 0) ? root.morphYc : root.fillBottomY

                PathArc {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYt
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? root.morphXcRight : root.fillRightX
                    y: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        // Top-edge Shape when notifDrawerPosition === "top-center"
        Shape {
            id: morphShapeTop
            visible: root.isTop
            preferredRendererType: Shape.CurveRenderer
            x: 0
            y: -morphShapeWrapper.y
            width: parent.width
            height: parent.height

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: root.fillTopY

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: root.fillTopY
                }

                PathArc {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYcTop + root.morphFilletR) : root.fillTopY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr; y: root.morphYb - root.morphCornerR }

                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYb }

                PathArc {
                    x: root.morphXl
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYcTop + root.morphFilletR) : root.fillTopY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                    y: root.fillTopY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Counterclockwise
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? (root.morphXl - root.morphFilletR) : root.morphXl
                startY: (root.morphFilletR > 0) ? root.morphYcTop : root.fillTopY

                PathArc {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYcTop + root.morphFilletR) : root.fillTopY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl; y: root.morphYb - root.morphCornerR }

                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYb }

                PathArc {
                    x: root.morphXr
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYcTop + root.morphFilletR) : root.fillTopY
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: (root.morphFilletR > 0) ? root.morphYcTop : root.fillTopY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }
            }
        }

        // Left-edge Shape when notifDrawerPosition === "left-center"
        Shape {
            id: morphShapeLeft
            visible: root.isLeft
            preferredRendererType: Shape.CurveRenderer
            x: -morphShapeWrapper.x
            y: 0
            width: root.width
            height: root.height

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: root.fillLeftX
                startY: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt

                PathLine {
                    x: root.fillLeftX
                    y: (root.morphFilletR > 0) ? (root.morphYb + root.morphFilletR) : root.morphYb
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYb
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYb }

                PathArc {
                    x: root.morphXr
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYt
                }

                PathArc {
                    x: root.fillLeftX
                    y: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? root.morphXcLeft : root.fillLeftX
                startY: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYt
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXr
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr; y: root.morphYb - root.morphCornerR }

                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcLeft + root.morphFilletR) : root.fillLeftX
                    y: root.morphYb
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? root.morphXcLeft : root.fillLeftX
                    y: (root.morphFilletR > 0) ? (root.morphYb + root.morphFilletR) : root.morphYb
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        // Right-edge Shape when notifDrawerPosition === "right-center"
        Shape {
            id: morphShapeRight
            visible: root.isRight
            preferredRendererType: Shape.CurveRenderer
            x: 0
            y: 0
            width: root.width
            height: root.height

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.drawerFillColor

                startX: root.fillRightX
                startY: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt

                PathLine {
                    x: root.fillRightX
                    y: (root.morphFilletR > 0) ? (root.morphYb + root.morphFilletR) : root.morphYb
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYb
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYb }

                PathArc {
                    x: root.morphXl
                    y: root.morphYb - root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl; y: root.morphYt + root.morphCornerR }

                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYt
                }

                PathArc {
                    x: root.fillRightX
                    y: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt
                    radiusX: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletR > 0) ? root.morphXcRight : root.fillRightX
                startY: (root.morphFilletR > 0) ? (root.morphYt - root.morphFilletR) : root.morphYt

                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYt
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYt }

                PathArc {
                    x: root.morphXl
                    y: root.morphYt + root.morphCornerR
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl; y: root.morphYb - root.morphCornerR }

                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYb
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: (root.morphFilletR > 0) ? (root.morphXcRight - root.morphFilletR) : root.fillRightX
                    y: root.morphYb
                }

                PathArc {
                    x: (root.morphFilletR > 0) ? root.morphXcRight : root.fillRightX
                    y: (root.morphFilletR > 0) ? (root.morphYb + root.morphFilletR) : root.morphYb
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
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

        transform: Translate {
            x: (root.isMorph || !root.isHorizontalMorph) ? 0 : (Notifications.drawerOpen ? 0 : (root.isLeft ? -36 : 36))
            y: (root.isMorph || root.isHorizontalMorph) ? 0 : (Notifications.drawerOpen ? 0 : (root.isTop ? -36 : 36))
            Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }

        // Rounded background when notifDrawerStyle === "floating"
        Rectangle {
            id: floatCardBg
            anchors.fill: parent
            radius: root.cardRadius
            color: root.drawerFillColor
            border.width: Metrics.borderSize
            border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
            visible: !root.isMorph
            opacity: Notifications.drawerOpen ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        }

        // Block click-through to backdrop
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: keyCatcher
            anchors.fill: parent
            focus: true

            Keys.onPressed: function(event) {
                if (!Notifications.drawerOpen) return;

                if (event.key === Qt.Key_Escape) {
                    Notifications.closeDrawer();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_J) {
                    if (Notifications.history.length > 0) {
                        root.selectedIndex = Math.min(Notifications.history.length - 1, root.selectedIndex + 1);
                        notifList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up || event.key === Qt.Key_K) {
                    if (Notifications.history.length > 0) {
                        root.selectedIndex = Math.max(0, root.selectedIndex - 1);
                        notifList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.selectedIndex >= 0 && root.selectedIndex < Notifications.history.length) {
                        Notifications.activateHistoryItem(Notifications.history[root.selectedIndex]);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Delete || event.key === Qt.Key_Backspace) {
                    if (root.selectedIndex >= 0 && root.selectedIndex < Notifications.history.length) {
                        Notifications.removeHistoryItem(Notifications.history[root.selectedIndex].id);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_D) {
                    Notifications.toggleDnd();
                    event.accepted = true;
                } else if (event.key === Qt.Key_C) {
                    Notifications.clearHistory();
                    event.accepted = true;
                }
            }

            Item {
                id: contentClipper
                anchors.fill: parent
                clip: true
                opacity: root.isMorph
                    ? Math.max(0.0, Math.min(1.0, (root.animProg - root.contentFadeStart) / (root.contentFadeEnd - root.contentFadeStart)))
                    : (Notifications.drawerOpen ? 1.0 : 0.0)
                Behavior on opacity {
                    enabled: !root.isMorph
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Item {
                    id: cardContent
                    anchors.centerIn: parent
                    width: root.cardWidth
                    height: root.cardHeight
                    transform: Translate {
                        x: (root.isMorph && root.isHorizontalMorph)
                            ? ((root.isLeft ? -12 : 12) * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                        y: (root.isMorph && !root.isHorizontalMorph)
                            ? ((root.isTop ? -12 : 12) * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        // ---------------- Header ----------------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: Notifications.dnd ? "󰂛  Notifications" : "󰂚  Notifications"
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                                font.weight: Font.Bold
                                color: Colors.accent
                            }

                            Rectangle {
                                Layout.preferredWidth: countBadgeLbl.implicitWidth + 10
                                Layout.preferredHeight: 18
                                radius: 5
                                color: Colors.alpha(Colors.accent, 0.16)

                                Text {
                                    id: countBadgeLbl
                                    anchors.centerIn: parent
                                    text: String(Notifications.history.length)
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: Colors.accent
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Do Not Disturb Toggle
                            Item {
                                Layout.preferredWidth: dndRow.implicitWidth
                                Layout.preferredHeight: 24

                                RowLayout {
                                    id: dndRow
                                    anchors.centerIn: parent
                                    spacing: 6

                                    Text {
                                        text: "Do Not Disturb"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 10
                                        font.weight: Font.DemiBold
                                        color: Notifications.dnd
                                            ? Colors.warning
                                            : (dndMouse.containsMouse ? Colors.warning : Colors.fg)
                                        Behavior on color { ColorAnimation { duration: 120 } }
                                    }

                                    Rectangle {
                                        width: 32
                                        height: 18
                                        radius: 9
                                        color: Notifications.dnd ? Colors.warning : Colors.alpha(Colors.muted, 0.25)
                                        border.width: 1
                                        border.color: Notifications.dnd ? Colors.warning : Colors.alpha(Colors.muted, 0.35)

                                        Behavior on color { ColorAnimation { duration: 130 } }
                                        Behavior on border.color { ColorAnimation { duration: 130 } }

                                        Rectangle {
                                            width: 12
                                            height: 12
                                            radius: 6
                                            anchors.verticalCenter: parent.verticalCenter
                                            x: Notifications.dnd ? (parent.width - width - 3) : 3
                                            color: Notifications.dnd ? Colors.bg : Colors.fg

                                            Behavior on x { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                        }
                                    }
                                }

                                MouseArea {
                                    id: dndMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifications.toggleDnd()
                                }
                            }

                            // Clear All Button (trash icon)
                            Rectangle {
                                visible: Notifications.history.length > 0
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 6
                                color: clearMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.14)
                                border.width: 1
                                border.color: Colors.alpha(Colors.accent, 0.4)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: clearLbl
                                    anchors.centerIn: parent
                                    text: "󰃢"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    color: clearMouse.containsMouse ? Colors.bg : Colors.accent
                                }

                                MouseArea {
                                    id: clearMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Notifications.clearHistory()
                                }
                            }
                        }

                        // ---------------- Chronological Feed ----------------
                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            // Empty State
                            Column {
                                anchors.centerIn: parent
                                spacing: 6
                                visible: Notifications.history.length === 0

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: Notifications.dnd ? "󰂛" : "󰂚"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 30
                                    color: Colors.alpha(Colors.muted, 0.45)
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: "No recent notifications"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Colors.muted
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    visible: Notifications.dnd
                                    text: "Do Not Disturb is active"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    color: Colors.warning
                                }
                            }

                            ListView {
                                id: notifList
                                anchors.fill: parent
                                visible: Notifications.history.length > 0
                                model: Notifications.history
                                spacing: 8
                                topMargin: 2
                                bottomMargin: 2
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds

                                delegate: Rectangle {
                                    id: notifCard
                                    required property var modelData
                                    required property int index

                                    readonly property bool isSelected: root.selectedIndex === index
                                    readonly property bool isHovered: cardHover.hovered
                                    readonly property bool isCritical: modelData && modelData.urgencyKey === "critical"
                                    readonly property string resolvedIcon: root._resolveIcon(modelData)

                                    width: notifList.width
                                    height: Math.max(54, cardRow.implicitHeight + 20)
                                    radius: 8
                                    color: isCritical
                                        ? Colors.alpha(Colors.critical, isHovered || isSelected ? 0.16 : 0.10)
                                        : (isHovered || isSelected ? Colors.alpha(Colors.surface, 0.95) : Colors.alpha(Colors.surface, 0.65))
                                    border.width: 1
                                    border.color: isCritical
                                        ? Colors.alpha(Colors.critical, isHovered || isSelected ? 0.85 : 0.45)
                                        : (isSelected ? Colors.accent : (isHovered ? Colors.alpha(Colors.accent, 0.55) : Colors.alpha(Colors.border, 0.45)))

                                    Behavior on color { ColorAnimation { duration: 110 } }
                                    Behavior on border.color { ColorAnimation { duration: 110 } }

                                    HoverHandler {
                                        id: cardHover
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            root.selectedIndex = notifCard.index;
                                            Notifications.activateHistoryItem(notifCard.modelData);
                                        }
                                    }

                                    RowLayout {
                                        id: cardRow
                                        anchors.left: parent.left
                                        anchors.right: parent.right
                                        anchors.top: parent.top
                                        anchors.margins: 10
                                        anchors.leftMargin: 12
                                        anchors.rightMargin: 10
                                        spacing: 10

                                        // Optional App Icon / Image
                                        Item {
                                            visible: notifCard.resolvedIcon !== ""
                                            Layout.preferredWidth: 36
                                            Layout.preferredHeight: 36
                                            Layout.alignment: Qt.AlignTop

                                            ClippingRectangle {
                                                anchors.fill: parent
                                                radius: Math.min(6, ShellConfig.notifRadius)
                                                color: Metrics.popupSurface

                                                Image {
                                                    anchors.fill: parent
                                                    source: notifCard.resolvedIcon
                                                    fillMode: Image.PreserveAspectCrop
                                                    asynchronous: true
                                                    smooth: true
                                                }
                                            }
                                        }

                                        ColumnLayout {
                                            Layout.fillWidth: true
                                            Layout.alignment: Qt.AlignVCenter
                                            spacing: 3

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: (notifCard.modelData && notifCard.modelData.summary !== "")
                                                        ? notifCard.modelData.summary
                                                        : ((notifCard.modelData && notifCard.modelData.appName !== "") ? notifCard.modelData.appName : "Notification")
                                                    textFormat: Text.PlainText
                                                    font.family: Metrics.fontMain
                                                    font.pixelSize: 12
                                                    font.weight: Font.Bold
                                                    color: notifCard.isCritical ? Colors.critical : Colors.fg
                                                    wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                    maximumLineCount: 2
                                                    elide: Text.ElideRight
                                                }

                                                Text {
                                                    visible: Boolean(notifCard.modelData && notifCard.modelData.appName !== "" && notifCard.modelData.summary !== "" && notifCard.modelData.appName !== notifCard.modelData.summary)
                                                    text: notifCard.modelData ? notifCard.modelData.appName : ""
                                                    textFormat: Text.PlainText
                                                    font.family: Metrics.fontMain
                                                    font.pixelSize: 10
                                                    color: Colors.alpha(Colors.muted, 0.72)
                                                }

                                                Text {
                                                    visible: text !== ""
                                                    text: notifCard.modelData ? Notifications.formatRelativeTime(notifCard.modelData.timestampMs, root.nowTick) : ""
                                                    textFormat: Text.PlainText
                                                    font.family: Metrics.fontMain
                                                    font.pixelSize: 10
                                                    color: Colors.alpha(Colors.muted, 0.72)
                                                }
                                            }

                                            Text {
                                                visible: Boolean(notifCard.modelData && notifCard.modelData.body !== "")
                                                Layout.fillWidth: true
                                                text: notifCard.modelData ? notifCard.modelData.body : ""
                                                textFormat: Text.StyledText
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 11
                                                color: Colors.muted
                                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                maximumLineCount: 3
                                                elide: Text.ElideRight
                                                lineHeight: 1.2
                                            }
                                        }

                                        // Per-item Dismiss Button
                                        Rectangle {
                                            Layout.preferredWidth: 22
                                            Layout.preferredHeight: 22
                                            Layout.alignment: Qt.AlignTop
                                            radius: 5
                                            opacity: (notifCard.isHovered || notifCard.isSelected || dismissBtnMouse.containsMouse) ? 1.0 : 0.0
                                            color: dismissBtnMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.muted, 0.14)

                                            Behavior on opacity { NumberAnimation { duration: 110 } }
                                            Behavior on color { ColorAnimation { duration: 110 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "×"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 13
                                                font.weight: Font.Bold
                                                color: dismissBtnMouse.containsMouse ? Colors.bg : Colors.muted
                                            }

                                            MouseArea {
                                                id: dismissBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Notifications.removeHistoryItem(notifCard.modelData.id)
                                            }
                                        }
                                    }
                                }
                            }

                            // Soft top scroll fade (when scrolled down)
                            Rectangle {
                                z: 5
                                anchors.top: parent.top
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 18
                                visible: Notifications.history.length > 0
                                opacity: notifList.contentY > 2 ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 140 } }

                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: root.drawerFillColor }
                                    GradientStop { position: 1.0; color: "transparent" }
                                }
                            }

                            // Soft bottom scroll fade (when more notifications lie below)
                            Rectangle {
                                z: 5
                                anchors.bottom: parent.bottom
                                anchors.left: parent.left
                                anchors.right: parent.right
                                height: 22
                                visible: Notifications.history.length > 0
                                opacity: (!notifList.atYEnd && notifList.contentHeight > notifList.height + 2) ? 1.0 : 0.0
                                Behavior on opacity { NumberAnimation { duration: 140 } }

                                gradient: Gradient {
                                    GradientStop { position: 0.0; color: "transparent" }
                                    GradientStop { position: 1.0; color: root.drawerFillColor }
                                }
                            }
                        }

                        // ---------------- Footer Hints ----------------
                        Text {
                            Layout.fillWidth: true
                            text: "↑↓ Navigate · Del Dismiss · C Clear · D DND · Esc Close"
                            font.family: Metrics.fontMain
                            font.pixelSize: 10
                            color: Colors.alpha(Colors.muted, 0.72)
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
