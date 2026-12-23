import QtQuick
import QtQuick.Controls

// What a folder is made of: one bar cut into kinds of file, and what each cut is.
Column {
    id: root
    // [{ kind, label, text, share }], the biggest first
    property var parts: []
    spacing: 12

    // Every part can be seen, however small; the biggest gives up the room.
    readonly property var widths: {
        const room = width - 2 * (parts.length - 1)
        const out = parts.map(part => Math.max(3, Math.round(room * part.share)))
        if (out.length > 0)
            out[0] += room - out.reduce((sum, w) => sum + w, 0)
        return out
    }

    Row {
        id: bar
        width: parent.width
        spacing: 2
        Repeater {
            model: root.parts
            delegate: Rectangle {
                required property int index
                required property var modelData
                width: root.widths[index] || 0
                height: 8
                radius: 2
                color: theme.kinds[modelData.kind] || theme.kinds.file
            }
        }
    }
    Column {
        width: parent.width
        spacing: 4
        Repeater {
            model: root.parts
            delegate: Item {
                id: line
                required property var modelData
                width: root.width
                height: 20
                Rectangle {
                    id: dot
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    width: 8
                    height: 8
                    radius: 2
                    color: theme.kinds[line.modelData.kind] || theme.kinds.file
                }
                Label {
                    anchors.left: dot.right
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.label
                    font.pixelSize: 12
                }
                Label {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.modelData.text
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    color: theme.dim
                }
            }
        }
    }
}
