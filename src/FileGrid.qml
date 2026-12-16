import QtQuick
import QtQuick.Controls

// The folder as big tiles; pictures show themselves.
FocusScope {
    id: root
    objectName: "fileGridScope"
    signal menuRequested(int row)

    readonly property var folder: backend.model

    function modifiersOf(mouse) {
        return (mouse.modifiers & Qt.ControlModifier) ? 1 : ((mouse.modifiers & Qt.ShiftModifier) ? 2 : 0)
    }

    GridView {
        id: grid
        objectName: "fileGrid"
        anchors.fill: parent
        anchors.margins: 10
        clip: true
        model: root.folder
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        readonly property int columns: Math.max(1, Math.floor(width / 132))
        cellWidth: Math.floor(width / columns)
        cellHeight: 132
        ScrollBar.vertical: ScrollBar {}

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection() }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection(); root.menuRequested(-1) }
        }

        delegate: Item {
            id: tile
            required property int index
            required property string name
            required property string path
            required property string kind
            required property bool selected
            required property bool hidden
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight

            Rectangle {
                anchors.fill: parent
                anchors.margins: 4
                radius: Math.min(8, theme.radius)
                color: tile.selected ? theme.selected : (hover.hovered ? theme.hover : "transparent")
                Behavior on color { ColorAnimation { duration: 90 } }
            }
            Column {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8
                opacity: tile.hidden ? 0.55 : 1
                FileIcon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: 64
                    height: 64
                    kind: tile.kind
                    path: tile.path
                    preview: true
                }
                Label {
                    width: parent.width
                    text: tile.name
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideMiddle
                    font.pixelSize: 13
                }
            }
            HoverHandler { id: hover }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    root.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) {
                        if (!tile.selected)
                            root.folder.select(tile.index, 0)
                        root.menuRequested(tile.index)
                    } else {
                        root.folder.select(tile.index, root.modifiersOf(mouse))
                    }
                }
                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) backend.activate(tile.index) }
            }
        }
    }

    Connections {
        target: root.folder
        function onCurrentChanged() {
            const row = root.folder.currentRow
            if (row >= 0)
                grid.positionViewAtIndex(row, GridView.Contain)
        }
    }

    Keys.onPressed: event => {
        const extend = (event.modifiers & Qt.ShiftModifier) !== 0
        const rows = Math.max(1, Math.floor(grid.height / grid.cellHeight) - 1)
        switch (event.key) {
        case Qt.Key_Right: root.folder.step(1, extend); break
        case Qt.Key_Left: root.folder.step(-1, extend); break
        case Qt.Key_Down: root.folder.step(grid.columns, extend); break
        case Qt.Key_Up: root.folder.step(-grid.columns, extend); break
        case Qt.Key_PageDown: root.folder.step(rows * grid.columns, extend); break
        case Qt.Key_PageUp: root.folder.step(-rows * grid.columns, extend); break
        case Qt.Key_Home: root.folder.selectEdge(false, extend); break
        case Qt.Key_End: root.folder.selectEdge(true, extend); break
        case Qt.Key_Return:
        case Qt.Key_Enter: backend.openSelected(); break
        default: event.accepted = false; return
        }
        event.accepted = true
    }
}
