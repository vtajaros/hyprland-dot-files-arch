import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Qt5Compat.GraphicalEffects
import Quickshell
import "../theme"
import "../components"
import "../services"

PopupPanel {
    id: root

    panelName: "tray-menu"
    rightAligned: true
    rightMargin: 14
    topOffset: Metrics.reservedStrip + 8

    readonly property int minCardWidth: 200
    readonly property int maxCardWidth: 280
    property int measuredContentWidth: 170
    cardWidth: Math.max(minCardWidth, Math.min(maxCardWidth, measuredContentWidth + cardPadding * 2 + 6))

    cardRadius: ShellConfig.popupRadius
    cardPadding: 12
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? Math.max(anchorItem.width, 60) : 120

    readonly property int normalOpenDuration: 450
    readonly property int normalCloseDuration: 240
    readonly property int switchOpenDuration: 380
    readonly property int switchCloseDuration: 160

    property var targetModelData: null
    property Item pendingTarget: null
    property var pendingModelData: null
    readonly property bool switching: Boolean(pendingTarget) || switchOpenTimer.running

    readonly property string headerSubtitle: (submenuDepth === 0) ? appSubtitle(targetModelData) : ""
    readonly property int headerRowHeight: headerSubtitle !== "" ? 34 : 24
    readonly property int maxCardHeight: 560
    readonly property int headerBlockHeight: headerRowHeight + 8 + 1 + 8
    cardHeight: Math.min(maxCardHeight, Math.max(72, headerBlockHeight + menuLayout.implicitHeight + cardPadding * 2))

    property var submenuStack: []
    readonly property int submenuDepth: submenuStack.length
    readonly property string currentTitle: submenuDepth > 0 ? submenuStack[submenuDepth - 1].title : ""
    readonly property var currentChildren: submenuDepth > 0
        ? submenuStack[submenuDepth - 1].opener.children
        : menuOpener.children

    QsMenuOpener {
        id: menuOpener
        menu: root.targetModelData ? root.targetModelData.menu : null
    }

    Component {
        id: submenuOpenerComponent
        QsMenuOpener {}
    }

    Timer {
        id: switchOpenTimer
        interval: 25
        repeat: false
        onTriggered: {
            root.recomputeContentWidth();
            root.open = true;
        }
    }

    function appDisplayTitle(item) {
        if (!item) return "Menu";
        var tt = String(item.tooltipTitle || "").trim();
        if (tt !== "" && tt.indexOf("\n") === -1 && tt.indexOf(":") === -1) {
            return tt;
        }
        var base = String(item.title || item.id || "").trim();
        if (base !== "") {
            if (base === base.toLowerCase()) {
                return base.charAt(0).toUpperCase() + base.slice(1);
            }
            return base;
        }
        return "Menu";
    }

    function normalizeStatusText(raw) {
        var parts = String(raw || "").replace(/\u00a0/g, " ").split("\n");
        var cleaned = [];
        for (var i = 0; i < parts.length; i++) {
            var line = parts[i].trim();
            if (line !== "") cleaned.push(line);
        }
        return cleaned.join(" · ");
    }

    function appSubtitle(item) {
        if (!item) return "";
        var tt = String(item.tooltipTitle || "").trim();
        if (tt !== "" && (tt.indexOf("\n") !== -1 || tt.indexOf(":") !== -1)) {
            return normalizeStatusText(tt);
        }
        var td = String(item.tooltipDescription || "").trim();
        if (td !== "" && td !== appDisplayTitle(item)) {
            return normalizeStatusText(td);
        }
        return "";
    }

    property bool _recomputeQueued: false

    function _doRecomputeContentWidth() {
        var maxW = 0;
        if (submenuDepth === 0) {
            var textW = Math.max(
                headerTitleText ? headerTitleText.implicitWidth : 0,
                (headerSubtitleText && headerSubtitleText.visible) ? headerSubtitleText.implicitWidth : 0
            );
            maxW = (targetModelData ? 23 : 0) + textW;
        } else {
            maxW = 24 + (submenuTitleText ? submenuTitleText.implicitWidth : 0);
        }

        if (menuRepeater) {
            for (var i = 0; i < menuRepeater.count; i++) {
                var it = menuRepeater.itemAt(i);
                if (it && it.visible && it.naturalWidth > maxW) {
                    maxW = it.naturalWidth;
                }
            }
        }
        measuredContentWidth = Math.ceil(maxW);
    }

    function recomputeContentWidth() {
        if (_recomputeQueued) return;
        _recomputeQueued = true;
        Qt.callLater(function() {
            _recomputeQueued = false;
            _doRecomputeContentWidth();
        });
    }

    function cancelPendingSwitch() {
        switchOpenTimer.stop();
        pendingTarget = null;
        pendingModelData = null;
    }

    function applyPendingSwitch() {
        if (!pendingTarget || !pendingModelData) return;
        anchorItem = pendingTarget;
        targetModelData = pendingModelData;
        pendingTarget = null;
        pendingModelData = null;
        updateAnchorX();
        recomputeContentWidth();
        switchOpenTimer.restart();
    }

    function close() {
        cancelPendingSwitch();
        closeDuration = normalCloseDuration;
        openDuration = normalOpenDuration;
        open = false;
    }

    function closeForPopoutSwitch() {
        cancelPendingSwitch();
        closeDuration = normalCloseDuration;
        openDuration = normalOpenDuration;
        open = false;
    }

    function openMenu(target, modelData) {
        if (!target || !modelData) return;
        if (open && anchorItem === target && !pendingTarget) {
            close();
            return;
        }
        if (open || animProg > 0.001 || switchOpenTimer.running) {
            switchOpenTimer.stop();
            pendingTarget = target;
            pendingModelData = modelData;
            closeDuration = switchCloseDuration;
            openDuration = switchOpenDuration;
            if (open) {
                open = false;
            } else if (!shouldBeVisible) {
                clearSubmenus();
                applyPendingSwitch();
            }
            return;
        }

        clearSubmenus();
        closeDuration = normalCloseDuration;
        openDuration = normalOpenDuration;
        anchorItem = target;
        targetModelData = modelData;
        updateAnchorX();
        recomputeContentWidth();
        open = true;
    }

    onShouldBeVisibleChanged: {
        if (!shouldBeVisible) {
            clearSubmenus();
            if (pendingTarget && pendingModelData) {
                applyPendingSwitch();
            } else {
                closeDuration = normalCloseDuration;
                openDuration = normalOpenDuration;
            }
        }
    }

    onAnimProgChanged: {
        if (open && animProg >= 0.999 && !switching) {
            closeDuration = normalCloseDuration;
            openDuration = normalOpenDuration;
        }
    }

    onSubmenuDepthChanged: recomputeContentWidth()
    onTargetModelDataChanged: recomputeContentWidth()

    function enterSubmenu(entry, title) {
        var opener = submenuOpenerComponent.createObject(root, { menu: entry });
        var stack = submenuStack.slice();
        stack.push({ opener: opener, title: title });
        submenuStack = stack;
    }

    function leaveSubmenu() {
        if (submenuStack.length === 0) return;
        var stack = submenuStack.slice();
        var top = stack.pop();
        submenuStack = stack;
        top.opener.destroy();
    }

    function clearSubmenus() {
        for (var i = 0; i < submenuStack.length; i++) {
            submenuStack[i].opener.destroy();
        }
        submenuStack = [];
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // ---------------- Header: App Icon + Title (+ Status Subtitle) OR Submenu Back Bar ----------------
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: root.headerRowHeight
            spacing: 8

            // Root header icon
            Item {
                visible: root.submenuDepth === 0 && Boolean(root.targetModelData)
                Layout.preferredWidth: 15
                Layout.preferredHeight: 15
                Layout.alignment: Qt.AlignVCenter

                readonly property bool isMono: Tray.isMonochrome(root.targetModelData)
                readonly property bool useMono: (ShellConfig.trayStyle === "monochrome") || (ShellConfig.trayStyle === "tinted" && isMono)
                readonly property bool useTinted: (ShellConfig.trayStyle === "tinted") && !isMono
                readonly property bool useOriginal: ShellConfig.trayStyle === "original"

                Image {
                    id: headerIconImg
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    sourceSize.width: Math.round(15 * Screen.devicePixelRatio)
                    sourceSize.height: Math.round(15 * Screen.devicePixelRatio)
                    source: Tray.iconSource(root.targetModelData)
                    smooth: true
                    visible: parent.useOriginal
                }

                ColorOverlay {
                    anchors.fill: headerIconImg
                    source: headerIconImg
                    visible: parent.useMono
                    color: Colors.accent
                }

                MultiEffect {
                    anchors.fill: headerIconImg
                    source: headerIconImg
                    visible: parent.useTinted
                    saturation: -0.50
                    colorization: 0.35
                    colorizationColor: Colors.accent
                }
            }

            // Root header title + optional muted subtitle
            ColumnLayout {
                visible: root.submenuDepth === 0
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignVCenter
                spacing: 1

                Text {
                    id: headerTitleText
                    text: root.appDisplayTitle(root.targetModelData)
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    color: Colors.accent
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    onImplicitWidthChanged: root.recomputeContentWidth()
                }

                Text {
                    id: headerSubtitleText
                    visible: root.headerSubtitle !== ""
                    text: root.headerSubtitle
                    font.family: Metrics.fontMain
                    font.pixelSize: 10
                    color: Colors.muted
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    onImplicitWidthChanged: root.recomputeContentWidth()
                }
            }

            // Submenu header with back button
            Rectangle {
                visible: root.submenuDepth > 0
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 6
                color: backMouse.containsMouse ? Colors.alpha(Colors.accent, 0.16) : "transparent"

                Behavior on color { ColorAnimation { duration: 120 } }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 4
                    anchors.rightMargin: 4
                    spacing: 6

                    Text {
                        text: ""
                        color: Colors.accent
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
                        Layout.alignment: Qt.AlignVCenter
                    }

                    Text {
                        id: submenuTitleText
                        text: root.currentTitle
                        color: Colors.accent
                        font.family: Metrics.fontMain
                        font.pixelSize: 13
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                        Layout.alignment: Qt.AlignVCenter
                        onImplicitWidthChanged: root.recomputeContentWidth()
                    }
                }

                MouseArea {
                    id: backMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.leaveSubmenu()
                }
            }
        }

        // ---------------- Divider ----------------
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.alpha(Colors.accent, 0.35)
        }

        // ---------------- Scrollable Menu List ----------------
        Flickable {
            id: menuFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: menuLayout.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: menuLayout
                width: menuFlick.width
                spacing: 3

                Repeater {
                    id: menuRepeater
                    model: root.currentChildren

                    onItemAdded: root.recomputeContentWidth()
                    onItemRemoved: root.recomputeContentWidth()

                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index

                        width: menuLayout.width
                        implicitHeight: (modelData && modelData.isSeparator) ? 9 : 32
                        height: implicitHeight
                        visible: Boolean(modelData && (String(modelData.text || "") !== "" || modelData.isSeparator))

                        readonly property real naturalWidth: {
                            if (!modelData || modelData.isSeparator) return 0;
                            var w = 20 + rowLabel.implicitWidth;
                            if (modelData.buttonType !== QsMenuButtonType.None) w += 22;
                            if (String(modelData.icon || "") !== "") w += 22;
                            if (modelData.hasChildren) w += 18;
                            return w;
                        }

                        onNaturalWidthChanged: if (visible) root.recomputeContentWidth()
                        onVisibleChanged: root.recomputeContentWidth()

                        // Separator
                        Rectangle {
                            visible: Boolean(rowItem.modelData && rowItem.modelData.isSeparator)
                            anchors.verticalCenter: parent.verticalCenter
                            anchors.left: parent.left
                            anchors.leftMargin: 6
                            anchors.right: parent.right
                            anchors.rightMargin: 6
                            height: 1
                            color: Colors.alpha(Colors.accent, 0.22)
                        }

                        // Card-style hover background
                        Rectangle {
                            visible: Boolean(rowItem.modelData && !rowItem.modelData.isSeparator)
                            anchors.fill: parent
                            radius: 8
                            color: rowMouse.containsMouse && rowItem.modelData && rowItem.modelData.enabled
                                ? Metrics.popupElevated
                                : "transparent"
                            border.width: rowMouse.containsMouse && rowItem.modelData && rowItem.modelData.enabled ? 1 : 0
                            border.color: Colors.alpha(Colors.accent, 0.45)

                            Behavior on color { ColorAnimation { duration: 120 } }
                        }

                        // Content row
                        RowLayout {
                            visible: Boolean(rowItem.modelData && !rowItem.modelData.isSeparator)
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 8
                            opacity: (rowItem.modelData && rowItem.modelData.enabled) ? 1.0 : 0.4

                            // Checkbox / radio indicator
                            Text {
                                visible: Boolean(rowItem.modelData && rowItem.modelData.buttonType !== QsMenuButtonType.None)
                                Layout.preferredWidth: 14
                                Layout.alignment: Qt.AlignVCenter
                                text: {
                                    if (!rowItem.modelData || rowItem.modelData.checkState !== Qt.Checked) return " ";
                                    return rowItem.modelData.buttonType === QsMenuButtonType.RadioButton ? "●" : "";
                                }
                                color: Colors.accent
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                            }

                            // Menu item icon if present
                            Item {
                                visible: Boolean(rowItem.modelData && String(rowItem.modelData.icon || "") !== "")
                                Layout.preferredWidth: 15
                                Layout.preferredHeight: 15
                                Layout.alignment: Qt.AlignVCenter

                                readonly property bool isMono: Tray.isMenuIconMonochrome(rowItem.modelData, root.targetModelData)
                                readonly property bool useMono: (ShellConfig.trayStyle === "monochrome") || (ShellConfig.trayStyle === "tinted" && isMono)
                                readonly property bool useTinted: (ShellConfig.trayStyle === "tinted") && !isMono
                                readonly property bool useOriginal: ShellConfig.trayStyle === "original"

                                Image {
                                    id: rowIconImg
                                    anchors.fill: parent
                                    sourceSize.width: Math.round(15 * Screen.devicePixelRatio)
                                    sourceSize.height: Math.round(15 * Screen.devicePixelRatio)
                                    source: Tray.menuIconSource(rowItem.modelData, root.targetModelData)
                                    fillMode: Image.PreserveAspectFit
                                    smooth: true
                                    visible: parent.useOriginal
                                }

                                ColorOverlay {
                                    anchors.fill: rowIconImg
                                    source: rowIconImg
                                    visible: parent.useMono
                                    color: rowMouse.containsMouse ? Colors.fg : Colors.accent

                                    Behavior on color { ColorAnimation { duration: 120 } }
                                }

                                MultiEffect {
                                    anchors.fill: rowIconImg
                                    source: rowIconImg
                                    visible: parent.useTinted
                                    saturation: rowMouse.containsMouse ? -0.15 : -0.50
                                    colorization: rowMouse.containsMouse ? 0.15 : 0.35
                                    colorizationColor: Colors.accent
                                }
                            }

                            // Label
                            Text {
                                id: rowLabel
                                Layout.fillWidth: true
                                Layout.alignment: Qt.AlignVCenter
                                text: rowItem.modelData ? String(rowItem.modelData.text || "") : ""
                                color: Colors.fg
                                font.family: Metrics.fontMain
                                font.pixelSize: 12
                                font.weight: rowMouse.containsMouse ? Font.DemiBold : Font.Medium
                                elide: Text.ElideRight
                            }

                            // Submenu chevron
                            Text {
                                visible: Boolean(rowItem.modelData && rowItem.modelData.hasChildren)
                                Layout.alignment: Qt.AlignVCenter
                                text: ""
                                color: rowMouse.containsMouse ? Colors.fg : Colors.accent
                                font.family: Metrics.fontMain
                                font.pixelSize: 11
                            }
                        }

                        MouseArea {
                            id: rowMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            enabled: Boolean(rowItem.modelData && !rowItem.modelData.isSeparator && rowItem.modelData.enabled)
                            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                            onClicked: {
                                if (!rowItem.modelData) return;
                                if (rowItem.modelData.hasChildren) {
                                    root.enterSubmenu(rowItem.modelData, rowItem.modelData.text);
                                } else {
                                    if (typeof rowItem.modelData.sendTriggered === "function") {
                                        rowItem.modelData.sendTriggered();
                                    } else if (typeof rowItem.modelData.triggered === "function") {
                                        rowItem.modelData.triggered();
                                    }
                                    root.close();
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
