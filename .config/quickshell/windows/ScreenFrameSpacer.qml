import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"

// Invisible layer-shell spacers on the 3 non-bar edges when ShellConfig.screenFrame is enabled.
// Reserves real Wayland exclusive zones so tiled & maximized windows sit cleanly inside
// the Caelestia-style enclosing screen frame without getting covered.
Item {
    id: root
    property var screen: null

    readonly property bool frameOn: ShellConfig.screenFrame && ShellConfig.frameT > 0

    Loader {
        active: root.frameOn && ShellConfig.barPosition !== "top"
        sourceComponent: PanelWindow {
            screen: root.screen
            anchors { top: true; left: true; right: true }
            implicitHeight: ShellConfig.frameT
            exclusiveZone: ShellConfig.frameT
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "qs-frame-spacer-top"
            WlrLayershell.layer: WlrLayer.Background
        }
    }

    Loader {
        active: root.frameOn && ShellConfig.barPosition !== "bottom"
        sourceComponent: PanelWindow {
            screen: root.screen
            anchors { bottom: true; left: true; right: true }
            implicitHeight: ShellConfig.frameT
            exclusiveZone: ShellConfig.frameT
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "qs-frame-spacer-bottom"
            WlrLayershell.layer: WlrLayer.Background
        }
    }

    Loader {
        active: root.frameOn && ShellConfig.barPosition !== "left"
        sourceComponent: PanelWindow {
            screen: root.screen
            anchors { left: true; top: true; bottom: true }
            implicitWidth: ShellConfig.frameT
            exclusiveZone: ShellConfig.frameT
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "qs-frame-spacer-left"
            WlrLayershell.layer: WlrLayer.Background
        }
    }

    Loader {
        active: root.frameOn && ShellConfig.barPosition !== "right"
        sourceComponent: PanelWindow {
            screen: root.screen
            anchors { right: true; top: true; bottom: true }
            implicitWidth: ShellConfig.frameT
            exclusiveZone: ShellConfig.frameT
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "qs-frame-spacer-right"
            WlrLayershell.layer: WlrLayer.Background
        }
    }
}
