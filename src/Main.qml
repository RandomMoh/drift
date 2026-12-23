import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1120
    height: 720
    minimumWidth: 420
    minimumHeight: 320
    visible: true
    title: backend.inTrash ? qsTr("Trash") : (backend.activePath === "/" ? "/" : backend.activePath.split("/").pop())
    // The window is the frame; the files lie on a sheet inside it.
    color: theme.surface

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.surface
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property var folder: backend.activeModel
    readonly property bool compact: width < 760
    readonly property bool tight: width < 580
    readonly property bool canSplit: width >= 780
    readonly property bool canShowPreview: width >= 860
    property bool drawerOpen: false
    property bool filterExpanded: false
    property bool syncingFilter: false
    property string renamingPath: ""
    property var sidebarMenuTarget: ({})

    function syncFilterFromFolder() {
        if (filterField.text === win.folder.filter)
            return
        syncingFilter = true
        filterField.text = win.folder.filter
        syncingFilter = false
    }

    // Keys that act on files stay off while a text input, inline rename, or modal is active.
    readonly property bool typing: pathBar.editing || filterField.active || renamingPath !== ""
                                   || nameDialog.visible || batchRenameDialog.visible
                                   || propertiesDialog.visible || openWithDialog.visible
                                   || searchOverlay.visible || commandPalette.visible
                                   || conflictDialog.visible || deleteDialog.visible
                                   || emptyTrashDialog.visible || help.visible || quickLook.visible

    onCompactChanged: if (!compact) drawerOpen = false

    function focusFiles() {
        const pane = (backend.splitView && canSplit && backend.activePane === 1) ? secondPane.item as FilePane : firstPane
        if (pane)
            pane.focusView()
    }
    function toggleSidebar() {
        if (compact)
            drawerOpen = !drawerOpen
        else
            backend.sidebarVisible = !backend.sidebarVisible
    }
    function startRename() {
        const paths = folder.selectedPaths()
        if (paths.length > 1) {
            batchRenameDialog.show(paths)
            return
        }
        if (paths.length !== 1)
            return
        // The map has no line to type on.
        if (backend.viewMode === 2) {
            const name = paths[0].split("/").pop()
            nameDialog.mode = "rename"
            nameDialog.heading = qsTr("Rename")
            nameDialog.okText = qsTr("Rename")
            nameDialog.original = name
            nameDialog.initial = name
            nameDialog.isFolder = folder.singleSelectedIsDir
            nameDialog.target = paths[0]
            nameDialog.open()
            return
        }
        renamingPath = paths[0]
    }
    function startNewFolder() {
        nameDialog.mode = "folder"
        nameDialog.heading = qsTr("New folder")
        nameDialog.okText = qsTr("Create")
        nameDialog.original = ""
        nameDialog.initial = qsTr("New Folder")
        nameDialog.isFolder = true
        nameDialog.target = ""
        nameDialog.open()
    }
    function startNewFile() {
        nameDialog.mode = "file"
        nameDialog.heading = qsTr("New file")
        nameDialog.okText = qsTr("Create")
        nameDialog.original = ""
        nameDialog.initial = qsTr("untitled.txt")
        nameDialog.isFolder = false
        nameDialog.target = ""
        nameDialog.open()
    }
    function startPaste(into) {
        const target = into || ""
        const conflicts = backend.pasteConflicts(target)
        if (conflicts.length > 0) {
            conflictDialog.targetDir = target
            conflictDialog.conflictNames = conflicts
            conflictDialog.open()
        } else {
            backend.paste(target, 0)
        }
    }
    function removeSelected(permanent) {
        if (folder.selectedCount === 0)
            return
        if (permanent || backend.inTrash)
            deleteDialog.open()
        else
            backend.trashSelected()
    }
    function showProperties(customPath) {
        if (customPath) {
            propertiesDialog.show(backend.properties(customPath))
            return
        }
        const paths = folder.selectedPaths()
        propertiesDialog.show(backend.properties(paths.length === 1 ? paths[0] : backend.activePath))
    }
    function showOpenWith() {
        const paths = folder.selectedPaths()
        if (paths.length > 0)
            openWithDialog.show(paths)
    }
    function clearFilter() {
        filterField.text = ""
        filterExpanded = false
        focusFiles()
    }
    function openFilter() {
        filterExpanded = true
        filterField.focusInput()
    }
    function popupAt(menu, mx, my) {
        const menuW = menu.width
        const menuH = Math.min(menu.calcHeight(), win.height - 16)
        const px = Math.max(8, Math.min(mx, win.width - menuW - 8))
        const py = Math.max(8, Math.min(my, win.height - menuH - 8))
        menu.popup(px, py)
    }
    function showMenu(row, mx, my) {
        popupAt(row >= 0 ? fileMenu : folderMenu, mx, my)
    }
    function showSidebarMenu(info, mx, my) {
        sidebarMenuTarget = info || ({})
        popupAt(sidebarMenu, mx, my)
    }
    function runPaletteAction(id, payload) {
        switch (id) {
        case "goTo": backend.goTo(payload); break
        case "newTab": backend.newTab(); break
        case "viewList": backend.viewMode = 0; break
        case "viewIcons": backend.viewMode = 1; break
        case "viewMap": backend.viewMode = 2; break
        case "quickLook": quickLook.openLook(); break
        case "toggleSplit": backend.splitView = !backend.splitView; break
        case "togglePreview": backend.previewVisible = !backend.previewVisible; break
        case "toggleSidebar": win.toggleSidebar(); break
        case "recursiveSearch": searchOverlay.openSearch(); break
        case "newFolder": win.startNewFolder(); break
        case "newFile": win.startNewFile(); break
        case "openTerminal": backend.openTerminal(); break
        case "toggleHidden": folder.showHidden = !folder.showHidden; break
        case "shelve": backend.shelveSelected(); break
        case "toggleBookmark": backend.toggleBookmark(); break
        case "undo": backend.undoLastAction(); break
        case "redo": backend.redoLastAction(); break
        case "help": help.open(); break
        }
    }

    // Navigation & app shortcuts
    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "F1"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Ctrl+?"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Ctrl+K"; onActivated: commandPalette.opened ? commandPalette.close() : commandPalette.openPalette() }
    Shortcut { sequence: "Ctrl+Shift+F"; onActivated: searchOverlay.openSearch() }
    Shortcut { sequence: "F3"; onActivated: backend.splitView = !backend.splitView }
    Shortcut { sequence: "Ctrl+\\"; onActivated: backend.splitView = !backend.splitView }
    Shortcut { sequence: "Alt+Left"; onActivated: backend.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Up"; onActivated: backend.up() }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.up() }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.startEditing() }
    Shortcut { sequence: "Ctrl+F"; onActivated: win.openFilter() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+R"; onActivated: backend.refresh() }
    Shortcut { sequence: "F6"; enabled: !win.typing && backend.splitView; onActivated: backend.moveToOtherPane() }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "Ctrl+3"; onActivated: backend.viewMode = 2 }
    // A space inside a name being typed belongs to the name.
    Shortcut { sequence: "Space"; enabled: !win.typing && !win.folder.typingName; onActivated: quickLook.openLook() }
    Shortcut { sequence: "Ctrl+B"; onActivated: win.toggleSidebar() }
    Shortcut { sequence: "Ctrl+I"; onActivated: backend.previewVisible = !backend.previewVisible }
    Shortcut { sequence: "Ctrl+T"; onActivated: backend.newTab() }
    Shortcut { sequence: "Ctrl+W"; onActivated: if (backend.tabCount > 1) backend.closeTab() }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: backend.nextTab() }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: backend.prevTab() }
    Shortcut { sequence: "Ctrl+D"; enabled: !win.typing; onActivated: backend.toggleBookmark() }
    Shortcut { sequence: "Ctrl++"; enabled: backend.viewMode === 1; onActivated: backend.gridSize = backend.gridSize + 16 }
    Shortcut { sequence: "Ctrl+="; enabled: backend.viewMode === 1; onActivated: backend.gridSize = backend.gridSize + 16 }
    Shortcut { sequence: "Ctrl+-"; enabled: backend.viewMode === 1; onActivated: backend.gridSize = backend.gridSize - 16 }
    Shortcut { sequence: "Ctrl+0"; enabled: backend.viewMode === 1; onActivated: backend.gridSize = 112 }

    // File action shortcuts
    Shortcut { sequence: "Ctrl+Z"; enabled: !win.typing && backend.canUndo; onActivated: backend.undoLastAction() }
    Shortcut { sequence: "Ctrl+Shift+Z"; enabled: !win.typing && backend.canRedo; onActivated: backend.redoLastAction() }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: folder.showHidden = !folder.showHidden }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: win.startNewFolder() }
    Shortcut { sequence: "Ctrl+Alt+N"; enabled: !win.typing; onActivated: win.startNewFile() }
    Shortcut { sequence: "F4"; enabled: !win.typing; onActivated: backend.openTerminal() }
    Shortcut { sequence: "Ctrl+A"; enabled: !win.typing; onActivated: folder.selectAll() }
    Shortcut { sequence: "Ctrl+C"; enabled: !win.typing; onActivated: backend.copySelected() }
    Shortcut { sequence: "Ctrl+X"; enabled: !win.typing; onActivated: backend.cutSelected() }
    Shortcut { sequence: "Ctrl+V"; enabled: !win.typing; onActivated: win.startPaste("") }
    Shortcut { sequence: "Ctrl+Shift+C"; enabled: !win.typing; onActivated: backend.copyPath() }
    Shortcut { sequence: "Ctrl+S"; enabled: !win.typing && !backend.inTrash; onActivated: backend.shelveSelected() }
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: !win.typing; onActivated: backend.duplicateSelected() }
    Shortcut { sequence: "Alt+Return"; enabled: !win.typing; onActivated: win.showProperties("") }
    Shortcut { sequence: "F2"; enabled: !win.typing; onActivated: win.startRename() }
    Shortcut { sequence: "Delete"; enabled: !win.typing; onActivated: win.removeSelected(false) }
    Shortcut { sequence: "Shift+Delete"; enabled: !win.typing; onActivated: win.removeSelected(true) }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: { if (win.drawerOpen) win.drawerOpen = false; else folder.clearSelection() } }

    Connections {
        target: backend
        function onPathChanged() {
            win.renamingPath = ""
            win.syncFilterFromFolder()
            win.focusFiles()
        }
        function onActivePaneChanged() { win.syncFilterFromFolder() }
    }

    Item {
        id: frame
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Mouse thumb buttons navigate back/forward anywhere in the window.
        TapHandler { acceptedButtons: Qt.BackButton; onTapped: backend.back() }
        TapHandler { acceptedButtons: Qt.ForwardButton; onTapped: backend.forward() }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Toolbar
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 52
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                spacing: 0

                IconButton {
                    glyph: "sidebar"
                    tip: win.compact || !backend.sidebarVisible ? qsTr("Show the sidebar") : qsTr("Hide the sidebar")
                    onClicked: win.toggleSidebar()
                }
                IconButton { Layout.leftMargin: 8; glyph: "back"; tip: qsTr("Back"); enabled: backend.canGoBack; onClicked: backend.back() }
                IconButton { glyph: "forward"; tip: qsTr("Forward"); enabled: backend.canGoForward; onClicked: backend.forward() }
                IconButton { glyph: "up"; tip: qsTr("Up one folder"); enabled: backend.canGoUp; onClicked: backend.up() }

                PathBar {
                    id: pathBar
                    objectName: "pathBar"
                    Layout.fillWidth: true
                    Layout.minimumWidth: 110
                    Layout.preferredHeight: 32
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    onFinished: win.focusFiles()
                }

                IconButton {
                    visible: !filterField.visible
                    glyph: "search"
                    tip: qsTr("Filter")
                    onClicked: win.openFilter()
                }
                DriftField {
                    id: filterField
                    inputName: "filterField"
                    visible: !win.tight || win.filterExpanded || text !== "" || active
                    Layout.preferredWidth: win.tight ? Math.min(180, Math.max(120, win.width * 0.34)) : 184
                    glyph: "search"
                    hint: qsTr("Filter")
                    clearable: true
                    onEdited: if (!win.syncingFilter) win.folder.filter = text
                    onActiveChanged: if (!active && text === "") win.filterExpanded = false
                    onEscaped: win.clearFilter()
                    onAccepted: win.focusFiles()
                    onMoved: by => { if (by > 0) win.focusFiles() }
                }
                SegmentedSwitch {
                    Layout.leftMargin: 8
                    Layout.rightMargin: 8
                    current: backend.viewMode
                    choices: [
                        { glyph: "list", tip: qsTr("List") },
                        { glyph: "grid", tip: qsTr("Icons") },
                        { glyph: "map", tip: qsTr("Space map") }
                    ]
                    onPicked: index => backend.viewMode = index
                }
                IconButton {
                    visible: win.canSplit
                    glyph: "split"
                    tip: qsTr("Split view")
                    active: backend.splitView
                    onClicked: backend.splitView = !backend.splitView
                }
                IconButton {
                    visible: win.canShowPreview
                    glyph: "preview"
                    tip: qsTr("Inspector")
                    active: backend.previewVisible
                    onClicked: backend.previewVisible = !backend.previewVisible
                }
                IconButton {
                    id: moreBtn
                    glyph: "more"
                    tip: qsTr("More")
                    onClicked: mainMenu.popup(moreBtn, moreBtn.width - mainMenu.width, moreBtn.height + 4)
                }
            }

            // Sidebar, sheets and inspector
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    PlacesPane {
                        visible: !win.compact && backend.sidebarVisible
                        Layout.preferredWidth: visible ? Math.min(backend.sidebarWidth, Math.floor(win.width * 0.32)) : 0
                        Layout.fillHeight: true
                        onItemMenuRequested: (info, mx, my) => win.showSidebarMenu(info, mx, my)
                    }

                    // The gap beside the sheet resizes the sidebar.
                    Item {
                        Layout.preferredWidth: 8
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.centerIn: parent
                            width: 2
                            height: 40
                            radius: 1
                            color: splitArea.pressed ? theme.accent : theme.faint
                            opacity: splitArea.containsMouse || splitArea.pressed ? 1 : 0
                            Behavior on opacity { NumberAnimation { duration: 120 } }
                        }
                        MouseArea {
                            id: splitArea
                            anchors.fill: parent
                            enabled: !win.compact && backend.sidebarVisible
                            hoverEnabled: true
                            cursorShape: enabled ? Qt.SplitHCursor : Qt.ArrowCursor
                            property real startX: 0
                            property int startW: 0
                            onPressed: mouse => {
                                startX = mapToItem(win.contentItem, mouse.x, 0).x
                                startW = backend.sidebarWidth
                            }
                            onPositionChanged: mouse => {
                                if (!pressed)
                                    return
                                const curX = mapToItem(win.contentItem, mouse.x, 0).x
                                backend.sidebarWidth = Math.round(startW + (curX - startX) * (win.rightToLeft ? -1 : 1))
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // What can be done in the trash
                        RowLayout {
                            visible: backend.inTrash
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.preferredHeight: 40
                            Layout.bottomMargin: 4
                            spacing: 8
                            Label {
                                Layout.fillWidth: true
                                text: qsTr("Deleted files stay here until you empty the trash")
                                horizontalAlignment: Text.AlignLeft
                                font.pixelSize: 13
                                color: theme.dim
                                elide: Text.ElideRight
                            }
                            DriftButton {
                                text: qsTr("Restore")
                                enabled: win.folder.selectedCount > 0
                                onClicked: backend.restoreSelected()
                            }
                            DriftButton {
                                text: qsTr("Empty trash")
                                tone: "danger"
                                enabled: win.folder.totalCount > 0
                                onClicked: emptyTrashDialog.open()
                            }
                        }

                        TabStrip {
                            visible: backend.tabCount > 1
                            z: 1
                            Layout.fillWidth: true
                            Layout.leftMargin: theme.panelRadius
                            // The front tab lies over the sheet's top edge.
                            Layout.bottomMargin: -1
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 8

                            FilePane {
                                id: firstPane
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                split: secondPane.active
                                renamingPath: win.renamingPath
                                onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                onNewFolderWanted: { backend.activePane = 0; win.startNewFolder() }
                                onFilterCleared: { backend.activePane = 0; win.clearFilter() }
                            }
                            Loader {
                                id: secondPane
                                active: backend.splitView && win.canSplit
                                visible: active
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.preferredWidth: 1
                                sourceComponent: FilePane {
                                    paneIndex: 1
                                    split: true
                                    folder: backend.secondaryModel
                                    panePath: backend.secondaryPath
                                    renamingPath: win.renamingPath
                                    onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                    onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                    onNewFolderWanted: { backend.activePane = 1; win.startNewFolder() }
                                    onFilterCleared: { backend.activePane = 1; win.clearFilter() }
                                    onCloseWanted: backend.splitView = false
                                }
                            }
                        }
                    }

                    PreviewPane {
                        visible: win.canShowPreview && backend.previewVisible
                        Layout.preferredWidth: visible ? Math.min(280, Math.floor(win.width * 0.28)) : 0
                        Layout.fillHeight: true
                        onOpenWithRequested: paths => openWithDialog.show(paths)
                    }
                    Item { Layout.preferredWidth: 8; visible: !(win.canShowPreview && backend.previewVisible) }
                }

                // On a narrow window the sidebar slides over the files.
                Rectangle {
                    opacity: win.compact && win.drawerOpen ? 1 : 0
                    visible: opacity > 0
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, theme.light ? 0.24 : 0.5)
                    z: 20
                    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    MouseArea {
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: win.drawerOpen = false
                    }
                }
                Rectangle {
                    id: drawer
                    visible: win.compact && slide.x !== away
                    readonly property real away: win.rightToLeft ? width : -width
                    width: Math.min(256, Math.max(200, Math.floor(win.width * 0.65)))
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    anchors.left: parent.left
                    z: 21
                    color: theme.surface
                    transform: Translate {
                        id: slide
                        x: win.drawerOpen ? 0 : drawer.away
                        Behavior on x { enabled: win.compact; NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease } }
                    }
                    PlacesPane {
                        anchors.fill: parent
                        onNavigated: win.drawerOpen = false
                        onItemMenuRequested: (info, mx, my) => win.showSidebarMenu(info, mx, my)
                    }
                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: theme.line
                    }
                }
            }

            // Slides up once something is on it.
            Item {
                id: shelfRoom
                readonly property bool open: backend.shelf.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: open ? 56 : 0
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                visible: open
                Shelf {
                    id: shelf
                    anchors.left: parent.left
                    anchors.right: parent.right
                    y: 8
                }
                onOpenChanged: if (open) rise.restart()
                ParallelAnimation {
                    id: rise
                    NumberAnimation { target: shelf; property: "y"; from: 24; to: 8; duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
                    NumberAnimation { target: shelf; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
                }
            }

            // Status bar
            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                Layout.leftMargin: 16
                Layout.rightMargin: 16
                spacing: 16

                Label {
                    objectName: "status"
                    Layout.fillWidth: !branchTag.visible
                    Layout.maximumWidth: implicitWidth + 1
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    color: win.folder.selectedCount > 0 ? theme.foreground : theme.dim
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignLeft
                    text: win.folder.selectedCount > 0
                          ? (win.folder.selectedBytes > 0
                             ? qsTr("%Ln selected", "", win.folder.selectedCount) + " · " + backend.formatSize(win.folder.selectedBytes)
                             : qsTr("%Ln selected", "", win.folder.selectedCount))
                          : (win.folder.filter !== ""
                             ? qsTr("%1 of %2 items").arg(win.folder.count).arg(win.folder.totalCount)
                             : qsTr("%Ln items", "", win.folder.count))
                }
                Row {
                    id: branchTag
                    visible: win.folder.branch !== "" && win.width >= 640
                    spacing: 4
                    Glyph {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 14
                        height: 14
                        name: "branch"
                        color: theme.dim
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, 200)
                        text: win.folder.branch
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 12
                        color: theme.dim
                        elide: Text.ElideMiddle
                    }
                }
                Item { Layout.fillWidth: true }

                // Shows up only when something takes a while.
                Spinner {
                    objectName: "progress"
                    readonly property bool working: (backend.busy && backend.jobCount === 0) || win.folder.loading
                    running: false
                    implicitWidth: 14
                    implicitHeight: 14
                    onWorkingChanged: {
                        running = false
                        if (working) delay.restart(); else delay.stop()
                    }
                    Timer { id: delay; interval: 220; onTriggered: parent.running = parent.working }
                }

                // A transfer under way; pressing it shows every one of them.
                AbstractButton {
                    id: jobsButton
                    visible: backend.jobCount > 0
                    Layout.preferredHeight: 24
                    leftPadding: 8
                    rightPadding: 8
                    hoverEnabled: true
                    Accessible.name: qsTr("Transfers")
                    background: Rectangle {
                        radius: theme.smallRadius
                        color: jobsButton.hovered || jobsPopup.visible ? theme.hover : "transparent"
                    }
                    contentItem: Row {
                        spacing: 8
                        LevelBar {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 96
                            value: backend.totalProgress
                            lively: true
                        }
                        Label {
                            anchors.verticalCenter: parent.verticalCenter
                            font.pixelSize: 12
                            font.features: ({ "tnum": 1 })
                            text: backend.totalProgress >= 0
                                  ? qsTr("%1%").arg(Math.round(backend.totalProgress * 100))
                                  : qsTr("%Ln active", "", backend.jobCount)
                        }
                    }
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: jobsPopup.opened ? jobsPopup.close() : jobsPopup.open()
                }

                DriftSlider {
                    visible: backend.viewMode === 1 && win.width >= 520
                    from: 84
                    to: 180
                    stepSize: 8
                    value: backend.gridSize
                    onMoved: backend.gridSize = Math.round(value)
                    Accessible.name: qsTr("Icon size")
                }
                Row {
                    visible: backend.freeBytes >= 0 && win.width >= 440
                    spacing: 8
                    LevelBar {
                        anchors.verticalCenter: parent.verticalCenter
                        width: 48
                        value: Math.max(0, backend.diskUsed)
                        color: backend.diskUsed > 0.9 ? theme.colors.red : theme.dim
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: theme.dim
                        text: qsTr("%1 free").arg(backend.formatSize(backend.freeBytes))
                    }
                }
            }
        }

        Toast {
            objectName: "toast"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 48
            room: parent.width - 32
        }
    }

    JobsPopup {
        id: jobsPopup
        objectName: "jobsPopup"
        x: win.rightToLeft ? 8 : Math.max(8, win.width - width - 8)
        y: Math.max(8, win.height - height - 40)
        width: Math.min(360, win.width - 16)
    }

    // Right click on a file or selection
    DriftMenu {
        id: fileMenu
        objectName: "fileMenu"
        readonly property int picked: win.folder.selectedCount
        readonly property bool single: picked === 1
        readonly property string firstPath: win.folder.firstSelectedPath
        readonly property bool singleFolder: win.folder.singleSelectedIsDir
        readonly property bool singleArchive: win.folder.singleSelectedIsArchive
        readonly property bool pinned: backend.bookmarks.length >= 0 && firstPath !== "" && backend.isBookmarked(firstPath)

        DriftMenuItem { glyph: "external"; text: qsTr("Open"); shortcutText: "↵"; onTriggered: backend.openSelected() }
        DriftMenuItem { glyph: "eye"; text: qsTr("Quick look"); shortcutText: qsTr("Space"); visible: fileMenu.single; onTriggered: quickLook.openLook() }
        DriftMenuItem {
            glyph: "tab"
            text: qsTr("Open in new tab")
            visible: fileMenu.singleFolder
            onTriggered: backend.newTab(fileMenu.firstPath)
        }
        DriftMenuItem {
            glyph: "split"
            text: qsTr("Open in other pane")
            visible: fileMenu.singleFolder && win.canSplit
            onTriggered: backend.openInOtherPane(fileMenu.firstPath)
        }
        DriftMenuItem {
            glyph: "external"
            text: qsTr("Open in new window")
            visible: fileMenu.singleFolder
            onTriggered: backend.openInNewWindow(fileMenu.firstPath)
        }
        DriftMenuItem {
            glyph: "bookmark"
            text: fileMenu.pinned ? qsTr("Unpin from Places") : qsTr("Pin to Places")
            visible: fileMenu.singleFolder && !backend.inTrash
            onTriggered: backend.toggleBookmark(fileMenu.firstPath)
        }
        DriftMenuItem {
            glyph: "more"
            text: qsTr("Open with…")
            visible: !fileMenu.singleFolder
            onTriggered: win.showOpenWith()
        }
        DriftMenuSeparator {}
        DriftMenuItem {
            glyph: "restore"
            text: qsTr("Restore")
            visible: backend.inTrash
            onTriggered: backend.restoreSelected()
        }
        DriftMenuItem { glyph: "cut"; text: qsTr("Cut"); shortcutText: "Ctrl+X"; visible: !backend.inTrash; onTriggered: backend.cutSelected() }
        DriftMenuItem { glyph: "copy"; text: qsTr("Copy"); shortcutText: "Ctrl+C"; onTriggered: backend.copySelected() }
        DriftMenuItem {
            glyph: "split"
            text: qsTr("Copy to other pane")
            visible: backend.splitView && win.canSplit && !backend.inTrash
            onTriggered: backend.copyToOtherPane()
        }
        DriftMenuItem {
            glyph: "split"
            text: qsTr("Move to other pane")
            shortcutText: "F6"
            visible: backend.splitView && win.canSplit && !backend.inTrash
            onTriggered: backend.moveToOtherPane()
        }
        DriftMenuItem {
            glyph: "copy"
            text: qsTr("Duplicate")
            shortcutText: "Ctrl+⇧D"
            visible: !backend.inTrash
            onTriggered: backend.duplicateSelected()
        }
        DriftMenuItem {
            glyph: "paste"
            text: qsTr("Paste into folder")
            visible: fileMenu.singleFolder && !backend.inTrash
            enabled: backend.clipboardHasFiles
            onTriggered: win.startPaste(fileMenu.firstPath)
        }
        DriftMenuItem { glyph: "link"; text: qsTr("Copy path"); shortcutText: "Ctrl+⇧C"; onTriggered: backend.copyPath() }
        DriftMenuItem { glyph: "shelf"; text: qsTr("Put on the shelf"); shortcutText: "Ctrl+S"; visible: !backend.inTrash; onTriggered: backend.shelveSelected() }
        DriftMenuSeparator { visible: !backend.inTrash }
        MarkRow { visible: !backend.inTrash; current: win.folder.selectedMark; onPicked: color => backend.markSelected(color) }
        DriftMenuSeparator {}
        DriftMenuItem {
            glyph: "archive"
            text: qsTr("Extract here")
            visible: fileMenu.singleArchive && !backend.inTrash
            onTriggered: backend.extractArchive(fileMenu.firstPath)
        }
        DriftMenuItem {
            glyph: "archive"
            text: qsTr("Compress…")
            visible: !backend.inTrash
            onTriggered: backend.compressSelected()
        }
        DriftMenuItem {
            glyph: "rename"
            text: fileMenu.picked > 1 ? qsTr("Rename together…") : qsTr("Rename")
            shortcutText: "F2"
            visible: !backend.inTrash
            onTriggered: win.startRename()
        }
        DriftMenuItem {
            glyph: "trash"
            danger: true
            text: backend.inTrash ? qsTr("Delete for good…") : qsTr("Move to trash")
            shortcutText: backend.inTrash ? "⇧Del" : "Del"
            onTriggered: win.removeSelected(false)
        }
        DriftMenuSeparator {}
        DriftMenuItem { glyph: "info"; text: qsTr("Properties"); shortcutText: "Alt+↵"; enabled: fileMenu.single; onTriggered: win.showProperties("") }
    }

    // Right click on empty folder space
    DriftMenu {
        id: folderMenu
        objectName: "folderMenu"
        readonly property bool pinned: backend.bookmarks.length >= 0 && backend.isBookmarked(backend.activePath)

        DriftMenuItem { glyph: "newFolder"; text: qsTr("New folder…"); shortcutText: "Ctrl+⇧N"; visible: !backend.inTrash; onTriggered: win.startNewFolder() }
        DriftMenuItem { glyph: "newFile"; text: qsTr("New file…"); shortcutText: "Ctrl+Alt+N"; visible: !backend.inTrash; onTriggered: win.startNewFile() }
        DriftMenuItem { glyph: "paste"; text: qsTr("Paste"); shortcutText: "Ctrl+V"; visible: !backend.inTrash; enabled: backend.clipboardHasFiles; onTriggered: win.startPaste("") }
        DriftMenuSeparator { visible: !backend.inTrash }
        DriftMenuItem {
            glyph: "bookmark"
            text: folderMenu.pinned ? qsTr("Unpin from Places") : qsTr("Pin to Places")
            shortcutText: "Ctrl+D"
            visible: !backend.inTrash
            onTriggered: backend.toggleBookmark()
        }
        DriftMenuItem { glyph: "terminal"; text: qsTr("Open terminal here"); shortcutText: "F4"; onTriggered: backend.openTerminal() }
        DriftMenuItem { glyph: "link"; text: qsTr("Copy path"); shortcutText: "Ctrl+⇧C"; onTriggered: backend.copyPath(backend.activePath) }
        DriftMenuItem {
            text: qsTr("Show hidden files")
            shortcutText: "Ctrl+H"
            checkable: true
            checked: win.folder.showHidden
            onTriggered: win.folder.showHidden = checked
        }
        DriftMenuItem { glyph: "trash"; danger: true; text: qsTr("Empty trash…"); visible: backend.inTrash; onTriggered: emptyTrashDialog.open() }
        DriftMenuSeparator {}
        DriftMenuItem { glyph: "refresh"; text: qsTr("Refresh"); shortcutText: "F5"; onTriggered: backend.refresh() }
        DriftMenuItem { glyph: "info"; text: qsTr("Properties"); shortcutText: "Alt+↵"; onTriggered: win.showProperties("") }
    }

    // Right click on a sidebar Place, Bookmark, Drive, or Network mount
    DriftMenu {
        id: sidebarMenu
        objectName: "sidebarMenu"
        readonly property var t: win.sidebarMenuTarget
        readonly property bool hasPath: !!t.path && t.path !== ""

        DriftMenuItem {
            glyph: "external"
            text: sidebarMenu.t.kind === "drive" && !sidebarMenu.t.mounted ? qsTr("Mount") : qsTr("Open")
            onTriggered: {
                if (sidebarMenu.t.kind === "drive")
                    backend.drives.open(sidebarMenu.t.row)
                else if (sidebarMenu.hasPath)
                    backend.goTo(sidebarMenu.t.path)
            }
        }
        DriftMenuItem {
            glyph: "tab"
            text: qsTr("Open in new tab")
            visible: sidebarMenu.hasPath
            onTriggered: backend.newTab(sidebarMenu.t.path)
        }
        DriftMenuItem {
            glyph: "split"
            text: qsTr("Open in other pane")
            visible: sidebarMenu.hasPath && win.canSplit
            onTriggered: backend.openInOtherPane(sidebarMenu.t.path)
        }
        DriftMenuItem {
            glyph: "external"
            text: qsTr("Open in new window")
            visible: sidebarMenu.hasPath
            onTriggered: backend.openInNewWindow(sidebarMenu.t.path)
        }
        DriftMenuSeparator { visible: sidebarMenu.hasPath || (sidebarMenu.t.kind === "drive" && !!sidebarMenu.t.mounted) }
        DriftMenuItem {
            glyph: "eject"
            text: qsTr("Unmount")
            visible: (sidebarMenu.t.kind === "drive" && !!sidebarMenu.t.mounted) || sidebarMenu.t.kind === "network"
            onTriggered: {
                if (sidebarMenu.t.kind === "drive")
                    backend.drives.unmount(sidebarMenu.t.row)
                else
                    backend.drives.unmountNetwork(sidebarMenu.t.path)
            }
        }
        DriftMenuItem {
            glyph: "close"
            text: qsTr("Unpin from Places")
            visible: sidebarMenu.t.kind === "bookmark"
            onTriggered: backend.removeBookmark(sidebarMenu.t.path)
        }
        DriftMenuItem {
            glyph: "trash"
            danger: true
            text: qsTr("Empty trash…")
            visible: !!sidebarMenu.t.isTrash
            onTriggered: emptyTrashDialog.open()
        }
        DriftMenuItem {
            glyph: "link"
            text: qsTr("Copy path")
            visible: sidebarMenu.hasPath
            onTriggered: backend.copyPath(sidebarMenu.t.path)
        }
        DriftMenuItem {
            glyph: "info"
            text: qsTr("Properties")
            visible: sidebarMenu.hasPath
            onTriggered: win.showProperties(sidebarMenu.t.path)
        }
    }

    // Toolbar overflow menu
    DriftMenu {
        id: mainMenu
        objectName: "mainMenu"
        DriftMenuItem { glyph: "command"; text: qsTr("Command palette"); shortcutText: "Ctrl+K"; onTriggered: commandPalette.openPalette() }
        DriftMenuItem { glyph: "search"; text: qsTr("Search subfolders"); shortcutText: "Ctrl+⇧F"; onTriggered: searchOverlay.openSearch() }
        DriftMenuSeparator {}
        DriftMenuItem { glyph: "tab"; text: qsTr("New tab"); shortcutText: "Ctrl+T"; onTriggered: backend.newTab() }
        DriftMenuItem { glyph: "newFolder"; text: qsTr("New folder…"); shortcutText: "Ctrl+⇧N"; enabled: !backend.inTrash; onTriggered: win.startNewFolder() }
        DriftMenuItem { glyph: "newFile"; text: qsTr("New file…"); shortcutText: "Ctrl+Alt+N"; enabled: !backend.inTrash; onTriggered: win.startNewFile() }
        DriftMenuSeparator {}
        DriftMenuItem { glyph: "undo"; text: qsTr("Undo"); shortcutText: "Ctrl+Z"; enabled: backend.canUndo; onTriggered: backend.undoLastAction() }
        DriftMenuItem { glyph: "redo"; text: qsTr("Redo"); shortcutText: "Ctrl+⇧Z"; enabled: backend.canRedo; onTriggered: backend.redoLastAction() }
        DriftMenuSeparator {}
        DriftMenuItem {
            text: qsTr("Show hidden files")
            shortcutText: "Ctrl+H"
            checkable: true
            checked: win.folder.showHidden
            onTriggered: win.folder.showHidden = checked
        }
        DriftMenuItem {
            text: qsTr("Split view")
            shortcutText: "F3"
            checkable: true
            checked: backend.splitView
            onTriggered: backend.splitView = checked
        }
        DriftMenuItem {
            text: qsTr("Show inspector")
            shortcutText: "Ctrl+I"
            checkable: true
            checked: backend.previewVisible
            onTriggered: backend.previewVisible = checked
        }
        DriftMenuItem {
            text: qsTr("Restore tabs on startup")
            checkable: true
            checked: backend.restoreSession
            onTriggered: backend.restoreSession = checked
        }
        DriftMenuItem { glyph: "terminal"; text: qsTr("Open terminal here"); shortcutText: "F4"; onTriggered: backend.openTerminal() }
        DriftMenuItem { glyph: "refresh"; text: qsTr("Refresh"); shortcutText: "F5"; onTriggered: backend.refresh() }
        DriftMenuSeparator {}
        DriftMenuItem { glyph: "keyboard"; text: qsTr("Keyboard shortcuts"); shortcutText: "F1"; onTriggered: help.open() }
        DriftMenuItem { glyph: "quit"; text: qsTr("Quit"); shortcutText: "Ctrl+Q"; onTriggered: Qt.quit() }
    }

    NameDialog {
        id: nameDialog
        property string mode: "folder"
        property string target
        onSubmitted: name => {
            if (mode === "rename" && target !== "")
                backend.rename(target, name)
            else if (mode === "file")
                backend.newFile(name)
            else
                backend.newFolder(name)
        }
        onClosed: win.focusFiles()
    }

    BatchRenameDialog {
        id: batchRenameDialog
        onClosed: win.focusFiles()
    }

    PropertiesDialog {
        id: propertiesDialog
        onClosed: win.focusFiles()
    }

    OpenWithDialog {
        id: openWithDialog
        onClosed: win.focusFiles()
    }

    SearchOverlay {
        id: searchOverlay
        onClosed: win.focusFiles()
    }

    CommandPalette {
        id: commandPalette
        onActionTriggered: (id, payload) => win.runPaletteAction(id, payload)
        onClosed: win.focusFiles()
    }

    // Some of what is being pasted is already here.
    DriftDialog {
        id: conflictDialog
        objectName: "conflictDialog"
        property string targetDir: ""
        property var conflictNames: []
        function go(policy) {
            backend.paste(targetDir, policy)
            accept()
        }
        wide: 460
        title: conflictNames.length === 1 ? qsTr("%1 is already here").arg(conflictNames[0])
                                          : qsTr("%Ln items are already here", "", conflictNames.length)
        subtitle: qsTr("Keeping both gives the new one another name.")
        onClosed: win.focusFiles()
        actions: [
            DriftButton { text: qsTr("Skip"); onClicked: conflictDialog.go(2) },
            DriftButton { text: qsTr("Replace"); tone: "danger"; onClicked: conflictDialog.go(1) },
            DriftButton { text: qsTr("Keep both"); tone: "primary"; onClicked: conflictDialog.go(0) }
        ]
    }

    DriftDialog {
        id: deleteDialog
        objectName: "deleteDialog"
        title: qsTr("Delete %Ln items for good?", "", win.folder.selectedCount)
        subtitle: qsTr("They won't go to the trash, and this can't be undone.")
        onAccepted: backend.deleteSelected()
        onClosed: win.focusFiles()
        actions: [
            DriftButton { text: qsTr("Cancel"); onClicked: deleteDialog.reject() },
            DriftButton { text: qsTr("Delete"); tone: "danger"; onClicked: deleteDialog.accept() }
        ]
    }

    DriftDialog {
        id: emptyTrashDialog
        objectName: "emptyTrashDialog"
        title: qsTr("Empty the trash?")
        subtitle: qsTr("Everything in it is deleted for good.")
        onAccepted: backend.emptyTrash()
        onClosed: win.focusFiles()
        actions: [
            DriftButton { text: qsTr("Cancel"); onClicked: emptyTrashDialog.reject() },
            DriftButton { text: qsTr("Empty trash"); tone: "danger"; onClicked: emptyTrashDialog.accept() }
        ]
    }

    QuickLook {
        id: quickLook
        folder: win.folder
        onClosed: win.focusFiles()
    }

    HelpSheet {
        id: help
        objectName: "help"
        onClosed: win.focusFiles()
    }
}
