import QtQuick
import QtQuick.Controls

// Bespoke thin overlay scrollbar tuned to the Omarchy palette and Hyprland
// corner radius: quiet at rest, expands crisply on hover or drag.
ScrollBar {
    id: bar
    policy: ScrollBar.AsNeeded
    hoverEnabled: true
    minimumSize: 0.08
    padding: 2
    implicitWidth: orientation === Qt.Vertical ? 12 : 0
    implicitHeight: orientation === Qt.Horizontal ? 12 : 0
    visible: size > 0 && size < 1.0

    readonly property bool isVertical: orientation === Qt.Vertical
    readonly property bool engaged: hovered || pressed

    background: Rectangle {
        color: theme.subtle
        opacity: bar.engaged ? 0.85 : 0
        Behavior on opacity { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }

        Rectangle {
            visible: bar.isVertical
            anchors.left: parent.left
            width: 1
            height: parent.height
            color: theme.borderSubtle
        }
    }

    contentItem: Item {
        implicitWidth: bar.isVertical ? 8 : 24
        implicitHeight: bar.isVertical ? 24 : 8

        Rectangle {
            id: thumb
            readonly property real thickness: bar.engaged ? 7 : 4
            width: bar.isVertical ? thickness : parent.width
            height: bar.isVertical ? parent.height : thickness
            anchors.right: bar.isVertical ? parent.right : undefined
            anchors.rightMargin: bar.isVertical ? 1 : 0
            anchors.bottom: bar.isVertical ? undefined : parent.bottom
            anchors.bottomMargin: bar.isVertical ? 0 : 1
            radius: theme.radius > 0 ? Math.min(thickness / 2, theme.radius) : 1
            color: bar.pressed ? theme.accent : (bar.hovered ? theme.foreground : theme.dim)
            opacity: bar.pressed ? 0.92 : (bar.hovered ? 0.62 : (bar.active ? 0.44 : 0.24))

            Behavior on width { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 100; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 90 } }
        }
    }
}
