import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland as QSH
import "../theme"
import "../services"

// Fullscreen-overlay popup card embedded inside the Bar window.
// Provides:
// - One-popup-at-a-time coordination via Popups.requestPopout / releasePopout
// - Caelestia-style fused morph animation or detached floating card
// - Automatic dismissal on workspace switch and Escape key handling
Item {
    id: root

    property Item anchorItem: null
    property var barWindow: anchorItem ? anchorItem.QsWindow.window : null
    property Item fillHost: null
    property Item strokeHost: null
    property bool fillLayerMode: false
    property string panelName: "popup"
    property bool open: false
    property bool settingsOpen: false
    property bool centerOnBar: false
    property bool leftAligned: false
    property real leftMargin: 14
    property bool rightAligned: false
    property real rightMargin: 14
    property int cardWidth: 348
    property int cardHeight: 220
    property int cardRadius: ShellConfig.popupRadius
    property int cardPadding: 12
    property int topOffset: Metrics.reservedStrip + 8 // 54px matching Hyprland popup placement

    // Morph animation properties (Caelestia-style "grow out of bar")
    property bool morphEnabled: false
    property bool fuseWithBar: true
    readonly property bool isVerticalBar: ShellConfig.isVertical
    readonly property bool isBottomBar: ShellConfig.barPosition === "bottom"
    readonly property bool isLeftBar: ShellConfig.barPosition === "left"
    readonly property bool isRightBar: ShellConfig.barPosition === "right"
    readonly property bool effectiveFuse: root.fuseWithBar && ShellConfig.effectivePopupFuse
    readonly property bool isFlushBar: ShellConfig.barStyle === "flush"
    readonly property int barConcaveR: (isFlushBar && ShellConfig.barConcaveCorners) ? Math.max(0, Math.min(24, ShellConfig.barRadius)) : 0
    readonly property bool dockFlushLeft: !isVerticalBar && effectiveFuse && isFlushBar && leftAligned
    readonly property bool dockFlushRight: !isVerticalBar && effectiveFuse && isFlushBar && rightAligned
    readonly property color popupFillColor: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
    readonly property color shapeFillColor: (fillLayerMode && barWindow && barWindow.anyFusedPopupActive) ? Colors.shellBg : popupFillColor
    property bool fillets: true
    property bool filletLeft: fillets
    property bool filletRight: fillets
    property bool bridge: true
    property real animProg: 0.0
    property real contentFadeStart: 0.20
    property real contentFadeEnd: 0.85

    readonly property real dpr: {
        var scr = barWindow ? barWindow.screen : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null);
        var m = scr ? QSH.Hyprland.monitorFor(scr) : QSH.Hyprland.focusedMonitor;
        if (m && m.scale > 0) return m.scale;
        return 1.0;
    }
    function snapPx(v) { return Math.round(v * dpr) / dpr; }

    readonly property real _frameExtraEdge: (ShellConfig.screenFrame && !ShellConfig.frameFusesBar) ? ShellConfig.frameT : 0
    readonly property real _frameExtraCross: ShellConfig.screenFrame ? ShellConfig.frameT : 0
    readonly property real barLeftX: snapPx(Metrics.barMargins.left + (isVerticalBar ? _frameExtraEdge : _frameExtraCross))
    readonly property real barWidth: snapPx(((root.width > 0) ? root.width : 1536) - Metrics.barMargins.left - Metrics.barMargins.right - (isVerticalBar ? (_frameExtraEdge * 2) : (_frameExtraCross * 2)))
    readonly property real barRightX: barLeftX + barWidth
    readonly property real barTopY: snapPx(Metrics.barMargins.top + (isVerticalBar ? _frameExtraCross : _frameExtraEdge))
    readonly property real barActualHeight: Math.ceil(Metrics.barHeight * dpr) / dpr
    readonly property real barBottomY: barTopY + barActualHeight
    readonly property real barTopEdgeY: snapPx(root.height - Metrics.barMargins.bottom - _frameExtraEdge - barActualHeight)
    readonly property real barRightEdgeX: snapPx(Metrics.barMargins.left + _frameExtraEdge + barActualHeight)
    readonly property real barLeftEdgeX: snapPx(root.width - Metrics.barMargins.right - _frameExtraEdge - barActualHeight)
    readonly property real effectiveTopOffset: (morphEnabled && effectiveFuse) ? barBottomY : topOffset
    readonly property real snappedCardWidth: snapPx(cardWidth)
    readonly property real snappedCardHeight: snapPx(cardHeight)
    readonly property real fullHeight: snapPx(Math.max(1, cardHeight))

    property real originWidth: cardWidth * 0.5
    property real closeEndWidth: Math.min((anchorItem && anchorItem.width > 0) ? anchorItem.width * 0.5 : 48, 56)
    property real effectiveOriginWidth: root.open ? originWidth : closeEndWidth
    Behavior on effectiveOriginWidth { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    property real originHeight: Math.min(cardHeight * 0.45, 160)
    property real closeEndHeight: 48
    property real effectiveOriginHeight: root.open ? originHeight : closeEndHeight
    Behavior on effectiveOriginHeight { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    readonly property real currentWidth: {
        if (!morphEnabled) return snappedCardWidth;
        if (isVerticalBar) return Math.max(0, snappedCardWidth * animProg);
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var pw = root.open ? p : Math.pow(p, 1.65);
        var w = effectiveOriginWidth + (snappedCardWidth - effectiveOriginWidth) * pw;
        if (animProg > 1.0) {
            w = Math.min(snappedCardWidth + 12, snappedCardWidth + (snappedCardWidth - effectiveOriginWidth) * (animProg - 1.0) * 0.5);
        }
        return w;
    }
    readonly property real currentHeight: {
        if (!morphEnabled) return cardHeight;
        if (!isVerticalBar) return Math.max(0, fullHeight * animProg);
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var ph = root.open ? p : Math.pow(p, 1.65);
        var h = effectiveOriginHeight + (snappedCardHeight - effectiveOriginHeight) * ph;
        if (animProg > 1.0) {
            h = Math.min(snappedCardHeight + 12, snappedCardHeight + (snappedCardHeight - effectiveOriginHeight) * (animProg - 1.0) * 0.5);
        }
        return h;
    }

    property real liveAnchorX: 0
    property real liveAnchorY: 0
    function updateAnchorX() {
        if (!anchorItem || !barWindow) {
            liveAnchorX = 0;
            liveAnchorY = 0;
            return;
        }
        var mapped = anchorItem.mapToItem(barWindow.contentItem, 0, 0);
        liveAnchorX = mapped.x + anchorItem.width / 2;
        liveAnchorY = mapped.y + anchorItem.height / 2;
    }

    readonly property real cardY: {
        if (!isVerticalBar) return 0;
        var minY = snapPx(flatTopY + rawFilletR);
        var maxY = snapPx(Math.max(minY, flatBottomY - rawFilletR - snappedCardHeight));
        var ay = liveAnchorY;
        if (ay <= 0 && anchorItem && barWindow) {
            ay = anchorItem.mapToItem(barWindow.contentItem, 0, 0).y + anchorItem.height / 2;
        }
        if (ay <= 0) return snapPx(Math.max(minY, Math.min(maxY, (flatTopY + flatBottomY - snappedCardHeight) / 2)));
        return snapPx(Math.max(minY, Math.min(maxY, ay - snappedCardHeight / 2)));
    }

    readonly property real currentX: {
        if (isLeftBar) return effectiveFuse ? barRightEdgeX : (barRightEdgeX + 8);
        if (isRightBar) return (effectiveFuse ? barLeftEdgeX : (barLeftEdgeX - 8)) - currentWidth;
        if (!morphEnabled) return cardX;
        if (dockFlushLeft || (leftAligned && !(fillets && filletLeft))) return cardX;
        if (dockFlushRight || (rightAligned && !(fillets && filletRight))) return cardX + snappedCardWidth - currentWidth;
        return (Math.abs(animProg - 1.0) < 0.0005) ? cardX : (cardX + (snappedCardWidth - currentWidth) / 2);
    }
    readonly property real currentY: {
        if (isVerticalBar) {
            return (!morphEnabled || Math.abs(animProg - 1.0) < 0.0005)
                ? cardY
                : (cardY + (snappedCardHeight - currentHeight) / 2);
        }
        if (!isBottomBar) {
            return (morphEnabled && effectiveFuse) ? barBottomY : topOffset;
        }
        return effectiveFuse ? (barTopEdgeY - currentHeight) : (barTopEdgeY - 8 - currentHeight);
    }

    readonly property real morphB: snapPx(Metrics.borderSize)
    readonly property real morphHalfB: morphB * 0.5
    readonly property real rawFilletR: Math.min(cardRadius, 12)
    readonly property real rawCornerR: cardRadius
    readonly property real dockLeftTailR: dockFlushLeft ? Math.min(barConcaveR, Math.max(0, cardRect.width - morphCornerR - morphB)) : 0
    readonly property real dockRightTailR: dockFlushRight ? Math.min(barConcaveR, Math.max(0, cardRect.width - morphCornerR - morphB)) : 0
    readonly property real dockLeftArcR: (dockLeftTailR > 0) ? (dockLeftTailR + morphHalfB) : 0
    readonly property real dockRightArcR: (dockRightTailR > 0) ? (dockRightTailR + morphHalfB) : 0

    // Ends of the bar's flat edge
    readonly property real flatLeftX: barLeftX + Metrics.radius
    readonly property real flatRightX: barRightX - Metrics.radius
    readonly property real _vertEndR: (ShellConfig.barStyle === "flush") ? 0 : Metrics.radius
    readonly property real flatTopY: snapPx(Metrics.barMargins.top + _vertEndR)
    readonly property real flatBottomY: snapPx(((root.height > 0) ? root.height : 960) - Metrics.barMargins.bottom - _vertEndR)

    // Safe bounds for cardX based on static fillet radius
    readonly property real minSafeX: flatLeftX + rawFilletR
    readonly property real maxSafeX: {
        var maxX = flatRightX - rawFilletR - snappedCardWidth;
        return (maxX < minSafeX) ? minSafeX : maxX;
    }

    readonly property real morphScale: Math.max(0.0, Math.min(1.0, ((isVerticalBar ? cardRect.width : cardRect.height) - morphB) / Math.max(1.0, rawFilletR + rawCornerR)))
    readonly property real morphFilletR: fillets ? Math.min((isVerticalBar ? cardRect.height : cardRect.width) * 0.5, rawFilletR * morphScale) : 0
    readonly property real morphCornerR: Math.max(0.0, Math.min((isVerticalBar ? cardRect.height : cardRect.width) * 0.5 - morphFilletR, Math.min((isVerticalBar ? cardRect.height : cardRect.width) * 0.5 - morphB, rawCornerR * morphScale)))

    readonly property real morphYc: barBottomY - morphB / 2
    readonly property real morphYcBottom: barTopEdgeY + morphB / 2
    readonly property real morphXcLeft: barRightEdgeX - morphB / 2
    readonly property real morphXcRight: barLeftEdgeX + morphB / 2
    readonly property real morphXl: cardRect.x + morphB / 2
    readonly property real morphXr: cardRect.x + cardRect.width - morphB / 2
    readonly property real morphYt: cardRect.y + morphB / 2
    readonly property real morphYb: cardRect.y + cardRect.height - morphB / 2
    readonly property real fillTopY: bridge ? (barBottomY - morphB) : morphYc
    readonly property real fillBottomY: bridge ? (barTopEdgeY + morphB) : morphYcBottom
    readonly property real fillLeftX: bridge ? (barRightEdgeX - morphB) : morphXcLeft
    readonly property real fillRightX: bridge ? (barLeftEdgeX + morphB) : morphXcRight

    readonly property real morphFilletLeftR: (!dockFlushLeft && fillets && filletLeft) ? Math.min(morphFilletR, Math.max(0, morphXl - flatLeftX)) : 0
    readonly property real morphFilletRightR: (!dockFlushRight && fillets && filletRight) ? Math.min(morphFilletR, Math.max(0, flatRightX - morphXr)) : 0
    readonly property real morphFilletTopR: (fillets && filletLeft) ? Math.min(morphFilletR, Math.max(0, morphYt - flatTopY)) : 0
    readonly property real morphFilletBottomR: (fillets && filletRight) ? Math.min(morphFilletR, Math.max(0, flatBottomY - morphYb)) : 0

    property real overshoot: 1.21
    property var openCurve: [0.38, overshoot, 0.22, 1.0, 1.0, 1.0]
    property var closeCurve: [0.4, 0.0, 0.2, 1.0, 1.0, 1.0]
    property int openDuration: 550
    property int closeDuration: 340

    readonly property bool shouldBeVisible: morphEnabled ? (open || animProg > 0.001) : open

    default property alias contentItem: cardContent.data

    Component.onCompleted: {
        if (panelName) {
            Popups.registerPanel(panelName, root);
        }
    }

    Component.onDestruction: {
        Popups.releasePopout(root);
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

    function handleKeyPress(event) {
        return false;
    }

    function focusPanel() {
        keyCatcher.forceActiveFocus();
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

    anchors.fill: parent
    visible: shouldBeVisible

    Connections {
        target: root.anchorItem ? root.anchorItem : null
        function onXChanged() { root.updateAnchorX(); }
        function onYChanged() { root.updateAnchorX(); }
        function onWidthChanged() { root.updateAnchorX(); }
        function onHeightChanged() { root.updateAnchorX(); }
    }

    readonly property real cardX: {
        var sw = (root.width > 0) ? root.width : 1536;
        var minMargin = barLeftX;
        var minX = (effectiveFuse && fillets && filletLeft) ? minSafeX : minMargin;
        var maxX = (effectiveFuse && fillets && filletRight) ? maxSafeX : (barRightX - snappedCardWidth);

        if (leftAligned) {
            if (dockFlushLeft || !(fillets && filletLeft)) return barLeftX;
            var lm = (leftMargin > 0) ? snapPx(leftMargin) : barLeftX;
            return snapPx(Math.max(minX, Math.min(maxX, lm)));
        }
        if (rightAligned) {
            if (dockFlushRight || !(fillets && filletRight)) return barRightX - snappedCardWidth;
            var rm = (rightMargin > 0) ? snapPx(rightMargin) : (sw - barRightX);
            return snapPx(Math.max(minX, Math.min(maxX, sw - rm - snappedCardWidth)));
        }
        if (centerOnBar || !anchorItem || !barWindow) {
            return snapPx(Math.max(minX, Math.min(maxX, (sw - snappedCardWidth) / 2)));
        }
        var ax = liveAnchorX;
        if (ax <= 0) {
            var mapped = anchorItem.mapToItem(barWindow.contentItem, 0, 0);
            ax = mapped.x + anchorItem.width / 2;
        }
        if (ax <= 0) {
            return snapPx(Math.max(minX, Math.min(maxX, (sw - snappedCardWidth) / 2)));
        }
        var desiredX = ax - snappedCardWidth / 2;
        return snapPx(Math.max(minX, Math.min(maxX, desiredX)));
    }

    // Split fill & stroke hosts so fused fills paint over the bar border before stroke outlines render.
    Item {
        id: morphFillWrapper
        parent: root.fillHost ? root.fillHost : root
        z: 1
        x: root.isLeftBar ? root.fillLeftX : 0
        y: (root.isVerticalBar || root.isBottomBar) ? 0 : root.fillTopY
        width: root.isLeftBar ? Math.max(0, root.width - x) : (root.isRightBar ? Math.max(0, root.fillRightX) : root.width)
        height: root.isBottomBar ? Math.max(0, root.fillBottomY) : Math.max(0, root.height - y)
        clip: true
        opacity: Math.max(0.0, Math.min(1.0, (root.isVerticalBar ? cardRect.width : cardRect.height) / 14.0))
        visible: root.shouldBeVisible && (root.morphEnabled && root.effectiveFuse) && (root.open || root.animProg > 0.001)

        Shape {
            id: morphFillTop
            visible: !root.isVerticalBar && !root.isBottomBar
            preferredRendererType: Shape.CurveRenderer
            x: 0
            y: -morphFillWrapper.y
            width: root.width
            height: root.height

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.shapeFillColor

                startX: root.dockFlushLeft
                    ? (root.barLeftX - root.morphHalfB)
                    : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                startY: root.fillTopY

                PathLine {
                    x: root.dockFlushRight
                        ? (root.barRightX + root.morphHalfB)
                        : ((root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr)
                    y: root.fillTopY
                }

                PathArc {
                    x: root.dockFlushRight ? (root.barRightX + root.morphHalfB) : root.morphXr
                    y: root.dockFlushRight ? root.fillTopY : ((root.morphFilletRightR > 0) ? (root.morphYc + root.morphFilletRightR) : root.fillTopY)
                    radiusX: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (!root.dockFlushRight && root.morphFilletRightR > 0) ? (root.morphFilletRightR + root.morphHalfB) : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushRight ? (root.barRightX + root.morphHalfB) : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockRightTailR) : root.morphYb)
                        : (root.morphYb - root.morphCornerR)
                }

                PathArc {
                    x: root.dockFlushRight ? (root.barRightX - root.dockRightTailR) : (root.morphXr - root.morphCornerR)
                    y: root.morphYb
                    radiusX: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    radiusY: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    direction: root.dockFlushRight ? PathArc.Counterclockwise : PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? (root.barLeftX + root.dockLeftTailR) : (root.morphXl + root.morphCornerR)
                    y: root.morphYb
                }

                PathArc {
                    x: root.dockFlushLeft ? (root.barLeftX - root.morphHalfB) : root.morphXl
                    y: root.dockFlushLeft
                        ? ((root.dockLeftTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockLeftTailR) : root.morphYb)
                        : (root.morphYb - root.morphCornerR)
                    radiusX: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    radiusY: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    direction: root.dockFlushLeft ? PathArc.Counterclockwise : PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? (root.barLeftX - root.morphHalfB) : root.morphXl
                    y: root.dockFlushLeft ? root.fillTopY : ((root.morphFilletLeftR > 0) ? (root.morphYc + root.morphFilletLeftR) : root.fillTopY)
                }

                PathArc {
                    x: root.dockFlushLeft
                        ? (root.barLeftX - root.morphHalfB)
                        : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                    y: root.fillTopY
                    radiusX: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? (root.morphFilletLeftR + root.morphHalfB) : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        Shape {
            id: morphFillBottom
            visible: !root.isVerticalBar && root.isBottomBar
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.shapeFillColor

                startX: root.dockFlushLeft
                    ? (root.barLeftX - root.morphHalfB)
                    : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                startY: root.fillBottomY

                PathLine {
                    x: root.dockFlushRight
                        ? (root.barRightX + root.morphHalfB)
                        : ((root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr)
                    y: root.fillBottomY
                }

                PathArc {
                    x: root.dockFlushRight ? (root.barRightX + root.morphHalfB) : root.morphXr
                    y: root.dockFlushRight ? root.fillBottomY : ((root.morphFilletRightR > 0) ? (root.morphYcBottom - root.morphFilletRightR) : root.fillBottomY)
                    radiusX: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (!root.dockFlushRight && root.morphFilletRightR > 0) ? (root.morphFilletRightR + root.morphHalfB) : 0
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushRight ? (root.barRightX + root.morphHalfB) : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockRightTailR) : root.morphYt)
                        : (root.morphYt + root.morphCornerR)
                }

                PathArc {
                    x: root.dockFlushRight ? (root.barRightX - root.dockRightTailR) : (root.morphXr - root.morphCornerR)
                    y: root.morphYt
                    radiusX: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    radiusY: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    direction: root.dockFlushRight ? PathArc.Clockwise : PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? (root.barLeftX + root.dockLeftTailR) : (root.morphXl + root.morphCornerR)
                    y: root.morphYt
                }

                PathArc {
                    x: root.dockFlushLeft ? (root.barLeftX - root.morphHalfB) : root.morphXl
                    y: root.dockFlushLeft
                        ? ((root.dockLeftTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockLeftTailR) : root.morphYt)
                        : (root.morphYt + root.morphCornerR)
                    radiusX: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    radiusY: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    direction: root.dockFlushLeft ? PathArc.Clockwise : PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? (root.barLeftX - root.morphHalfB) : root.morphXl
                    y: root.dockFlushLeft ? root.fillBottomY : ((root.morphFilletLeftR > 0) ? (root.morphYcBottom - root.morphFilletLeftR) : root.fillBottomY)
                }

                PathArc {
                    x: root.dockFlushLeft
                        ? (root.barLeftX - root.morphHalfB)
                        : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                    y: root.fillBottomY
                    radiusX: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? (root.morphFilletLeftR + root.morphHalfB) : 0
                    direction: PathArc.Clockwise
                }
            }
        }

        Shape {
            id: morphFillLeft
            visible: root.isLeftBar
            preferredRendererType: Shape.CurveRenderer
            x: -morphFillWrapper.x
            y: 0
            width: root.width
            height: root.height

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.shapeFillColor

                startX: root.fillLeftX
                startY: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt

                PathLine {
                    x: root.fillLeftX
                    y: (root.morphFilletBottomR > 0) ? (root.morphYb + root.morphFilletBottomR) : root.morphYb
                }

                PathArc {
                    x: (root.morphFilletBottomR > 0) ? (root.morphXcLeft + root.morphFilletBottomR) : root.fillLeftX
                    y: root.morphYb
                    radiusX: (root.morphFilletBottomR > 0) ? (root.morphFilletBottomR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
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
                    x: (root.morphFilletTopR > 0) ? (root.morphXcLeft + root.morphFilletTopR) : root.fillLeftX
                    y: root.morphYt
                }

                PathArc {
                    x: root.fillLeftX
                    y: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt
                    radiusX: (root.morphFilletTopR > 0) ? (root.morphFilletTopR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
                    direction: PathArc.Clockwise
                }
            }
        }

        Shape {
            id: morphFillRight
            visible: root.isRightBar
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                strokeColor: "transparent"
                fillColor: root.shapeFillColor

                startX: root.fillRightX
                startY: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt

                PathLine {
                    x: root.fillRightX
                    y: (root.morphFilletBottomR > 0) ? (root.morphYb + root.morphFilletBottomR) : root.morphYb
                }

                PathArc {
                    x: (root.morphFilletBottomR > 0) ? (root.morphXcRight - root.morphFilletBottomR) : root.fillRightX
                    y: root.morphYb
                    radiusX: (root.morphFilletBottomR > 0) ? (root.morphFilletBottomR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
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
                    x: (root.morphFilletTopR > 0) ? (root.morphXcRight - root.morphFilletTopR) : root.fillRightX
                    y: root.morphYt
                }

                PathArc {
                    x: root.fillRightX
                    y: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt
                    radiusX: (root.morphFilletTopR > 0) ? (root.morphFilletTopR + root.morphB * 0.5) : 0
                    radiusY: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }
    }

    Item {
        id: morphStrokeWrapper
        parent: root.strokeHost ? root.strokeHost : root
        z: 2
        x: root.isLeftBar ? root.fillLeftX : 0
        y: (root.isVerticalBar || root.isBottomBar) ? 0 : root.fillTopY
        width: root.isLeftBar ? Math.max(0, root.width - x) : (root.isRightBar ? Math.max(0, root.fillRightX) : root.width)
        height: root.isBottomBar ? Math.max(0, root.fillBottomY) : Math.max(0, root.height - y)
        clip: true
        opacity: Math.max(0.0, Math.min(1.0, (root.isVerticalBar ? cardRect.width : cardRect.height) / 14.0))
        visible: root.shouldBeVisible && root.morphB > 0 && (root.morphEnabled && root.effectiveFuse) && (root.open || root.animProg > 0.001)

        Shape {
            id: morphShape
            visible: !root.isVerticalBar && !root.isBottomBar
            preferredRendererType: Shape.CurveRenderer
            x: 0
            y: -morphStrokeWrapper.y
            width: root.width
            height: root.height

            ShapePath {
                id: morphShapePath
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: root.dockFlushLeft
                    ? ((root.dockLeftTailR > 0) ? (root.barLeftX - root.morphHalfB) : root.barLeftX)
                    : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                startY: root.dockFlushLeft
                    ? ((root.dockLeftTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockLeftTailR) : root.morphYb)
                    : ((root.morphFilletLeftR > 0) ? root.morphYc : root.fillTopY)

                PathArc {
                    x: root.dockFlushLeft ? morphShapePath.startX : root.morphXl
                    y: root.dockFlushLeft ? morphShapePath.startY : ((root.morphFilletLeftR > 0) ? (root.morphYc + root.morphFilletLeftR) : root.fillTopY)
                    radiusX: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    direction: PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? morphShapePath.startX : root.morphXl
                    y: root.dockFlushLeft ? morphShapePath.startY : (root.morphYb - root.morphCornerR)
                }

                PathArc {
                    x: root.dockFlushLeft ? (root.barLeftX + root.dockLeftTailR) : (root.morphXl + root.morphCornerR)
                    y: root.morphYb
                    radiusX: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    radiusY: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    direction: root.dockFlushLeft ? PathArc.Clockwise : PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushRight ? (root.barRightX - root.dockRightTailR) : (root.morphXr - root.morphCornerR)
                    y: root.morphYb
                }

                PathArc {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockRightTailR) : root.morphYb)
                        : (root.morphYb - root.morphCornerR)
                    radiusX: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    radiusY: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    direction: root.dockFlushRight ? PathArc.Clockwise : PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockRightTailR) : root.morphYb)
                        : ((root.morphFilletRightR > 0) ? (root.morphYc + root.morphFilletRightR) : root.fillTopY)
                }

                PathArc {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : ((root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr)
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYb + root.morphHalfB + root.dockRightTailR) : root.morphYb)
                        : ((root.morphFilletRightR > 0) ? root.morphYc : root.fillTopY)
                    radiusX: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    direction: PathArc.Clockwise
                }
            }
        }

        Shape {
            id: morphShapeBottom
            visible: !root.isVerticalBar && root.isBottomBar
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                id: morphShapeBottomPath
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: root.dockFlushLeft
                    ? ((root.dockLeftTailR > 0) ? (root.barLeftX - root.morphHalfB) : root.barLeftX)
                    : ((root.morphFilletLeftR > 0) ? (root.morphXl - root.morphFilletLeftR) : root.morphXl)
                startY: root.dockFlushLeft
                    ? ((root.dockLeftTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockLeftTailR) : root.morphYt)
                    : ((root.morphFilletLeftR > 0) ? root.morphYcBottom : root.fillBottomY)

                PathArc {
                    x: root.dockFlushLeft ? morphShapeBottomPath.startX : root.morphXl
                    y: root.dockFlushLeft ? morphShapeBottomPath.startY : ((root.morphFilletLeftR > 0) ? (root.morphYcBottom - root.morphFilletLeftR) : root.fillBottomY)
                    radiusX: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    radiusY: (!root.dockFlushLeft && root.morphFilletLeftR > 0) ? root.morphFilletLeftR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine {
                    x: root.dockFlushLeft ? morphShapeBottomPath.startX : root.morphXl
                    y: root.dockFlushLeft ? morphShapeBottomPath.startY : (root.morphYt + root.morphCornerR)
                }

                PathArc {
                    x: root.dockFlushLeft ? (root.barLeftX + root.dockLeftTailR) : (root.morphXl + root.morphCornerR)
                    y: root.morphYt
                    radiusX: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    radiusY: root.dockFlushLeft ? root.dockLeftArcR : root.morphCornerR
                    direction: root.dockFlushLeft ? PathArc.Counterclockwise : PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushRight ? (root.barRightX - root.dockRightTailR) : (root.morphXr - root.morphCornerR)
                    y: root.morphYt
                }

                PathArc {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockRightTailR) : root.morphYt)
                        : (root.morphYt + root.morphCornerR)
                    radiusX: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    radiusY: root.dockFlushRight ? root.dockRightArcR : root.morphCornerR
                    direction: root.dockFlushRight ? PathArc.Counterclockwise : PathArc.Clockwise
                }

                PathLine {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : root.morphXr
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockRightTailR) : root.morphYt)
                        : ((root.morphFilletRightR > 0) ? (root.morphYcBottom - root.morphFilletRightR) : root.fillBottomY)
                }

                PathArc {
                    x: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.barRightX + root.morphHalfB) : root.barRightX)
                        : ((root.morphFilletRightR > 0) ? (root.morphXr + root.morphFilletRightR) : root.morphXr)
                    y: root.dockFlushRight
                        ? ((root.dockRightTailR > 0) ? (root.morphYt - root.morphHalfB - root.dockRightTailR) : root.morphYt)
                        : ((root.morphFilletRightR > 0) ? root.morphYcBottom : root.fillBottomY)
                    radiusX: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    radiusY: (!root.dockFlushRight && root.morphFilletRightR > 0) ? root.morphFilletRightR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        Shape {
            id: morphShapeLeft
            visible: root.isLeftBar
            preferredRendererType: Shape.CurveRenderer
            x: -morphStrokeWrapper.x
            y: 0
            width: root.width
            height: root.height

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletTopR > 0) ? root.morphXcLeft : root.fillLeftX
                startY: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt

                PathArc {
                    x: (root.morphFilletTopR > 0) ? (root.morphXcLeft + root.morphFilletTopR) : root.fillLeftX
                    y: root.morphYt
                    radiusX: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
                    radiusY: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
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
                    x: (root.morphFilletBottomR > 0) ? (root.morphXcLeft + root.morphFilletBottomR) : root.fillLeftX
                    y: root.morphYb
                }

                PathArc {
                    x: (root.morphFilletBottomR > 0) ? root.morphXcLeft : root.fillLeftX
                    y: (root.morphFilletBottomR > 0) ? (root.morphYb + root.morphFilletBottomR) : root.morphYb
                    radiusX: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
                    radiusY: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        Shape {
            id: morphShapeRight
            visible: root.isRightBar
            preferredRendererType: Shape.CurveRenderer
            anchors.fill: parent

            ShapePath {
                fillColor: "transparent"
                strokeColor: root.morphB > 0 ? Colors.border : "transparent"
                strokeWidth: root.morphB
                capStyle: ShapePath.FlatCap
                joinStyle: ShapePath.RoundJoin

                startX: (root.morphFilletTopR > 0) ? root.morphXcRight : root.fillRightX
                startY: (root.morphFilletTopR > 0) ? (root.morphYt - root.morphFilletTopR) : root.morphYt

                PathArc {
                    x: (root.morphFilletTopR > 0) ? (root.morphXcRight - root.morphFilletTopR) : root.fillRightX
                    y: root.morphYt
                    radiusX: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
                    radiusY: (root.morphFilletTopR > 0) ? root.morphFilletTopR : 0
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
                    x: (root.morphFilletBottomR > 0) ? (root.morphXcRight - root.morphFilletBottomR) : root.fillRightX
                    y: root.morphYb
                }

                PathArc {
                    x: (root.morphFilletBottomR > 0) ? root.morphXcRight : root.fillRightX
                    y: (root.morphFilletBottomR > 0) ? (root.morphYb + root.morphFilletBottomR) : root.morphYb
                    radiusX: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
                    radiusY: (root.morphFilletBottomR > 0) ? root.morphFilletBottomR : 0
                    direction: PathArc.Clockwise
                }
            }
        }
    }

    Rectangle {
        id: cardBgFill
        parent: root.fillHost ? root.fillHost : root
        z: 1
        x: cardRect.x
        y: cardRect.y
        width: cardRect.width
        height: cardRect.height
        radius: root.cardRadius
        color: root.shapeFillColor
        visible: root.shouldBeVisible && !(root.morphEnabled && root.effectiveFuse)
    }

    Rectangle {
        id: cardBgBorder
        parent: root.strokeHost ? root.strokeHost : root
        z: 2
        x: cardRect.x
        y: cardRect.y
        width: cardRect.width
        height: cardRect.height
        radius: root.cardRadius
        color: "transparent"
        border.width: Metrics.borderSize
        border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
        visible: root.shouldBeVisible && Metrics.borderSize > 0 && !(root.morphEnabled && root.effectiveFuse)
    }

    Item {
        id: cardRect
        z: 3
        x: root.currentX
        y: root.currentY
        width: root.currentWidth
        height: root.currentHeight

        // Prevent clicks inside the card from reaching the dismissal MouseArea
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
        }

        Item {
            id: keyCatcher
            anchors.fill: parent
            focus: root.open
            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    if (Boolean(root.settingsOpen)) {
                        root.settingsOpen = false;
                        event.accepted = true;
                        return;
                    }
                    root.close();
                    event.accepted = true;
                    return;
                }
                if (root.handleKeyPress(event)) {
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
                        x: (root.morphEnabled && root.isVerticalBar)
                            ? ((root.isRightBar ? 12 : -12) * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                        y: (root.morphEnabled && !root.isVerticalBar)
                            ? ((root.isBottomBar ? 12 : -12) * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                    }
                }
            }
        }
    }
}
