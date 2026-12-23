import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Sidebar with standard Places, pinned Bookmarks, UDisks2 Drives, and GVfs
// Network mounts. Supports middle-click new tab, right-click context menu,
// and drag-and-drop onto any target.
Rectangle {
    id: root
    color: theme.surface
    signal navigated()
    signal itemMenuRequested(var itemInfo, real mx, real my)

    property Item currentRow: null

    readonly property var places: [
        { id: "home", name: qsTr("Home"), glyph: "home" },
        { id: "desktop", name: qsTr("Desktop"), glyph: "desktop" },
        { id: "documents", name: qsTr("Documents"), glyph: "text" },
        { id: "downloads", name: qsTr("Downloads"), glyph: "download" },
        { id: "music", name: qsTr("Music"), glyph: "audio" },
        { id: "pictures", name: qsTr("Pictures"), glyph: "image" },
        { id: "videos", name: qsTr("Videos"), glyph: "video" }
    ]

    function pinDroppedUrls(drop) {
        if (!drop.hasUrls)
            return false
        const urls = []
        for (let i = 0; i < drop.urls.length; ++i)
            urls.push(drop.urls[i].toString())
        if (backend.addBookmarks(urls)) {
            drop.accept()
            return true
        }
        return false
    }

    component Heading: Label {
        Layout.leftMargin: 16
        Layout.topMargin: 20
        Layout.bottomMargin: 4
        font.pixelSize: 12
        color: theme.dim
    }

    component PlaceRow: Rectangle {
        id: row
        property string glyph
        property string label
        // Said at the end of the line: a drive's size, or what is free on it.
        property string note
        property string tipText
        property string dropTarget
        // How full it is, for a drive that is open; the bar shows it.
        property real usage: -1
        property bool current: false
        readonly property bool hovered: hover.hovered
        default property alias extra: slot.data
        signal clicked()
        signal middleClicked()
        signal rightClicked(real mx, real my)

        // The plate behind the open place slides to whichever row this is.
        function claim() {
            if (current)
                root.currentRow = row
            else if (root.currentRow === row)
                root.currentRow = null
        }
        onCurrentChanged: claim()
        Component.onCompleted: claim()
        Component.onDestruction: if (root.currentRow === row) root.currentRow = null

        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.preferredHeight: !visible ? 0 : (usage >= 0 ? 44 : 32)
        radius: theme.controlRadius
        color: dropZone.containsDrag ? theme.selected : (hover.hovered && !current ? theme.hover : "transparent")
        border.color: dropZone.containsDrag ? theme.accent : "transparent"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 120 } }
        Accessible.role: Accessible.Button
        Accessible.name: row.label

        DriftTip { visible: hover.hovered && row.tipText !== ""; text: row.tipText; delay: 800; y: row.height + 4 }

        Glyph {
            id: icon
            anchors.left: parent.left
            anchors.leftMargin: 8
            y: 8
            width: 16
            height: 16
            name: row.glyph
            color: row.current || hover.hovered ? theme.foreground : theme.dim
            Behavior on color { ColorAnimation { duration: 120 } }
        }
        Label {
            id: words
            anchors.left: icon.right
            anchors.leftMargin: 8
            anchors.right: slot.children.length > 0 && slot.width > 0 ? slot.left : side.left
            anchors.rightMargin: 8
            y: 0
            height: 32
            verticalAlignment: Text.AlignVCenter
            text: row.label
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
            font.pixelSize: 13
            font.weight: row.current ? Font.Medium : Font.Normal
        }
        Label {
            id: side
            anchors.right: parent.right
            anchors.rightMargin: 8
            height: 32
            width: visible ? implicitWidth : 0
            visible: row.note !== "" && slot.width === 0
            verticalAlignment: Text.AlignVCenter
            text: row.note
            font.pixelSize: 12
            font.features: ({ "tnum": 1 })
            color: theme.dim
        }
        Row {
            id: slot
            anchors.right: parent.right
            anchors.rightMargin: 4
            y: 4
            height: 24
        }
        LevelBar {
            visible: row.usage >= 0
            anchors.left: words.left
            anchors.right: parent.right
            anchors.rightMargin: 8
            y: 32
            value: row.usage
            color: row.usage > 0.9 ? theme.colors.red : theme.accent
        }

        HoverHandler { id: hover }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            z: -1
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.MiddleButton) {
                    row.middleClicked()
                } else if (mouse.button === Qt.RightButton) {
                    const pt = rowMouse.mapToItem(null, mouse.x, mouse.y)
                    row.rightClicked(pt.x, pt.y)
                } else {
                    row.clicked()
                }
            }
        }
        DropArea {
            id: dropZone
            anchors.fill: parent
            enabled: row.dropTarget !== ""
            onDropped: drop => {
                if (!drop.hasUrls || row.dropTarget === "")
                    return
                backend.dropPaths(drop.urls.map(u => u.toString()), row.dropTarget, drop.proposedAction === Qt.CopyAction)
                drop.accept()
            }
        }
    }

    SmoothScroller { id: sideScroller; view: sideFlick }

    Flickable {
        id: sideFlick
        anchors.fill: parent
        contentHeight: column.implicitHeight + 12
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: DriftScrollBar {}

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => sideScroller.wheel(event)
        }

        // Dropping a folder on empty sidebar space pins it to Places.
        DropArea {
            id: sidebarPinDrop
            anchors.fill: parent
            z: -2
            onDropped: drop => root.pinDroppedUrls(drop)
        }

        Rectangle {
            id: pill
            property bool animateMove: false
            // Kept off the edge of the window, whichever side that is
            x: LayoutMirroring.enabled ? 0 : 8
            width: column.width - 8
            y: root.currentRow ? root.currentRow.y : 0
            height: root.currentRow ? root.currentRow.height : 0
            opacity: root.currentRow ? 1 : 0
            radius: theme.controlRadius
            color: theme.light ? theme.background : theme.hover
            border.width: 1
            border.color: theme.line
            Behavior on y { enabled: pill.animateMove; NumberAnimation { duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease } }
            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
        Connections {
            target: root
            function onCurrentRowChanged() {
                if (root.currentRow) {
                    if (!pill.animateMove)
                        Qt.callLater(function() { pill.animateMove = true })
                } else {
                    pill.animateMove = false
                }
            }
        }

        ColumnLayout {
            id: column
            width: parent.width
            spacing: 2

            Heading { text: qsTr("Places"); Layout.topMargin: 4 }
            Repeater {
                model: root.places
                delegate: PlaceRow {
                    id: place
                    required property var modelData
                    readonly property string target: backend.placePath(modelData.id)
                    visible: target !== ""
                    glyph: modelData.glyph
                    label: modelData.name
                    dropTarget: target
                    current: backend.activePath === target
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = place
                        else if (root.currentRow === place)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = place
                    Component.onDestruction: if (root.currentRow === place) root.currentRow = null
                    onClicked: { backend.goTo(target); root.navigated() }
                    onMiddleClicked: { backend.newTab(target); root.navigated() }
                    onRightClicked: (mx, my) => root.itemMenuRequested({ kind: "place", path: target, isTrash: modelData.id === "trash" }, mx, my)
                }
            }

            Repeater {
                model: backend.bookmarks
                delegate: PlaceRow {
                    id: bookmark
                    required property var modelData
                    glyph: "bookmark"
                    label: modelData.name
                    tipText: modelData.path
                    dropTarget: modelData.path
                    current: backend.activePath === modelData.path
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = bookmark
                        else if (root.currentRow === bookmark)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = bookmark
                    Component.onDestruction: if (root.currentRow === bookmark) root.currentRow = null
                    onClicked: { backend.goTo(modelData.path); root.navigated() }
                    onMiddleClicked: { backend.newTab(modelData.path); root.navigated() }
                    onRightClicked: (mx, my) => root.itemMenuRequested({ kind: "bookmark", path: modelData.path }, mx, my)

                    IconButton {
                        visible: bookmark.hovered
                        implicitWidth: 24
                        implicitHeight: 24
                        iconSize: 14
                        glyph: "close"
                        tip: qsTr("Unpin from Places")
                        onClicked: backend.removeBookmark(bookmark.modelData.path)
                    }
                }
            }

            // Dedicated drop target that wakes up when dragging a folder over the sidebar.
            Rectangle {
                id: pinDropSlot
                readonly property bool activeDrop: sidebarPinDrop.containsDrag || pinSlotDrop.containsDrag
                visible: activeDrop
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.preferredHeight: visible ? 32 : 0
                radius: theme.controlRadius
                color: pinSlotDrop.containsDrag ? theme.selected : Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.08)
                border.color: theme.accent
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    Glyph {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        name: "bookmark"
                        color: theme.accent
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("Drop folder to pin")
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 12
                        color: theme.accentInk
                        elide: Text.ElideRight
                    }
                }
                DropArea {
                    id: pinSlotDrop
                    anchors.fill: parent
                    onDropped: drop => root.pinDroppedUrls(drop)
                }
            }

            PlaceRow {
                id: trashRow
                readonly property string target: backend.placePath("trash")
                visible: target !== ""
                glyph: "trash"
                label: qsTr("Trash")
                dropTarget: target
                current: backend.activePath === target
                onCurrentChanged: {
                    if (current)
                        root.currentRow = trashRow
                    else if (root.currentRow === trashRow)
                        root.currentRow = null
                }
                Component.onCompleted: if (current) root.currentRow = trashRow
                Component.onDestruction: if (root.currentRow === trashRow) root.currentRow = null
                onClicked: { backend.goTo(target); root.navigated() }
                onMiddleClicked: { backend.newTab(target); root.navigated() }
                onRightClicked: (mx, my) => root.itemMenuRequested({ kind: "place", path: target, isTrash: true }, mx, my)
            }

            Heading { text: qsTr("Drives"); visible: backend.drives.count > 0 }
            Repeater {
                model: backend.drives
                delegate: PlaceRow {
                    id: drive
                    required property int index
                    required property string name
                    required property string sizeText
                    required property string freeText
                    required property string mountPath
                    required property bool mounted
                    required property bool busy
                    required property double used
                    glyph: "drive"
                    label: name
                    note: mounted ? qsTr("%1 free").arg(freeText) : sizeText
                    tipText: mounted ? qsTr("%1 free of %2").arg(freeText).arg(sizeText) : sizeText
                    dropTarget: mounted ? mountPath : ""
                    usage: used
                    current: mounted && (backend.activePath === mountPath || backend.activePath.startsWith(mountPath + "/"))
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = drive
                        else if (root.currentRow === drive)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = drive
                    Component.onDestruction: if (root.currentRow === drive) root.currentRow = null
                    onClicked: { backend.drives.open(index); root.navigated() }
                    onMiddleClicked: { if (mounted) { backend.newTab(mountPath); root.navigated() } }
                    onRightClicked: (mx, my) => root.itemMenuRequested({ kind: "drive", row: index, path: mountPath, mounted: mounted }, mx, my)

                    Spinner { running: drive.busy; implicitWidth: 24; implicitHeight: 24 }
                    IconButton {
                        visible: drive.mounted && !drive.busy && drive.hovered
                        implicitWidth: 24
                        implicitHeight: 24
                        iconSize: 14
                        glyph: "eject"
                        tip: qsTr("Unmount")
                        onClicked: backend.drives.unmount(drive.index)
                    }
                }
            }

            Heading { text: qsTr("Network"); visible: backend.drives.networkMounts.length > 0 }
            Repeater {
                model: backend.drives.networkMounts
                delegate: PlaceRow {
                    id: netRow
                    required property var modelData
                    glyph: "network"
                    label: modelData.name
                    tipText: modelData.path
                    dropTarget: modelData.path
                    current: backend.activePath === modelData.path || backend.activePath.startsWith(modelData.path + "/")
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = netRow
                        else if (root.currentRow === netRow)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = netRow
                    Component.onDestruction: if (root.currentRow === netRow) root.currentRow = null
                    onClicked: { backend.goTo(modelData.path); root.navigated() }
                    onMiddleClicked: { backend.newTab(modelData.path); root.navigated() }
                    onRightClicked: (mx, my) => root.itemMenuRequested({ kind: "network", path: modelData.path }, mx, my)

                    IconButton {
                        visible: netRow.hovered
                        implicitWidth: 24
                        implicitHeight: 24
                        iconSize: 14
                        glyph: "eject"
                        tip: qsTr("Unmount")
                        onClicked: backend.drives.unmountNetwork(netRow.modelData.path)
                    }
                }
            }
            Item { Layout.preferredHeight: 8 }
        }
    }
}
