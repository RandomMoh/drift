import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// A context menu that opens from the click, never leaves the window, and
// scrolls when the window is too short for it.
Menu {
    id: menu
    readonly property real roomX: Overlay.overlay ? Overlay.overlay.width : 640
    readonly property real roomY: Overlay.overlay ? Overlay.overlay.height : 480

    // Items hide themselves when they don't apply, so add up the ones that show.
    function calcHeight() {
        let h = topPadding + bottomPadding
        for (let i = 0; i < count; ++i) {
            const it = itemAt(i)
            if (it && it.visible)
                h += it.implicitHeight
        }
        return h
    }

    topPadding: 4
    bottomPadding: 4
    leftPadding: 4
    rightPadding: 4
    margins: 8
    width: Math.min(256, roomX - 16)
    height: Math.min(Math.max(rows.contentHeight + topPadding + bottomPadding, menu.calcHeight(), 36), roomY - 16)
    Material.roundedScale: theme.panelRadius
    transformOrigin: Popup.TopLeft

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 160; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
        }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80; easing.type: Easing.InCubic } }

    background: Rectangle {
        implicitWidth: 248
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: theme.panelRadius
    }
    contentItem: ListView {
        id: rows
        implicitHeight: contentHeight
        model: menu.contentModel
        interactive: contentHeight + menu.topPadding + menu.bottomPadding > menu.roomY - 16
        clip: true
        currentIndex: menu.currentIndex
        ScrollBar.vertical: DriftScrollBar {}
    }
}
