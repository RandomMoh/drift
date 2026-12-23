import QtQuick

// A button that is only an icon. An active one keeps a raised plate, so what
// is switched on can be told from what the pointer is over.
Item {
    id: root
    property string glyph
    property string tip
    property bool active: false
    property int iconSize: 16
    signal clicked()

    implicitWidth: 32
    implicitHeight: 32
    opacity: enabled ? 1 : 0.35
    Accessible.role: Accessible.Button
    Accessible.name: root.tip
    Accessible.onPressAction: root.clicked()

    Rectangle {
        anchors.fill: parent
        radius: Math.min(theme.controlRadius, height / 3)
        color: root.active ? theme.line : (area.pressed ? theme.line : (area.containsMouse ? theme.hover : "transparent"))
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Glyph {
        anchors.centerIn: parent
        width: root.iconSize
        height: root.iconSize
        name: root.glyph
        color: root.active || area.containsMouse ? theme.foreground : theme.dim
        scale: area.pressed ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
    // Made only once the pointer is there: a window holds many of these.
    Loader {
        active: area.containsMouse && root.tip !== ""
        anchors.fill: parent
        sourceComponent: Item {
            DriftTip { visible: true; text: root.tip; y: parent.height + 4 }
        }
    }
}
