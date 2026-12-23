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
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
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
    readonly property bool typing: pathBar.editing || filterField.activeFocus || renamingPath !== ""
                                   || nameDialog.visible || batchRenameDialog.visible
                                   || propertiesDialog.visible || openWithDialog.visible
                                   || searchOverlay.visible || commandPalette.visible
                                   || conflictDialog.visible || deleteDialog.visible
                                   || emptyTrashDialog.visible || help.visible

    onCompactChanged: if (!compact) drawerOpen = false

    function focusFiles() {
        const loader = (backend.splitView && canSplit && backend.activePane === 1) ? secondaryViewLoader : viewLoader
        if (loader.item)
            (loader.item as Item).forceActiveFocus()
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
        if (paths.length === 1)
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
    function openFilter() {
        filterExpanded = true
        filterField.forceActiveFocus()
        filterField.selectAll()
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
        case "toggleSplit": backend.splitView = !backend.splitView; break
        case "togglePreview": backend.previewVisible = !backend.previewVisible; break
        case "toggleSidebar": win.toggleSidebar(); break
        case "recursiveSearch": searchOverlay.openSearch(); break
        case "newFolder": win.startNewFolder(); break
        case "newFile": win.startNewFile(); break
        case "openTerminal": backend.openTerminal(); break
        case "toggleHidden": folder.showHidden = !folder.showHidden; break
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
    Shortcut { sequence: "Ctrl+Shift+D"; enabled: !win.typing; onActivated: backend.duplicateSelected() }
    Shortcut { sequence: "Alt+Return"; enabled: !win.typing; onActivated: win.showProperties("") }
    Shortcut { sequence: "F2"; enabled: !win.typing; onActivated: win.startRename() }
    Shortcut { sequence: "Delete"; enabled: !win.typing; onActivated: win.removeSelected(false) }
    Shortcut { sequence: "Shift+Delete"; enabled: !win.typing; onActivated: win.removeSelected(true) }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: { if (win.drawerOpen) win.drawerOpen = false; else folder.clearSelection() } }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        // Mouse thumb buttons navigate back/forward anywhere in the window.
        TapHandler {
            acceptedButtons: Qt.BackButton
            onTapped: backend.back()
        }
        TapHandler {
            acceptedButtons: Qt.ForwardButton
            onTapped: backend.forward()
        }

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // Top toolbar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 48
                color: theme.background

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 4

                    IconButton {
                        glyph: "sidebar"
                        tip: qsTr("Toggle sidebar")
                        active: win.compact ? win.drawerOpen : backend.sidebarVisible
                        onClicked: win.toggleSidebar()
                    }
                    IconButton { glyph: "back"; tip: qsTr("Back"); enabled: backend.canGoBack; onClicked: backend.back() }
                    IconButton { glyph: "forward"; tip: qsTr("Forward"); enabled: backend.canGoForward; onClicked: backend.forward() }
                    IconButton { glyph: "up"; tip: qsTr("Up one folder"); enabled: backend.canGoUp; onClicked: backend.up() }

                    PathBar {
                        id: pathBar
                        objectName: "pathBar"
                        Layout.fillWidth: true
                        Layout.minimumWidth: 110
                        Layout.preferredHeight: 32
                        Layout.leftMargin: 4
                        onFinished: win.focusFiles()
                    }

                    // Collapsible filter button on narrow windows
                    IconButton {
                        visible: win.tight && !win.filterExpanded && filterField.text === ""
                        glyph: "search"
                        tip: qsTr("Filter")
                        onClicked: win.openFilter()
                    }

                    // Filter input box
                    Rectangle {
                        id: filterBox
                        readonly property bool openBox: !win.tight || win.filterExpanded || filterField.text !== "" || filterField.activeFocus
                        visible: openBox
                        Layout.preferredWidth: win.tight ? Math.min(180, Math.max(110, win.width * 0.34))
                                                         : (filterField.activeFocus || filterField.text !== "" ? 210 : 156)
                        Layout.preferredHeight: 32
                        Layout.leftMargin: 4
                        color: filterField.activeFocus ? theme.elevated : theme.surface
                        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
                        border.color: filterField.activeFocus ? theme.accent : theme.borderSubtle
                        border.width: 1
                        Behavior on Layout.preferredWidth { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }

                        Glyph {
                            anchors.left: parent.left
                            anchors.leftMargin: 9
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14
                            height: 14
                            name: "search"
                            color: theme.dim
                        }
                        TextInput {
                            id: filterField
                            objectName: "filterField"
                            anchors.fill: parent
                            anchors.leftMargin: 28
                            anchors.rightMargin: clearFilter.visible ? 26 : 8
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.foreground
                            selectionColor: theme.accent
                            selectedTextColor: theme.accentForeground
                            font.pixelSize: 13
                            clip: true
                            selectByMouse: true
                            onTextChanged: if (!win.syncingFilter) win.folder.filter = text
                            onActiveFocusChanged: if (!activeFocus && text === "") win.filterExpanded = false
                            Keys.onEscapePressed: { text = ""; win.filterExpanded = false; win.focusFiles() }
                            Keys.onDownPressed: win.focusFiles()
                            onAccepted: win.focusFiles()
                            Label {
                                visible: !parent.text
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Filter")
                                color: theme.dim
                                font: parent.font
                            }
                        }
                        IconButton {
                            id: clearFilter
                            visible: filterField.text !== ""
                            anchors.right: parent.right
                            anchors.rightMargin: 3
                            anchors.verticalCenter: parent.verticalCenter
                            implicitWidth: 22
                            implicitHeight: 22
                            iconSize: 12
                            glyph: "close"
                            tip: qsTr("Clear filter")
                            onClicked: { filterField.text = ""; win.filterExpanded = false; win.focusFiles() }
                        }
                    }

                    // Segmented list / grid toggle
                    Rectangle {
                        Layout.leftMargin: 4
                        Layout.preferredWidth: 66
                        Layout.preferredHeight: 32
                        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
                        color: theme.surface
                        border.color: theme.borderSubtle
                        border.width: 1

                        Row {
                            anchors.centerIn: parent
                            spacing: 2
                            IconButton {
                                implicitWidth: 28
                                implicitHeight: 26
                                iconSize: 16
                                glyph: "list"
                                tip: qsTr("List view")
                                active: backend.viewMode === 0
                                onClicked: backend.viewMode = 0
                            }
                            IconButton {
                                implicitWidth: 28
                                implicitHeight: 26
                                iconSize: 16
                                glyph: "grid"
                                tip: qsTr("Icon view")
                                active: backend.viewMode === 1
                                onClicked: backend.viewMode = 1
                            }
                        }
                    }

                    IconButton {
                        visible: win.canSplit
                        glyph: "split"
                        tip: qsTr("Toggle split view")
                        active: backend.splitView
                        onClicked: backend.splitView = !backend.splitView
                    }
                    IconButton {
                        visible: win.canShowPreview
                        glyph: "preview"
                        tip: qsTr("Toggle inspector")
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

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: theme.line
                }

                // Delayed progress runner (determinate when byte totals are known)
                Item {
                    id: progress
                    objectName: "progress"
                    readonly property bool working: backend.busy || win.folder.loading
                    property bool shown: false
                    onWorkingChanged: {
                        if (working)
                            delay.restart()
                        else {
                            delay.stop()
                            shown = false
                        }
                    }
                    Timer { id: delay; interval: 220; onTriggered: progress.shown = progress.working }
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 2
                    clip: true
                    opacity: shown ? 1 : 0
                    visible: opacity > 0
                    Behavior on opacity { NumberAnimation { duration: 150 } }

                    Rectangle {
                        visible: backend.totalProgress >= 0
                        height: parent.height
                        width: parent.width * Math.max(0, backend.totalProgress)
                        color: theme.accent
                        Behavior on width { NumberAnimation { duration: 100 } }
                    }
                    Rectangle {
                        id: runner
                        visible: backend.totalProgress < 0
                        height: parent.height
                        width: parent.width * 0.25
                        radius: 1
                        color: theme.accent
                        SequentialAnimation on x {
                            running: progress.visible && backend.totalProgress < 0
                            loops: Animation.Infinite
                            NumberAnimation { from: -runner.width; to: progress.width; duration: 950; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }

            // Tab strip (appears cleanly once 2 or more tabs are open)
            Rectangle {
                id: tabBar
                visible: backend.tabCount > 1
                Layout.fillWidth: true
                Layout.preferredHeight: visible ? 34 : 0
                color: theme.surface

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 6
                    anchors.rightMargin: 6
                    spacing: 2

                    ListView {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        orientation: ListView.Horizontal
                        clip: true
                        spacing: 2
                        model: backend.tabs
                        delegate: Rectangle {
                            id: tabItem
                            required property int index
                            required property var modelData
                            readonly property bool isCurrent: !!modelData.active
                            width: Math.min(200, Math.max(100, (ListView.view.width - 8) / Math.max(1, backend.tabCount)))
                            height: ListView.view.height - 4
                            y: 2
                            radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                            color: isCurrent ? theme.background : (tabHover.hovered ? theme.hover : "transparent")
                            border.color: isCurrent ? theme.line : "transparent"
                            border.width: 1

                            Rectangle {
                                visible: tabItem.isCurrent
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                width: Math.max(16, parent.width - 16)
                                height: 2
                                radius: 1
                                color: theme.accent
                            }

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 4
                                spacing: 4
                                Label {
                                    Layout.fillWidth: true
                                    text: tabItem.modelData.title
                                    elide: Text.ElideRight
                                    font.pixelSize: 12
                                    font.weight: tabItem.isCurrent ? Font.DemiBold : Font.Normal
                                    color: tabItem.isCurrent ? theme.foreground : theme.dim
                                }
                                IconButton {
                                    visible: tabItem.isCurrent || tabHover.hovered
                                    implicitWidth: 20
                                    implicitHeight: 20
                                    iconSize: 11
                                    glyph: "close"
                                    tip: qsTr("Close tab")
                                    onClicked: backend.closeTab(tabItem.index)
                                }
                            }
                            HoverHandler { id: tabHover }
                            MouseArea {
                                anchors.fill: parent
                                z: -1
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    if (mouse.button === Qt.MiddleButton)
                                        backend.closeTab(tabItem.index)
                                    else
                                        backend.switchTab(tabItem.index)
                                }
                            }
                        }
                    }

                    IconButton {
                        implicitWidth: 26
                        implicitHeight: 26
                        iconSize: 14
                        glyph: "plus"
                        tip: qsTr("New tab")
                        onClicked: backend.newTab()
                    }
                }

                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: theme.line
                }
            }

            // Main body: docked sidebar + primary pane (+ optional split pane) + optional inspector
            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true

                RowLayout {
                    anchors.fill: parent
                    spacing: 0

                    // Docked sidebar on wide/medium windows
                    PlacesPane {
                        visible: !win.compact && backend.sidebarVisible
                        Layout.preferredWidth: visible ? Math.min(backend.sidebarWidth, Math.floor(win.width * 0.32)) : 0
                        Layout.fillHeight: true
                        onItemMenuRequested: (info, mx, my) => win.showSidebarMenu(info, mx, my)
                    }

                    // Draggable resize splitter for docked sidebar
                    Item {
                        visible: !win.compact && backend.sidebarVisible
                        Layout.preferredWidth: visible ? 5 : 0
                        Layout.fillHeight: true
                        Rectangle {
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 1
                            height: parent.height
                            color: splitArea.containsMouse || splitArea.pressed ? theme.accent : theme.line
                            Behavior on color { ColorAnimation { duration: 100 } }
                        }
                        MouseArea {
                            id: splitArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.SplitHCursor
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
                                const delta = (curX - startX) * (win.rightToLeft ? -1 : 1)
                                backend.sidebarWidth = Math.round(startW + delta)
                            }
                        }
                    }

                    // File area (Trash banner + primary pane + optional secondary split pane)
                    ColumnLayout {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 0

                        // Action banner shown when viewing Trash
                        Rectangle {
                            visible: backend.inTrash
                            Layout.fillWidth: true
                            Layout.preferredHeight: visible ? 38 : 0
                            color: theme.subtle

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 14
                                anchors.rightMargin: 14
                                spacing: 8
                                Label {
                                    Layout.fillWidth: true
                                    text: qsTr("Items in the trash")
                                    font.pixelSize: 12
                                    color: theme.dim
                                    elide: Text.ElideRight
                                }
                                Button {
                                    text: qsTr("Restore")
                                    flat: true
                                    enabled: win.folder.selectedCount > 0
                                    font.pixelSize: 12
                                    Material.roundedScale: theme.radius
                                    Material.foreground: theme.accent
                                    onClicked: backend.restoreSelected()
                                }
                                Button {
                                    text: qsTr("Empty trash…")
                                    flat: true
                                    enabled: win.folder.count > 0
                                    font.pixelSize: 12
                                    Material.roundedScale: theme.radius
                                    Material.foreground: theme.colors.red
                                    onClicked: emptyTrashDialog.open()
                                }
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width
                                height: 1
                                color: theme.line
                            }
                        }

                        RowLayout {
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 0

                            // Primary Pane (index 0)
                            Item {
                                id: contentArea
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true

                                Rectangle {
                                    visible: backend.splitView && win.canSplit
                                    anchors.top: parent.top
                                    width: parent.width
                                    height: 2
                                    z: 6
                                    color: backend.activePane === 0 ? theme.accent : "transparent"
                                }

                                Loader {
                                    id: viewLoader
                                    anchors.fill: parent
                                    sourceComponent: backend.viewMode === 0 ? listView : gridView
                                    onLoaded: (item as Item).forceActiveFocus()
                                }
                                Component {
                                    id: listView
                                    FileList {
                                        folder: backend.model
                                        panePath: backend.path
                                        paneIndex: 0
                                        renamingPath: backend.activePane === 0 ? win.renamingPath : ""
                                        onPaneFocused: p => backend.activePane = p
                                        onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                        onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                    }
                                }
                                Component {
                                    id: gridView
                                    FileGrid {
                                        folder: backend.model
                                        panePath: backend.path
                                        paneIndex: 0
                                        renamingPath: backend.activePane === 0 ? win.renamingPath : ""
                                        onPaneFocused: p => backend.activePane = p
                                        onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                        onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                    }
                                }

                                // Crisp minimal directional transition on folder change
                                transform: Translate { id: shift }
                                ParallelAnimation {
                                    id: navTransition
                                    property real distance: 0
                                    NumberAnimation { target: shift; property: "x"; from: navTransition.distance; to: 0; duration: 120; easing.type: Easing.OutCubic }
                                    NumberAnimation { target: viewLoader; property: "opacity"; from: 0.65; to: 1; duration: 110; easing.type: Easing.OutCubic }
                                }
                                Connections {
                                    target: backend
                                    function onPathChanged() {
                                        win.renamingPath = ""
                                        const dir = backend.navDirection
                                        if (dir !== 0 && backend.activePane === 0) {
                                            navTransition.distance = dir * (win.rightToLeft ? -1 : 1) * 8
                                            navTransition.restart()
                                        }
                                        win.syncFilterFromFolder()
                                        win.focusFiles()
                                    }
                                    function onActivePaneChanged() {
                                        win.syncFilterFromFolder()
                                    }
                                }

                                // Actionable empty, filtered-empty, or error state
                                ColumnLayout {
                                    id: message
                                    readonly property string text: backend.model.error !== "" ? backend.model.error
                                        : (backend.model.count === 0 && !backend.model.loading
                                           ? (backend.model.filter !== "" ? qsTr("Nothing matches that filter.") : qsTr("This folder is empty."))
                                           : "")
                                    objectName: "message"
                                    property string shown
                                    onTextChanged: if (text !== "") shown = text
                                    anchors.centerIn: parent
                                    spacing: 10
                                    opacity: text !== "" ? 1 : 0
                                    visible: opacity > 0
                                    Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                    Glyph {
                                        Layout.alignment: Qt.AlignHCenter
                                        Layout.preferredWidth: 36
                                        Layout.preferredHeight: 36
                                        name: backend.model.error !== "" ? "warning" : "folder"
                                        color: theme.dim
                                        strokeWidth: 1.3
                                    }
                                    Label {
                                        Layout.alignment: Qt.AlignHCenter
                                        text: message.shown
                                        color: theme.dim
                                        font.pixelSize: 14
                                    }
                                    RowLayout {
                                        Layout.alignment: Qt.AlignHCenter
                                        spacing: 8
                                        visible: backend.model.error === "" && backend.model.count === 0 && !backend.model.loading

                                        Button {
                                            visible: backend.model.filter !== ""
                                            text: qsTr("Clear filter")
                                            flat: true
                                            font.pixelSize: 12
                                            Material.roundedScale: theme.radius
                                            Material.foreground: theme.accent
                                            onClicked: { filterField.text = ""; win.filterExpanded = false; win.focusFiles() }
                                        }
                                        Button {
                                            visible: backend.model.filter === "" && !backend.inTrash
                                            text: qsTr("New folder")
                                            flat: true
                                            font.pixelSize: 12
                                            Material.roundedScale: theme.radius
                                            Material.foreground: theme.accent
                                            onClicked: win.startNewFolder()
                                        }
                                        Button {
                                            visible: backend.model.filter === "" && !backend.inTrash
                                            text: qsTr("Open terminal here")
                                            flat: true
                                            font.pixelSize: 12
                                            Material.roundedScale: theme.radius
                                            onClicked: backend.openTerminal(backend.path)
                                        }
                                    }
                                }
                            }

                            // Dual-pane divider + Secondary Pane (index 1)
                            Rectangle {
                                visible: backend.splitView && win.canSplit
                                Layout.preferredWidth: visible ? 1 : 0
                                Layout.fillHeight: true
                                color: theme.line
                            }
                            ColumnLayout {
                                visible: backend.splitView && win.canSplit
                                Layout.fillWidth: visible
                                Layout.preferredWidth: visible ? 1 : 0
                                Layout.fillHeight: true
                                spacing: 0

                                Rectangle {
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 28
                                    color: theme.surface
                                    Rectangle {
                                        anchors.top: parent.top
                                        width: parent.width
                                        height: 2
                                        color: backend.activePane === 1 ? theme.accent : "transparent"
                                    }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 6
                                        spacing: 6
                                        Label {
                                            Layout.fillWidth: true
                                            text: backend.secondaryPath
                                            font.family: theme.monoFont
                                            font.pixelSize: 11
                                            color: backend.activePane === 1 ? theme.foreground : theme.dim
                                            elide: Text.ElideLeft
                                        }
                                        IconButton {
                                            implicitWidth: 22
                                            implicitHeight: 22
                                            iconSize: 12
                                            glyph: "close"
                                            tip: qsTr("Close split pane")
                                            onClicked: backend.splitView = false
                                        }
                                    }
                                    Rectangle {
                                        anchors.bottom: parent.bottom
                                        width: parent.width
                                        height: 1
                                        color: theme.line
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        z: -1
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { backend.activePane = 1; win.focusFiles() }
                                    }
                                }

                                Item {
                                    Layout.fillWidth: true
                                    Layout.fillHeight: true
                                    clip: true

                                    Loader {
                                        id: secondaryViewLoader
                                        anchors.fill: parent
                                        active: backend.splitView && win.canSplit
                                        sourceComponent: backend.viewMode === 0 ? secondaryListView : secondaryGridView
                                    }
                                    Component {
                                        id: secondaryListView
                                        FileList {
                                            folder: backend.secondaryModel
                                            panePath: backend.secondaryPath
                                            paneIndex: 1
                                            renamingPath: backend.activePane === 1 ? win.renamingPath : ""
                                            onPaneFocused: p => backend.activePane = p
                                            onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                            onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                        }
                                    }
                                    Component {
                                        id: secondaryGridView
                                        FileGrid {
                                            folder: backend.secondaryModel
                                            panePath: backend.secondaryPath
                                            paneIndex: 1
                                            renamingPath: backend.activePane === 1 ? win.renamingPath : ""
                                            onPaneFocused: p => backend.activePane = p
                                            onMenuRequested: (row, mx, my) => win.showMenu(row, mx, my)
                                            onRenameFinished: { win.renamingPath = ""; win.focusFiles() }
                                        }
                                    }

                                    // Empty, filtered-empty, or error state for secondary split pane
                                    ColumnLayout {
                                        id: secondaryMessage
                                        readonly property string text: backend.secondaryModel.error !== "" ? backend.secondaryModel.error
                                            : (backend.secondaryModel.count === 0 && !backend.secondaryModel.loading
                                               ? (backend.secondaryModel.filter !== "" ? qsTr("Nothing matches that filter.") : qsTr("This folder is empty."))
                                               : "")
                                        property string shown
                                        onTextChanged: if (text !== "") shown = text
                                        anchors.centerIn: parent
                                        spacing: 10
                                        opacity: text !== "" ? 1 : 0
                                        visible: opacity > 0
                                        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                                        Glyph {
                                            Layout.alignment: Qt.AlignHCenter
                                            Layout.preferredWidth: 32
                                            Layout.preferredHeight: 32
                                            name: backend.secondaryModel.error !== "" ? "warning" : "folder"
                                            color: theme.dim
                                            strokeWidth: 1.3
                                        }
                                        Label {
                                            Layout.alignment: Qt.AlignHCenter
                                            text: secondaryMessage.shown
                                            color: theme.dim
                                            font.pixelSize: 13
                                        }
                                        RowLayout {
                                            Layout.alignment: Qt.AlignHCenter
                                            spacing: 8
                                            visible: backend.secondaryModel.error === "" && backend.secondaryModel.count === 0 && !backend.secondaryModel.loading

                                            Button {
                                                visible: backend.secondaryModel.filter !== ""
                                                text: qsTr("Clear filter")
                                                flat: true
                                                font.pixelSize: 12
                                                Material.roundedScale: theme.radius
                                                Material.foreground: theme.accent
                                                onClicked: {
                                                    backend.activePane = 1
                                                    backend.secondaryModel.filter = ""
                                                    win.syncFilterFromFolder()
                                                    win.focusFiles()
                                                }
                                            }
                                            Button {
                                                visible: backend.secondaryModel.filter === ""
                                                text: qsTr("New folder")
                                                flat: true
                                                font.pixelSize: 12
                                                Material.roundedScale: theme.radius
                                                Material.foreground: theme.accent
                                                onClicked: { backend.activePane = 1; win.startNewFolder() }
                                            }
                                            Button {
                                                visible: backend.secondaryModel.filter === ""
                                                text: qsTr("Open terminal here")
                                                flat: true
                                                font.pixelSize: 12
                                                Material.roundedScale: theme.radius
                                                onClicked: backend.openTerminal(backend.secondaryPath)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // Inspector pane on right (hidden automatically when window is narrow)
                    Rectangle {
                        visible: win.canShowPreview && backend.previewVisible
                        Layout.preferredWidth: visible ? 1 : 0
                        Layout.fillHeight: true
                        color: theme.line
                    }
                    PreviewPane {
                        visible: win.canShowPreview && backend.previewVisible
                        Layout.preferredWidth: visible ? Math.min(264, Math.floor(win.width * 0.28)) : 0
                        Layout.fillHeight: true
                        onOpenWithRequested: paths => openWithDialog.show(paths)
                        onCloseRequested: backend.previewVisible = false
                    }
                }

                // Responsive overlay sidebar drawer on narrow windows (< 760px)
                Rectangle {
                    opacity: win.compact && drawerOpen ? 1 : 0
                    visible: opacity > 0
                    anchors.fill: parent
                    color: Qt.rgba(0, 0, 0, 0.38)
                    z: 20
                    Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: win.drawerOpen = false
                    }
                }
                PlacesPane {
                    id: drawerPane
                    visible: win.compact && (win.drawerOpen || x > -width + 1)
                    width: Math.min(240, Math.max(190, Math.floor(win.width * 0.65)))
                    height: parent.height
                    x: win.drawerOpen ? 0 : -width
                    z: 21
                    Behavior on x { enabled: win.compact; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                    onNavigated: win.drawerOpen = false
                    onItemMenuRequested: (info, mx, my) => win.showSidebarMenu(info, mx, my)
                    Rectangle {
                        anchors.right: parent.right
                        width: 1
                        height: parent.height
                        color: theme.line
                    }
                }
            }

            // Status bar
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                color: theme.surface
                Rectangle { width: parent.width; height: 1; color: theme.line }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    spacing: 12

                    Label {
                        objectName: "status"
                        Layout.fillWidth: true
                        font.pixelSize: 12
                        color: theme.dim
                        elide: Text.ElideRight
                        text: win.folder.selectedCount > 0
                              ? (win.folder.selectedBytes > 0
                                 ? qsTr("%Ln selected", "", win.folder.selectedCount) + " · " + backend.formatSize(win.folder.selectedBytes)
                                 : qsTr("%Ln selected", "", win.folder.selectedCount))
                              : (win.folder.filter !== ""
                                 ? qsTr("%1 of %2 items").arg(win.folder.count).arg(win.folder.totalCount)
                                 : qsTr("%Ln items", "", win.folder.count))
                    }

                    // Active transfer progress pill (opens cancelable job popover)
                    Rectangle {
                        id: jobsPill
                        visible: backend.jobCount > 0
                        Layout.preferredWidth: jobsPillRow.implicitWidth + 16
                        Layout.preferredHeight: 22
                        radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                        color: jobsHover.hovered ? theme.hover : theme.elevated
                        border.color: theme.line
                        border.width: 1
                        RowLayout {
                            id: jobsPillRow
                            anchors.centerIn: parent
                            spacing: 6
                            BusyIndicator {
                                running: jobsPill.visible
                                implicitWidth: 12
                                implicitHeight: 12
                                padding: 0
                            }
                            Label {
                                font.family: theme.monoFont
                                font.pixelSize: 11
                                color: theme.foreground
                                text: backend.totalProgress >= 0
                                      ? qsTr("%1%").arg(Math.round(backend.totalProgress * 100))
                                      : qsTr("%Ln active", "", backend.jobCount)
                            }
                        }
                        HoverHandler { id: jobsHover }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: jobsPopup.opened ? jobsPopup.close() : jobsPopup.open()
                        }
                    }

                    // Compact grid zoom control when in icon view
                    RowLayout {
                        visible: backend.viewMode === 1 && win.width >= 520
                        spacing: 4
                        Label {
                            text: "-"
                            font.family: theme.monoFont
                            font.pixelSize: 12
                            color: theme.dim
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.gridSize = backend.gridSize - 16
                            }
                        }
                        Slider {
                            from: 84
                            to: 180
                            stepSize: 8
                            value: backend.gridSize
                            implicitWidth: 72
                            implicitHeight: 20
                            onMoved: backend.gridSize = Math.round(value)
                        }
                        Label {
                            text: "+"
                            font.family: theme.monoFont
                            font.pixelSize: 12
                            color: theme.dim
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: backend.gridSize = backend.gridSize + 16
                            }
                        }
                    }

                    BusyIndicator {
                        visible: backend.busy && backend.jobCount === 0
                        running: visible
                        implicitWidth: 16
                        implicitHeight: 16
                        padding: 0
                    }

                    Label {
                        visible: backend.freeBytes >= 0 && win.width >= 440
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        color: theme.dim
                        text: qsTr("%1 free").arg(backend.formatSize(backend.freeBytes))
                    }
                }
            }
        }

        // Restrained toast notification with optional Undo action
        Rectangle {
            id: toast
            objectName: "toast"
            property string shown
            Connections {
                target: backend
                function onNoticeChanged() { if (backend.notice !== "") toast.shown = backend.notice }
            }
            anchors.right: win.tight ? undefined : parent.right
            anchors.rightMargin: win.tight ? 0 : 18
            anchors.horizontalCenter: win.tight ? parent.horizontalCenter : undefined
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 42
            transform: Translate {
                y: backend.notice !== "" ? 0 : 8
                Behavior on y { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
            width: Math.min(toastRow.implicitWidth + 28, parent.width - 32)
            height: Math.max(38, toastRow.implicitHeight + 16)
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 5)
            color: backend.noticeIsError ? mixColors(theme.background, theme.colors.red, 0.28) : theme.elevated
            border.color: backend.noticeIsError ? theme.colors.red : theme.line
            border.width: 1
            opacity: backend.notice !== "" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

            function mixColors(a, b, t) {
                return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
            }

            RowLayout {
                id: toastRow
                anchors.centerIn: parent
                width: Math.min(implicitWidth, toast.parent.width - 60)
                spacing: 10

                Glyph {
                    Layout.preferredWidth: 15
                    Layout.preferredHeight: 15
                    name: backend.noticeIsError ? "warning" : "check"
                    color: backend.noticeIsError ? theme.colors.red : theme.accent
                }
                Label {
                    Layout.fillWidth: true
                    text: toast.shown
                    wrapMode: Text.Wrap
                    font.pixelSize: 12
                }
                Button {
                    visible: backend.toastCanUndo
                    text: qsTr("Undo")
                    flat: true
                    padding: 4
                    topInset: 0
                    bottomInset: 0
                    font.pixelSize: 12
                    Material.foreground: theme.accent
                    onClicked: backend.undoLastAction()
                }
            }
        }
    }

    // Active transfer jobs popover
    Popup {
        id: jobsPopup
        objectName: "jobsPopup"
        x: Math.max(8, win.width - width - 14)
        y: Math.max(8, win.height - height - 38)
        width: Math.min(340, win.width - 16)
        padding: 12
        Material.roundedScale: theme.radius
        background: Rectangle {
            color: theme.elevated
            border.color: theme.line
            border.width: 1
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }
        ColumnLayout {
            width: parent.width
            spacing: 10
            Label {
                text: qsTr("Transfers")
                font.pixelSize: 13
                font.weight: Font.DemiBold
            }
            Repeater {
                model: backend.jobs
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: 4
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6
                        Label {
                            Layout.fillWidth: true
                            text: modelData.currentFile ? (modelData.label + " · " + modelData.currentFile) : modelData.label
                            font.pixelSize: 12
                            elide: Text.ElideMiddle
                        }
                        IconButton {
                            visible: !!modelData.cancellable
                            implicitWidth: 22
                            implicitHeight: 22
                            iconSize: 12
                            glyph: "close"
                            tip: qsTr("Cancel")
                            onClicked: backend.cancelJob(modelData.id)
                        }
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 4
                        radius: 2
                        color: theme.line
                        Rectangle {
                            height: parent.height
                            width: modelData.progress >= 0 ? parent.width * modelData.progress : parent.width * 0.35
                            radius: 2
                            color: theme.accent
                        }
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        Label {
                            Layout.fillWidth: true
                            text: modelData.totalText ? (modelData.doneText + " / " + modelData.totalText) : modelData.doneText
                            font.family: theme.monoFont
                            font.pixelSize: 10
                            color: theme.dim
                        }
                        Label {
                            visible: !!modelData.speedText
                            text: modelData.speedText || ""
                            font.family: theme.monoFont
                            font.pixelSize: 10
                            color: theme.dim
                        }
                    }
                }
            }
        }
    }

    component DriftMenu: Menu {
        id: dm
        function calcHeight() {
            let h = topPadding + bottomPadding
            for (let i = 0; i < count; ++i) {
                const it = itemAt(i)
                if (it && it.visible)
                    h += it.implicitHeight
            }
            return h
        }
        topPadding: 5
        bottomPadding: 5
        leftPadding: 0
        rightPadding: 0
        margins: 8
        width: Math.min(248, win.width - 16)
        height: Math.min(Math.max(menuList.contentHeight + topPadding + bottomPadding, dm.calcHeight(), 36), win.height - 16)
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 100; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.98; to: 1; duration: 100; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 75; easing.type: Easing.InCubic } }
        background: Rectangle {
            implicitWidth: 242
            color: theme.elevated
            border.color: theme.line
            border.width: 1
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }
        contentItem: ListView {
            id: menuList
            implicitHeight: contentHeight
            model: dm.contentModel
            interactive: contentHeight + dm.topPadding + dm.bottomPadding > win.height - 16
            clip: true
            currentIndex: dm.currentIndex
            ScrollBar.vertical: DriftScrollBar {}
        }
    }

    component DriftMenuItem: MenuItem {
        id: mi
        property string glyph: ""
        property string shortcutText: ""
        property bool danger: false

        hoverEnabled: true
        implicitHeight: visible ? 30 : 0
        height: visible ? 30 : 0
        padding: 0
        leftPadding: 10
        rightPadding: 10
        topPadding: 0
        bottomPadding: 0
        indicator: Item { implicitWidth: 0; implicitHeight: 0 }
        opacity: enabled ? 1 : 0.38

        readonly property bool lit: enabled && (hovered || highlighted)
        readonly property color fg: danger ? theme.colors.red : theme.foreground

        background: Rectangle {
            anchors.fill: parent
            anchors.leftMargin: 5
            anchors.rightMargin: 5
            radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
            color: mi.lit
                   ? (mi.danger ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.14) : theme.hover)
                   : "transparent"
            Behavior on color { ColorAnimation { duration: 70 } }
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 12
            spacing: 9

            Glyph {
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
                visible: mi.glyph !== "" || mi.checkable
                name: mi.checkable ? (mi.checked ? "check" : "") : mi.glyph
                color: mi.danger ? theme.colors.red : (mi.checkable && mi.checked ? theme.accent : (mi.lit ? theme.foreground : theme.dim))
                opacity: mi.checkable && !mi.checked ? 0 : 1
                strokeWidth: 1.75
            }
            Item {
                visible: mi.glyph === "" && !mi.checkable
                Layout.preferredWidth: 14
                Layout.preferredHeight: 14
            }
            Label {
                Layout.fillWidth: true
                text: mi.text
                font.pixelSize: 13
                color: mi.fg
                elide: Text.ElideRight
                verticalAlignment: Text.AlignVCenter
            }
            Label {
                visible: mi.shortcutText !== "" && mi.width >= 195
                text: mi.shortcutText
                font.family: theme.monoFont
                font.pixelSize: 11
                color: mi.danger ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.72) : theme.dim
                verticalAlignment: Text.AlignVCenter
            }
        }
    }

    component DriftMenuSeparator: MenuSeparator {
        implicitHeight: visible ? 9 : 0
        height: visible ? 9 : 0
        padding: 0
        topPadding: 4
        bottomPadding: 4
        contentItem: Rectangle {
            implicitHeight: 1
            color: theme.borderSubtle
        }
        background: Item {}
        leftPadding: 10
        rightPadding: 10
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
            text: fileMenu.picked > 1 ? qsTr("Batch rename…") : qsTr("Rename…")
            shortcutText: "F2"
            visible: !backend.inTrash
            onTriggered: win.startRename()
        }
        DriftMenuItem {
            glyph: "trash"
            danger: true
            text: backend.inTrash ? qsTr("Delete permanently…") : qsTr("Move to trash")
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

    // Paste conflict resolution dialog (Keep both / Replace / Skip)
    Dialog {
        id: conflictDialog
        objectName: "conflictDialog"
        property string targetDir: ""
        property var conflictNames: []

        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        width: Math.min(430, Overlay.overlay ? Overlay.overlay.width - 32 : 430)
        title: qsTr("File already exists")
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 150; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: 0.98; duration: 100; easing.type: Easing.InCubic }
            }
        }
        background: Rectangle {
            color: theme.elevated
            border.color: theme.line
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Item {}
            Button {
                text: qsTr("Skip")
                flat: true
                Material.roundedScale: theme.radius
                onClicked: { backend.paste(conflictDialog.targetDir, 2); conflictDialog.accept() }
            }
            Button {
                text: qsTr("Replace")
                flat: true
                Material.roundedScale: theme.radius
                Material.foreground: theme.colors.red
                onClicked: { backend.paste(conflictDialog.targetDir, 1); conflictDialog.accept() }
            }
            Button {
                text: qsTr("Keep both")
                flat: true
                Material.roundedScale: theme.radius
                Material.foreground: theme.accent
                onClicked: { backend.paste(conflictDialog.targetDir, 0); conflictDialog.accept() }
            }
        }
        onClosed: win.focusFiles()

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: conflictDialog.conflictNames.length === 1
                  ? qsTr("%1 already exists in this folder.").arg(conflictDialog.conflictNames[0])
                  : qsTr("%Ln items already exist in this folder.", "", conflictDialog.conflictNames.length)
        }
    }

    Dialog {
        id: deleteDialog
        objectName: "deleteDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        width: Math.min(400, Overlay.overlay ? Overlay.overlay.width - 32 : 400)
        title: qsTr("Delete permanently?")
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 150; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: 0.98; duration: 100; easing.type: Easing.InCubic }
            }
        }
        background: Rectangle {
            color: theme.elevated
            border.color: theme.line
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Item {}
            Button {
                text: qsTr("Cancel")
                flat: true
                Material.roundedScale: theme.radius
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }
            Button {
                text: qsTr("Delete")
                flat: true
                Material.roundedScale: theme.radius
                Material.foreground: theme.colors.red
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
        }
        onAccepted: backend.deleteSelected()
        onClosed: win.focusFiles()

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("This can't be undone. %Ln items will be deleted.", "", win.folder.selectedCount)
        }
    }

    Dialog {
        id: emptyTrashDialog
        objectName: "emptyTrashDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        width: Math.min(400, Overlay.overlay ? Overlay.overlay.width - 32 : 400)
        title: qsTr("Empty the trash?")
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 150; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: 0.98; duration: 100; easing.type: Easing.InCubic }
            }
        }
        background: Rectangle {
            color: theme.elevated
            border.color: theme.line
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }
        footer: DialogButtonBox {
            alignment: Qt.AlignRight
            padding: 12
            background: Item {}
            Button {
                text: qsTr("Cancel")
                flat: true
                Material.roundedScale: theme.radius
                DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
            }
            Button {
                text: qsTr("Empty trash")
                flat: true
                Material.roundedScale: theme.radius
                Material.foreground: theme.colors.red
                DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
            }
        }
        onAccepted: backend.emptyTrash()
        onClosed: win.focusFiles()

        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("Everything in the trash will be deleted permanently.")
        }
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 22
        width: Math.min(480, Overlay.overlay ? Overlay.overlay.width - 32 : 480)
        height: Math.min(helpCol.implicitHeight + 48, Overlay.overlay ? Overlay.overlay.height - 32 : 560)
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 150; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
                NumberAnimation { property: "scale"; to: 0.98; duration: 100; easing.type: Easing.InCubic }
            }
        }
        background: Rectangle {
            color: theme.elevated
            border.color: theme.line
            radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
        }

        SmoothScroller { id: helpScroller; view: helpFlick }

        Flickable {
            id: helpFlick
            anchors.fill: parent
            contentHeight: helpCol.implicitHeight
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: DriftScrollBar {}

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => helpScroller.wheel(event)
            }

            ColumnLayout {
                id: helpCol
                width: parent.width
                spacing: 7
                LayoutMirroring.enabled: win.rightToLeft
                LayoutMirroring.childrenInherit: true

                Label {
                    text: qsTr("Keyboard shortcuts")
                    font.pixelSize: 16
                    font.weight: Font.DemiBold
                    Layout.bottomMargin: 6
                }
                Repeater {
                    model: [
                        { keys: "Ctrl+K", action: qsTr("Command palette") },
                        { keys: "Ctrl+Shift+F", action: qsTr("Search subfolders") },
                        { keys: "F3 / Ctrl+\\", action: qsTr("Toggle split view") },
                        { keys: "Alt+← / Alt+→", action: qsTr("Back and forward") },
                        { keys: "Alt+↑ / Backspace", action: qsTr("Up one folder") },
                        { keys: "Ctrl+T / Ctrl+W", action: qsTr("New tab and close tab") },
                        { keys: "Ctrl+Tab", action: qsTr("Switch tabs") },
                        { keys: "Ctrl+B / Ctrl+I", action: qsTr("Sidebar and inspector") },
                        { keys: "Ctrl+L", action: qsTr("Type a path") },
                        { keys: "Ctrl+F", action: qsTr("Filter this folder") },
                        { keys: "Ctrl+1 / Ctrl+2", action: qsTr("List view and icon view") },
                        { keys: "Ctrl++ / Ctrl+-", action: qsTr("Resize icons") },
                        { keys: "Ctrl+H", action: qsTr("Show or hide hidden files") },
                        { keys: "Ctrl+D", action: qsTr("Pin or unpin folder") },
                        { keys: "Ctrl+Z / Ctrl+Shift+Z", action: qsTr("Undo and redo") },
                        { keys: "Ctrl+A", action: qsTr("Select everything") },
                        { keys: "Ctrl+C / X / V", action: qsTr("Copy, cut and paste") },
                        { keys: "Ctrl+Shift+C", action: qsTr("Copy path") },
                        { keys: "Ctrl+Shift+D", action: qsTr("Duplicate") },
                        { keys: "F6", action: qsTr("Move to other pane") },
                        { keys: "F2", action: qsTr("Rename or batch rename") },
                        { keys: "Delete", action: qsTr("Move to the trash") },
                        { keys: "Shift+Delete", action: qsTr("Delete permanently") },
                        { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
                        { keys: "Ctrl+Alt+N", action: qsTr("New file") },
                        { keys: "Alt+Enter", action: qsTr("Properties") },
                        { keys: "F4", action: qsTr("Open a terminal here") },
                        { keys: "F5", action: qsTr("Refresh") },
                        { keys: "F1", action: qsTr("Show or hide this list") },
                        { keys: "Ctrl+Q", action: qsTr("Quit") }
                    ]
                    delegate: RowLayout {
                        required property var modelData
                        Layout.fillWidth: true
                        spacing: 12
                        Item {
                            Layout.preferredWidth: 152
                            Layout.preferredHeight: 22
                            Rectangle {
                                width: Math.min(parent.width, keyLabel.implicitWidth + 14)
                                height: parent.height
                                radius: 4
                                color: theme.background
                                border.color: theme.line
                                border.width: 1
                                Label {
                                    id: keyLabel
                                    anchors.centerIn: parent
                                    text: modelData.keys
                                    font.family: theme.monoFont
                                    font.pixelSize: 11
                                    color: theme.accent
                                }
                            }
                        }
                        Label {
                            Layout.fillWidth: true
                            text: modelData.action
                            font.pixelSize: 12
                            elide: Text.ElideRight
                        }
                    }
                }
            }
        }
    }
}
