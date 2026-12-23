import QtQuick
import QtQuick.Controls

// A check box: the whole line can be clicked, not only the square.
AbstractButton {
    id: root
    checkable: true
    implicitHeight: 28
    implicitWidth: contentItem.implicitWidth
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    Accessible.role: Accessible.CheckBox
    Accessible.name: text
    Accessible.checked: checked
    HoverHandler { cursorShape: Qt.PointingHandCursor }

    contentItem: Row {
        spacing: 8
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            radius: theme.smallRadius
            color: root.checked ? theme.accent : theme.background
            border.width: root.visualFocus ? 2 : 1
            border.color: root.checked || root.visualFocus ? theme.accent : (root.hovered ? theme.dim : theme.faint)
            Behavior on color { ColorAnimation { duration: 120 } }
            Glyph {
                anchors.centerIn: parent
                width: 12
                height: 12
                name: "check"
                strokeWidth: 3
                color: theme.accentForeground
                opacity: root.checked ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 100 } }
            }
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            text: root.text
            font.pixelSize: 13
        }
    }
}
