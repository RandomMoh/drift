import QtQuick
import QtQuick.Controls

// The folder you are in, as clickable pieces. Click the empty end (or press
// Ctrl+L) to type a path instead.
Item {
    id: root
    property bool editing: false
    signal finished()

    function startEditing() {
        editing = true
        field.text = backend.path
        field.forceActiveFocus()
        field.selectAll()
    }

    Rectangle {
        anchors.fill: parent
        color: theme.surface
        radius: Math.min(6, theme.radius)
        border.color: root.editing ? theme.accent : "transparent"
        border.width: 1
    }

    // Everything the crumbs don't cover is the click that starts typing.
    MouseArea {
        anchors.fill: parent
        enabled: !root.editing
        onClicked: root.startEditing()
    }

    ListView {
        id: crumbs
        objectName: "crumbs"
        visible: !root.editing
        anchors.fill: parent
        anchors.margins: 4
        orientation: ListView.Horizontal
        clip: true
        interactive: false
        model: backend.pathParts
        populate: Transition {
            SequentialAnimation {
                PauseAnimation { duration: Math.max(0, ViewTransition.index) * 22 }
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
                    NumberAnimation { property: "x"; from: ViewTransition.destination.x - 10; duration: 240; easing.type: Easing.OutCubic }
                }
            }
        }

        // A path longer than the bar shows its end, where you are.
        function follow() {
            contentX = Math.max(0, contentWidth - width)
        }
        onContentWidthChanged: follow()
        onWidthChanged: follow()

        // The space after the last piece is for typing a path.
        TapHandler {
            onTapped: eventPoint => {
                if (crumbs.indexAt(eventPoint.position.x + crumbs.contentX, eventPoint.position.y) < 0)
                    root.startEditing()
            }
        }

        delegate: Item {
            id: crumb
            required property int index
            required property var modelData
            readonly property bool last: index === ListView.view.count - 1
            width: label.implicitWidth + 16 + (index > 0 ? 14 : 0)
            height: ListView.view.height

            Glyph {
                visible: crumb.index > 0
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                name: "chevron"
                color: theme.dim
                strokeWidth: 2
            }
            Rectangle {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                width: label.implicitWidth + 12
                height: 28
                radius: Math.min(4, theme.radius)
                color: hover.hovered ? theme.hover : "transparent"
                Behavior on color { ColorAnimation { duration: 100 } }
                Label {
                    id: label
                    anchors.centerIn: parent
                    text: crumb.modelData.name
                    font.pixelSize: 14
                    font.weight: crumb.last ? Font.DemiBold : Font.Normal
                    color: crumb.last ? theme.foreground : theme.dim
                }
                HoverHandler { id: hover }
                TapHandler { onTapped: backend.goTo(crumb.modelData.path) }
            }
        }
    }

    TextInput {
        id: field
        visible: root.editing
        anchors.fill: parent
        anchors.leftMargin: 12
        anchors.rightMargin: 12
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        font.pixelSize: 14
        clip: true
        selectByMouse: true
        onAccepted: {
            root.editing = false
            backend.goTo(text)
            root.finished()
        }
        Keys.onEscapePressed: {
            root.editing = false
            root.finished()
        }
        onActiveFocusChanged: if (!activeFocus) root.editing = false
    }
}
