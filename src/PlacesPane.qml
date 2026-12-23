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
        Layout.topMargin: 12
        Layout.bottomMargin: 3
        font.pixelSize: 11
        font.weight: Font.Medium
        font.letterSpacing: 0.4
        color: theme.dim
    }

    component PlaceRow: Rectangle {
        id: row
        property string glyph
        property string label
        property string subtitle
        property string tipText
        property string dropTarget
        property real usage: -1
        property bool current: false
        readonly property bool hovered: hover.hovered
        default property alias extra: slot.data
        signal clicked()
        signal middleClicked()
        signal rightClicked(real mx, real my)

        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.preferredHeight: 34
        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
        color: dropZone.containsDrag ? theme.selected
             : (current ? "transparent" : (hover.hovered ? theme.hover : "transparent"))
        border.color: dropZone.containsDrag ? theme.accent : "transparent"
        border.width: 1
        Behavior on color { ColorAnimation { duration: 90 } }
        Accessible.role: Accessible.Button
        Accessible.name: row.label

        ToolTip.visible: hover.hovered && row.tipText !== ""
        ToolTip.delay: 750
        ToolTip.text: row.tipText

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 6
            spacing: 9
            Glyph {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                name: row.glyph
                color: row.current ? theme.accent : (hover.hovered ? theme.foreground : theme.dim)
                Behavior on color { ColorAnimation { duration: 100 } }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label {
                    Layout.fillWidth: true
                    text: row.label
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    font.weight: row.current ? Font.DemiBold : Font.Normal
                }
                Label {
                    Layout.fillWidth: true
                    visible: row.subtitle !== ""
                    text: row.subtitle
                    elide: Text.ElideRight
                    font.family: theme.monoFont
                    font.pixelSize: 10
                    color: theme.dim
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    visible: row.usage >= 0
                    Layout.preferredHeight: 2
                    radius: 1
                    color: theme.line
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, row.usage))
                        height: parent.height
                        radius: parent.radius
                        color: row.usage > 0.9 ? theme.colors.red : theme.accent
                    }
                }
            }
            Item {
                id: slot
                Layout.preferredWidth: childrenRect.width
                Layout.preferredHeight: 26
            }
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
                if (drop.hasUrls && row.dropTarget !== "") {
                    const urls = []
                    for (let i = 0; i < drop.urls.length; ++i)
                        urls.push(drop.urls[i].toString())
                    backend.dropPaths(urls, row.dropTarget, drop.proposedAction === Qt.CopyAction)
                    drop.accept()
                }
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
            x: 8
            width: column.width - 16
            y: root.currentRow ? root.currentRow.y : 0
            height: root.currentRow ? root.currentRow.height : 0
            opacity: root.currentRow ? 1 : 0
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
            color: theme.selected
            Behavior on y { enabled: pill.animateMove; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on height { enabled: pill.animateMove; NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 110 } }
            Rectangle {
                width: 2
                height: Math.max(0, parent.height - 12)
                anchors.verticalCenter: parent.verticalCenter
                radius: 1
                color: theme.accent
            }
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

            Heading { text: qsTr("Places") }
            Repeater {
                model: root.places
                delegate: PlaceRow {
                    id: place
                    required property var modelData
                    readonly property string target: backend.placePath(modelData.id)
                    visible: target !== ""
                    Layout.preferredHeight: visible ? 34 : 0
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
                    Layout.preferredHeight: 34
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
                        iconSize: 13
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
                Layout.rightMargin: 8
                Layout.preferredHeight: visible ? 32 : 0
                radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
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
                        font.pixelSize: 12
                        font.weight: Font.Medium
                        color: theme.accent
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
                Layout.preferredHeight: visible ? 34 : 0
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
                    Layout.preferredHeight: 48
                    glyph: "drive"
                    label: name
                    // Compact subtitle fits cleanly at default sidebar width; full detail in tooltip.
                    subtitle: mounted ? qsTr("%1 free").arg(freeText) : sizeText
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

                    BusyIndicator {
                        visible: drive.busy
                        running: visible
                        implicitWidth: 20
                        implicitHeight: 20
                        padding: 0
                    }
                    IconButton {
                        visible: drive.mounted && !drive.busy
                        implicitWidth: 26
                        implicitHeight: 26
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
                    Layout.preferredHeight: 34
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
                        iconSize: 13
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
