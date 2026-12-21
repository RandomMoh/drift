import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Fast keyboard command palette (Ctrl+K) for jumping to places, bookmarks,
// drives, recent folders, and running app actions.
Popup {
    id: pop
    objectName: "commandPalette"
    x: Math.round((Overlay.overlay ? Overlay.overlay.width - width : 0) / 2)
    y: Math.min(64, Overlay.overlay ? Math.max(12, (Overlay.overlay.height - height) / 2) : 64)
    modal: true
    focus: true
    padding: 0
    width: Math.min(540, Overlay.overlay ? Overlay.overlay.width - 32 : 540)
    height: Math.min(420, Overlay.overlay ? Overlay.overlay.height - 48 : 420)
    Material.roundedScale: theme.radius

    signal actionTriggered(string actionId, var payload)

    property var allEntries: []
    property var filtered: []
    property int selectedIndex: 0

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 70; easing.type: Easing.InCubic }
    }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
    }

    function openPalette() {
        const list = []
        // Actions
        list.push({ title: qsTr("New tab"), group: qsTr("Action"), shortcut: "Ctrl+T", glyph: "tab", id: "newTab" })
        list.push({ title: qsTr("Toggle split view"), group: qsTr("Action"), shortcut: "F3", glyph: "split", id: "toggleSplit" })
        list.push({ title: qsTr("Toggle inspector"), group: qsTr("Action"), shortcut: "Ctrl+I", glyph: "preview", id: "togglePreview" })
        list.push({ title: qsTr("Toggle sidebar"), group: qsTr("Action"), shortcut: "Ctrl+B", glyph: "sidebar", id: "toggleSidebar" })
        list.push({ title: qsTr("Search subfolders"), group: qsTr("Action"), shortcut: "Ctrl+⇧F", glyph: "search", id: "recursiveSearch" })
        list.push({ title: qsTr("New folder"), group: qsTr("Action"), shortcut: "Ctrl+⇧N", glyph: "newFolder", id: "newFolder" })
        list.push({ title: qsTr("New file"), group: qsTr("Action"), shortcut: "Ctrl+Alt+N", glyph: "newFile", id: "newFile" })
        list.push({ title: qsTr("Open terminal here"), group: qsTr("Action"), shortcut: "F4", glyph: "terminal", id: "openTerminal" })
        list.push({ title: qsTr("Show or hide hidden files"), group: qsTr("Action"), shortcut: "Ctrl+H", glyph: "eye", id: "toggleHidden" })
        list.push({ title: qsTr("Pin or unpin folder"), group: qsTr("Action"), shortcut: "Ctrl+D", glyph: "bookmark", id: "toggleBookmark" })
        if (backend.canUndo)
            list.push({ title: qsTr("Undo"), group: qsTr("Action"), shortcut: "Ctrl+Z", glyph: "undo", id: "undo" })
        if (backend.canRedo)
            list.push({ title: qsTr("Redo"), group: qsTr("Action"), shortcut: "Ctrl+⇧Z", glyph: "redo", id: "redo" })
        list.push({ title: qsTr("Keyboard shortcuts"), group: qsTr("Action"), shortcut: "F1", glyph: "keyboard", id: "help" })

        // Places
        const placeDefs = [
            { id: "home", name: qsTr("Home"), glyph: "home" },
            { id: "desktop", name: qsTr("Desktop"), glyph: "desktop" },
            { id: "documents", name: qsTr("Documents"), glyph: "text" },
            { id: "downloads", name: qsTr("Downloads"), glyph: "download" },
            { id: "pictures", name: qsTr("Pictures"), glyph: "image" },
            { id: "music", name: qsTr("Music"), glyph: "audio" },
            { id: "videos", name: qsTr("Videos"), glyph: "video" },
            { id: "trash", name: qsTr("Trash"), glyph: "trash" }
        ]
        for (let i = 0; i < placeDefs.length; ++i) {
            const p = backend.placePath(placeDefs[i].id)
            if (p !== "")
                list.push({ title: placeDefs[i].name, subtitle: p, group: qsTr("Places"), glyph: placeDefs[i].glyph, id: "goTo", payload: p })
        }

        // Bookmarks
        const bms = backend.bookmarks
        for (let i = 0; i < bms.length; ++i)
            list.push({ title: bms[i].name, subtitle: bms[i].path, group: qsTr("Bookmarks"), glyph: "bookmark", id: "goTo", payload: bms[i].path })

        // Mounted drives & network mounts
        const drives = backend.drives.mountedDrives()
        for (let i = 0; i < drives.length; ++i)
            list.push({ title: drives[i].name, subtitle: drives[i].path, group: qsTr("Drives"), glyph: "drive", id: "goTo", payload: drives[i].path })
        const nets = backend.drives.networkMounts
        for (let i = 0; i < nets.length; ++i)
            list.push({ title: nets[i].name, subtitle: nets[i].path, group: qsTr("Network"), glyph: "network", id: "goTo", payload: nets[i].path })

        // Recent folders
        const recents = backend.recentPaths
        for (let i = 0; i < recents.length; ++i) {
            const rp = recents[i]
            const name = rp === "/" ? "/" : rp.split("/").pop()
            list.push({ title: name, subtitle: rp, group: qsTr("Recent"), glyph: "folder", id: "goTo", payload: rp })
        }

        allEntries = list
        input.text = ""
        applyFilter()
        open()
        input.forceActiveFocus()
    }

    function applyFilter() {
        const q = input.text.trim().toLowerCase()
        if (q === "") {
            filtered = allEntries
        } else {
            const parts = q.split(/\s+/)
            filtered = allEntries.filter(e => {
                const hay = (e.title + " " + (e.subtitle || "") + " " + (e.group || "")).toLowerCase()
                return parts.every(p => hay.indexOf(p) >= 0)
            })
        }
        selectedIndex = filtered.length > 0 ? 0 : -1
    }

    function runSelected() {
        if (selectedIndex < 0 || selectedIndex >= filtered.length)
            return
        const entry = filtered[selectedIndex]
        close()
        actionTriggered(entry.id, entry.payload)
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 12
                spacing: 10
                Glyph {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    name: "command"
                    color: theme.accent
                }
                TextInput {
                    id: input
                    objectName: "commandPaletteInput"
                    Layout.fillWidth: true
                    color: theme.foreground
                    selectionColor: theme.accent
                    selectedTextColor: theme.accentForeground
                    font.pixelSize: 14
                    clip: true
                    selectByMouse: true
                    onTextChanged: pop.applyFilter()
                    onAccepted: pop.runSelected()
                    Keys.onEscapePressed: pop.close()
                    Keys.onDownPressed: {
                        if (pop.filtered.length > 0) {
                            pop.selectedIndex = (pop.selectedIndex + 1) % pop.filtered.length
                            cmdList.positionViewAtIndex(pop.selectedIndex, ListView.Contain)
                        }
                    }
                    Keys.onUpPressed: {
                        if (pop.filtered.length > 0) {
                            pop.selectedIndex = (pop.selectedIndex - 1 + pop.filtered.length) % pop.filtered.length
                            cmdList.positionViewAtIndex(pop.selectedIndex, ListView.Contain)
                        }
                    }
                    Label {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Jump to folder or run command…")
                        color: theme.dim
                        font: parent.font
                    }
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: theme.line
            }
        }

        SmoothScroller { id: cmdScroller; view: cmdList }

        ListView {
            id: cmdList
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.margins: 6
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: pop.filtered
            currentIndex: pop.selectedIndex
            spacing: 2
            ScrollBar.vertical: DriftScrollBar {}

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => cmdScroller.wheel(event)
            }

            delegate: Rectangle {
                id: cmdRow
                required property int index
                required property var modelData
                readonly property bool picked: index === pop.selectedIndex
                width: ListView.view.width
                height: modelData.subtitle ? 40 : 32
                radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                color: picked ? theme.selected : (cmdHov.hovered ? theme.hover : "transparent")

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10
                    Glyph {
                        Layout.preferredWidth: 15
                        Layout.preferredHeight: 15
                        name: cmdRow.modelData.glyph || "command"
                        color: cmdRow.picked ? theme.accent : theme.dim
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            text: cmdRow.modelData.title
                            font.pixelSize: 13
                            font.weight: cmdRow.picked ? Font.DemiBold : Font.Normal
                            elide: Text.ElideRight
                        }
                        Label {
                            visible: !!cmdRow.modelData.subtitle
                            Layout.fillWidth: true
                            text: cmdRow.modelData.subtitle || ""
                            font.family: theme.monoFont
                            font.pixelSize: 10
                            color: theme.dim
                            elide: Text.ElideLeft
                        }
                    }
                    Label {
                        visible: !!cmdRow.modelData.shortcut
                        text: cmdRow.modelData.shortcut || ""
                        font.family: theme.monoFont
                        font.pixelSize: 11
                        color: theme.dim
                    }
                    Label {
                        visible: !cmdRow.modelData.shortcut && !!cmdRow.modelData.group
                        text: cmdRow.modelData.group || ""
                        font.pixelSize: 11
                        color: theme.dim
                    }
                }
                HoverHandler { id: cmdHov }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { pop.selectedIndex = cmdRow.index; pop.runSelected() }
                }
            }
        }
    }
}
