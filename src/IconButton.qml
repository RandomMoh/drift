import QtQuick
import QtQuick.Controls

// A quiet utilitarian icon button: crisp surface shift on hover, subtle press
// compression, zero gimmicky icon bounce.
Item {
    id: root
    property string glyph
    property string tip
    property bool active: false
    property int iconSize: 17
    signal clicked()

    implicitWidth: 32
    implicitHeight: 32
    opacity: enabled ? 1 : 0.32
    Accessible.role: Accessible.Button
    Accessible.name: root.tip
    Accessible.onPressAction: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
        color: root.active ? theme.selected
             : (area.pressed ? theme.line : (area.containsMouse ? theme.hover : "transparent"))
        border.color: root.active ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4) : "transparent"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    Glyph {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        name: root.glyph
        color: root.active ? theme.accent : (area.containsMouse ? theme.foreground : theme.dim)
        scale: area.pressed ? 0.94 : 1
        Behavior on color { ColorAnimation { duration: 100 } }
        Behavior on scale { NumberAnimation { duration: 75; easing.type: Easing.OutQuad } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    ToolTip.visible: area.containsMouse && root.tip !== ""
    ToolTip.delay: 750
    ToolTip.text: root.tip
}
