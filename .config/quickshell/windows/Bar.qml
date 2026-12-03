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
    readonly property int flushCornerR: (isFlush && ShellConfig.barConcaveCorners) ? Math.max(0, Math.min(24, ShellConfig.barRadius)) : 0
    readonly property real marginTop: (isTop || isVertical) ? (isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) : 0
    readonly property real marginBottom: (isBottom || isVertical) ? (isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) : 0
    readonly property real marginLeft: (isLeft || !isVertical) ? (isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) : 0
    readonly property real marginRight: (isRight || !isVertical) ? (isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) : 0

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
            powerPopupLoader.item,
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

    readonly property var _powerPopup: powerPopupLoader.item
    readonly property var _trayMenuPopup: trayMenuLoader.item

    function ensurePopup(name) {
        popupIdleUnloadTimer.stop();
        let loader = null;
        if (name === "calendar") loader = calendarPopupLoader;
        else if (name === "media") loader = mediaPopupLoader;
        else if (name === "audio") loader = audioPopupLoader;
        else if (name === "bluetooth") loader = bluetoothPopupLoader;
        else if (name === "network") loader = networkPopupLoader;
        else if (name === "power") loader = powerPopupLoader;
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
                powerPopupLoader,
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
        Popups.registerLazyPanel("power", barWindow, function() { return barWindow.ensurePopup("power"); });
    }

    Component.onDestruction: {
        Popups.unregisterLazyPanel("calendar", barWindow);
        Popups.unregisterLazyPanel("media", barWindow);
        Popups.unregisterLazyPanel("audio", barWindow);
        Popups.unregisterLazyPanel("bluetooth", barWindow);
        Popups.unregisterLazyPanel("network", barWindow);
        Popups.unregisterLazyPanel("power", barWindow);
    }

    readonly property bool anyFusedPopupActive: {
        const list = [
            powerPopupLoader.item,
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
                    visible: barWindow.isFlush && barWindow.isTop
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
                    visible: barWindow.isFlush && barWindow.isBottom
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
                    visible: barWindow.isFlush && barWindow.isLeft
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
                    visible: barWindow.isFlush && barWindow.isRight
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
                    visible: barWindow.isFlush && barWindow.isTop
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
                    visible: barWindow.isFlush && barWindow.isBottom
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
                    visible: barWindow.isFlush && barWindow.isLeft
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
                    visible: barWindow.isFlush && barWindow.isRight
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
        bottomLeftRadius: (barWindow.isTop && !barWindow.isIslands && !barWindow.isFlush && ShellConfig.effectivePopupFuse && barWindow._powerPopup && (barWindow._powerPopup.open || barWindow._powerPopup.animProg > 0.001)) ? 0 : radius
        topLeftRadius: (barWindow.isBottom && !barWindow.isIslands && !barWindow.isFlush && ShellConfig.effectivePopupFuse && barWindow._powerPopup && (barWindow._powerPopup.open || barWindow._powerPopup.animProg > 0.001)) ? 0 : radius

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

            // Left: distro + workspaces
            RowLayout {
                id: leftRow
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: Metrics.borderSize + 2
                spacing: 6

                Item {
                    id: archSlot
                    implicitWidth: distro.implicitWidth + 10 + 4
                    Layout.fillHeight: true
                    Text {
                        id: distro
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        text: "\uDB82\uDCC7"   // nf-md-arch (U+F08C7)
                        font.family: Metrics.fontMain
                        font.pixelSize: Math.min(28, Metrics.barHeight - Metrics.borderSize * 2 - 4)
                        color: Colors.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barWindow.togglePopup("power")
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
                anchors.rightMargin: Metrics.borderSize + 8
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

            // Top: Arch logo + Workspaces
            Column {
                id: topColV
                anchors.top: parent.top
                anchors.topMargin: Metrics.borderSize + 8
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 8

                Item {
                    id: archSlotV
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Metrics.barHeight - 4
                    height: distroV.implicitHeight + 6

                    Text {
                        id: distroV
                        anchors.centerIn: parent
                        text: "\uDB82\uDCC7"
                        font.family: Metrics.fontMain
                        font.pixelSize: 24
                        color: Colors.accent
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: barWindow.togglePopup("power")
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
                anchors.bottomMargin: Metrics.borderSize + 8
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
            id: powerPopupLoader
            anchors.fill: parent
            asynchronous: false
            active: false
            source: "PowerMenuCard.qml"
            onLoaded: {
                const p = powerPopupLoader.item;
                p.barWindow = barWindow;
                p.fillHost = popupFillHost;
                p.strokeHost = popupStrokeHost;
                p.fillLayerMode = true;
                p.anchorItem = Qt.binding(function() { return barWindow.isVertical ? archSlotV : archSlot; });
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
