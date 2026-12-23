import QtQuick
import QtQuick.Controls

// A slider on a level bar, so it reads like every other bar here.
Slider {
    id: root
    implicitWidth: 88
    implicitHeight: 20
    padding: 0
    HoverHandler { cursorShape: Qt.PointingHandCursor }
    // The control stretches its background, so the bar sits inside one.
    background: Item {
        LevelBar {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width
            value: root.position
            color: theme.dim
        }
    }
    handle: Rectangle {
        x: root.visualPosition * (root.width - width)
        y: (root.height - height) / 2
        width: 12
        height: 12
        radius: 6
        color: root.pressed ? theme.accent : theme.foreground
        border.width: root.visualFocus ? 2 : 0
        border.color: theme.accent
        scale: root.hovered || root.pressed ? 1.15 : 1
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Behavior on color { ColorAnimation { duration: 120 } }
    }
}
