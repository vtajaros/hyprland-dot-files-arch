import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import "../theme"
import "../components"

PopupPanel {
    id: root

    panelName: "tray-menu"
    cardWidth: 210
    cardPadding: 6
    cardHeight: Math.max(36, menuLayout.implicitHeight + cardPadding * 2)

    property var targetModelData: null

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

    function openMenu(target, modelData) {
        if (!target || !modelData) return;
        if (open && anchorItem === target) {
            close();
            return;
        }
        anchorItem = target;
        targetModelData = modelData;
        open = true;
    }

    onOpenChanged: {
        if (!open) {
            clearSubmenus();
        }
    }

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

    Column {
        id: menuLayout
        width: parent.width
        spacing: 2

        // Submenu header with back button
        Item {
            visible: root.submenuDepth > 0
            width: parent.width
            implicitHeight: 28
            height: implicitHeight

            Rectangle {
                anchors.fill: parent
                radius: 6
                color: backMouse.containsMouse ? Colors.alpha(Colors.accent, 0.20) : "transparent"
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.left: parent.left
                anchors.leftMargin: 6
                spacing: 6

                Text {
                    text: ""
                    color: Colors.accent
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                }

                Text {
                    text: root.currentTitle
                    color: Colors.accent
                    font.family: Metrics.fontMain
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    elide: Text.ElideRight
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

        Rectangle {
            visible: root.submenuDepth > 0
            width: parent.width
            implicitHeight: 1
            height: 1
            color: Colors.alpha(Colors.accent, 0.25)
        }

        Repeater {
            model: root.currentChildren

            delegate: Item {
                id: rowItem
                required property var modelData
                required property int index

                width: menuLayout.width
                implicitHeight: (modelData && modelData.isSeparator) ? 7 : 30
                height: implicitHeight
                visible: Boolean(modelData && (String(modelData.text || "") !== "" || modelData.isSeparator))

                // Separator
                Rectangle {
                    visible: Boolean(rowItem.modelData && rowItem.modelData.isSeparator)
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 4
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    height: 1
                    color: Colors.alpha(Colors.accent, 0.20)
                }

                // Hover background
                Rectangle {
                    visible: Boolean(rowItem.modelData && !rowItem.modelData.isSeparator)
                    anchors.fill: parent
                    radius: 6
                    color: rowMouse.containsMouse && rowItem.modelData && rowItem.modelData.enabled
                        ? Colors.alpha(Colors.accent, 0.22)
                        : "transparent"
                }

                // Content row
                Row {
                    visible: Boolean(rowItem.modelData && !rowItem.modelData.isSeparator)
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    spacing: 8
                    opacity: (rowItem.modelData && rowItem.modelData.enabled) ? 1.0 : 0.4

                    // Checkbox / radio check mark
                    Text {
                        visible: Boolean(rowItem.modelData && rowItem.modelData.buttonType !== QsMenuButtonType.None)
                        anchors.verticalCenter: parent.verticalCenter
                        text: (rowItem.modelData && rowItem.modelData.checkState === Qt.Checked) ? "" : " "
                        color: rowMouse.containsMouse ? Colors.fg : Colors.accent
                        font.family: Metrics.fontMain
                        font.pixelSize: 11
                        width: 14
                    }

                    // Icon if present
                    Item {
                        visible: Boolean(rowItem.modelData && String(rowItem.modelData.icon || "") !== "")
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14

                        Image {
                            id: rowIconImg
                            anchors.fill: parent
                            source: rowItem.modelData ? String(rowItem.modelData.icon || "") : ""
                            fillMode: Image.PreserveAspectFit
                            visible: false
                        }

                        MultiEffect {
                            anchors.fill: rowIconImg
                            source: rowIconImg
                            colorization: 1.0
                            colorizationColor: rowMouse.containsMouse ? Colors.fg : Colors.accent
                        }
                    }

                    // Label
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        text: rowItem.modelData ? String(rowItem.modelData.text || "") : ""
                        color: rowMouse.containsMouse && rowItem.modelData && rowItem.modelData.enabled
                            ? Colors.fg
                            : Colors.accent
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        elide: Text.ElideRight
                        width: rowItem.width - 16
                            - (rowItem.modelData && rowItem.modelData.hasChildren ? 20 : 0)
                            - (rowItem.modelData && rowItem.modelData.buttonType !== QsMenuButtonType.None ? 20 : 0)
                            - (rowItem.modelData && String(rowItem.modelData.icon || "") !== "" ? 22 : 0)
                    }

                    // Submenu indicator
                    Text {
                        visible: Boolean(rowItem.modelData && rowItem.modelData.hasChildren)
                        anchors.verticalCenter: parent.verticalCenter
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
