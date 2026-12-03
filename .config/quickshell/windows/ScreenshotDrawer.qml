import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland as QSH
import "../theme"
import "../services"

// Persistent Clipboard Drawer toggled via Super+F1 or clicking the ScreenshotChip.
// Docked flush at the bottom center edge with Caelestia-style Shape morph animation,
// All/Text/Images/Screenshots tabs, KDE-style click-to-copy-and-close, and keyboard nav.
PanelWindow {
    id: root

    readonly property var tabs: [
        { id: "all",        label: "All" },
        { id: "text",       label: "Text" },
        { id: "image",      label: "Images" },
        { id: "screenshot", label: "Screenshots" }
    ]

    readonly property var filteredItems: Clipboard.itemsForTab(Clipboard.activeTab)
    property int selectedIndex: 0
    property bool focusPrimed: false

    // Dimensions & ShellConfig-reactive placement/morph properties
    property int cardWidth: ShellConfig.clipboardWidth
    readonly property int cardHeight: Math.min(Math.max(300, root.height - 96), ShellConfig.clipboardHeight)
    property int cardRadius: ShellConfig.popupRadius
    readonly property color drawerFillColor: Colors.alpha(Colors.shellBg, ShellConfig.barOpacity)

    readonly property string pos: ShellConfig.clipboardPosition // "bottom-left" | "bottom-center" | "bottom-right" | "top-center"
    readonly property bool isTop: pos === "top-center"
    readonly property bool isMorph: ShellConfig.clipboardStyle === "morph"
    readonly property real topEdgeY: (ShellConfig.barPosition === "top") ? Metrics.reservedStrip : 0
    readonly property real bottomEdgeY: (ShellConfig.barPosition === "bottom") ? (root.height - Metrics.reservedStrip) : root.height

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
    property int openDuration: 450
    property int closeDuration: 240
    property real contentFadeStart: 0.20
    property real contentFadeEnd: 0.85

    readonly property real snappedCardWidth: snapPx(cardWidth)
    readonly property real fullHeight: snapPx(Math.max(1, cardHeight))

    property real originWidth: cardWidth * 0.42
    property real closeEndWidth: 56
    property real effectiveOriginWidth: Clipboard.drawerOpen ? originWidth : closeEndWidth
    Behavior on effectiveOriginWidth { NumberAnimation { duration: 90; easing.type: Easing.OutQuad } }

    readonly property real currentWidth: {
        if (!isMorph) return snappedCardWidth;
        var p = Math.max(0.0, Math.min(1.0, animProg));
        var pw = Clipboard.drawerOpen ? p : Math.pow(p, 1.65);
        var w = effectiveOriginWidth + (snappedCardWidth - effectiveOriginWidth) * pw;
        if (animProg > 1.0) {
            w = Math.min(snappedCardWidth + 12, snappedCardWidth + (snappedCardWidth - effectiveOriginWidth) * (animProg - 1.0) * 0.5);
        }
        return w;
    }
    readonly property real currentHeight: isMorph ? Math.max(0, fullHeight * animProg) : fullHeight
    readonly property real cardX: {
        if (root.pos === "bottom-left") {
            var leftPad = (ShellConfig.barPosition === "left") ? (Metrics.reservedStrip + 16) : 16;
            return snapPx(Math.max(16, leftPad));
        }
        if (root.pos === "bottom-right") {
            var rightPad = (ShellConfig.barPosition === "right") ? (Metrics.reservedStrip + 16) : 16;
            return snapPx(Math.max(16, root.width - snappedCardWidth - rightPad));
        }
        return snapPx((root.width - snappedCardWidth) / 2);
    }
    readonly property real currentX: {
        if (!isMorph) return cardX;
        return (Math.abs(animProg - 1.0) < 0.0005) ? cardX : (cardX + (snappedCardWidth - currentWidth) / 2);
    }
    readonly property real currentY: {
        if (!isMorph) {
            return root.isTop ? (root.topEdgeY + 16) : (root.bottomEdgeY - 16 - fullHeight);
        }
        return root.isTop ? root.topEdgeY : (root.bottomEdgeY - currentHeight);
    }

    readonly property real morphB: snapPx(Metrics.borderSize)
    readonly property real rawFilletR: Math.min(cardRadius, 12)
    readonly property real rawCornerR: cardRadius
    readonly property real morphScale: Math.max(0.0, Math.min(1.0, (cardRect.height - morphB) / Math.max(1.0, rawFilletR + rawCornerR)))
    readonly property real morphFilletR: Math.min(cardRect.width * 0.5, rawFilletR * morphScale)
    readonly property real morphCornerR: Math.max(0.0, Math.min(cardRect.width * 0.5 - morphFilletR, Math.min(cardRect.width * 0.5 - morphB, rawCornerR * morphScale)))

    readonly property real morphXl: cardRect.x + morphB / 2
    readonly property real morphXr: cardRect.x + cardRect.width - morphB / 2
    readonly property real morphYt: cardRect.y + morphB / 2
    readonly property real morphYb: cardRect.y + cardRect.height - morphB / 2
    readonly property real morphYcTop: root.topEdgeY - morphB / 2
    readonly property real morphYc: (ShellConfig.barPosition === "bottom") ? (root.bottomEdgeY + morphB / 2) : (root.bottomEdgeY - morphB / 2)
    readonly property real fillTopY: root.topEdgeY - morphB
    readonly property real fillBottomY: (ShellConfig.barPosition === "bottom") ? (root.bottomEdgeY + morphB) : root.bottomEdgeY

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    visible: Clipboard.drawerOpen || root.animProg > 0.001 || (!root.isMorph && floatCardBg.opacity > 0.01)
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "qs-popup-clipboard"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: Clipboard.drawerOpen
        ? (focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
        : WlrKeyboardFocus.None

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    NumberAnimation {
        id: morphAnim
        target: root
        property: "animProg"
        alwaysRunToEnd: false
    }

    onFilteredItemsChanged: {
        if (root.filteredItems.length === 0) {
            root.selectedIndex = 0;
        } else if (root.selectedIndex >= root.filteredItems.length) {
            root.selectedIndex = root.filteredItems.length - 1;
        }
    }

    function selectTab(tabId) {
        if (Clipboard.activeTab === tabId) return;
        Clipboard.activeTab = tabId;
        root.selectedIndex = 0;
        if (clipList) clipList.contentY = 0;
    }

    function cycleTab(delta) {
        var idx = 0;
        for (var i = 0; i < root.tabs.length; i++) {
            if (root.tabs[i].id === Clipboard.activeTab) {
                idx = i;
                break;
            }
        }
        var nextIdx = (idx + delta + root.tabs.length) % root.tabs.length;
        selectTab(root.tabs[nextIdx].id);
    }

    function _syncDrawerOpen(isOpen) {
        if (isOpen) {
            root.selectedIndex = 0;
            if (clipList) clipList.contentY = 0;
            root.focusPrimed = false;
            focusPrimeTimer.restart();
            morphAnim.stop();
            morphAnim.duration = root.openDuration;
            morphAnim.easing.type = Easing.BezierSpline;
            morphAnim.easing.bezierCurve = root.openCurve;
            morphAnim.to = 1.0;
            morphAnim.start();
            Qt.callLater(function() {
                if (Clipboard.drawerOpen) keyCatcher.forceActiveFocus();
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
        target: Clipboard
        function onDrawerOpenChanged() {
            root._syncDrawerOpen(Clipboard.drawerOpen);
        }
    }

    Component.onCompleted: {
        if (Clipboard.drawerOpen) {
            root._syncDrawerOpen(true);
        }
    }

    Timer {
        id: focusPrimeTimer
        interval: 75
        repeat: false
        onTriggered: if (Clipboard.drawerOpen) root.focusPrimed = true
    }

    QSH.HyprlandFocusGrab {
        active: Clipboard.drawerOpen && root.focusPrimed
        windows: [root]
        onCleared: Clipboard.closeDrawer()
    }

    // Click outside drawer to close
    MouseArea {
        anchors.fill: parent
        enabled: Clipboard.drawerOpen
        acceptedButtons: Qt.AllButtons
        onPressed: Clipboard.closeDrawer()
    }

    // Edge Caelestia-style morph shape (supports bottom-edge and top-edge)
    Item {
        id: morphShapeWrapper
        z: 1
        x: 0
        y: root.isTop ? Math.max(0, root.fillTopY) : 0
        width: parent.width
        height: root.isTop ? Math.max(0, parent.height - y) : Math.max(0, root.fillBottomY)
        clip: true
        opacity: Math.max(0.0, Math.min(1.0, cardRect.height / 14.0))
        visible: root.isMorph && (Clipboard.drawerOpen || root.animProg > 0.001)

        Shape {
            id: morphShape
            visible: !root.isTop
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

                // Concave right fillet: from (xr + r, fillBottomY) to (xr, yc - r)
                PathArc {
                    x: root.morphXr
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? (root.morphFilletR + root.morphB * 0.5) : 0
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr; y: root.morphYt + root.morphCornerR }

                // Convex top-right corner: to (xr - R, yt)
                PathArc {
                    x: root.morphXr - root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl + root.morphCornerR; y: root.morphYt }

                // Convex top-left corner: to (xl, yt + R)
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

                // Concave left fillet: from (xl, yc - r) to (xl - r, fillBottomY)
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

                // Concave left fillet: to (xl, yc - r)
                PathArc {
                    x: root.morphXl
                    y: (root.morphFilletR > 0) ? (root.morphYc - root.morphFilletR) : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }

                PathLine { x: root.morphXl; y: root.morphYt + root.morphCornerR }

                // Convex top-left corner: to (xl + R, yt)
                PathArc {
                    x: root.morphXl + root.morphCornerR
                    y: root.morphYt
                    radiusX: root.morphCornerR
                    radiusY: root.morphCornerR
                    direction: PathArc.Clockwise
                }

                PathLine { x: root.morphXr - root.morphCornerR; y: root.morphYt }

                // Convex top-right corner: to (xr, yt + R)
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

                // Concave right fillet: to (xr + r, yc)
                PathArc {
                    x: (root.morphFilletR > 0) ? (root.morphXr + root.morphFilletR) : root.morphXr
                    y: (root.morphFilletR > 0) ? root.morphYc : root.fillBottomY
                    radiusX: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    radiusY: (root.morphFilletR > 0) ? root.morphFilletR : 0
                    direction: PathArc.Counterclockwise
                }
            }
        }

        // Top-edge Caelestia-style Shape when clipboardPosition === "top-center"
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
    }

    Item {
        id: cardRect
        z: 2
        x: root.currentX
        y: root.currentY
        width: root.currentWidth
        height: root.currentHeight

        transform: Translate {
            y: root.isMorph ? 0 : (Clipboard.drawerOpen ? 0 : (root.isTop ? -36 : 36))
            Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        }

        // Rounded background when clipboardStyle === "floating"
        Rectangle {
            id: floatCardBg
            anchors.fill: parent
            radius: root.cardRadius
            color: root.drawerFillColor
            border.width: Metrics.borderSize
            border.color: Metrics.borderSize > 0 ? Colors.border : "transparent"
            visible: !root.isMorph
            opacity: Clipboard.drawerOpen ? 1.0 : 0.0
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
                if (!Clipboard.drawerOpen) return;

                if (event.key === Qt.Key_Escape) {
                    Clipboard.closeDrawer();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Down) {
                    if (root.filteredItems.length > 0) {
                        root.selectedIndex = Math.min(root.filteredItems.length - 1, root.selectedIndex + 1);
                        clipList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Up) {
                    if (root.filteredItems.length > 0) {
                        root.selectedIndex = Math.max(0, root.selectedIndex - 1);
                        clipList.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                    if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredItems.length) {
                        Clipboard.copyItem(root.filteredItems[root.selectedIndex], true);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Delete) {
                    if (root.selectedIndex >= 0 && root.selectedIndex < root.filteredItems.length) {
                        Clipboard.deleteItem(root.filteredItems[root.selectedIndex]);
                    }
                    event.accepted = true;
                } else if (event.key === Qt.Key_Tab || event.key === Qt.Key_Right) {
                    root.cycleTab(1);
                    event.accepted = true;
                } else if (event.key === Qt.Key_Backtab || event.key === Qt.Key_Left) {
                    root.cycleTab(-1);
                    event.accepted = true;
                }
            }

            Item {
                id: contentClipper
                anchors.fill: parent
                clip: true
                opacity: root.isMorph
                    ? Math.max(0.0, Math.min(1.0, (root.animProg - root.contentFadeStart) / (root.contentFadeEnd - root.contentFadeStart)))
                    : (Clipboard.drawerOpen ? 1.0 : 0.0)
                Behavior on opacity {
                    enabled: !root.isMorph
                    NumberAnimation { duration: 180; easing.type: Easing.OutCubic }
                }

                Item {
                    id: cardContent
                    anchors.top: parent.top
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: root.cardWidth
                    height: root.cardHeight
                    transform: Translate {
                        y: root.isMorph
                            ? ((root.isTop ? -12 : 12) * (1.0 - Math.max(0.0, Math.min(1.0, root.animProg))))
                            : 0
                    }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 8

                        // ---------------- Header ----------------
                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                text: "󰅍  Clipboard"
                                font.family: Metrics.fontMain
                                font.pixelSize: 13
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
                                    text: String(root.filteredItems.length)
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: Font.Bold
                                    color: Colors.accent
                                }
                            }

                            Item { Layout.fillWidth: true }

                            // Open Screenshots Folder Button
                            Rectangle {
                                visible: Clipboard.activeTab === "all" || Clipboard.activeTab === "screenshot"
                                Layout.preferredWidth: folderLbl.implicitWidth + 14
                                Layout.preferredHeight: 24
                                radius: 6
                                color: folderMouse.containsMouse ? Colors.accent : Colors.surface
                                border.width: 1
                                border.color: Colors.alpha(Colors.accent, 0.4)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: folderLbl
                                    anchors.centerIn: parent
                                    text: "󰉋 Folder"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: folderMouse.containsMouse ? Colors.bg : Colors.accent
                                }

                                MouseArea {
                                    id: folderMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Clipboard.openFolder()
                                }
                            }

                            // Clear Active Tab Button
                            Rectangle {
                                visible: root.filteredItems.length > 0
                                Layout.preferredWidth: clearLbl.implicitWidth + 12
                                Layout.preferredHeight: 24
                                radius: 6
                                color: clearMouse.containsMouse ? Colors.critical : Colors.surface
                                border.width: 1
                                border.color: Colors.alpha(clearMouse.containsMouse ? Colors.critical : Colors.accent, 0.4)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    id: clearLbl
                                    anchors.centerIn: parent
                                    text: "󰆴 Clear"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    font.weight: Font.DemiBold
                                    color: clearMouse.containsMouse ? Colors.bg : Colors.muted
                                }

                                MouseArea {
                                    id: clearMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Clipboard.clearTab(Clipboard.activeTab)
                                }
                            }

                            // Close Button
                            Rectangle {
                                Layout.preferredWidth: 24
                                Layout.preferredHeight: 24
                                radius: 6
                                color: closeMouse.containsMouse ? Colors.accent : Colors.surface
                                border.width: 1
                                border.color: Colors.alpha(Colors.accent, 0.4)

                                Behavior on color { ColorAnimation { duration: 120 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: "󰅖"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 11
                                    color: closeMouse.containsMouse ? Colors.bg : Colors.fg
                                }

                                MouseArea {
                                    id: closeMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: Clipboard.closeDrawer()
                                }
                            }
                        }

                        // ---------------- Minimal Segmented Tab Bar ----------------
                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: 7
                            color: Colors.alpha(Colors.surface, 0.72)
                            border.width: 1
                            border.color: Colors.alpha(Colors.accent, 0.20)

                            RowLayout {
                                anchors.fill: parent
                                anchors.margins: 3
                                spacing: 3

                                Repeater {
                                    model: root.tabs

                                    Rectangle {
                                        id: tabBtn
                                        required property var modelData
                                        readonly property bool isSelected: Clipboard.activeTab === tabBtn.modelData.id

                                        Layout.fillWidth: true
                                        Layout.fillHeight: true
                                        radius: 5
                                        color: tabBtn.isSelected
                                            ? Colors.accent
                                            : (tabMouse.containsMouse ? Colors.alpha(Colors.accent, 0.14) : "transparent")

                                        Behavior on color { ColorAnimation { duration: 110 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: tabBtn.modelData.label
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 10
                                            font.weight: tabBtn.isSelected ? Font.Bold : Font.Medium
                                            color: tabBtn.isSelected ? Colors.bg : Colors.alpha(Colors.fg, 0.85)
                                        }

                                        MouseArea {
                                            id: tabMouse
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: root.selectTab(tabBtn.modelData.id)
                                        }
                                    }
                                }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            Layout.preferredHeight: 1
                            color: Colors.alpha(Colors.accent, 0.26)
                        }

                        // Feedback line
                        Text {
                            visible: Clipboard.statusBanner !== ""
                            text: "󰄬 " + Clipboard.statusBanner
                            font.family: Metrics.fontMain
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            color: Colors.accent
                            Layout.fillWidth: true
                        }

                        // Empty State
                        Item {
                            visible: root.filteredItems.length === 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            Column {
                                anchors.centerIn: parent
                                spacing: 8

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: {
                                        if (Clipboard.activeTab === "text") return "󰈚";
                                        if (Clipboard.activeTab === "image") return "󰋩";
                                        if (Clipboard.activeTab === "screenshot") return "󰄀";
                                        return "󰅍";
                                    }
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 32
                                    color: Colors.alpha(Colors.accent, 0.55)
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: {
                                        if (Clipboard.activeTab === "text") return "No copied text";
                                        if (Clipboard.activeTab === "image") return "No copied images";
                                        if (Clipboard.activeTab === "screenshot") return "No recent screenshots";
                                        return "Clipboard is empty";
                                    }
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    font.weight: Font.DemiBold
                                    color: Colors.fg
                                }

                                Text {
                                    anchors.horizontalCenter: parent.horizontalCenter
                                    text: {
                                        if (Clipboard.activeTab === "text") return "Copied text snippets will appear here";
                                        if (Clipboard.activeTab === "image") return "Copied images will appear here";
                                        if (Clipboard.activeTab === "screenshot") return "Press Print or Super+Shift+S to capture";
                                        return "Copy text, images, or press Print / Super+Shift+S";
                                    }
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    color: Colors.muted
                                }
                            }
                        }

                        // ---------------- Scrollable Clipboard List ----------------
                        ListView {
                            id: clipList
                            visible: root.filteredItems.length > 0
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            model: root.filteredItems
                            spacing: 8
                            clip: true
                            boundsBehavior: Flickable.StopAtBounds

                            delegate: Rectangle {
                                id: clipCard
                                required property var modelData
                                required property int index

                                readonly property bool isText: clipCard.modelData && clipCard.modelData.kind === "text"
                                readonly property bool isShot: clipCard.modelData && clipCard.modelData.kind === "screenshot"
                                readonly property bool isSelected: clipCard.index === root.selectedIndex
                                readonly property bool isHighlighted: clipCard.isSelected || cardHover.hovered

                                width: clipList.width
                                height: cardCol.implicitHeight + 16
                                radius: 10
                                color: clipCard.isHighlighted ? Metrics.popupElevated : Metrics.popupSurface
                                border.width: clipCard.isSelected ? 1.5 : 1
                                border.color: Colors.alpha(
                                    Colors.accent,
                                    clipCard.isSelected ? 0.85 : (cardHover.hovered ? 0.50 : 0.22)
                                )

                                Behavior on color { ColorAnimation { duration: 110 } }
                                Behavior on border.color { ColorAnimation { duration: 110 } }

                                HoverHandler { id: cardHover }

                                ColumnLayout {
                                    id: cardCol
                                    anchors.left: parent.left
                                    anchors.right: parent.right
                                    anchors.top: parent.top
                                    anchors.margins: 8
                                    spacing: 6

                                    // ---- TEXT CARD CONTENT ----
                                    Item {
                                        visible: clipCard.isText
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: textCardCol.implicitHeight

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Clipboard.copyItem(clipCard.modelData, true)
                                        }

                                        ColumnLayout {
                                            id: textCardCol
                                            anchors.left: parent.left
                                            anchors.right: parent.right
                                            spacing: 6

                                            Text {
                                                Layout.fillWidth: true
                                                text: clipCard.modelData ? String(clipCard.modelData.preview || clipCard.modelData.text || "") : ""
                                                textFormat: Text.PlainText
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 11
                                                color: Colors.fg
                                                wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                                                maximumLineCount: 3
                                                elide: Text.ElideRight
                                                lineHeight: 1.25
                                            }

                                            RowLayout {
                                                Layout.fillWidth: true
                                                spacing: 6

                                                Text {
                                                    Layout.fillWidth: true
                                                    text: {
                                                        if (!clipCard.modelData) return "";
                                                        var lc = Number(clipCard.modelData.lineCount || 1);
                                                        var cc = Number(clipCard.modelData.charCount || 0);
                                                        var span = (lc > 1) ? (lc + " lines") : (cc + " chars");
                                                        return "󰈚 Text • " + span + " • " + (clipCard.modelData.timestamp || "");
                                                    }
                                                    font.family: Metrics.fontMain
                                                    font.pixelSize: 9
                                                    color: Colors.muted
                                                    elide: Text.ElideRight
                                                }

                                                // Hover Copy Icon Button
                                                Rectangle {
                                                    Layout.preferredWidth: 24
                                                    Layout.preferredHeight: 22
                                                    radius: 5
                                                    opacity: (clipCard.isHighlighted || textCopyMouse.containsMouse) ? 1.0 : 0.45
                                                    color: textCopyMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.14)
                                                    border.width: 1
                                                    border.color: Colors.alpha(Colors.accent, 0.35)

                                                    Behavior on color { ColorAnimation { duration: 110 } }
                                                    Behavior on opacity { NumberAnimation { duration: 110 } }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "󰆏"
                                                        font.family: Metrics.fontMain
                                                        font.pixelSize: 10
                                                        color: textCopyMouse.containsMouse ? Colors.bg : Colors.accent
                                                    }

                                                    MouseArea {
                                                        id: textCopyMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Clipboard.copyItem(clipCard.modelData, true)
                                                    }
                                                }

                                                // Delete Icon Button
                                                Rectangle {
                                                    Layout.preferredWidth: 24
                                                    Layout.preferredHeight: 22
                                                    radius: 5
                                                    opacity: (clipCard.isHighlighted || textDelMouse.containsMouse) ? 1.0 : 0.45
                                                    color: textDelMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.muted, 0.12)
                                                    border.width: 1
                                                    border.color: Colors.alpha(textDelMouse.containsMouse ? Colors.critical : Colors.muted, 0.3)

                                                    Behavior on color { ColorAnimation { duration: 110 } }
                                                    Behavior on opacity { NumberAnimation { duration: 110 } }

                                                    Text {
                                                        anchors.centerIn: parent
                                                        text: "󰆴"
                                                        font.family: Metrics.fontMain
                                                        font.pixelSize: 10
                                                        color: textDelMouse.containsMouse ? Colors.bg : Colors.muted
                                                    }

                                                    MouseArea {
                                                        id: textDelMouse
                                                        anchors.fill: parent
                                                        hoverEnabled: true
                                                        cursorShape: Qt.PointingHandCursor
                                                        onClicked: Clipboard.deleteItem(clipCard.modelData)
                                                    }
                                                }
                                            }
                                        }
                                    }

                                    // ---- IMAGE / SCREENSHOT CARD CONTENT ----
                                    Rectangle {
                                        visible: !clipCard.isText
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 108
                                        radius: 7
                                        color: Colors.bg
                                        clip: true

                                        Image {
                                            anchors.fill: parent
                                            source: (!clipCard.isText && clipCard.modelData && clipCard.modelData.path)
                                                ? root._encodeFileUrl(clipCard.modelData.path)
                                                : ""
                                            asynchronous: true
                                            cache: false
                                            fillMode: Image.PreserveAspectCrop
                                            smooth: true
                                        }

                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: Clipboard.copyItem(clipCard.modelData, true)
                                        }

                                        // Top-left type/mode + time pill
                                        Rectangle {
                                            anchors.top: parent.top
                                            anchors.left: parent.left
                                            anchors.margins: 6
                                            width: metaLbl.implicitWidth + 12
                                            height: 19
                                            radius: 5
                                            color: Colors.alpha(Colors.bg, 0.85)
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)

                                            Text {
                                                id: metaLbl
                                                anchors.centerIn: parent
                                                text: {
                                                    if (!clipCard.modelData || clipCard.isText) return "";
                                                    var ts = clipCard.modelData.timestamp || "";
                                                    if (clipCard.isShot) {
                                                        return Clipboard.modeLabel(clipCard.modelData.mode) + " • " + ts;
                                                    }
                                                    var w = Number(clipCard.modelData.width || 0);
                                                    var h = Number(clipCard.modelData.height || 0);
                                                    var dims = (w > 0 && h > 0) ? (" " + w + "×" + h) : "";
                                                    return "Image" + dims + " • " + ts;
                                                }
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 9
                                                font.weight: Font.DemiBold
                                                color: Colors.fg
                                            }
                                        }

                                        // Top-right Saved badge
                                        Rectangle {
                                            visible: !!(clipCard.modelData && clipCard.modelData.savedPath)
                                            anchors.top: parent.top
                                            anchors.right: parent.right
                                            anchors.margins: 6
                                            width: savedPillLbl.implicitWidth + 10
                                            height: 19
                                            radius: 5
                                            color: Colors.alpha(Colors.accent, 0.9)

                                            Text {
                                                id: savedPillLbl
                                                anchors.centerIn: parent
                                                text: "󰄬 Saved"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 9
                                                font.weight: Font.Bold
                                                color: Colors.bg
                                            }
                                        }
                                    }

                                    // Image/Screenshot action buttons row (Annotate, Save, Delete)
                                    RowLayout {
                                        visible: !clipCard.isText
                                        Layout.fillWidth: true
                                        spacing: 6

                                        // Annotate
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: editBtnMouse.containsMouse ? Colors.accent : Colors.alpha(Colors.accent, 0.14)
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰏫 Annotate"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: editBtnMouse.containsMouse ? Colors.bg : Colors.accent
                                            }

                                            MouseArea {
                                                id: editBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Clipboard.annotateItem(clipCard.modelData)
                                            }
                                        }

                                        // Save
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: saveBtnMouse.containsMouse
                                                ? Colors.accent
                                                : ((clipCard.modelData && clipCard.modelData.savedPath) ? Colors.alpha(Colors.accent, 0.24) : Colors.alpha(Colors.accent, 0.14))
                                            border.width: 1
                                            border.color: Colors.alpha(Colors.accent, 0.35)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: (clipCard.modelData && clipCard.modelData.savedPath) ? "󰄬 Saved" : "󰆓 Save"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 10
                                                font.weight: Font.DemiBold
                                                color: saveBtnMouse.containsMouse ? Colors.bg : Colors.accent
                                            }

                                            MouseArea {
                                                id: saveBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Clipboard.saveItem(clipCard.modelData)
                                            }
                                        }

                                        // Delete
                                        Rectangle {
                                            Layout.preferredWidth: 28
                                            Layout.preferredHeight: 24
                                            radius: 6
                                            color: delBtnMouse.containsMouse ? Colors.critical : Colors.alpha(Colors.muted, 0.12)
                                            border.width: 1
                                            border.color: Colors.alpha(delBtnMouse.containsMouse ? Colors.critical : Colors.muted, 0.3)
                                            Behavior on color { ColorAnimation { duration: 120 } }

                                            Text {
                                                anchors.centerIn: parent
                                                text: "󰆴"
                                                font.family: Metrics.fontMain
                                                font.pixelSize: 11
                                                color: delBtnMouse.containsMouse ? Colors.bg : Colors.muted
                                            }

                                            MouseArea {
                                                id: delBtnMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: Clipboard.deleteItem(clipCard.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
