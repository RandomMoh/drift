import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

ApplicationWindow {
    id: win
    width: 1120
    height: 720
    minimumWidth: 720
    minimumHeight: 460
    visible: true
    title: backend.path === "/" ? "/" : backend.path.split("/").pop()
    color: theme.background

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property bool rightToLeft: Qt.application.layoutDirection === Qt.RightToLeft
    readonly property var folder: backend.model
    // Keys that act on the files are off while a text field has the keyboard,
    // so typing a name never copies, pastes or deletes anything.
    readonly property bool typing: pathBar.editing || filterField.activeFocus || nameDialog.visible
                                   || propertiesDialog.visible || deleteDialog.visible || help.visible

    function focusFiles() {
        if (viewLoader.item)
            (viewLoader.item as Item).forceActiveFocus()
    }
    function startRename() {
        const paths = folder.selectedPaths()
        if (paths.length !== 1)
            return
        const row = folder.indexOfPath(paths[0])
        nameDialog.heading = qsTr("Rename")
        nameDialog.okText = qsTr("Rename")
        nameDialog.original = folder.entryName(row)
        nameDialog.initial = nameDialog.original
        nameDialog.isFolder = folder.entryIsDir(row)
        nameDialog.target = paths[0]
        nameDialog.open()
    }
    function startNewFolder() {
        nameDialog.heading = qsTr("New folder")
        nameDialog.okText = qsTr("Create")
        nameDialog.original = ""
        nameDialog.initial = qsTr("New Folder")
        nameDialog.isFolder = true
        nameDialog.target = ""
        nameDialog.open()
    }
    function removeSelected(permanent) {
        if (folder.selectedCount === 0)
            return
        if (permanent || backend.inTrash)
            deleteDialog.open()
        else
            backend.trashSelected()
    }
    function showProperties() {
        const paths = folder.selectedPaths()
        propertiesDialog.show(backend.properties(paths.length === 1 ? paths[0] : backend.path))
    }
    function showMenu(row) {
        if (row >= 0)
            fileMenu.popup()
        else
            folderMenu.popup()
    }

    Shortcut { sequence: "Ctrl+Q"; onActivated: Qt.quit() }
    Shortcut { sequence: "F1"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Ctrl+?"; onActivated: help.opened ? help.close() : help.open() }
    Shortcut { sequence: "Alt+Left"; onActivated: backend.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Up"; onActivated: backend.up() }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.up() }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.startEditing() }
    Shortcut { sequence: "Ctrl+F"; onActivated: filterField.forceActiveFocus() }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+R"; onActivated: backend.refresh() }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: folder.showHidden = !folder.showHidden }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: win.startNewFolder() }
    Shortcut { sequence: "F4"; enabled: !win.typing; onActivated: backend.openTerminal() }
    Shortcut { sequence: "Ctrl+A"; enabled: !win.typing; onActivated: folder.selectAll() }
    Shortcut { sequence: "Ctrl+C"; enabled: !win.typing; onActivated: backend.copySelected() }
    Shortcut { sequence: "Ctrl+X"; enabled: !win.typing; onActivated: backend.cutSelected() }
    Shortcut { sequence: "Ctrl+V"; enabled: !win.typing; onActivated: backend.paste() }
    Shortcut { sequence: "F2"; enabled: !win.typing; onActivated: win.startRename() }
    Shortcut { sequence: "Delete"; enabled: !win.typing; onActivated: win.removeSelected(false) }
    Shortcut { sequence: "Shift+Delete"; enabled: !win.typing; onActivated: win.removeSelected(true) }
    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: folder.clearSelection() }

    // Right-to-left languages mirror the window; the Translator sets the
    // application's layout direction.
    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: win.rightToLeft
        LayoutMirroring.childrenInherit: true

        ColumnLayout {
            anchors.fill: parent
            spacing: 0

            // The toolbar: where you are, and how to move.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 56
                color: theme.background

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 4

                    IconButton { glyph: "back"; tip: qsTr("Back"); enabled: backend.canGoBack; onClicked: backend.back() }
                    IconButton { glyph: "forward"; tip: qsTr("Forward"); enabled: backend.canGoForward; onClicked: backend.forward() }
                    IconButton { glyph: "up"; tip: qsTr("Up one folder"); enabled: backend.canGoUp; onClicked: backend.up() }
                    Item { Layout.preferredWidth: 6 }

                    PathBar {
                        id: pathBar
                        objectName: "pathBar"
                        Layout.fillWidth: true
                        Layout.preferredHeight: 36
                        onFinished: win.focusFiles()
                    }

                    Rectangle {
                        id: filterBox
                        Layout.preferredWidth: filterField.activeFocus || filterField.text !== "" ? 250 : 190
                        Layout.preferredHeight: 36
                        Layout.leftMargin: 6
                        color: theme.surface
                        radius: Math.min(6, theme.radius)
                        border.color: filterField.activeFocus ? theme.accent : "transparent"
                        border.width: 1
                        Behavior on Layout.preferredWidth { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                        Glyph {
                            anchors.left: parent.left
                            anchors.leftMargin: 10
                            anchors.verticalCenter: parent.verticalCenter
                            width: 16
                            height: 16
                            name: "search"
                            color: theme.dim
                        }
                        TextInput {
                            id: filterField
                            objectName: "filterField"
                            anchors.fill: parent
                            anchors.leftMargin: 34
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.foreground
                            selectionColor: theme.accent
                            selectedTextColor: theme.accentForeground
                            font.pixelSize: 14
                            clip: true
                            selectByMouse: true
                            onTextChanged: win.folder.filter = text
                            Keys.onEscapePressed: { text = ""; win.focusFiles() }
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
                    }

                    Item { Layout.preferredWidth: 6 }
                    IconButton { glyph: "list"; tip: qsTr("List view"); active: backend.viewMode === 0; onClicked: backend.viewMode = 0 }
                    IconButton { glyph: "grid"; tip: qsTr("Icon view"); active: backend.viewMode === 1; onClicked: backend.viewMode = 1 }
                    IconButton { glyph: "more"; tip: qsTr("More"); onClicked: mainMenu.popup() }
                }
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: 1
                    color: theme.line
                }

                // Work that takes a moment (a big folder, a copy) shows as a
                // light running along the toolbar's edge; quick work shows nothing.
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
                    Behavior on opacity { NumberAnimation { duration: 200 } }
                    Rectangle {
                        id: runner
                        height: parent.height
                        width: parent.width * 0.28
                        radius: 1
                        color: theme.accent
                        SequentialAnimation on x {
                            running: progress.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: -runner.width; to: progress.width; duration: 1100; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 0

                PlacesPane {
                    Layout.preferredWidth: 244
                    Layout.fillHeight: true
                }
                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 1
                    color: theme.line
                }

                // The files themselves.
                Item {
                    id: contentArea
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    Loader {
                        id: viewLoader
                        anchors.fill: parent
                        sourceComponent: backend.viewMode === 0 ? listView : gridView
                        onLoaded: (item as Item).forceActiveFocus()
                    }
                    Component { id: listView; FileList { onMenuRequested: row => win.showMenu(row) } }
                    Component { id: gridView; FileGrid { onMenuRequested: row => win.showMenu(row) } }

                    // Going into a folder slides the new one in from the right, coming
                    // back out brings it in from the left.
                    property int depth: 0
                    transform: Translate { id: shift }
                    ParallelAnimation {
                        id: slideIn
                        property real distance: 0
                        NumberAnimation { target: shift; property: "x"; from: slideIn.distance; to: 0; duration: 300; easing.type: Easing.OutCubic }
                        NumberAnimation { target: viewLoader; property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
                    }
                    Connections {
                        target: backend
                        function onPathChanged() {
                            const depth = backend.path === "/" ? 0 : backend.path.split("/").length - 1
                            const forward = depth >= contentArea.depth
                            contentArea.depth = depth
                            slideIn.distance = (forward ? 1 : -1) * (win.rightToLeft ? -1 : 1) * 36
                            slideIn.restart()
                            filterField.text = ""
                            win.focusFiles()
                        }
                    }

                    // An empty folder, a failed one and an empty filter say so.
                    ColumnLayout {
                        id: message
                        readonly property string text: win.folder.error !== "" ? win.folder.error
                            : (win.folder.count === 0 && !win.folder.loading
                               ? (win.folder.filter !== "" ? qsTr("Nothing matches that filter.") : qsTr("This folder is empty."))
                               : "")
                        objectName: "message"
                        // What is said stays through the fade-out.
                        property string shown
                        onTextChanged: if (text !== "") shown = text
                        anchors.centerIn: parent
                        anchors.verticalCenterOffset: text !== "" ? 0 : 10
                        spacing: 12
                        opacity: text !== "" ? 1 : 0
                        visible: opacity > 0
                        Behavior on opacity { NumberAnimation { duration: 220 } }
                        Behavior on anchors.verticalCenterOffset { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        Glyph {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 44
                            Layout.preferredHeight: 44
                            name: win.folder.error !== "" ? "warning" : "folder"
                            color: theme.dim
                            strokeWidth: 1.25
                        }
                        Label {
                            Layout.alignment: Qt.AlignHCenter
                            text: message.shown
                            color: theme.dim
                            font.pixelSize: 15
                        }
                    }
                }
            }

            // The status bar: what you are looking at, and how much room is left.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 32
                color: theme.surface
                Rectangle { width: parent.width; height: 1; color: theme.line }

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 18
                    anchors.rightMargin: 18
                    spacing: 12
                    Label {
                        objectName: "status"
                        Layout.fillWidth: true
                        font.pixelSize: 12
                        color: theme.dim
                        text: win.folder.selectedCount > 0
                              ? (win.folder.selectedBytes > 0
                                 ? qsTr("%Ln selected", "", win.folder.selectedCount) + " · " + backend.formatSize(win.folder.selectedBytes)
                                 : qsTr("%Ln selected", "", win.folder.selectedCount))
                              : qsTr("%Ln items", "", win.folder.count)
                    }
                    BusyIndicator {
                        visible: backend.busy
                        running: visible
                        implicitWidth: 20
                        implicitHeight: 20
                        padding: 0
                    }
                    Label {
                        visible: backend.freeBytes >= 0
                        font.pixelSize: 12
                        color: theme.dim
                        text: qsTr("%1 free").arg(backend.formatSize(backend.freeBytes))
                    }
                }
            }
        }

        // A short message that fades away: what was done, or what went wrong.
        Rectangle {
            id: toast
            property string shown
            Connections {
                target: backend
                function onNoticeChanged() { if (backend.notice !== "") toast.shown = backend.notice }
            }
            objectName: "toast"
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 52
            transform: Translate {
                y: backend.notice !== "" ? 0 : 16
                Behavior on y { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
            }
            width: Math.min(toastText.implicitWidth + 40, parent.width - 48)
            height: toastText.implicitHeight + 24
            radius: Math.min(8, theme.radius)
            color: backend.noticeIsError ? mixColors(theme.background, theme.colors.red, 0.35) : theme.hover
            border.color: backend.noticeIsError ? theme.colors.red : theme.line
            opacity: backend.notice !== "" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
            function mixColors(a, b, t) {
                return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
            }
            Label {
                id: toastText
                anchors.centerIn: parent
                width: parent.width - 40
                text: toast.shown
                wrapMode: Text.Wrap
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 13
            }
        }
    }

    component DriftMenu: Menu {
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 130 }
                NumberAnimation { property: "scale"; from: 0.95; to: 1; duration: 180; easing.type: Easing.OutCubic }
            }
        }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 100 } }
        background: Rectangle {
            implicitWidth: 240
            color: theme.surface
            border.color: theme.line
            radius: theme.radius
        }
    }

    // Right click on a file or a selection.
    DriftMenu {
        id: fileMenu
        readonly property int picked: win.folder.selectedCount
        readonly property bool single: picked === 1
        readonly property bool singleFolder: single && win.folder.entryIsDir(win.folder.currentRow)
        MenuItem { text: qsTr("Open"); onTriggered: backend.openSelected() }
        MenuItem {
            text: qsTr("Open in new window")
            enabled: fileMenu.singleFolder
            onTriggered: backend.openInNewWindow(win.folder.selectedPaths()[0])
        }
        MenuSeparator {}
        MenuItem { text: qsTr("Cut"); onTriggered: backend.cutSelected() }
        MenuItem { text: qsTr("Copy"); onTriggered: backend.copySelected() }
        MenuItem {
            text: qsTr("Paste into folder")
            enabled: fileMenu.singleFolder && backend.clipboardHasFiles
            onTriggered: backend.paste(win.folder.selectedPaths()[0])
        }
        MenuSeparator {}
        MenuItem { text: qsTr("Rename…"); enabled: fileMenu.single; onTriggered: win.startRename() }
        MenuItem {
            text: backend.inTrash ? qsTr("Delete permanently…") : qsTr("Move to trash")
            onTriggered: win.removeSelected(false)
        }
        MenuSeparator {}
        MenuItem { text: qsTr("Properties"); enabled: fileMenu.single; onTriggered: win.showProperties() }
    }

    // Right click on the empty part of a folder.
    DriftMenu {
        id: folderMenu
        MenuItem { text: qsTr("New folder…"); onTriggered: win.startNewFolder() }
        MenuItem { text: qsTr("Paste"); enabled: backend.clipboardHasFiles; onTriggered: backend.paste() }
        MenuSeparator {}
        MenuItem { text: qsTr("Open terminal here"); onTriggered: backend.openTerminal() }
        MenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: win.folder.showHidden
            onTriggered: win.folder.showHidden = checked
        }
        MenuItem { text: qsTr("Empty trash"); visible: backend.inTrash; height: visible ? implicitHeight : 0; onTriggered: backend.emptyTrash() }
        MenuSeparator {}
        MenuItem { text: qsTr("Refresh"); onTriggered: backend.refresh() }
        MenuItem { text: qsTr("Properties"); onTriggered: win.showProperties() }
    }

    // The ⋯ button in the toolbar.
    DriftMenu {
        id: mainMenu
        MenuItem { text: qsTr("New folder…"); onTriggered: win.startNewFolder() }
        MenuItem {
            text: qsTr("Show hidden files")
            checkable: true
            checked: win.folder.showHidden
            onTriggered: win.folder.showHidden = checked
        }
        MenuItem { text: qsTr("Open terminal here"); onTriggered: backend.openTerminal() }
        MenuItem { text: qsTr("Refresh"); onTriggered: backend.refresh() }
        MenuSeparator {}
        MenuItem { text: qsTr("Keyboard shortcuts"); onTriggered: help.open() }
        MenuItem { text: qsTr("Quit"); onTriggered: Qt.quit() }
    }

    NameDialog {
        id: nameDialog
        property string target
        onSubmitted: name => {
            if (target !== "")
                backend.rename(target, name)
            else
                backend.newFolder(name)
        }
        onClosed: win.focusFiles()
    }

    PropertiesDialog {
        id: propertiesDialog
        onClosed: win.focusFiles()
    }

    Dialog {
        id: deleteDialog
        objectName: "deleteDialog"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 24
        title: qsTr("Delete permanently?")
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160 }
                NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 240; easing.type: Easing.OutBack }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 120 }
                NumberAnimation { property: "scale"; to: 0.97; duration: 120 }
            }
        }
        background: Rectangle {
            color: theme.surface
            border.color: theme.line
            radius: theme.radius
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

        Item {
            implicitWidth: 380
            implicitHeight: warning.implicitHeight
            Label {
                id: warning
                width: parent.width
                wrapMode: Text.Wrap
                text: qsTr("This can't be undone. %Ln items will be deleted.", "", win.folder.selectedCount)
            }
        }
    }

    Popup {
        id: help
        objectName: "help"
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 28
        Material.roundedScale: theme.radius
        enter: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160 }
                NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 240; easing.type: Easing.OutBack }
            }
        }
        exit: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 120 }
                NumberAnimation { property: "scale"; to: 0.97; duration: 120 }
            }
        }
        background: Rectangle {
            color: theme.surface
            border.color: theme.line
            radius: theme.radius
        }

        ColumnLayout {
            spacing: 6
            // A popup is not an Item and doesn't inherit the window's
            // mirroring, so its content opts in.
            LayoutMirroring.enabled: win.rightToLeft
            LayoutMirroring.childrenInherit: true

            Label {
                text: qsTr("Keyboard shortcuts")
                font.pixelSize: 18
                font.weight: Font.DemiBold
                Layout.bottomMargin: 8
            }
            Repeater {
                model: [
                    { keys: "Alt+←  Alt+→", action: qsTr("Back and forward") },
                    { keys: "Alt+↑  Backspace", action: qsTr("Up one folder") },
                    { keys: "Ctrl+L", action: qsTr("Type a path") },
                    { keys: "Ctrl+F", action: qsTr("Filter this folder") },
                    { keys: "Ctrl+1  Ctrl+2", action: qsTr("List view and icon view") },
                    { keys: "Ctrl+H", action: qsTr("Show or hide hidden files") },
                    { keys: "Ctrl+A", action: qsTr("Select everything") },
                    { keys: "Ctrl+C  Ctrl+X  Ctrl+V", action: qsTr("Copy, cut and paste") },
                    { keys: "F2", action: qsTr("Rename") },
                    { keys: "Delete", action: qsTr("Move to the trash") },
                    { keys: "Shift+Delete", action: qsTr("Delete permanently") },
                    { keys: "Ctrl+Shift+N", action: qsTr("New folder") },
                    { keys: "F4", action: qsTr("Open a terminal here") },
                    { keys: "F5", action: qsTr("Refresh") },
                    { keys: "F1", action: qsTr("Show or hide this list") },
                    { keys: "Ctrl+Q", action: qsTr("Quit") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    spacing: 28
                    Label {
                        Layout.preferredWidth: 190
                        text: modelData.keys
                        color: theme.accent
                        font.weight: Font.DemiBold
                    }
                    Label { text: modelData.action }
                }
            }
        }
    }
}
