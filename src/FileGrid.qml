import QtQuick
import QtQuick.Controls

// Responsive icon grid supporting dual-pane hosting, inline rename, framed
// image/video/PDF thumbnails, cut dimming, drag-and-drop, and quiet motion.
FocusScope {
    id: root
    objectName: paneIndex === 0 ? "fileGridScope" : "secondaryFileGridScope"
    property var folder: backend.model
    property string panePath: backend.path
    property int paneIndex: 0
    property string renamingPath: ""
    property bool chooserMode: false
    property bool draggingSelected: false
    readonly property bool isActivePane: !backend.splitView || backend.activePane === paneIndex
    signal menuRequested(int row, real mx, real my)
    signal paneFocused(int pane)
    signal renameFinished()
    signal itemActivated(int row)

    function modifiersOf(mouse) {
        return (mouse.modifiers & Qt.ControlModifier) ? 1 : ((mouse.modifiers & Qt.ShiftModifier) ? 2 : 0)
    }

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

    // Outer margin empty-space click/right-click outside GridView's 8px inset.
    MouseArea {
        id: rootEmptyClick
        anchors.fill: parent
        z: -2
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            root.paneFocused(root.paneIndex)
            root.forceActiveFocus()
            root.folder.clearSelection()
            if (mouse.button === Qt.RightButton) {
                const pt = rootEmptyClick.mapToItem(null, mouse.x, mouse.y)
                root.menuRequested(-1, pt.x, pt.y)
            }
        }
    }

    GridView {
        id: grid
        objectName: root.paneIndex === 0 ? "fileGrid" : "secondaryFileGrid"
        anchors.fill: parent
        anchors.margins: 8
        clip: true
        model: root.folder
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        readonly property int targetCell: backend.gridSize
        readonly property int columns: Math.max(1, Math.floor(width / targetCell))
        cellWidth: Math.floor(width / columns)
        cellHeight: targetCell + 14
        footer: Item { width: grid.width; height: 72 }
        ScrollBar.vertical: DriftScrollBar {}

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        add: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 140; easing.type: Easing.OutCubic }
        }
        remove: Transition {
            NumberAnimation { property: "opacity"; to: 0; duration: 110; easing.type: Easing.InCubic }
        }
        displaced: Transition {
            NumberAnimation { properties: "x,y"; duration: 150; easing.type: Easing.OutCubic }
        }

        DropArea {
            anchors.fill: parent
            z: -1
            onDropped: drop => {
                if (drop.hasUrls) {
                    const urls = []
                    for (let i = 0; i < drop.urls.length; ++i)
                        urls.push(drop.urls[i].toString())
                    backend.dropPaths(urls, root.panePath, drop.proposedAction === Qt.CopyAction)
                    drop.accept()
                }
            }
        }

        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: eventPoint => {
                const cx = eventPoint.position.x + grid.contentX
                const cy = eventPoint.position.y + grid.contentY
                const idx = grid.indexAt(cx, cy)
                const localX = cx % grid.cellWidth
                const localY = cy % grid.cellHeight
                const inSeam = localX < 5 || localX > grid.cellWidth - 5 || localY < 5 || localY > grid.cellHeight - 5
                if (idx < 0 || inSeam) {
                    root.paneFocused(root.paneIndex)
                    root.forceActiveFocus()
                    root.folder.clearSelection()
                }
            }
        }
        MouseArea {
            id: gridEmptyRight
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.RightButton
            onClicked: mouse => {
                root.paneFocused(root.paneIndex)
                root.forceActiveFocus()
                root.folder.clearSelection()
                const pt = gridEmptyRight.mapToItem(null, mouse.x, mouse.y)
                root.menuRequested(-1, pt.x, pt.y)
            }
        }
        BandHandler { view: grid; folder: root.folder; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.NoModifier }
        BandHandler { view: grid; folder: root.folder; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.ControlModifier; additive: true }

        Rectangle {
            id: band
            visible: false
            z: 10
            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.12)
            border.color: theme.accent
            border.width: 1
            radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
        }

        delegate: Item {
            id: tile
            required property int index
            required property string name
            required property string path
            required property string kind
            required property bool isDir
            required property bool isLink
            required property bool selected
            required property bool hidden
            required property bool cut
            readonly property bool isRenaming: root.renamingPath !== "" && root.renamingPath === tile.path
            width: GridView.view.cellWidth
            height: GridView.view.cellHeight

            Item {
                id: dragProxy
                Drag.dragType: Drag.Automatic
                Drag.supportedActions: Qt.MoveAction | Qt.CopyAction
                Drag.hotSpot.x: 24
                Drag.hotSpot.y: 22
                Drag.onDragFinished: {
                    dragProxy.Drag.active = false
                    root.draggingSelected = false
                }
            }
            Connections {
                target: tileArea.drag
                function onActiveChanged() {
                    if (tileArea.drag.active && !tile.isRenaming) {
                        const paths = tile.selected ? root.folder.selectedPaths() : [tile.path]
                        root.draggingSelected = tile.selected
                        dragProxy.Drag.mimeData = { "text/uri-list": backend.uriListForPaths(paths) }
                        dragProxy.Drag.imageSource = backend.dragPreviewSource(paths)
                        dragProxy.Drag.active = true
                    } else {
                        dragProxy.Drag.active = false
                        root.draggingSelected = false
                    }
                }
            }

            Rectangle {
                id: tilePlate
                anchors.fill: parent
                anchors.margins: 5
                radius: Math.min(7, theme.radius > 0 ? theme.radius : 5)
                color: tileDrop.containsDrag ? theme.selected
                     : (tile.selected ? theme.selected : (hover.hovered ? theme.hover : "transparent"))
                border.color: tileDrop.containsDrag ? theme.accent
                            : (tile.selected ? (root.isActivePane ? theme.accent : theme.line) : "transparent")
                border.width: 1
                Behavior on color { ColorAnimation { duration: 90 } }
            }
            Column {
                anchors.fill: parent
                anchors.margins: 8
                spacing: 6
                readonly property bool isDragged: dragProxy.Drag.active || (root.draggingSelected && tile.selected)
                opacity: isDragged ? 0.30 : (tile.cut ? 0.42 : (tile.hidden ? 0.58 : 1))
                Behavior on opacity { NumberAnimation { duration: 90 } }

                FileIcon {
                    readonly property int iconDim: Math.max(40, Math.round(grid.targetCell * 0.52))
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: iconDim
                    height: iconDim
                    kind: tile.kind
                    path: tile.path
                    isLink: tile.isLink
                    preview: true
                }
                Label {
                    visible: !tile.isRenaming
                    width: parent.width
                    text: tile.name
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WrapAnywhere
                    maximumLineCount: 2
                    elide: Text.ElideMiddle
                    font.pixelSize: 12
                    font.weight: tile.selected ? Font.Medium : Font.Normal
                }
                Loader {
                    active: tile.isRenaming
                    width: parent.width
                    height: 26
                    z: 5
                    sourceComponent: Rectangle {
                        id: tileEditBox
                        readonly property string err: backend.nameError(tileInput.text, tile.name)
                        radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
                        color: theme.background
                        border.color: err !== "" ? theme.colors.red : theme.accent
                        border.width: 1
                        TextInput {
                            id: tileInput
                            objectName: "inlineRenameField"
                            anchors.fill: parent
                            anchors.leftMargin: 4
                            anchors.rightMargin: 4
                            verticalAlignment: TextInput.AlignVCenter
                            horizontalAlignment: TextInput.AlignHCenter
                            color: theme.foreground
                            selectionColor: theme.accent
                            selectedTextColor: theme.accentForeground
                            font.pixelSize: 12
                            clip: true
                            selectByMouse: true
                            text: tile.name
                            property bool committed: false
                            property bool hadFocus: false
                            Component.onCompleted: Qt.callLater(function() {
                                if (!tileInput)
                                    return
                                tileInput.forceActiveFocus()
                                const dot = tile.name.lastIndexOf(".")
                                tileInput.select(0, (!tile.isDir && dot > 0) ? dot : tile.name.length)
                            })
                            function finish(commit) {
                                if (committed)
                                    return
                                committed = true
                                if (commit && tileEditBox.err === "" && text.trim() !== tile.name)
                                    backend.rename(tile.path, text.trim())
                                root.renameFinished()
                            }
                            onAccepted: finish(true)
                            Keys.onEscapePressed: finish(false)
                            onActiveFocusChanged: {
                                if (activeFocus)
                                    hadFocus = true
                                else if (hadFocus)
                                    finish(true)
                            }
                        }
                    }
                }
            }
            HoverHandler { id: hover }
            DropArea {
                id: tileDrop
                anchors.fill: parent
                enabled: tile.isDir
                onDropped: drop => {
                    if (drop.hasUrls && tile.isDir) {
                        const urls = []
                        for (let i = 0; i < drop.urls.length; ++i)
                            urls.push(drop.urls[i].toString())
                        backend.dropPaths(urls, tile.path, drop.proposedAction === Qt.CopyAction)
                        drop.accept()
                    }
                }
            }
            MouseArea {
                id: tileArea
                anchors.fill: tilePlate
                enabled: !tile.isRenaming
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                drag.target: dragProxy
                drag.threshold: 10
                onPressed: mouse => {
                    root.paneFocused(root.paneIndex)
                    root.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) {
                        if (!tile.selected)
                            root.folder.select(tile.index, 0)
                    } else if (mouse.button === Qt.MiddleButton) {
                        if (tile.isDir)
                            backend.newTab(tile.path)
                    } else if (mouse.button === Qt.LeftButton) {
                        const mod = root.modifiersOf(mouse)
                        if (!(mod === 0 && tile.selected && root.folder.selectedCount > 1))
                            root.folder.select(tile.index, mod)
                    }
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        const pt = tileArea.mapToItem(null, mouse.x, mouse.y)
                        root.menuRequested(tile.index, pt.x, pt.y)
                    } else if (mouse.button === Qt.LeftButton && root.modifiersOf(mouse) === 0
                            && tile.selected && root.folder.selectedCount > 1) {
                        root.folder.select(tile.index, 0)
                    }
                }
                onDoubleClicked: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        return
                    if (root.chooserMode)
                        root.itemActivated(tile.index)
                    else
                        backend.activateInPane(root.paneIndex, tile.index)
                }
            }
        }
    }

    Connections {
        target: root.folder
        function onPathChanged() { scroller.stop() }
        function onSortChanged() { scroller.stop() }
        function onFilterChanged() { scroller.stop() }
        function onCurrentChanged() {
            const row = root.folder.currentRow
            if (row >= 0) {
                const line = Math.floor(row / grid.columns)
                scroller.reveal(line * grid.cellHeight, (line + 1) * grid.cellHeight)
            }
        }
    }

    Keys.onPressed: event => {
        if (root.renamingPath !== "") {
            event.accepted = false
            return
        }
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
        case Qt.Key_Enter:
            if (root.chooserMode)
                root.itemActivated(root.folder.currentRow)
            else
                backend.openSelected()
            break
        default:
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
