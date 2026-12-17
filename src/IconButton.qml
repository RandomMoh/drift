import QtQuick
import QtQuick.Controls

// A flat button with a drawn icon: quiet until the pointer is over it.
Item {
    id: root
    property string glyph
    property string tip
    // The one that is on, among a few (the current view).
    property bool active: false
    property int iconSize: 20
    signal clicked()

    implicitWidth: 36
    implicitHeight: 36
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Button
    Accessible.name: root.tip
    Accessible.onPressAction: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: Math.min(6, theme.radius)
        color: root.active ? theme.selected : (area.pressed ? theme.line : (area.containsMouse ? theme.hover : "transparent"))
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    Glyph {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        name: root.glyph
        color: root.active ? theme.accent : theme.foreground
        scale: area.pressed ? 0.86 : (area.containsMouse ? 1.08 : 1)
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        onClicked: root.clicked()
    }
    ToolTip.visible: area.containsMouse && root.tip !== ""
    ToolTip.delay: 600
    ToolTip.text: root.tip
}
