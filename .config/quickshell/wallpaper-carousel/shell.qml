import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Io

ShellRoot {
    id: root

    property var allWallpapers: []
    property string defaultAccent: "#c4bca6"
    property bool isClosing: false
    property bool initialReady: false
    property int loadedCardCount: 0
    property bool precacheEnabled: false

    // Dynamic accent color: morphs in real-time to match the currently focused wallpaper!
    property color currentAccent: {
        if (allWallpapers && allWallpapers.length > 0 && carousel.currentIndex >= 0 && carousel.currentIndex < allWallpapers.length) {
            var item = allWallpapers[carousel.currentIndex];
            if (item && item.accent) return item.accent;
        }
        return defaultAccent;
    }

    Behavior on currentAccent {
        ColorAnimation {
            duration: 160
            easing.type: Easing.OutQuad
        }
    }

    function _encodeFileUrl(p) {
        return "file://" + String(p || "").split("/").map(function(seg) {
            return encodeURIComponent(seg);
        }).join("/");
    }

    FileView {
        id: colorsFile
        path: "/home/delata/.config/quickshell/theme/colors.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            colorsFile.reload();
            root.loadDefaultColor();
        }
    }

    FileView {
        id: jsonFile
        path: "/home/delata/.config/quickshell/wallpaper-carousel/wallpapers.json"
        blockLoading: true
        watchChanges: true
        onFileChanged: {
            jsonFile.reload();
            root.loadWallpapers();
        }
    }

    function loadDefaultColor() {
        try {
            var raw = colorsFile.text();
            if (raw && raw.trim().startsWith("{")) {
                var data = JSON.parse(raw);
                if (data && data.accent) {
                    defaultAccent = data.accent;
                    return;
                }
            }
            if (raw) {
                var m = raw.match(/@define-color\s+accent\s+(#[0-9a-fA-F]{6})/);
                if (m && m[1]) defaultAccent = m[1];
            }
        } catch(e) {
            console.error("Failed to parse colors.json:", e);
        }
    }

    function loadWallpapers() {
        try {
            var raw = jsonFile.text();
            if (raw && raw.length > 0) {
                var prevIndex = carousel.currentIndex;
                var parsed = JSON.parse(raw);
                allWallpapers = parsed;
                var currentWall = Quickshell.env("CURRENT_WALLPAPER") || "";
                if (currentWall.length > 0) {
                    for (var i = 0; i < parsed.length; i++) {
                        if (parsed[i].path === currentWall) {
                            carousel.currentIndex = i;
                            carousel.positionViewAtIndex(i, PathView.Center);
                            break;
                        }
                    }
                } else if (prevIndex >= 0 && prevIndex < parsed.length) {
                    carousel.currentIndex = prevIndex;
                }
            }
            checkInitialReady();
        } catch(e) {
            console.error("Failed to load wallpapers.json:", e);
        }
    }

    function checkInitialReady() {
        if (initialReady) return;
        var expected = Math.min(allWallpapers.length, carousel.pathItemCount);
        if (expected > 0 && loadedCardCount >= expected && carousel.width > 0) {
            initialReady = true;
            fallbackRevealTimer.stop();
            precacheTimer.start();
        }
    }

    function dismiss(reason) {
        console.log("[WallpaperCarousel] Dismiss called with reason:", reason || "unspecified");
        if (isClosing) return;
        isClosing = true;
        closeTimer.start();
    }

    function applySelected() {
        if (!allWallpapers || allWallpapers.length === 0) return;
        var item = allWallpapers[carousel.currentIndex];
        if (item && item.path) {
            Quickshell.execDetached(["/home/delata/.local/bin/wallpaper-picker.sh", "--apply", item.path]);
            root.dismiss("apply_selected");
        }
    }

    Timer {
        id: closeTimer
        interval: 180
        onTriggered: Qt.quit()
    }

    Timer {
        id: fallbackRevealTimer
        interval: 450
        running: !root.initialReady
        onTriggered: {
            root.initialReady = true;
            precacheTimer.start();
        }
    }

    Timer {
        id: precacheTimer
        interval: 220
        onTriggered: root.precacheEnabled = true
    }

    IpcHandler {
        target: "app"
        function close() {
            root.dismiss("ipc_close");
        }
    }

    Component.onCompleted: {
        loadDefaultColor();
        loadWallpapers();
        focusItem.forceActiveFocus();
    }

    // -------------------------------------------------------------------------
    // 1. Separate Black Transparent Backdrop Window
    // Fades in and out smoothly in place without the drop/slide animation
    // -------------------------------------------------------------------------
    PanelWindow {
        id: bgWindow

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "wallpaper-backdrop"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // Deep cinematic dark vignette over the entire monitor
        color: "#b8090b0e"
        visible: !root.isClosing

        // Dismiss on clicking the dark backdrop outside the cards
        MouseArea {
            anchors.fill: parent
            onClicked: root.dismiss("bg_click")
        }
    }

    // -------------------------------------------------------------------------
    // 2. Wallpaper Selection Foreground Window
    // Transparent window containing the 3D wallpaper carousel (fades in/out smoothly in place)
    // -------------------------------------------------------------------------
    PanelWindow {
        id: fgWindow

        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }

        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "wallpaper-carousel"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        color: "transparent"
        visible: !root.isClosing

        // Dismiss on clicking anywhere outside the cards
        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: root.dismiss("fg_click")
        }

        Item {
            id: focusItem
            anchors.fill: parent
            focus: true

            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape || event.key === Qt.Key_Q) {
                    root.dismiss("escape_key");
                    event.accepted = true;
                } else if (event.key === Qt.Key_Left || event.key === Qt.Key_H || event.key === Qt.Key_A) {
                    carousel.decrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Right || event.key === Qt.Key_L || event.key === Qt.Key_D) {
                    carousel.incrementCurrentIndex();
                    event.accepted = true;
                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
                    root.applySelected();
                    event.accepted = true;
                }
            }

            // --- Large Immersive Layered Deck (Razor-Sharp Rectangular Cards) ---
            PathView {
                id: carousel
                anchors.centerIn: parent
                width: parent.width
                height: 560
                model: root.allWallpapers
                pathItemCount: 11
                cacheItemCount: root.precacheEnabled ? 48 : 0
                preferredHighlightBegin: 0.5
                preferredHighlightEnd: 0.5
                highlightRangeMode: PathView.StrictlyEnforceRange
                highlightMoveDuration: root.initialReady ? 105 : 0
                movementDirection: PathView.Shortest
                flickDeceleration: 5000
                opacity: root.initialReady ? 1.0 : 0.0
                layer.enabled: opacity > 0.0 && opacity < 1.0
                onWidthChanged: root.checkInitialReady()

                Behavior on opacity {
                    NumberAnimation {
                        duration: 180
                        easing.type: Easing.OutCubic
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.NoButton
                    onWheel: function(wheel) {
                        if (wheel.angleDelta.y < 0 || wheel.angleDelta.x > 0) {
                            carousel.incrementCurrentIndex();
                        } else if (wheel.angleDelta.y > 0 || wheel.angleDelta.x < 0) {
                            carousel.decrementCurrentIndex();
                        }
                    }
                }

                path: Path {
                    // Symmetrical dynamic cascade: cards progressively scale up towards center focus
                    startX: carousel.width * 0.5 - 500
                    startY: carousel.height / 2
                    PathAttribute { name: "itemZ"; value: 10 }
                    PathAttribute { name: "itemScale"; value: 0.58 }
                    PathAttribute { name: "itemDarkness"; value: 0.70 }
                    PathPercent { value: 0.0 }

                    PathLine {
                        x: carousel.width * 0.5
                        y: carousel.height / 2
                    }
                    PathAttribute { name: "itemZ"; value: 100 }
                    PathAttribute { name: "itemScale"; value: 1.0 }
                    PathAttribute { name: "itemDarkness"; value: 0.0 }
                    PathPercent { value: 0.50 }

                    PathLine {
                        x: carousel.width * 0.5 + 500
                        y: carousel.height / 2
                    }
                    PathAttribute { name: "itemZ"; value: 10 }
                    PathAttribute { name: "itemScale"; value: 0.58 }
                    PathAttribute { name: "itemDarkness"; value: 0.70 }
                    PathPercent { value: 1.0 }
                }

                delegate: Item {
                    id: card
                    // Clean 16:10 aspect ratio matching display, scaled to viewport
                    width: Math.min(740, Math.round(Math.max(320, carousel.width * 0.62)))
                    height: Math.round(width * 462 / 740)
                    z: PathView.itemZ !== undefined ? Math.round(PathView.itemZ) : 0
                    scale: PathView.itemScale !== undefined ? PathView.itemScale : 1.0

                    // Subtle sharp outer accent frame around the focused center card
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -4
                        color: "transparent"
                        radius: 0
                        visible: carousel.currentIndex === index
                        border.width: 1
                        border.color: root.currentAccent
                        opacity: 0.45
                    }

                    // Sharp, razor-edge rectangular card (0% radius, 100% pixel-crisp)
                    Rectangle {
                        id: mainCard
                        anchors.fill: parent
                        color: "#141417"
                        radius: 0
                        border.width: carousel.currentIndex === index ? 3 : 1
                        border.color: carousel.currentIndex === index ? root.currentAccent : "#33000000"

                        Image {
                            id: cardImage
                            anchors.fill: parent
                            anchors.margins: carousel.currentIndex === index ? 2 : 0
                            source: modelData ? root._encodeFileUrl(modelData.thumb || modelData.path) : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: true
                            sourceSize.width: 750
                            sourceSize.height: 470
                            smooth: true

                            property bool reportedReady: false
                            function reportIfReady() {
                                if (!reportedReady && (status === Image.Ready || status === Image.Error)) {
                                    reportedReady = true;
                                    root.loadedCardCount += 1;
                                    root.checkInitialReady();
                                }
                            }
                            onStatusChanged: reportIfReady()
                            onSourceChanged: {
                                if (reportedReady) {
                                    reportedReady = false;
                                    root.loadedCardCount = Math.max(0, root.loadedCardCount - 1);
                                }
                                reportIfReady();
                            }
                            Component.onCompleted: reportIfReady()
                            Component.onDestruction: {
                                if (reportedReady) {
                                    reportedReady = false;
                                    root.loadedCardCount = Math.max(0, root.loadedCardCount - 1);
                                }
                            }
                        }

                        // Depth shading overlay: side cards get progressively darker as they recede
                        Rectangle {
                            anchors.fill: parent
                            radius: 0
                            color: "#000000"
                            opacity: card.PathView.itemDarkness !== undefined ? card.PathView.itemDarkness : 0.0
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (carousel.currentIndex === index) {
                                    root.applySelected();
                                } else {
                                    carousel.currentIndex = index;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
