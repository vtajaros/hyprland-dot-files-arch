import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland as QSH
import Quickshell.Widgets
import "../theme"
import "../components"
import "../services"

PanelWindow {
    id: barWindow

    readonly property bool debug: Quickshell.env("QS_DEBUG") === "1"
    readonly property bool isVertical: ShellConfig.isVertical
    readonly property bool isTop: ShellConfig.barPosition === "top"
    readonly property bool isBottom: ShellConfig.barPosition === "bottom"
    readonly property bool isLeft: ShellConfig.barPosition === "left"
    readonly property bool isRight: ShellConfig.barPosition === "right"
    readonly property bool isFlush: ShellConfig.barStyle === "flush"
    readonly property bool isIslands: ShellConfig.barStyle === "islands"
    readonly property int flushCornerR: (isFlush && ShellConfig.barConcaveCorners && !ShellConfig.frameFusesBar) ? Math.max(0, Math.min(24, ShellConfig.barRadius)) : 0
    readonly property int frameMarginExtra: (ShellConfig.screenFrame && !ShellConfig.frameFusesBar) ? ShellConfig.frameT : 0
    readonly property real marginTop: (isTop || isVertical) ? ((isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) + frameMarginExtra) : 0
    readonly property real marginBottom: (isBottom || isVertical) ? ((isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) + frameMarginExtra) : 0
    readonly property real marginLeft: (isLeft || !isVertical) ? ((isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) + frameMarginExtra) : 0
    readonly property real marginRight: (isRight || !isVertical) ? ((isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) + frameMarginExtra) : 0

    readonly property real barSpanW: Math.max(1, barWindow.width - marginLeft - marginRight)
    readonly property real barSpanH: Math.max(1, barWindow.height - marginTop - marginBottom)
    readonly property real barOuterX: isRight ? Math.max(0, barWindow.width - marginRight - Metrics.barHeight - flushCornerR) : marginLeft
    readonly property real barOuterY: isBottom ? Math.max(0, barWindow.height - marginBottom - Metrics.barHeight - flushCornerR) : marginTop
    readonly property real barOuterW: isVertical ? (Metrics.barHeight + flushCornerR) : barSpanW
    readonly property real barOuterH: isVertical ? barSpanH : (Metrics.barHeight + flushCornerR)
    readonly property real barStripX: isRight ? (barOuterX + flushCornerR) : barOuterX
    readonly property real barStripY: isBottom ? (barOuterY + flushCornerR) : barOuterY
    readonly property real barStripW: isVertical ? Metrics.barHeight : barSpanW
    readonly property real barStripH: isVertical ? barSpanH : Metrics.barHeight

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    exclusionMode: ExclusionMode.Ignore
    color: "transparent"

    readonly property bool anyPopupOpen: Popups.activePopout !== null && Popups.activePopout.barWindow === barWindow
    readonly property bool _anyPopupVisible: {
        const list = [
            calendarPopupLoader.item,
            mediaPopupLoader.item,
            audioPopupLoader.item,
            bluetoothPopupLoader.item,
            networkPopupLoader.item,
            trayMenuLoader.item
        ];
        for (let i = 0; i < list.length; ++i) {
            const p = list[i];
            if (p && (p.open || p.shouldBeVisible)) return true;
        }
        return false;
    }
    readonly property bool anyPopupActive: barWindow.anyPopupOpen || barWindow.anyFusedPopupActive || barWindow._anyPopupVisible
    property bool focusPrimed: false

    Timer {
        id: focusPrimeTimer
        interval: 75
        repeat: false
        onTriggered: if (barWindow.anyPopupOpen) barWindow.focusPrimed = true
    }

    Connections {
        target: Popups
        function onActivePopoutChanged() {
            if (barWindow.anyPopupOpen) {
                barWindow.focusPrimed = false;
                focusPrimeTimer.restart();
            } else {
                focusPrimeTimer.stop();
                barWindow.focusPrimed = false;
            }
        }
    }

    mask: Region {
        x: barWindow.anyPopupOpen ? 0 : barWindow.barStripX
        y: barWindow.anyPopupOpen ? 0 : barWindow.barStripY
        width: barWindow.anyPopupOpen ? barWindow.width : barWindow.barStripW
        height: barWindow.anyPopupOpen ? barWindow.height : barWindow.barStripH
    }

    WlrLayershell.namespace: "qs-bar"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: anyPopupOpen
        ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
        : WlrKeyboardFocus.None

    QSH.HyprlandFocusGrab {
        active: barWindow.anyPopupOpen && barWindow.focusPrimed
        windows: [barWindow]
        onCleared: Popups.closeAll()
    }

    MouseArea {
        id: popupBackdropCatcher
        anchors.fill: parent
        z: 0
        enabled: barWindow.anyPopupOpen
        acceptedButtons: Qt.AllButtons
        onPressed: Popups.closeAll()
    }

    BarTooltip {
        id: barTooltip
        barWindow: barWindow
    }

    readonly property var _trayMenuPopup: trayMenuLoader.item

    function ensurePopup(name) {
        popupIdleUnloadTimer.stop();
        let loader = null;
        if (name === "calendar") loader = calendarPopupLoader;
        else if (name === "media") loader = mediaPopupLoader;
        else if (name === "audio") loader = audioPopupLoader;
        else if (name === "bluetooth") loader = bluetoothPopupLoader;
        else if (name === "network") loader = networkPopupLoader;
        else if (name === "tray-menu") loader = trayMenuLoader;
        if (!loader) return null;
        if (!loader.active) loader.active = true;
        return loader.item;
    }

    function togglePopup(name) {
        const p = ensurePopup(name);
        if (p) p.toggle();
    }

    function openTrayMenu(anchor, modelData) {
        const p = ensurePopup("tray-menu");
        if (p) p.openMenu(anchor, modelData);
    }

    Timer {
        id: popupIdleUnloadTimer
        interval: 10000
        repeat: false
        onTriggered: {
            const loaders = [
                calendarPopupLoader,
                mediaPopupLoader,
                audioPopupLoader,
                bluetoothPopupLoader,
                networkPopupLoader,
                trayMenuLoader
            ];
            for (let i = 0; i < loaders.length; ++i) {
                const l = loaders[i];
                if (!l || !l.active) continue;
                const p = l.item;
                if (!p || (!p.open && !p.shouldBeVisible && !Boolean(p.switching))) {
                    l.active = false;
                }
            }
        }
    }

    onAnyPopupActiveChanged: {
        if (barWindow.anyPopupActive) {
            popupIdleUnloadTimer.stop();
        } else {
            popupIdleUnloadTimer.restart();
        }
    }

    Component.onCompleted: {
        Popups.registerLazyPanel("calendar", barWindow, function() { return barWindow.ensurePopup("calendar"); });
        Popups.registerLazyPanel("media", barWindow, function() { return barWindow.ensurePopup("media"); });
        Popups.registerLazyPanel("audio", barWindow, function() { return barWindow.ensurePopup("audio"); });
        Popups.registerLazyPanel("bluetooth", barWindow, function() { return barWindow.ensurePopup("bluetooth"); });
        Popups.registerLazyPanel("network", barWindow, function() { return barWindow.ensurePopup("network"); });
    }

    Component.onDestruction: {
        Popups.unregisterLazyPanel("calendar", barWindow);
        Popups.unregisterLazyPanel("media", barWindow);
        Popups.unregisterLazyPanel("audio", barWindow);
        Popups.unregisterLazyPanel("bluetooth", barWindow);
        Popups.unregisterLazyPanel("network", barWindow);
    }

    readonly property bool anyFusedPopupActive: {
        const list = [
            calendarPopupLoader.item,
            mediaPopupLoader.item,
            audioPopupLoader.item,
            bluetoothPopupLoader.item,
            networkPopupLoader.item,
            trayMenuLoader.item
        ];
        for (let i = 0; i < list.length; ++i) {
            const p = list[i];
            if (p && p.morphEnabled && Boolean(p.effectiveFuse) && (p.open || p.animProg > 0.001 || Boolean(p.switching)))
                return true;
        }
        return false;
    }

    readonly property color _glassFill: unifiedGlassBg.layer.enabled ? Colors.shellBg : Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)
    readonly property color powerRed: Colors.mix("#e5534b", Colors.critical, 0.15)
    readonly property color powerRedHover: Colors.mix(powerRed, Colors.fg, 0.22)
    readonly property int hwIconSize: Math.max(12, Math.min(24, ShellConfig.trayIconSize - 3))
    readonly property int hwGlyphSize: Math.max(11, Math.min(22, ShellConfig.trayIconSize - 5))

    // Shared clock date tick
    property date now: new Date()
    Timer {
        interval: 1000
        running: true
        repeat: true
        onTriggered: barWindow.now = new Date()
    }

    // Seamless single-Shape background + concave frame corners for Edge-Flush mode
    readonly property real _fH: Metrics.barHeight
    readonly property real _fR: barWindow.flushCornerR
    readonly property real _fB: Metrics.borderSize
    readonly property real _fHalfB: _fB * 0.5
    readonly property real _fW: barWindow.barSpanW
    readonly property real _fVH: barWindow.barSpanH
    readonly property real _fArcR: barWindow._fR > 0 ? (barWindow._fR + barWindow._fHalfB) : 0

    // Caelestia enclosing screen-frame geometry (shared single-pass glass + inner border)
    readonly property bool showScreenFrame: ShellConfig.screenFrame && ShellConfig.frameT > 0
    readonly property real sfInX: ShellConfig.frameInsetLeft
    readonly property real sfInY: ShellConfig.frameInsetTop
    readonly property real sfInW: Math.max(2, barWindow.width - ShellConfig.frameInsetLeft - ShellConfig.frameInsetRight)
    readonly property real sfInH: Math.max(2, barWindow.height - ShellConfig.frameInsetTop - ShellConfig.frameInsetBottom)
    readonly property real sfInR: Math.max(0, Math.min(24, ShellConfig.barRadius, Math.min(sfInW, sfInH) * 0.25))
    readonly property real sfB: Metrics.borderSize
    readonly property real sfHalfB: sfB * 0.5
    readonly property real sfStrokeX: sfInX - sfHalfB
    readonly property real sfStrokeY: sfInY - sfHalfB
    readonly property real sfStrokeW: sfInW + sfB
    readonly property real sfStrokeH: sfInH + sfB
    readonly property real sfStrokeR: sfInR > 0 ? (sfInR + sfHalfB) : 0

    // Hyprland-style drop shadow behind bar & popups
    DropShadow {
        id: barShadowEffect
        anchors.fill: unifiedGlassBg
        z: 0
        visible: ShellConfig.barShadow && ShellConfig.barShadowRange > 0
        source: visible ? unifiedGlassBg : null
        horizontalOffset: barWindow.isLeft ? 3 : (barWindow.isRight ? -3 : 0)
        verticalOffset: barWindow.isBottom ? -3 : (barWindow.isTop ? 3 : 0)
        radius: ShellConfig.barShadowRange
        samples: Math.min(33, Math.max(9, ShellConfig.barShadowRange * 2 + 1))
        color: "#dd0b0e10"
        transparentBorder: true
    }

    // Unified single-pass translucent glass layer shared by Bar + fused Bar popups
    Item {
        id: unifiedGlassBg
        anchors.fill: parent
        z: 1
        layer.enabled: barWindow.anyFusedPopupActive
        opacity: layer.enabled ? ShellConfig.barOpacity : 1.0

        Item {
            id: barGlassFills
            anchors.fill: parent
            z: 0

            Item {
                x: barWindow.barOuterX
                y: barWindow.barOuterY
                width: barWindow.barOuterW
                height: barWindow.barOuterH
                clip: true

                Shape {
                    id: flushShapeTop
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isTop
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: barWindow._glassFill

                        startX: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        startY: 0
                        PathLine { x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW; y: 0 }
                        PathLine { x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW; y: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB) }
                        PathArc {
                            x: barWindow._fW - barWindow._fR
                            y: barWindow._fH - barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: barWindow._fR; y: barWindow._fH - barWindow._fHalfB }
                        PathArc {
                            x: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                            y: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: barWindow._fR > 0 ? -barWindow._fHalfB : 0; y: 0 }
                    }
                }

                Shape {
                    id: flushShapeBottom
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isBottom
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: barWindow._glassFill

                        startX: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        startY: barWindow._fH + barWindow._fR
                        PathLine { x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW; y: barWindow._fH + barWindow._fR }
                        PathLine { x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW; y: barWindow._fR > 0 ? 0 : barWindow._fHalfB }
                        PathArc {
                            x: barWindow._fW - barWindow._fR
                            y: barWindow._fR + barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine { x: barWindow._fR; y: barWindow._fR + barWindow._fHalfB }
                        PathArc {
                            x: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                            y: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine { x: barWindow._fR > 0 ? -barWindow._fHalfB : 0; y: barWindow._fH + barWindow._fR }
                    }
                }

                Shape {
                    id: flushShapeLeft
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isLeft
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: barWindow._glassFill

                        startX: 0
                        startY: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        PathLine { x: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB); y: barWindow._fR > 0 ? -barWindow._fHalfB : 0 }
                        PathArc {
                            x: barWindow._fH - barWindow._fHalfB
                            y: barWindow._fR
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: barWindow._fH - barWindow._fHalfB; y: barWindow._fVH - barWindow._fR }
                        PathArc {
                            x: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                            y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine { x: 0; y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH }
                        PathLine { x: 0; y: barWindow._fR > 0 ? -barWindow._fHalfB : 0 }
                    }
                }

                Shape {
                    id: flushShapeRight
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isRight
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        strokeColor: "transparent"
                        fillColor: barWindow._glassFill

                        startX: barWindow._fH + barWindow._fR
                        startY: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        PathLine { x: barWindow._fR > 0 ? 0 : barWindow._fHalfB; y: barWindow._fR > 0 ? -barWindow._fHalfB : 0 }
                        PathArc {
                            x: barWindow._fR + barWindow._fHalfB
                            y: barWindow._fR
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine { x: barWindow._fR + barWindow._fHalfB; y: barWindow._fVH - barWindow._fR }
                        PathArc {
                            x: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                            y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine { x: barWindow._fH + barWindow._fR; y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH }
                        PathLine { x: barWindow._fH + barWindow._fR; y: barWindow._fR > 0 ? -barWindow._fHalfB : 0 }
                    }
                }
            }

            // Caelestia enclosing screen-frame fill (outer screen rect minus rounded inner window cutout)
            Shape {
                id: screenFrameFillRounded
                visible: barWindow.showScreenFrame && barWindow.sfInR > 0
                preferredRendererType: Shape.CurveRenderer
                anchors.fill: parent

                ShapePath {
                    fillRule: ShapePath.OddEvenFill
                    strokeColor: "transparent"
                    fillColor: barWindow._glassFill

                    startX: 0
                    startY: 0
                    PathLine { x: barWindow.width; y: 0 }
                    PathLine { x: barWindow.width; y: barWindow.height }
                    PathLine { x: 0; y: barWindow.height }
                    PathLine { x: 0; y: 0 }

                    PathMove { x: barWindow.sfInX + barWindow.sfInR; y: barWindow.sfInY }
                    PathLine { x: barWindow.sfInX + barWindow.sfInW - barWindow.sfInR; y: barWindow.sfInY }
                    PathArc {
                        x: barWindow.sfInX + barWindow.sfInW
                        y: barWindow.sfInY + barWindow.sfInR
                        radiusX: barWindow.sfInR; radiusY: barWindow.sfInR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfInX + barWindow.sfInW; y: barWindow.sfInY + barWindow.sfInH - barWindow.sfInR }
                    PathArc {
                        x: barWindow.sfInX + barWindow.sfInW - barWindow.sfInR
                        y: barWindow.sfInY + barWindow.sfInH
                        radiusX: barWindow.sfInR; radiusY: barWindow.sfInR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfInX + barWindow.sfInR; y: barWindow.sfInY + barWindow.sfInH }
                    PathArc {
                        x: barWindow.sfInX
                        y: barWindow.sfInY + barWindow.sfInH - barWindow.sfInR
                        radiusX: barWindow.sfInR; radiusY: barWindow.sfInR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfInX; y: barWindow.sfInY + barWindow.sfInR }
                    PathArc {
                        x: barWindow.sfInX + barWindow.sfInR
                        y: barWindow.sfInY
                        radiusX: barWindow.sfInR; radiusY: barWindow.sfInR
                        direction: PathArc.Clockwise
                    }
                }
            }

            Shape {
                id: screenFrameFillSharp
                visible: barWindow.showScreenFrame && barWindow.sfInR <= 0
                preferredRendererType: Shape.CurveRenderer
                anchors.fill: parent

                ShapePath {
                    fillRule: ShapePath.OddEvenFill
                    strokeColor: "transparent"
                    fillColor: barWindow._glassFill

                    startX: 0
                    startY: 0
                    PathLine { x: barWindow.width; y: 0 }
                    PathLine { x: barWindow.width; y: barWindow.height }
                    PathLine { x: 0; y: barWindow.height }
                    PathLine { x: 0; y: 0 }

                    PathMove { x: barWindow.sfInX; y: barWindow.sfInY }
                    PathLine { x: barWindow.sfInX + barWindow.sfInW; y: barWindow.sfInY }
                    PathLine { x: barWindow.sfInX + barWindow.sfInW; y: barWindow.sfInY + barWindow.sfInH }
                    PathLine { x: barWindow.sfInX; y: barWindow.sfInY + barWindow.sfInH }
                    PathLine { x: barWindow.sfInX; y: barWindow.sfInY }
                }
            }

            Rectangle {
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH
                visible: !barWindow.isIslands && !barWindow.isFlush
                color: barWindow._glassFill
                radius: Metrics.radius
                bottomLeftRadius: barSurface.bottomLeftRadius
                topLeftRadius: barSurface.topLeftRadius
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            // Horizontal Islands fills
            Item {
                visible: barWindow.isIslands && !barWindow.isVertical
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH

                Rectangle {
                    x: 0
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: leftRow.x + leftRow.implicitWidth + 10
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }

                Rectangle {
                    visible: clockPill.visible
                    x: clockPill.x - 10
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: clockPill.width + 20
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }

                Rectangle {
                    visible: mprisPill.visible || hardwareGroup.visible
                    x: (mprisPill.visible ? mprisPill.x : hardwareGroup.x) - 10
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width - x)
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }
            }

            // Vertical Islands fills
            Item {
                visible: barWindow.isIslands && barWindow.isVertical
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: 0
                    height: topColV.y + topColV.implicitHeight + 10
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }

                Rectangle {
                    visible: clockPillV.visible
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: clockPillV.y - 8
                    height: clockPillV.height + 16
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }

                Rectangle {
                    visible: mprisPillV.visible || ShellConfig.showTray
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: bottomColV.y - 10
                    height: Math.max(0, parent.height - y)
                    radius: ShellConfig.barRadius
                    color: barWindow._glassFill
                }
            }
        }

        // Bar border layer (rendered below popupFillHost so fused popup fills cover the join edge)
        Item {
            id: barGlassBorders
            anchors.fill: parent
            z: 1
            visible: Metrics.borderSize > 0

            Item {
                x: barWindow.barOuterX
                y: barWindow.barOuterY
                width: barWindow.barOuterW
                height: barWindow.barOuterH
                clip: true

                Shape {
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isTop
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: barWindow._fB > 0 ? Colors.border : "transparent"
                        strokeWidth: barWindow._fB
                        capStyle: ShapePath.FlatCap

                        startX: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        startY: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                        PathArc {
                            x: barWindow._fR
                            y: barWindow._fH - barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine {
                            x: barWindow._fW - barWindow._fR
                            y: barWindow._fH - barWindow._fHalfB
                        }
                        PathArc {
                            x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW
                            y: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                    }
                }

                Shape {
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isBottom
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: barWindow._fB > 0 ? Colors.border : "transparent"
                        strokeWidth: barWindow._fB
                        capStyle: ShapePath.FlatCap

                        startX: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        startY: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                        PathArc {
                            x: barWindow._fR
                            y: barWindow._fR + barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: barWindow._fW - barWindow._fR
                            y: barWindow._fR + barWindow._fHalfB
                        }
                        PathArc {
                            x: barWindow._fR > 0 ? (barWindow._fW + barWindow._fHalfB) : barWindow._fW
                            y: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                    }
                }

                Shape {
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isLeft
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: barWindow._fB > 0 ? Colors.border : "transparent"
                        strokeWidth: barWindow._fB
                        capStyle: ShapePath.FlatCap

                        startX: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                        startY: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        PathArc {
                            x: barWindow._fH - barWindow._fHalfB
                            y: barWindow._fR
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                        PathLine {
                            x: barWindow._fH - barWindow._fHalfB
                            y: barWindow._fVH - barWindow._fR
                        }
                        PathArc {
                            x: barWindow._fR > 0 ? (barWindow._fH + barWindow._fR) : (barWindow._fH - barWindow._fHalfB)
                            y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Counterclockwise
                        }
                    }
                }

                Shape {
                    visible: barWindow.isFlush && !ShellConfig.frameFusesBar && barWindow.isRight
                    preferredRendererType: Shape.CurveRenderer
                    anchors.fill: parent

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: barWindow._fB > 0 ? Colors.border : "transparent"
                        strokeWidth: barWindow._fB
                        capStyle: ShapePath.FlatCap

                        startX: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                        startY: barWindow._fR > 0 ? -barWindow._fHalfB : 0
                        PathArc {
                            x: barWindow._fR + barWindow._fHalfB
                            y: barWindow._fR
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                        PathLine {
                            x: barWindow._fR + barWindow._fHalfB
                            y: barWindow._fVH - barWindow._fR
                        }
                        PathArc {
                            x: barWindow._fR > 0 ? 0 : barWindow._fHalfB
                            y: barWindow._fR > 0 ? (barWindow._fVH + barWindow._fHalfB) : barWindow._fVH
                            radiusX: barWindow._fArcR; radiusY: barWindow._fArcR
                            direction: PathArc.Clockwise
                        }
                    }
                }
            }

            // Caelestia enclosing screen-frame inner border
            Shape {
                id: screenFrameBorderRounded
                visible: barWindow.showScreenFrame && barWindow.sfB > 0 && barWindow.sfStrokeR > 0
                preferredRendererType: Shape.CurveRenderer
                anchors.fill: parent

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Colors.border
                    strokeWidth: barWindow.sfB
                    joinStyle: ShapePath.RoundJoin

                    startX: barWindow.sfStrokeX + barWindow.sfStrokeR
                    startY: barWindow.sfStrokeY
                    PathLine { x: barWindow.sfStrokeX + barWindow.sfStrokeW - barWindow.sfStrokeR; y: barWindow.sfStrokeY }
                    PathArc {
                        x: barWindow.sfStrokeX + barWindow.sfStrokeW
                        y: barWindow.sfStrokeY + barWindow.sfStrokeR
                        radiusX: barWindow.sfStrokeR; radiusY: barWindow.sfStrokeR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfStrokeX + barWindow.sfStrokeW; y: barWindow.sfStrokeY + barWindow.sfStrokeH - barWindow.sfStrokeR }
                    PathArc {
                        x: barWindow.sfStrokeX + barWindow.sfStrokeW - barWindow.sfStrokeR
                        y: barWindow.sfStrokeY + barWindow.sfStrokeH
                        radiusX: barWindow.sfStrokeR; radiusY: barWindow.sfStrokeR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfStrokeX + barWindow.sfStrokeR; y: barWindow.sfStrokeY + barWindow.sfStrokeH }
                    PathArc {
                        x: barWindow.sfStrokeX
                        y: barWindow.sfStrokeY + barWindow.sfStrokeH - barWindow.sfStrokeR
                        radiusX: barWindow.sfStrokeR; radiusY: barWindow.sfStrokeR
                        direction: PathArc.Clockwise
                    }
                    PathLine { x: barWindow.sfStrokeX; y: barWindow.sfStrokeY + barWindow.sfStrokeR }
                    PathArc {
                        x: barWindow.sfStrokeX + barWindow.sfStrokeR
                        y: barWindow.sfStrokeY
                        radiusX: barWindow.sfStrokeR; radiusY: barWindow.sfStrokeR
                        direction: PathArc.Clockwise
                    }
                }
            }

            Shape {
                id: screenFrameBorderSharp
                visible: barWindow.showScreenFrame && barWindow.sfB > 0 && barWindow.sfStrokeR <= 0
                preferredRendererType: Shape.CurveRenderer
                anchors.fill: parent

                ShapePath {
                    fillColor: "transparent"
                    strokeColor: Colors.border
                    strokeWidth: barWindow.sfB
                    joinStyle: ShapePath.MiterJoin

                    startX: barWindow.sfStrokeX
                    startY: barWindow.sfStrokeY
                    PathLine { x: barWindow.sfStrokeX + barWindow.sfStrokeW; y: barWindow.sfStrokeY }
                    PathLine { x: barWindow.sfStrokeX + barWindow.sfStrokeW; y: barWindow.sfStrokeY + barWindow.sfStrokeH }
                    PathLine { x: barWindow.sfStrokeX; y: barWindow.sfStrokeY + barWindow.sfStrokeH }
                    PathLine { x: barWindow.sfStrokeX; y: barWindow.sfStrokeY }
                }
            }

            Rectangle {
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH
                visible: !barWindow.isIslands && !barWindow.isFlush
                color: "transparent"
                border.width: Metrics.borderSize
                border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                radius: Metrics.radius
                bottomLeftRadius: barSurface.bottomLeftRadius
                topLeftRadius: barSurface.topLeftRadius
                Behavior on border.color { ColorAnimation { duration: 300 } }
            }

            // Horizontal Islands borders
            Item {
                visible: barWindow.isIslands && !barWindow.isVertical
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH

                Rectangle {
                    x: 0
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: leftRow.x + leftRow.implicitWidth + 10
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }

                Rectangle {
                    visible: clockPill.visible
                    x: clockPill.x - 10
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: clockPill.width + 20
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }

                Rectangle {
                    visible: mprisPill.visible || hardwareGroup.visible
                    x: (mprisPill.visible ? mprisPill.x : hardwareGroup.x) - 10
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width - x)
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }
            }

            // Vertical Islands borders
            Item {
                visible: barWindow.isIslands && barWindow.isVertical
                x: barWindow.barStripX
                y: barWindow.barStripY
                width: barWindow.barStripW
                height: barWindow.barStripH

                Rectangle {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: 0
                    height: topColV.y + topColV.implicitHeight + 10
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }

                Rectangle {
                    visible: clockPillV.visible
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: clockPillV.y - 8
                    height: clockPillV.height + 16
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }

                Rectangle {
                    visible: mprisPillV.visible || ShellConfig.showTray
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: bottomColV.y - 10
                    height: Math.max(0, parent.height - y)
                    radius: ShellConfig.barRadius
                    color: "transparent"
                    border.width: Metrics.borderSize
                    border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
                }
            }
        }

        Item {
            id: popupFillHost
            anchors.fill: parent
            z: 2
        }

        Item {
            id: popupStrokeHost
            anchors.fill: parent
            z: 3
        }
    }

    Rectangle {
        id: barSurface
        z: 5
        x: barWindow.barStripX
        y: barWindow.barStripY
        width: barWindow.barStripW
        height: barWindow.barStripH
        color: "transparent"
        border.width: 0
        radius: (barWindow.isFlush || barWindow.isIslands) ? 0 : Metrics.radius
        bottomLeftRadius: radius
        topLeftRadius: radius

        // ==================== HORIZONTAL BAR CONTENT ====================
        Item {
            anchors.fill: parent
            visible: !barWindow.isVertical

            ClippingRectangle {
                id: barVisualizerClip
                anchors.fill: parent
                anchors.margins: Metrics.borderSize
                radius: Math.max(0, (barWindow.isFlush ? 0 : Metrics.radius) - Metrics.borderSize)
                bottomLeftRadius: (barSurface.bottomLeftRadius > 0) ? Math.max(0, Metrics.radius - Metrics.borderSize) : 0
                topLeftRadius: (barSurface.topLeftRadius > 0) ? Math.max(0, Metrics.radius - Metrics.borderSize) : 0
                color: "transparent"
                readonly property bool visShow: Cava.barEnabled && (Cava.barWantsRun || Cava.hasSignal)
                readonly property bool _visActive: !barWindow.isVertical && !barWindow.isIslands && Cava.barEnabled && (visShow || visUnloadTimer.running)
                readonly property var _visSingle: visSingleLoader.item
                readonly property var _visSplitLeft: visSplitLeftLoader.item
                readonly property var _visSplitRight: visSplitRightLoader.item
                visible: !barWindow.isVertical && !barWindow.isIslands && Cava.barEnabled && (Cava.hasSignal || (_visSingle && _visSingle.opacity > 0.01) || (_visSplitLeft && _visSplitLeft.opacity > 0.01) || (_visSplitRight && _visSplitRight.opacity > 0.01))

                onVisShowChanged: {
                    if (visShow) visUnloadTimer.stop();
                    else visUnloadTimer.restart();
                }

                Timer {
                    id: visUnloadTimer
                    interval: 400
                    repeat: false
                }

                Loader {
                    id: visSingleLoader
                    x: (Cava.barZone === "right") ? Math.max(0, clockPill.x + clockPill.width + 16) : 0
                    y: 0
                    width: {
                        if (Cava.barZone === "left") return Math.max(0, clockPill.x - 16);
                        if (Cava.barZone === "right") return Math.max(0, barVisualizerClip.width - x);
                        return barVisualizerClip.width;
                    }
                    height: barVisualizerClip.height
                    asynchronous: false
                    active: barVisualizerClip._visActive && Cava.barZone !== "split"
                    sourceComponent: AudioVisualizer {
                        style: Cava.barStyle
                        align: Cava.barAlign
                        channel: Cava.barChannel
                        reverseFreq: Cava.barReverse
                        invert: Cava.barInvert
                        barCount: Cava.barBars
                        fillOpacity: Cava.barOpacity
                        maxHeightRatio: 0.84
                        opacity: (Cava.barZone !== "split" && barVisualizerClip.visShow) ? 1.0 : 0.0
                    }
                }

                Loader {
                    id: visSplitLeftLoader
                    x: 0
                    y: 0
                    width: Math.max(0, clockPill.x - 16)
                    height: barVisualizerClip.height
                    asynchronous: false
                    active: barVisualizerClip._visActive && Cava.barZone === "split" && Cava.barLeftEnabled
                    sourceComponent: AudioVisualizer {
                        style: Cava.barLeftStyle
                        align: Cava.barLeftAlign
                        channel: Cava.barLeftChannel
                        reverseFreq: Cava.barLeftReverse
                        invert: Cava.barLeftInvert
                        barCount: Cava.barLeftBars
                        fillOpacity: Cava.barLeftOpacity
                        maxHeightRatio: 0.84
                        opacity: (Cava.barZone === "split" && Cava.barLeftEnabled && barVisualizerClip.visShow) ? 1.0 : 0.0
                    }
                }

                Loader {
                    id: visSplitRightLoader
                    x: Math.max(0, clockPill.x + clockPill.width + 16)
                    y: 0
                    width: Math.max(0, barVisualizerClip.width - x)
                    height: barVisualizerClip.height
                    asynchronous: false
                    active: barVisualizerClip._visActive && Cava.barZone === "split" && Cava.barRightEnabled
                    sourceComponent: AudioVisualizer {
                        style: Cava.barRightStyle
                        align: Cava.barRightAlign
                        channel: Cava.barRightChannel
                        reverseFreq: Cava.barRightReverse
                        invert: Cava.barRightInvert
                        barCount: Cava.barRightBars
                        fillOpacity: Cava.barRightOpacity
                        maxHeightRatio: 0.84
                        opacity: (Cava.barZone === "split" && Cava.barRightEnabled && barVisualizerClip.visShow) ? 1.0 : 0.0
                    }
                }
            }

            MouseArea {
                anchors.fill: parent
                onClicked: Popups.closeAll()
            }

            // Left: unclickable Arch logo + workspaces
            RowLayout {
                id: leftRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: ShellConfig.frameFusesBar ? ShellConfig.frameT : (Metrics.borderSize + 4)
                spacing: 2

                Item {
                    id: archSlot
                    implicitWidth: distro.implicitWidth + 4
                    Layout.fillHeight: true
                    Text {
                        id: distro
                        x: 2
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uDB82\uDCC7"   // nf-md-arch (U+F08C7)
                        font.family: Metrics.fontMain
                        font.pixelSize: Math.min(25, Metrics.barHeight - Metrics.borderSize * 2 - 6)
                        color: Colors.accent
                    }
                }

                Row {
                    visible: ShellConfig.showWorkspaces
                    spacing: 0
                    Repeater {
                        model: Hyprland.workspaceCount
                        WorkspaceButton {
                            required property int index
                            wsId: index + 1
                            debug: barWindow.debug
                        }
                    }
                }
            }

            // Center: clock
            Pill {
                id: clockPill
                visible: ShellConfig.showClock
                anchors.centerIn: parent
                debug: barWindow.debug

                Text {
                    text: Holidays.formatClock(barWindow.now)
                    font.family: Metrics.fontMain
                    font.pixelSize: Metrics.fontSize
                    font.weight: Metrics.fontWeight
                    color: Colors.accent
                }

                onClicked: barWindow.togglePopup("calendar")
            }

            // Right: MPRIS pill + hardware group
            Pill {
                id: mprisPill
                visible: ShellConfig.showMediaPill && Media.hasPlayer
                anchors.right: hardwareGroup.visible ? hardwareGroup.left : parent.right
                anchors.rightMargin: hardwareGroup.visible ? 4 : (Metrics.borderSize + 8)
                anchors.verticalCenter: parent.verticalCenter
                debug: barWindow.debug

                Marquee {
                    prefixIcon: Media.barIcon
                    rawText: Media.barText
                    playing: Media.isPlaying
                    alwaysScrollWhenPlaying: true
                    minScrollWidth: 140
                    maxTextWidth: ShellConfig.mediaMarqueeWidth
                }

                onClicked: barWindow.togglePopup("media")
                onMiddleClicked: Media.togglePlaying()
                onRightClicked: Media.next()
                onScrolled: function(delta) {
                    Media.stepVolume(delta);
                }
            }

            Row {
                id: hardwareGroup
                visible: ShellConfig.showTray
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.rightMargin: ShellConfig.frameFusesBar ? Math.max(2, ShellConfig.frameT - 2) : (Metrics.borderSize + 6)
                spacing: ShellConfig.traySpacing

                BarIconSlot {
                    id: networkSlot
                    text: Network.icon
                    iconSource: Network.iconSource
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    alert: Network.isAlert
                    dimmed: Network.dimmed
                    tooltipText: Network.tooltip
                    onTooltipTextChanged: {
                        if (hovered) barTooltip.show(networkSlot, tooltipText);
                    }
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(networkSlot, tooltipText);
                        else barTooltip.hide(networkSlot);
                    }
                    onClicked: barWindow.togglePopup("network")
                    onMiddleClicked: Network.checkConnectivity(true)
                    onRightClicked: Quickshell.execDetached(["nm-connection-editor"])
                }

                BarIconSlot {
                    id: bluetoothSlot
                    text: Bluetooth.icon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Bluetooth.dimmed
                    tooltipText: Bluetooth.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(bluetoothSlot, tooltipText);
                        else barTooltip.hide(bluetoothSlot);
                    }
                    onClicked: barWindow.togglePopup("bluetooth")
                    onRightClicked: Quickshell.execDetached(["blueman-manager"])
                }

                BarIconSlot {
                    id: audioSlot
                    text: Audio.icon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Audio.muted
                    tooltipText: Audio.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(audioSlot, tooltipText);
                        else barTooltip.hide(audioSlot);
                    }
                    onClicked: barWindow.togglePopup("audio")
                    onRightClicked: Quickshell.execDetached(["pavucontrol"])
                    onMiddleClicked: Audio.toggleMute()
                    onScrolled: function(delta) {
                        Audio.stepVolume(delta);
                    }
                }

                BarIconSlot {
                    id: batterySlot
                    visible: Power.visibleInBar
                    text: Power.label
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    warning: Power.isWarning
                    critical: Power.isCritical
                    tooltipText: Power.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(batterySlot, tooltipText);
                        else barTooltip.hide(batterySlot);
                    }
                }

                BarIconSlot {
                    id: notificationSlot
                    visible: Notifications.unreadCount > 0 || Notifications.dnd
                    text: Notifications.barIcon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Notifications.dnd
                    tooltipText: Notifications.barTooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(notificationSlot, tooltipText);
                        else barTooltip.hide(notificationSlot);
                    }
                    onClicked: Notifications.toggleDrawer()
                    onRightClicked: Notifications.toggleDnd()

                    Rectangle {
                        visible: !Notifications.dnd && Notifications.unreadCount > 0
                        width: 6
                        height: 6
                        radius: 3
                        color: Colors.accent
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 7
                        anchors.rightMargin: 4
                    }
                }

                Item {
                    id: trayContainer
                    visible: Tray.count > 0
                    implicitWidth: visible ? trayRow.implicitWidth : 0
                    implicitHeight: Metrics.barHeight

                    Row {
                        id: trayRow
                        anchors.centerIn: parent
                        spacing: ShellConfig.traySpacing

                        Repeater {
                            model: Tray.items

                            Item {
                                id: trayItemDelegate
                                required property var modelData
                                readonly property int iconSize: Math.max(12, Math.min(24, Tray.iconSize(trayItemDelegate.modelData) + (ShellConfig.trayIconSize - 18)))
                                width: Math.max(22, iconSize + 6)
                                height: Metrics.barHeight

                                readonly property bool isMono: Tray.isMonochrome(trayItemDelegate.modelData)
                                readonly property bool useMono: (ShellConfig.trayStyle === "monochrome") || (ShellConfig.trayStyle === "tinted" && isMono)
                                readonly property bool useTinted: (ShellConfig.trayStyle === "tinted") && !isMono
                                readonly property bool useOriginal: ShellConfig.trayStyle === "original"
                                readonly property color baseTintColor: ShellConfig.trayStyle === "tinted" ? Colors.mix(Colors.fg, Colors.accent, 0.55) : Colors.accent
                                readonly property color monoColor: {
                                    if (trayMouseArea.containsMouse) return Colors.alpha(Colors.fg, 0.95);
                                    if (Tray.isRecording(trayItemDelegate.modelData)) return Colors.critical;
                                    if (Tray.isAttention(trayItemDelegate.modelData)) return Colors.warning;
                                    return baseTintColor;
                                }

                                Image {
                                    id: trayIconImage
                                    width: trayItemDelegate.iconSize
                                    height: trayItemDelegate.iconSize
                                    anchors.centerIn: parent
                                    fillMode: Image.PreserveAspectFit
                                    sourceSize.width: Math.round(trayItemDelegate.iconSize * Screen.devicePixelRatio)
                                    sourceSize.height: Math.round(trayItemDelegate.iconSize * Screen.devicePixelRatio)
                                    source: Tray.iconSource(trayItemDelegate.modelData)
                                    smooth: true
                                    visible: trayItemDelegate.useOriginal
                                }

                                ColorOverlay {
                                    anchors.fill: trayIconImage
                                    source: trayIconImage
                                    visible: trayItemDelegate.useMono
                                    color: trayItemDelegate.monoColor

                                    Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }

                                MultiEffect {
                                    anchors.fill: trayIconImage
                                    source: trayIconImage
                                    visible: trayItemDelegate.useTinted
                                    saturation: trayMouseArea.containsMouse ? -0.15 : -0.50
                                    colorization: trayMouseArea.containsMouse ? 0.15 : 0.35
                                    colorizationColor: trayItemDelegate.baseTintColor

                                    Behavior on saturation { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on colorization { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                    Behavior on colorizationColor { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                                }

                                MouseArea {
                                    id: trayMouseArea
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                    cursorShape: Qt.PointingHandCursor
                                    onEntered: {
                                        if (Popups.activePopout === null && !(barWindow._trayMenuPopup && barWindow._trayMenuPopup.open)) {
                                            barTooltip.show(trayItemDelegate, Tray.tooltipFor(trayItemDelegate.modelData));
                                        }
                                    }
                                    onExited: barTooltip.hide(trayItemDelegate)
                                    onClicked: function(mouse) {
                                        barTooltip.hideImmediately();
                                        if (mouse.button === Qt.RightButton) {
                                            if (trayItemDelegate.modelData.hasMenu || trayItemDelegate.modelData.menu) {
                                                barWindow.openTrayMenu(trayItemDelegate, trayItemDelegate.modelData);
                                            } else {
                                                var pt = trayItemDelegate.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                                trayItemDelegate.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                            }
                                        } else if (mouse.button === Qt.MiddleButton) {
                                            trayItemDelegate.modelData.secondaryActivate();
                                        } else if (trayItemDelegate.modelData.onlyMenu) {
                                            if (trayItemDelegate.modelData.hasMenu || trayItemDelegate.modelData.menu) {
                                                barWindow.openTrayMenu(trayItemDelegate, trayItemDelegate.modelData);
                                            } else {
                                                var pt = trayItemDelegate.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                                trayItemDelegate.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                            }
                                        } else {
                                            trayItemDelegate.modelData.activate();
                                        }
                                    }
                                    onWheel: function(wheel) {
                                        trayItemDelegate.modelData.scroll(wheel.angleDelta.y, false);
                                    }
                                }
                            }
                        }
                    }
                }

                BarIconSlot {
                    id: powerSlot
                    text: "\uDB81\uDC25"
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize + 2
                    iconStyle: ShellConfig.trayStyle
                    customColor: (ShellConfig.powerButtonStyle === "red") ? barWindow.powerRed : "transparent"
                    customHoverColor: (ShellConfig.powerButtonStyle === "red") ? barWindow.powerRedHover : "transparent"
                    tooltipText: "Power Menu (Super+Shift+P)"
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(powerSlot, tooltipText);
                        else barTooltip.hide(powerSlot);
                    }
                    onClicked: {
                        barTooltip.hideImmediately();
                        Popups.closeAll();
                        Quickshell.execDetached(["bash", "-c", "pkill -x wlogout || wlogout -b 4 -L 260 -R 260 -T 380 -B 380 -c 0 -r 0"]);
                    }
                    onRightClicked: {
                        barTooltip.hideImmediately();
                        Quickshell.execDetached([Quickshell.env("HOME") + "/Shared/Projects/hyprdeck/scripts/hyprdeck-settings", "--open"]);
                    }
                }
            }
        }

        // ==================== VERTICAL RAIL CONTENT (Left / Right Docking) ====================
        Item {
            anchors.fill: parent
            visible: barWindow.isVertical

            MouseArea {
                anchors.fill: parent
                onClicked: Popups.closeAll()
            }

            // Top: unclickable Arch logo + Workspaces
            Column {
                id: topColV
                anchors.top: parent.top
                anchors.topMargin: Metrics.borderSize + 8 + (ShellConfig.frameFusesBar ? ShellConfig.frameT : 0)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4

                Item {
                    id: archSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Metrics.barHeight - 4
                    height: distroV.implicitHeight + 2

                    Text {
                        id: distroV
                        anchors.centerIn: parent
                        text: "\uDB82\uDCC7"
                        font.family: Metrics.fontMain
                        font.pixelSize: 22
                        color: Colors.accent
                    }
                }

                Column {
                    visible: ShellConfig.showWorkspaces
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 2

                    Repeater {
                        model: Hyprland.workspaceCount
                        WorkspaceButton {
                            required property int index
                            anchors.horizontalCenter: parent.horizontalCenter
                            wsId: index + 1
                            debug: barWindow.debug
                        }
                    }
                }
            }

            // Center: Stacked Clock Pill
            Pill {
                id: clockPillV
                visible: ShellConfig.showClock
                anchors.centerIn: parent
                paddingX: 6
                paddingY: 6
                debug: barWindow.debug

                Text {
                    text: Qt.formatDateTime(barWindow.now, (Holidays.clockTimeFormat === "12h") ? "hh\nmm\nAP" : "HH\nmm")
                    horizontalAlignment: Text.AlignHCenter
                    lineHeight: 0.95
                    font.family: Metrics.fontMain
                    font.pixelSize: Math.max(10, Metrics.fontSize - 1)
                    font.weight: Metrics.fontWeight
                    color: Colors.accent
                }

                onClicked: barWindow.togglePopup("calendar")
            }

            // Bottom: Media Icon + Hardware + Tray
            Column {
                id: bottomColV
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Metrics.borderSize + 8 + (ShellConfig.frameFusesBar ? ShellConfig.frameT : 0)
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 4

                Pill {
                    id: mprisPillV
                    visible: ShellConfig.showMediaPill && Media.hasPlayer
                    anchors.horizontalCenter: parent.horizontalCenter
                    paddingX: 6
                    paddingY: 6
                    debug: barWindow.debug

                    Text {
                        text: Media.barIcon !== "" ? Media.barIcon : "󰎆"
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
                        color: Media.isPlaying ? Colors.accent : Colors.alpha(Colors.fg, 0.55)
                    }

                    onClicked: barWindow.togglePopup("media")
                    onMiddleClicked: Media.togglePlaying()
                    onRightClicked: Media.next()
                    onScrolled: function(delta) { Media.stepVolume(delta); }
                    onHoveredChanged: {
                        if (hovered && Media.barText) barTooltip.show(mprisPillV, Media.barText);
                        else barTooltip.hide(mprisPillV);
                    }
                }

                Column {
                    id: statusTrayColV
                    visible: ShellConfig.showTray
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: ShellConfig.traySpacing

                BarIconSlot {
                    id: networkSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: Network.icon
                    iconSource: Network.iconSource
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    alert: Network.isAlert
                    dimmed: Network.dimmed
                    tooltipText: Network.tooltip
                    onTooltipTextChanged: {
                        if (hovered) barTooltip.show(networkSlotV, tooltipText);
                    }
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(networkSlotV, tooltipText);
                        else barTooltip.hide(networkSlotV);
                    }
                    onClicked: barWindow.togglePopup("network")
                    onMiddleClicked: Network.checkConnectivity(true)
                    onRightClicked: Quickshell.execDetached(["nm-connection-editor"])
                }

                BarIconSlot {
                    id: bluetoothSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: Bluetooth.icon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Bluetooth.dimmed
                    tooltipText: Bluetooth.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(bluetoothSlotV, tooltipText);
                        else barTooltip.hide(bluetoothSlotV);
                    }
                    onClicked: barWindow.togglePopup("bluetooth")
                    onRightClicked: Quickshell.execDetached(["blueman-manager"])
                }

                BarIconSlot {
                    id: audioSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: Audio.icon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Audio.muted
                    tooltipText: Audio.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(audioSlotV, tooltipText);
                        else barTooltip.hide(audioSlotV);
                    }
                    onClicked: barWindow.togglePopup("audio")
                    onRightClicked: Quickshell.execDetached(["pavucontrol"])
                    onMiddleClicked: Audio.toggleMute()
                    onScrolled: function(delta) { Audio.stepVolume(delta); }
                }

                BarIconSlot {
                    id: batterySlotV
                    visible: Power.visibleInBar
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: Power.icon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    warning: Power.isWarning
                    critical: Power.isCritical
                    tooltipText: Power.tooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(batterySlotV, tooltipText);
                        else barTooltip.hide(batterySlotV);
                    }
                }

                BarIconSlot {
                    id: notificationSlotV
                    visible: Notifications.unreadCount > 0 || Notifications.dnd
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: Notifications.barIcon
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize
                    iconStyle: ShellConfig.trayStyle
                    dimmed: Notifications.dnd
                    tooltipText: Notifications.barTooltip
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(notificationSlotV, tooltipText);
                        else barTooltip.hide(notificationSlotV);
                    }
                    onClicked: Notifications.toggleDrawer()
                    onRightClicked: Notifications.toggleDnd()

                    Rectangle {
                        visible: !Notifications.dnd && Notifications.unreadCount > 0
                        width: 6
                        height: 6
                        radius: 3
                        color: Colors.accent
                        anchors.top: parent.top
                        anchors.right: parent.right
                        anchors.topMargin: 5
                        anchors.rightMargin: 4
                    }
                }

                Column {
                    id: trayColumnV
                    visible: Tray.count > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: ShellConfig.traySpacing

                    Repeater {
                        model: Tray.items

                        Item {
                            id: trayItemV
                            required property var modelData
                            readonly property int iconSize: Math.max(12, Math.min(24, Tray.iconSize(trayItemV.modelData) + (ShellConfig.trayIconSize - 18)))
                            width: Metrics.barHeight - 4
                            height: Math.max(22, iconSize + 6)

                            readonly property bool isMono: Tray.isMonochrome(trayItemV.modelData)
                            readonly property bool useMono: (ShellConfig.trayStyle === "monochrome") || (ShellConfig.trayStyle === "tinted" && isMono)
                            readonly property bool useTinted: (ShellConfig.trayStyle === "tinted") && !isMono
                            readonly property bool useOriginal: ShellConfig.trayStyle === "original"
                            readonly property color baseTintColor: ShellConfig.trayStyle === "tinted" ? Colors.mix(Colors.fg, Colors.accent, 0.55) : Colors.accent
                            readonly property color monoColor: {
                                if (trayMouseV.containsMouse) return Colors.alpha(Colors.fg, 0.95);
                                if (Tray.isRecording(trayItemV.modelData)) return Colors.critical;
                                if (Tray.isAttention(trayItemV.modelData)) return Colors.warning;
                                return baseTintColor;
                            }

                            Image {
                                id: trayIconImageV
                                width: trayItemV.iconSize
                                height: trayItemV.iconSize
                                anchors.centerIn: parent
                                fillMode: Image.PreserveAspectFit
                                sourceSize.width: Math.round(trayItemV.iconSize * Screen.devicePixelRatio)
                                sourceSize.height: Math.round(trayItemV.iconSize * Screen.devicePixelRatio)
                                source: Tray.iconSource(trayItemV.modelData)
                                smooth: true
                                visible: trayItemV.useOriginal
                            }

                            ColorOverlay {
                                anchors.fill: trayIconImageV
                                source: trayIconImageV
                                visible: trayItemV.useMono
                                color: trayItemV.monoColor
                                Behavior on color { ColorAnimation { duration: 200; easing.type: Easing.OutCubic } }
                            }

                            MultiEffect {
                                anchors.fill: trayIconImageV
                                source: trayIconImageV
                                visible: trayItemV.useTinted
                                saturation: trayMouseV.containsMouse ? -0.15 : -0.50
                                colorization: trayMouseV.containsMouse ? 0.15 : 0.35
                                colorizationColor: trayItemV.baseTintColor
                            }

                            MouseArea {
                                id: trayMouseV
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onEntered: {
                                    if (Popups.activePopout === null && !(barWindow._trayMenuPopup && barWindow._trayMenuPopup.open)) {
                                        barTooltip.show(trayItemV, Tray.tooltipFor(trayItemV.modelData));
                                    }
                                }
                                onExited: barTooltip.hide(trayItemV)
                                onClicked: function(mouse) {
                                    barTooltip.hideImmediately();
                                    if (mouse.button === Qt.RightButton) {
                                        if (trayItemV.modelData.hasMenu || trayItemV.modelData.menu) {
                                            barWindow.openTrayMenu(trayItemV, trayItemV.modelData);
                                        } else {
                                            var pt = trayItemV.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                            trayItemV.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                        }
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        trayItemV.modelData.secondaryActivate();
                                    } else if (trayItemV.modelData.onlyMenu) {
                                        if (trayItemV.modelData.hasMenu || trayItemV.modelData.menu) {
                                            barWindow.openTrayMenu(trayItemV, trayItemV.modelData);
                                        } else {
                                            var pt = trayItemV.mapToItem(barWindow.contentItem, mouse.x, mouse.y);
                                            trayItemV.modelData.display(barWindow, Math.round(pt.x), Math.round(pt.y));
                                        }
                                    } else {
                                        trayItemV.modelData.activate();
                                    }
                                }
                                    onWheel: function(wheel) {
                                    trayItemV.modelData.scroll(wheel.angleDelta.y, false);
                                }
                            }
                        }
                    }
                }
                }

                BarIconSlot {
                    id: powerSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    implicitWidth: Metrics.barHeight - 4
                    implicitHeight: Math.max(24, barWindow.hwIconSize + 10)
                    text: "\uDB81\uDC25"
                    iconSize: barWindow.hwIconSize
                    fontSize: barWindow.hwGlyphSize + 2
                    iconStyle: ShellConfig.trayStyle
                    customColor: (ShellConfig.powerButtonStyle === "red") ? barWindow.powerRed : "transparent"
                    customHoverColor: (ShellConfig.powerButtonStyle === "red") ? barWindow.powerRedHover : "transparent"
                    tooltipText: "Power Menu (Super+Shift+P)"
                    onHoverChanged: function(isHovered) {
                        if (isHovered) barTooltip.show(powerSlotV, tooltipText);
                        else barTooltip.hide(powerSlotV);
                    }
                    onClicked: {
                        barTooltip.hideImmediately();
                        Popups.closeAll();
                        Quickshell.execDetached(["bash", "-c", "pkill -x wlogout || wlogout -b 4 -L 260 -R 260 -T 380 -B 380 -c 0 -r 0"]);
                    }
                    onRightClicked: {
                        barTooltip.hideImmediately();
                        Quickshell.execDetached([Quickshell.env("HOME") + "/Shared/Projects/hyprdeck/scripts/hyprdeck-settings", "--open"]);
                    }
                }
            }
        }
    }

    Item {
        id: popupsHost
        anchors.fill: parent
        z: 6

        Loader {
            id: calendarPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "CalendarCard.qml"
            onLoaded: {
                const p = calendarPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? clockPillV : clockPill; });
            }
        }

        Loader {
            id: mediaPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "MediaCard.qml"
            onLoaded: {
                const p = mediaPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? mprisPillV : mprisPill; });
            }
        }

        Loader {
            id: audioPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "AudioCard.qml"
            onLoaded: {
                const p = audioPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? audioSlotV : audioSlot; });
            }
        }

        Loader {
            id: bluetoothPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "BluetoothCard.qml"
            onLoaded: {
                const p = bluetoothPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? bluetoothSlotV : bluetoothSlot; });
            }
        }

        Loader {
            id: networkPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "NetworkCard.qml"
            onLoaded: {
                const p = networkPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? networkSlotV : networkSlot; });
            }
        }

        Loader {
            id: trayMenuLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "../components/TrayMenu.qml"
            onLoaded: {
                const p = trayMenuLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
            }
        }
    }
}
