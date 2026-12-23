import QtQuick
import QtQuick.Controls

// What a pane says when it has nothing to list, with what to do about it.
Item {
    id: root
    property string text
    property bool trouble: false
    default property alias actions: row.data
    // Keeps its words while it fades out.
    property string shown
    onTextChanged: if (text !== "") shown = text

    implicitWidth: 320
    implicitHeight: col.implicitHeight
    opacity: text !== "" ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

    Column {
        id: col
        width: parent.width
        spacing: 16

        FileIcon {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: !root.trouble
            width: 72
            height: 72
            kind: "folder"
            bare: true
        }
        Glyph {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.trouble
            width: 40
            height: 40
            name: "warning"
            color: theme.dim
            strokeWidth: 1.2
        }
        Label {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            text: root.shown
            wrapMode: Text.Wrap
            color: theme.dim
            font.pixelSize: 13
        }
        Row {
            id: row
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
        }
    }
}
