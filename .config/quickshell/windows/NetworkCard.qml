import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import "../theme"
import "../components"
import "../services"

// Native NetworkManager Wi-Fi Card replacing wifi-popup.py.
// Built on PopupPanel.qml with Wi-Fi radio toggle, rescan button, nm-connection-editor
// shortcut, active connection banner, AP list, and inline password prompt.
PopupPanel {
    id: root

    panelName: "network"
    rightAligned: true
    rightMargin: 14
    topOffset: Metrics.reservedStrip + 8
    cardWidth: 340
    cardHeight: 380
    cardRadius: ShellConfig.popupRadius
    cardPadding: 14
    morphEnabled: true
    fuseWithBar: true
    overshoot: 1.06
    originWidth: (anchorItem && anchorItem.width > 0) ? anchorItem.width : 180

    property string passwordPromptSsid: ""
    property string passwordInputText: ""

    onOpenChanged: {
        if (open) {
            Network.refresh();
            if (Network.connected) Network.checkConnectivity(false);
        } else {
            passwordPromptSsid = "";
            passwordInputText = "";
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 8

        // ---------------- Header: Title + Scan + Settings + Radio Switch ----------------
        RowLayout {
            Layout.fillWidth: true
            spacing: 6

            Text {
                text: "󰤨  Wi-Fi Networks"
                font.family: Metrics.fontMain
                font.pixelSize: 13
                font.weight: Font.Bold
                color: Colors.accent
                Layout.fillWidth: true
            }

            // Rescan Button
            Rectangle {
                visible: Network.wifiEnabled
                implicitWidth: rescanLbl.implicitWidth + 14
                implicitHeight: 24
                radius: 6
                color: Network.scanning || rescanMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    id: rescanLbl
                    anchors.centerIn: parent
                    text: Network.scanning ? "󰑐 Scanning…" : "󰑐 Rescan"
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.weight: Font.DemiBold
                    color: Network.scanning || rescanMouse.containsMouse ? Colors.bg : Colors.accent
                }

                MouseArea {
                    id: rescanMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Network.rescanWifi()
                }
            }

            // Settings (HyprDeck Settings → Network tab) Button
            Rectangle {
                implicitWidth: 26
                implicitHeight: 24
                radius: 6
                color: settingsMouse.containsMouse ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Colors.alpha(Colors.accent, 0.45)

                Behavior on color { ColorAnimation { duration: 120 } }

                Text {
                    anchors.centerIn: parent
                    text: "󰒓"
                    font.family: Metrics.fontMain
                    font.pixelSize: 13
                    color: settingsMouse.containsMouse ? Colors.bg : Colors.accent
                }

                MouseArea {
                    id: settingsMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.close();
                        Quickshell.execDetached([
                            Quickshell.env("HOME") + "/Shared/Projects/hyprdeck/scripts/hyprdeck-settings",
                            "--open",
                            "--page", "network"
                        ]);
                    }
                }
            }

            // Wi-Fi Radio Toggle Switch
            Rectangle {
                Layout.preferredWidth: 42
                Layout.preferredHeight: 22
                radius: 11
                color: Network.wifiEnabled ? Colors.accent : Colors.surface
                border.width: 1
                border.color: Network.wifiEnabled ? Colors.accent : Colors.alpha(Colors.accent, 0.4)

                Behavior on color { ColorAnimation { duration: 140 } }

                Rectangle {
                    width: 16
                    height: 16
                    radius: 8
                    anchors.verticalCenter: parent.verticalCenter
                    x: Network.wifiEnabled ? (parent.width - width - 3) : 3
                    color: Network.wifiEnabled ? Colors.bg : Colors.alpha(Colors.fg, 0.8)

                    Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Network.toggleWifiRadio()
                }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 1
            color: Colors.alpha(Colors.accent, 0.35)
        }

        // ---------------- Active Connection Banner ----------------
        Rectangle {
            id: activeBanner
            visible: Network.connected || Network.kind === "linked"
            Layout.fillWidth: true
            implicitHeight: 42
            radius: 8
            readonly property color bannerAccent: Network.isLimited
                ? Colors.critical
                : (Network.connected ? Colors.accent : Colors.muted)
            color: Colors.alpha(bannerAccent, 0.14)
            border.width: 1
            border.color: Colors.alpha(bannerAccent, 0.55)

            Behavior on color { ColorAnimation { duration: 150 } }
            Behavior on border.color { ColorAnimation { duration: 150 } }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 8

                Item {
                    Layout.preferredWidth: 18
                    Layout.preferredHeight: 18
                    Layout.alignment: Qt.AlignVCenter

                    Image {
                        id: bannerSvgIcon
                        width: 16
                        height: 16
                        anchors.centerIn: parent
                        source: Network.iconSource
                        fillMode: Image.PreserveAspectFit
                        sourceSize.width: Math.round(16 * Screen.devicePixelRatio)
                        sourceSize.height: Math.round(16 * Screen.devicePixelRatio)
                        smooth: true
                        visible: false
                    }

                    ColorOverlay {
                        anchors.fill: bannerSvgIcon
                        source: bannerSvgIcon
                        visible: Network.iconSource.toString() !== ""
                        color: Qt.rgba(activeBanner.bannerAccent.r, activeBanner.bannerAccent.g, activeBanner.bannerAccent.b, 1.0)
                        opacity: activeBanner.bannerAccent.a

                        Behavior on color { ColorAnimation { duration: 150 } }
                        Behavior on opacity { NumberAnimation { duration: 150 } }
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: Network.iconSource.toString() === ""
                        text: Network.icon
                        font.family: Metrics.fontMain
                        font.pixelSize: 16
                        color: activeBanner.bannerAccent

                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0

                    Text {
                        text: Network.kind === "ethernet"
                            ? ("Ethernet (" + Network.interfaceName + ")")
                            : (Network.kind === "linked"
                                ? (Network.ssid || Network.interfaceName || "Connecting…")
                                : (Network.ssid || "Connected"))
                        font.family: Metrics.fontMain
                        font.pixelSize: 12
                        font.weight: Font.Bold
                        color: Colors.fg
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Text {
                        text: {
                            if (Network.kind === "ethernet") return "Wired • " + Network.statusDetail;
                            if (Network.kind === "wifi") return Network.statusDetail + " • " + Network.signalStrength + "% Signal";
                            return "No IP address";
                        }
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        color: activeBanner.bannerAccent
                        elide: Text.ElideRight
                        Layout.fillWidth: true

                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                }

                // Quick Recheck Button
                Rectangle {
                    visible: Network.connected
                    implicitWidth: recheckLbl.implicitWidth + 12
                    implicitHeight: 22
                    radius: 5
                    color: (Network.checkingConnectivity || recheckMouse.containsMouse)
                        ? activeBanner.bannerAccent
                        : Colors.alpha(activeBanner.bannerAccent, 0.16)
                    border.width: 1
                    border.color: Colors.alpha(activeBanner.bannerAccent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: recheckLbl
                        anchors.centerIn: parent
                        text: Network.checkingConnectivity ? "󰑐 Checking…" : "󰑐 Check"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: (Network.checkingConnectivity || recheckMouse.containsMouse)
                            ? Colors.bg
                            : activeBanner.bannerAccent
                    }

                    MouseArea {
                        id: recheckMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Network.checkConnectivity(true)
                    }
                }

                Rectangle {
                    visible: Network.kind === "wifi"
                    implicitWidth: discLbl.implicitWidth + 14
                    implicitHeight: 22
                    radius: 5
                    color: discMouse.containsMouse ? activeBanner.bannerAccent : Colors.alpha(activeBanner.bannerAccent, 0.16)
                    border.width: 1
                    border.color: Colors.alpha(activeBanner.bannerAccent, 0.45)

                    Behavior on color { ColorAnimation { duration: 120 } }

                    Text {
                        id: discLbl
                        anchors.centerIn: parent
                        text: "Disconnect"
                        font.family: Metrics.fontMain
                        font.pixelSize: 10
                        font.weight: Font.Bold
                        color: discMouse.containsMouse ? Colors.bg : activeBanner.bannerAccent
                    }

                    MouseArea {
                        id: discMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Network.disconnectWifi()
                    }
                }
            }
        }

        // Status / Progress Feedback Line
        Text {
            visible: Network.statusMessage !== ""
            text: Network.statusMessage
            font.family: Metrics.fontMain
            font.pixelSize: 11
            color: Colors.accent
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        // ---------------- Scrollable Wi-Fi AP List ----------------
        Flickable {
            id: netFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentWidth: width
            contentHeight: netCol.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ColumnLayout {
                id: netCol
                width: netFlick.width
                spacing: 5

                Text {
                    visible: !Network.wifiEnabled
                    text: "Wi-Fi radio is turned off."
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.italic: true
                    color: Colors.muted
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 36
                }

                Text {
                    visible: Network.wifiEnabled && Network.networks.length === 0
                    text: Network.scanning ? "Scanning for Wi-Fi networks…" : "No Wi-Fi networks found."
                    font.family: Metrics.fontMain
                    font.pixelSize: 11
                    font.italic: true
                    color: Colors.muted
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 36
                }

                Repeater {
                    model: Network.wifiEnabled ? Network.networks : []

                    Rectangle {
                        id: apCard
                        required property var modelData
                        readonly property bool showPwdPrompt: root.passwordPromptSsid === modelData.ssid

                        Layout.fillWidth: true
                        implicitHeight: apInnerCol.implicitHeight + 14
                        radius: 8
                        color: modelData.inUse
                            ? Colors.alpha(Colors.accent, 0.14)
                            : (apRowMouse.containsMouse ? Metrics.popupElevated : Metrics.popupSurface)
                        border.width: modelData.inUse || showPwdPrompt ? 1 : 0
                        border.color: Colors.accent

                        Behavior on color { ColorAnimation { duration: 120 } }

                        ColumnLayout {
                            id: apInnerCol
                            anchors.fill: parent
                            anchors.margins: 7
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            spacing: 6

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8

                                Text {
                                    text: apCard.modelData.icon
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 15
                                    color: apCard.modelData.inUse ? Colors.accent : Colors.fg
                                }

                                Text {
                                    text: apCard.modelData.ssid
                                    textFormat: Text.PlainText
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 12
                                    font.weight: apCard.modelData.inUse ? Font.Bold : Font.DemiBold
                                    color: Colors.fg
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                // Saved badge
                                Rectangle {
                                    visible: apCard.modelData.saved && !apCard.modelData.inUse
                                    implicitWidth: savedBadgeLbl.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: 4
                                    color: Colors.alpha(Colors.secondary, 0.25)

                                    Text {
                                        id: savedBadgeLbl
                                        anchors.centerIn: parent
                                        text: "Saved"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 9
                                        font.weight: Font.DemiBold
                                        color: Colors.fg
                                    }
                                }

                                // Connected / Security Badge
                                Rectangle {
                                    implicitWidth: badgeLbl.implicitWidth + 10
                                    implicitHeight: 18
                                    radius: 4
                                    color: apCard.modelData.inUse
                                        ? Colors.accent
                                        : Colors.alpha(Colors.accent, 0.18)

                                    Text {
                                        id: badgeLbl
                                        anchors.centerIn: parent
                                        text: apCard.modelData.inUse
                                            ? "Active"
                                            : (apCard.modelData.secured ? ("󰌾 " + apCard.modelData.security) : "Open")
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 9
                                        font.weight: Font.Bold
                                        color: apCard.modelData.inUse ? Colors.bg : Colors.accent
                                    }
                                }

                                Text {
                                    text: apCard.modelData.signal + "%"
                                    font.family: Metrics.fontMain
                                    font.pixelSize: 10
                                    color: Colors.muted
                                    horizontalAlignment: Text.AlignRight
                                    Layout.preferredWidth: 28
                                }
                            }

                            // Inline Password Entry Form (for unknown secured networks)
                            RowLayout {
                                visible: apCard.showPwdPrompt
                                Layout.fillWidth: true
                                spacing: 6

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 26
                                    radius: 6
                                    color: Colors.bg
                                    border.width: 1
                                    border.color: Colors.accent

                                    TextInput {
                                        id: pwdInput
                                        anchors.fill: parent
                                        anchors.leftMargin: 8
                                        anchors.rightMargin: 8
                                        verticalAlignment: TextInput.AlignVCenter
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        color: Colors.fg
                                        echoMode: TextInput.Password
                                        clip: true
                                        onVisibleChanged: {
                                            if (visible && apCard.showPwdPrompt) {
                                                if (text !== root.passwordInputText) text = root.passwordInputText;
                                                forceActiveFocus();
                                            }
                                        }
                                        Component.onCompleted: {
                                            if (apCard.showPwdPrompt && root.passwordInputText !== "") {
                                                text = root.passwordInputText;
                                                forceActiveFocus();
                                            }
                                        }
                                        onTextEdited: root.passwordInputText = text
                                        Keys.onReturnPressed: {
                                            if (text !== "") {
                                                var target = apCard.modelData.ssid;
                                                var pwd = text;
                                                root.passwordPromptSsid = "";
                                                root.passwordInputText = "";
                                                Network.connectToSsid(target, pwd);
                                            }
                                        }
                                        Keys.onEscapePressed: {
                                            root.passwordPromptSsid = "";
                                            root.passwordInputText = "";
                                            root.focusPanel();
                                        }

                                        Text {
                                            visible: pwdInput.text.length === 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "Password for " + apCard.modelData.ssid + "…"
                                            textFormat: Text.PlainText
                                            font.family: Metrics.fontMain
                                            font.pixelSize: 11
                                            color: Colors.muted
                                        }
                                    }
                                }

                                Rectangle {
                                    implicitWidth: joinLbl.implicitWidth + 16
                                    implicitHeight: 26
                                    radius: 6
                                    color: Colors.accent

                                    Text {
                                        id: joinLbl
                                        anchors.centerIn: parent
                                        text: "Join"
                                        font.family: Metrics.fontMain
                                        font.pixelSize: 11
                                        font.weight: Font.Bold
                                        color: Colors.bg
                                    }

                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            var pwd = pwdInput.text;
                                            if (pwd !== "") {
                                                var target = apCard.modelData.ssid;
                                                root.passwordPromptSsid = "";
                                                root.passwordInputText = "";
                                                Network.connectToSsid(target, pwd);
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        MouseArea {
                            id: apRowMouse
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            height: 32
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (apCard.modelData.inUse) return;
                                if (apCard.modelData.saved || !apCard.modelData.secured) {
                                    root.passwordPromptSsid = "";
                                    root.passwordInputText = "";
                                    Network.connectToSsid(apCard.modelData.ssid, "");
                                } else {
                                    if (root.passwordPromptSsid === apCard.modelData.ssid) {
                                        root.passwordPromptSsid = "";
                                        root.passwordInputText = "";
                                    } else {
                                        root.passwordInputText = "";
                                        pwdInput.text = "";
                                        root.passwordPromptSsid = apCard.modelData.ssid;
                                        pwdInput.forceActiveFocus();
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
