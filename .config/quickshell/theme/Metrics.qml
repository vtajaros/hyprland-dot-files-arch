pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int barHeight: 38
    readonly property QtObject barMargins: QtObject {
        readonly property int top: 8
        readonly property int left: 14
        readonly property int right: 14
    }
    readonly property int reservedStrip: 46
    readonly property int radius: 10
    readonly property int borderSize: 2
    readonly property string fontMain: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 13
    readonly property int fontWeight: Font.DemiBold
}
