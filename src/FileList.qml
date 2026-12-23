import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Responsive table view supporting dual-pane hosting, inline rename, tabular
// metadata, semantic icons, cut-file dimming, drag-and-drop, and quiet motion.
FocusScope {
    id: root
    objectName: paneIndex === 0 ? "fileListScope" : "secondaryFileListScope"
    property var folder: backend.model
    property string panePath: backend.path
    property int paneIndex: 0
    property string renamingPath: ""
    property bool chooserMode: false
    property bool draggingSelected: false
    signal menuRequested(int row, real mx, real my)
    signal paneFocused(int pane)
    signal renameFinished()
    signal itemActivated(int row)

    readonly property bool showType: width > 760
    readonly property bool showModified: width > 520
    readonly property bool showSize: width > 340
    readonly property int rowHeight: 36
    readonly property bool isActivePane: !backend.splitView || backend.activePane === paneIndex

    function modifiersOf(mouse) {
        return (mouse.modifiers & Qt.ControlModifier) ? 1 : ((mouse.modifiers & Qt.ShiftModifier) ? 2 : 0)
    }
    function rowsIn(x, y, w, h) {
        const rows = []
        const first = Math.max(0, Math.floor(y / rowHeight))
        const last = Math.min(list.count - 1, Math.floor((y + h) / rowHeight))
        for (let i = first; i <= last; ++i)
            rows.push(i)
        return rows
    }

    component HeadingCell: Item {
        id: cell
        property string text
        property int column
        property bool alignRight: false
        implicitHeight: 30
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: cell.alignRight ? undefined : parent.left
            anchors.right: cell.alignRight ? parent.right : undefined
            spacing: 4
            Label {
                text: cell.text
                font.pixelSize: 11
                font.weight: Font.DemiBold
                color: root.folder.sortColumn === cell.column ? theme.foreground : theme.dim
                Behavior on color { ColorAnimation { duration: 100 } }
                anchors.verticalCenter: parent.verticalCenter
            }
            Glyph {
                width: 11
                height: 11
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.folder.sortColumn === cell.column ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 110 } }
                name: "sortUp"
                rotation: root.folder.sortDescending ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                color: theme.foreground
                strokeWidth: 2.2
            }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.folder.sortBy(cell.column)
        }
    }

    Rectangle {
        id: headings
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 30
        color: theme.subtle
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 18
            anchors.rightMargin: list.ScrollBar.vertical.visible ? 22 : 18
            spacing: 12
            Item { Layout.preferredWidth: 20 }
            HeadingCell { Layout.fillWidth: true; Layout.minimumWidth: 120; text: qsTr("Name"); column: 0 }
            HeadingCell { Layout.preferredWidth: 152; text: qsTr("Modified"); column: 1; visible: root.showModified }
            HeadingCell { Layout.preferredWidth: 78; text: qsTr("Size"); column: 2; alignRight: true; visible: root.showSize }
            HeadingCell { Layout.preferredWidth: 150; text: qsTr("Type"); column: 3; visible: root.showType }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: theme.line
        }
    }

    SmoothScroller { id: scroller; view: list }

    ListView {
        id: list
        objectName: root.paneIndex === 0 ? "fileList" : "secondaryFileList"
        anchors.top: headings.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        topMargin: 3
        clip: true
        model: root.folder
        boundsBehavior: Flickable.StopAtBounds
        interactive: false
        // Bottom breathing room so even full folders always have empty clickable space.
        footer: Item { width: list.width; height: 72 }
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
                const posX = eventPoint.position.x + list.contentX
                const posY = eventPoint.position.y + list.contentY
                const idx = list.indexAt(posX, posY)
                const inGutter = eventPoint.position.x < 6 || eventPoint.position.x > list.width - 6
                if (idx < 0 || inGutter) {
                    root.paneFocused(root.paneIndex)
                    root.forceActiveFocus()
                    root.folder.clearSelection()
                }
            }
        }
        MouseArea {
            id: emptyRightClick
            anchors.fill: parent
            z: -1
            acceptedButtons: Qt.RightButton
            onClicked: mouse => {
                root.paneFocused(root.paneIndex)
                root.forceActiveFocus()
                root.folder.clearSelection()
                const pt = emptyRightClick.mapToItem(null, mouse.x, mouse.y)
                root.menuRequested(-1, pt.x, pt.y)
            }
        }
        BandHandler { view: list; folder: root.folder; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.NoModifier }
        BandHandler { view: list; folder: root.folder; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.ControlModifier; additive: true }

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
            id: row
            required property int index
            required property string name
            required property string path
            required property string kind
            required property string sizeText
            required property string modifiedText
            required property string typeText
            required property bool isDir
            required property bool isLink
            required property bool selected
            required property bool hidden
            required property bool cut
            readonly property bool isRenaming: root.renamingPath !== "" && root.renamingPath === row.path
            width: ListView.view.width
            height: root.rowHeight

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
                target: rowArea.drag
                function onActiveChanged() {
                    if (rowArea.drag.active && !row.isRenaming) {
                        const paths = row.selected ? root.folder.selectedPaths() : [row.path]
                        root.draggingSelected = row.selected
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
                id: plate
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                color: rowDrop.containsDrag ? theme.selected
                     : (row.selected ? theme.selected : (hover.hovered ? theme.hover : "transparent"))
                border.color: rowDrop.containsDrag ? theme.accent : "transparent"
                border.width: 1
                Behavior on color { ColorAnimation { duration: 90 } }

                Rectangle {
                    width: 2
                    height: row.selected ? Math.max(0, parent.height - 12) : 0
                    anchors.verticalCenter: parent.verticalCenter
                    radius: 1
                    color: root.isActivePane ? theme.accent : theme.dim
                    opacity: root.isActivePane ? 1 : 0.6
                    Behavior on height { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
                }
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: list.ScrollBar.vertical.visible ? 22 : 18
                spacing: 12
                readonly property bool isDragged: dragProxy.Drag.active || (root.draggingSelected && row.selected)
                opacity: isDragged ? 0.30 : (row.cut ? 0.42 : (row.hidden ? 0.58 : 1))
                Behavior on opacity { NumberAnimation { duration: 90 } }

                FileIcon {
                    Layout.preferredWidth: 20
                    Layout.preferredHeight: 20
                    kind: row.kind
                    path: row.path
                    isLink: row.isLink
                }

                // Inline filename display or live rename input
                Item {
                    Layout.fillWidth: true
                    Layout.minimumWidth: 120
                    Layout.fillHeight: true

                    Label {
                        visible: !row.isRenaming
                        anchors.fill: parent
                        verticalAlignment: Text.AlignVCenter
                        text: row.name
                        elide: Text.ElideMiddle
                        font.pixelSize: 13
                        font.weight: row.selected ? Font.Medium : Font.Normal
                    }

                    Loader {
                        active: row.isRenaming
                        anchors.fill: parent
                        anchors.topMargin: 4
                        anchors.bottomMargin: 4
                        z: 5
                        sourceComponent: Rectangle {
                            id: editBox
                            readonly property string err: backend.nameError(inlineInput.text, row.name)
                            radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
                            color: theme.background
                            border.color: err !== "" ? theme.colors.red : theme.accent
                            border.width: 1

                            TextInput {
                                id: inlineInput
                                objectName: "inlineRenameField"
                                anchors.fill: parent
                                anchors.leftMargin: 6
                                anchors.rightMargin: 6
                                verticalAlignment: TextInput.AlignVCenter
                                color: theme.foreground
                                selectionColor: theme.accent
                                selectedTextColor: theme.accentForeground
                                font.pixelSize: 13
                                clip: true
                                selectByMouse: true
                                text: row.name
                                property bool committed: false
                                property bool hadFocus: false
                                Component.onCompleted: Qt.callLater(function() {
                                    if (!inlineInput)
                                        return
                                    inlineInput.forceActiveFocus()
                                    const dot = row.name.lastIndexOf(".")
                                    inlineInput.select(0, (!row.isDir && dot > 0) ? dot : row.name.length)
                                })
                                function finish(commit) {
                                    if (committed)
                                        return
                                    committed = true
                                    if (commit && editBox.err === "" && text.trim() !== row.name)
                                        backend.rename(row.path, text.trim())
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

                Label {
                    visible: root.showModified
                    Layout.preferredWidth: 152
                    text: row.modifiedText
                    elide: Text.ElideRight
                    font.family: theme.monoFont
                    font.pixelSize: 12
                    color: theme.dim
                }
                Label {
                    visible: root.showSize
                    Layout.preferredWidth: 78
                    text: row.sizeText
                    horizontalAlignment: Text.AlignRight
                    font.family: theme.monoFont
                    font.pixelSize: 12
                    color: theme.dim
                }
                Label {
                    visible: root.showType
                    Layout.preferredWidth: 150
                    text: row.typeText
                    elide: Text.ElideRight
                    font.pixelSize: 12
                    color: theme.dim
                }
            }

            HoverHandler { id: hover }
            DropArea {
                id: rowDrop
                anchors.fill: parent
                enabled: row.isDir
                onDropped: drop => {
                    if (drop.hasUrls && row.isDir) {
                        const urls = []
                        for (let i = 0; i < drop.urls.length; ++i)
                            urls.push(drop.urls[i].toString())
                        backend.dropPaths(urls, row.path, drop.proposedAction === Qt.CopyAction)
                        drop.accept()
                    }
                }
            }
            MouseArea {
                id: rowArea
                anchors.fill: plate
                enabled: !row.isRenaming
                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                drag.target: dragProxy
                drag.threshold: 10
                onPressed: mouse => {
                    root.paneFocused(root.paneIndex)
                    root.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) {
                        if (!row.selected)
                            root.folder.select(row.index, 0)
                    } else if (mouse.button === Qt.MiddleButton) {
                        if (row.isDir)
                            backend.newTab(row.path)
                    } else if (mouse.button === Qt.LeftButton) {
                        const mod = root.modifiersOf(mouse)
                        if (!(mod === 0 && row.selected && root.folder.selectedCount > 1))
                            root.folder.select(row.index, mod)
                    }
                }
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) {
                        const pt = rowArea.mapToItem(null, mouse.x, mouse.y)
                        root.menuRequested(row.index, pt.x, pt.y)
                    } else if (mouse.button === Qt.LeftButton && root.modifiersOf(mouse) === 0
                            && row.selected && root.folder.selectedCount > 1) {
                        root.folder.select(row.index, 0)
                    }
                }
                onDoubleClicked: mouse => {
                    if (mouse.button !== Qt.LeftButton)
                        return
                    if (root.chooserMode)
                        root.itemActivated(row.index)
                    else
                        backend.activateInPane(root.paneIndex, row.index)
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
            if (row >= 0)
                scroller.reveal(row * root.rowHeight, (row + 1) * root.rowHeight)
        }
    }

    Keys.onPressed: event => {
        if (root.renamingPath !== "") {
            event.accepted = false
            return
        }
        const extend = (event.modifiers & Qt.ShiftModifier) !== 0
        const page = Math.max(1, Math.floor(list.height / root.rowHeight) - 1)
        switch (event.key) {
        case Qt.Key_Down: root.folder.step(1, extend); break
        case Qt.Key_Up: root.folder.step(-1, extend); break
        case Qt.Key_PageDown: root.folder.step(page, extend); break
        case Qt.Key_PageUp: root.folder.step(-page, extend); break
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
