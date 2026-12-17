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

    // The tiles a box (in content coordinates) reaches.
    function rowsIn(x, y, w, h) {
        const rows = []
        const cw = grid.cellWidth, ch = grid.cellHeight
        const c0 = Math.max(0, Math.floor(x / cw)), c1 = Math.min(grid.columns - 1, Math.floor((x + w) / cw))
        const r0 = Math.max(0, Math.floor(y / ch)), r1 = Math.floor((y + h) / ch)
        for (let r = r0; r <= r1; ++r)
            for (let c = c0; c <= c1; ++c)
                if (r * grid.columns + c < grid.count)
                    rows.push(r * grid.columns + c)
        return rows
    }

    SmoothScroller { id: scroller; view: grid }

    GridView {
        id: grid
        objectName: "fileGrid"
        anchors.fill: parent
        anchors.margins: 10
        clip: true
        model: root.folder
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        readonly property int columns: Math.max(1, Math.floor(width / 132))
        cellWidth: Math.floor(width / columns)
        cellHeight: 132
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        populate: Transition {
            SequentialAnimation {
                PauseAnimation { duration: Math.min(Math.max(0, ViewTransition.index), 24) * 14 }
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "scale"; from: 0.9; to: 1; duration: 320; easing.type: Easing.OutBack }
                }
            }
        }
        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.85; to: 1; duration: 300; easing.type: Easing.OutBack }
            }
        }
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 160 }
                NumberAnimation { property: "scale"; to: 0.85; duration: 160 }
            }
        }
        displaced: Transition {
            NumberAnimation { properties: "x,y"; duration: 260; easing.type: Easing.OutCubic }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection() }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection(); root.menuRequested(-1) }
        }
        BandHandler { view: grid; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.NoModifier }
        BandHandler { view: grid; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.ControlModifier; additive: true }

        Rectangle {
            id: band
            visible: false
            z: 10
            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)
            border.color: theme.accent
            border.width: 1
            radius: Math.min(4, theme.radius)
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
                Behavior on color { ColorAnimation { duration: 110 } }
                border.color: theme.accent
                border.width: tile.selected ? 1 : 0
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
                    // The icon leans toward the pointer.
                    scale: hover.hovered ? 1.08 : 1
                    Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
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
            if (row >= 0) {
                const line = Math.floor(row / grid.columns)
                scroller.reveal(line * grid.cellHeight, (line + 1) * grid.cellHeight)
            }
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
        default:
            // Typing letters jumps to the file that starts with them.
            if (event.text.length > 0 && event.text.charCodeAt(0) >= 32
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                root.folder.typeAhead(event.text)
                break
            }
            event.accepted = false
            return
        }
        event.accepted = true
    }
}
