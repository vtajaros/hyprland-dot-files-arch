pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: root

    readonly property int barHeight: ShellConfig.barHeight
    readonly property string barPosition: ShellConfig.barPosition
    readonly property bool isVertical: ShellConfig.isVertical
    readonly property QtObject barMargins: QtObject {
        readonly property int top: isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin
        readonly property int bottom: isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin
        readonly property int left: isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin
        readonly property int right: isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin
    }
    readonly property int reservedStrip: ShellConfig.barHeight + ShellConfig.effectiveEdgeMargin
    readonly property int radius: ShellConfig.effectiveBarRadius
    readonly property int borderSize: ShellConfig.barBorderWidth
    readonly property string fontMain: "JetBrainsMono Nerd Font"
    readonly property int fontSize: ShellConfig.barFontSize
    readonly property int fontWeight: Font.DemiBold
    readonly property color popupSurface: Colors.alpha(Colors.surface, ShellConfig.barOpacity * 0.28)
    readonly property color popupElevated: Colors.alpha(Colors.elevated, ShellConfig.barOpacity * 0.45)
}
