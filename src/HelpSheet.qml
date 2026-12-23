import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Every shortcut, in groups, as the keys to press.
DriftDialog {
    id: root
    title: qsTr("Keyboard shortcuts")
    wide: 760
    height: Math.min(groups.implicitHeight + implicitHeaderHeight + 4, Overlay.overlay ? Overlay.overlay.height - 32 : 640)
    footer: Item { implicitHeight: 20 }

    readonly property var sets: [
        { title: qsTr("Getting around"), rows: [
            { keys: "Alt+← / Alt+→", action: qsTr("Back and forward") },
            { keys: "Alt+↑ / Backspace", action: qsTr("Up one folder") },
            { keys: "Ctrl+L", action: qsTr("Type a path") },
            { keys: "Ctrl+K", action: qsTr("Command palette") },
            { keys: "Ctrl+F", action: qsTr("Filter this folder") },
            { keys: "Ctrl+Shift+F", action: qsTr("Search subfolders") },
            { keys: "Ctrl+D", action: qsTr("Pin or unpin folder") } ] },
        { title: qsTr("Files"), rows: [
            { keys: "Ctrl+C / X / V", action: qsTr("Copy, cut and paste") },
            { keys: "Ctrl+Shift+D", action: qsTr("Duplicate") },
            { keys: "F2", action: qsTr("Rename") },
            { keys: "Delete", action: qsTr("Move to the trash") },
            { keys: "Shift+Delete", action: qsTr("Delete for good") },
            { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
            { keys: "Ctrl+Alt+N", action: qsTr("New file") },
            { keys: "Ctrl+A", action: qsTr("Select everything") },
            { keys: "Ctrl+S", action: qsTr("Put on the shelf") },
            { keys: "Ctrl+Shift+C", action: qsTr("Copy path") },
            { keys: "Alt+Enter", action: qsTr("Properties") } ] },
        { title: qsTr("View"), rows: [
            { keys: "Space", action: qsTr("Quick look") },
            { keys: "Ctrl+1 / 2 / 3", action: qsTr("List, icons, space map") },
            { keys: "Ctrl++ / Ctrl+-", action: qsTr("Resize icons") },
            { keys: "Ctrl+B", action: qsTr("Sidebar") },
            { keys: "Ctrl+I", action: qsTr("Inspector") },
            { keys: "Ctrl+H", action: qsTr("Show hidden files") } ] },
        { title: qsTr("Tabs and panes"), rows: [
            { keys: "Ctrl+T / Ctrl+W", action: qsTr("New tab, close tab") },
            { keys: "Ctrl+Tab", action: qsTr("Switch tabs") },
            { keys: "F3", action: qsTr("Split view") },
            { keys: "F6", action: qsTr("Move to other pane") } ] },
        { title: qsTr("Everything else"), rows: [
            { keys: "Ctrl+Z / Ctrl+Shift+Z", action: qsTr("Undo and redo") },
            { keys: "F4", action: qsTr("Open a terminal here") },
            { keys: "F5", action: qsTr("Refresh") },
            { keys: "Ctrl+Q", action: qsTr("Quit") } ] }
    ]

    SmoothScroller { id: scroller; view: flick }
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: groups.implicitHeight
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: DriftScrollBar {}
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        component Group: ColumnLayout {
            id: group
            required property var modelData
            Layout.fillWidth: true
            Layout.bottomMargin: 20
            spacing: 4
            Label {
                Layout.bottomMargin: 4
                text: group.modelData.title
                font.pixelSize: 12
                color: theme.dim
            }
            Repeater {
                model: group.modelData.rows
                delegate: RowLayout {
                    id: line
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28
                    spacing: 12
                    Label {
                        Layout.fillWidth: true
                        text: line.modelData.action
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }
                    Keycaps { keys: line.modelData.keys }
                }
            }
        }

        RowLayout {
            id: groups
            readonly property bool two: width >= 560
            width: parent.width - 12
            spacing: 40
            ColumnLayout {
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 0
                Repeater { model: groups.two ? root.sets.filter((s, i) => i < 2) : root.sets; delegate: Group {} }
            }
            ColumnLayout {
                visible: groups.two
                Layout.fillWidth: true
                Layout.preferredWidth: 1
                Layout.alignment: Qt.AlignTop
                spacing: 0
                Repeater { model: groups.two ? root.sets.filter((s, i) => i >= 2) : []; delegate: Group {} }
            }
        }
    }
}
