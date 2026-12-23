import QtQuick
import QtQuick.Controls

// The folder by weight: every block is as large as what it stands for, and
// colored by the kind of file that fills it. Selection and keys work as in
// the other views; the arrows go from the biggest to the smallest.
FocusScope {
    id: root
    objectName: paneIndex === 0 ? "spaceMapView" : "secondarySpaceMapView"
    property var folder: backend.model
    property string panePath: backend.path
    property int paneIndex: 0
    readonly property var map: paneIndex === 0 ? backend.spaceMap : backend.secondarySpaceMap
    // The block or part under the pointer, spelled out at the bottom.
    property var under: null
    signal menuRequested(int row, real mx, real my)
    signal paneFocused(int pane)

    onPanePathChanged: map.open(panePath)
    Component.onCompleted: { map.open(panePath); fit() }
    // Nobody is looking, so stop walking the disk.
    Component.onDestruction: map.open("")

    function fit() { map.lay(area.width, area.height) }
    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }
    function tone(kind, strength) {
        return mix(theme.background, theme.kinds[kind] || theme.kinds.file, strength)
    }
    function rowOf(path) {
        const row = folder.indexOfPath(path)
        if (row >= 0 || path === "")
            return row
        // The map draws hidden files too: they are often what takes the room.
        if (!folder.showHidden && path.split("/").pop().startsWith("."))
            folder.showHidden = true
        return folder.indexOfPath(path)
    }
    function pick(path, modifiers) {
        const row = rowOf(path)
        if (row >= 0)
            folder.select(row, modifiers)
        else
            folder.clearSelection()
        return row
    }
    function step(by) {
        const paths = map.blocks.filter(b => b.path !== "").map(b => b.path)
        if (paths.length === 0)
            return
        const now = paths.indexOf(folder.firstSelectedPath)
        pick(paths[now < 0 ? 0 : Math.max(0, Math.min(paths.length - 1, now + by))], 0)
    }

    Keys.onPressed: event => {
        switch (event.key) {
        case Qt.Key_Right: case Qt.Key_Down: step(1); break
        case Qt.Key_Left: case Qt.Key_Up: step(-1); break
        case Qt.Key_Home: step(-100000); break
        case Qt.Key_End: step(100000); break
        case Qt.Key_Return: case Qt.Key_Enter: backend.openSelected(); break
        default:
            if (event.text.length > 0 && event.text.charCodeAt(0) >= 32
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                folder.typeAhead(event.text)
                break
            }
            event.accepted = false
            return
        }
        event.accepted = true
    }

    MouseArea {
        id: empty
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            root.paneFocused(root.paneIndex)
            root.forceActiveFocus()
            root.folder.clearSelection()
            if (mouse.button === Qt.RightButton) {
                const at = empty.mapToItem(null, mouse.x, mouse.y)
                root.menuRequested(-1, at.x, at.y)
            }
        }
    }

    Item {
        id: area
        anchors.fill: parent
        anchors.margins: 11
        anchors.bottomMargin: 44
        onWidthChanged: Qt.callLater(root.fit)
        onHeightChanged: Qt.callLater(root.fit)
        opacity: root.map.scanning && root.map.blocks.length === 0 ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Repeater {
            model: root.map.blocks
            delegate: Rectangle {
                id: block
                required property var modelData
                readonly property bool framed: modelData.parts.length > 0
                readonly property bool selected: root.folder.selectedCount > 0 && modelData.path !== ""
                                                 && root.folder.selectedPaths().indexOf(modelData.path) >= 0
                readonly property bool off: root.folder.filter !== "" && modelData.name.toLowerCase().indexOf(root.folder.filter.trim().toLowerCase()) < 0
                objectName: modelData.path !== "" ? "block:" + modelData.name : ""
                x: Math.round(modelData.x) + 1
                y: Math.round(modelData.y) + 1
                width: Math.max(1, Math.round(modelData.x + modelData.w) - Math.round(modelData.x) - 2)
                height: Math.max(1, Math.round(modelData.y + modelData.h) - Math.round(modelData.y) - 2)
                radius: Math.min(theme.controlRadius, width / 4, height / 4)
                color: modelData.more > 0 ? theme.hover
                     : framed ? (over.containsMouse ? theme.line : theme.surface)
                              : root.tone(modelData.kind, over.containsMouse ? 0.5 : 0.4)
                border.width: selected ? 2 : (framed ? 1 : 0)
                border.color: selected ? theme.accentInk : theme.line
                opacity: off ? 0.25 : 1
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Behavior on color { ColorAnimation { duration: 100 } }

                MouseArea {
                    id: over
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    readonly property var part: {
                        if (!containsMouse)
                            return null
                        for (const p of block.modelData.parts)
                            if (mouseX >= p.x && mouseX < p.x + p.w && mouseY >= p.y && mouseY < p.y + p.h)
                                return p
                        return null
                    }
                    onPartChanged: if (containsMouse) root.under = part || block.modelData
                    onContainsMouseChanged: root.under = containsMouse ? (part || block.modelData) : (root.under === block.modelData ? null : root.under)
                    onPressed: mouse => {
                        root.paneFocused(root.paneIndex)
                        root.forceActiveFocus()
                        const already = block.selected
                        if (mouse.button === Qt.LeftButton || !already)
                            root.pick(block.modelData.path, mouse.modifiers & Qt.ControlModifier ? 1 : 0)
                    }
                    onClicked: mouse => {
                        if (mouse.button !== Qt.RightButton)
                            return
                        const at = over.mapToItem(null, mouse.x, mouse.y)
                        root.menuRequested(root.folder.indexOfPath(block.modelData.path), at.x, at.y)
                    }
                    onDoubleClicked: mouse => {
                        if (mouse.button !== Qt.LeftButton || block.modelData.path === "")
                            return
                        if (part && part.path !== "") {
                            if (part.isDir)
                                backend.goToInPane(root.paneIndex, part.path)
                            else
                                backend.revealPath(part.path)
                        } else {
                            const row = root.rowOf(block.modelData.path)
                            if (row >= 0)
                                backend.activateInPane(root.paneIndex, row)
                        }
                    }
                }

                // Name and size, as far as there is room for them
                Label {
                    id: title
                    visible: block.width >= 48 && block.height >= 20
                    x: 8
                    y: block.framed ? 0 : 4
                    height: block.framed ? 28 : implicitHeight
                    width: parent.width - 16 - (size.beside && size.visible ? size.width + 8 : 0)
                    verticalAlignment: Text.AlignVCenter
                    text: block.modelData.more > 0 ? qsTr("%Ln smaller", "", block.modelData.more) : block.modelData.name
                    font.pixelSize: 12
                    font.weight: block.modelData.isDir ? Font.Medium : Font.Normal
                    color: block.modelData.more > 0 ? theme.dim : theme.foreground
                    elide: Text.ElideRight
                }
                Label {
                    id: size
                    readonly property bool beside: block.framed
                    visible: beside ? block.width >= 128 : (block.width >= 56 && block.height >= 40)
                    x: beside ? parent.width - width - 8 : 8
                    y: beside ? 0 : title.y + title.height + 2
                    height: beside ? 28 : implicitHeight
                    verticalAlignment: Text.AlignVCenter
                    text: block.modelData.text
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    color: theme.soft
                }

                Repeater {
                    model: block.modelData.parts
                    delegate: Rectangle {
                        id: part
                        required property var modelData
                        x: Math.round(modelData.x) + 1
                        y: Math.round(modelData.y) + 1
                        width: Math.max(1, Math.round(modelData.x + modelData.w) - Math.round(modelData.x) - 2)
                        height: Math.max(1, Math.round(modelData.y + modelData.h) - Math.round(modelData.y) - 2)
                        radius: Math.min(theme.smallRadius, width / 4, height / 4)
                        color: modelData.more > 0 ? theme.hover : root.tone(modelData.kind, over.part === modelData ? 0.5 : 0.4)
                        Behavior on color { ColorAnimation { duration: 100 } }
                        Label {
                            visible: parent.width >= 48 && parent.height >= 20
                            x: 6
                            y: 3
                            width: parent.width - 12
                            text: part.modelData.more > 0 ? qsTr("%Ln smaller", "", part.modelData.more) : part.modelData.name
                            font.pixelSize: 11
                            color: part.modelData.more > 0 ? theme.dim : theme.foreground
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }

    // Counting, the first time round
    Column {
        visible: root.map.scanning && root.map.blocks.length === 0
        anchors.centerIn: area
        spacing: 12
        Spinner { anchors.horizontalCenter: parent.horizontalCenter; running: parent.visible; implicitWidth: 24; implicitHeight: 24 }
        Label {
            anchors.horizontalCenter: parent.horizontalCenter
            text: qsTr("Weighing %Ln files", "", root.map.files)
            font.pixelSize: 13
            font.features: ({ "tnum": 1 })
            color: theme.dim
        }
    }

    // What the pointer is on, or else what the colors mean
    Item {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: 40
        Label {
            visible: !!root.under
            horizontalAlignment: Text.AlignLeft
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - total.width - 16
            text: {
                const u = root.under
                if (!u)
                    return ""
                const share = u.share >= 0.01 ? qsTr("%1%").arg(Math.round(u.share * 100)) : qsTr("under 1%")
                const what = u.more > 0 ? qsTr("%Ln smaller", "", u.more) : u.path.slice(root.panePath === "/" ? 1 : root.panePath.length + 1)
                return what + "  ·  " + u.text + "  ·  " + share
            }
            font.pixelSize: 12
            font.features: ({ "tnum": 1 })
            elide: Text.ElideMiddle
        }
        Row {
            visible: !root.under
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - total.width - 16
            clip: true
            spacing: 16
            Repeater {
                model: root.map.makeup
                delegate: Row {
                    id: key
                    required property var modelData
                    spacing: 6
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 8
                        height: 8
                        radius: 2
                        color: theme.kinds[key.modelData.kind] || theme.kinds.file
                    }
                    Label { text: key.modelData.label; font.pixelSize: 12; color: theme.dim }
                }
            }
        }
        Row {
            id: total
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            Spinner { anchors.verticalCenter: parent.verticalCenter; running: root.map.scanning && root.map.blocks.length > 0; implicitWidth: 12; implicitHeight: 12 }
            Label {
                text: root.map.totalText
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                font.weight: Font.Medium
            }
        }
    }
}
