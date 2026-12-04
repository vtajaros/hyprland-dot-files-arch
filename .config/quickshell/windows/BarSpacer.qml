import QtQuick
import Quickshell
import Quickshell.Wayland
import "../theme"

// Invisible layer-shell spacer that reserves exclusive screen-edge space for the bar.
// Keeping exclusiveZone on a dedicated 3-edge PanelWindow lets Bar + fused popups share a
// single fullscreen surface without two-pass compositor blur seams or exclusive-zone loss.
PanelWindow {
    id: spacerWindow

    readonly property bool isVertical: ShellConfig.isVertical
    readonly property bool isTop: ShellConfig.barPosition === "top"
    readonly property bool isBottom: ShellConfig.barPosition === "bottom"
    readonly property bool isLeft: ShellConfig.barPosition === "left"
    readonly property bool isRight: ShellConfig.barPosition === "right"

    anchors {
        top: isTop || isVertical
        bottom: isBottom || isVertical
        left: isLeft || !isVertical
        right: isRight || !isVertical
    }

    readonly property int frameExtra: (ShellConfig.screenFrame && !ShellConfig.frameFusesBar) ? ShellConfig.frameT : 0

    margins {
        top: (isTop || isVertical) ? ((isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) + (isTop || isVertical ? frameExtra : 0)) : 0
        bottom: (isBottom || isVertical) ? ((isVertical ? ShellConfig.effectiveSideMargin : ShellConfig.effectiveEdgeMargin) + (isBottom || isVertical ? frameExtra : 0)) : 0
        left: (isLeft || !isVertical) ? ((isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) + (isLeft || !isVertical ? frameExtra : 0)) : 0
        right: (isRight || !isVertical) ? ((isVertical ? ShellConfig.effectiveEdgeMargin : ShellConfig.effectiveSideMargin) + (isRight || !isVertical ? frameExtra : 0)) : 0
    }

    implicitWidth: isVertical ? Metrics.barHeight : 0
    implicitHeight: isVertical ? 0 : Metrics.barHeight
    exclusiveZone: Metrics.barHeight
    color: "transparent"

    mask: Region {}

    WlrLayershell.namespace: "qs-bar-spacer"
    WlrLayershell.layer: WlrLayer.Background
}
