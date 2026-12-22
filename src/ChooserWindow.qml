import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Native XDG FileChooser dialog built from Drift's own components and theme.
ApplicationWindow {
    id: win
    width: 920
    height: 600
    minimumWidth: 520
    minimumHeight: 380
    visible: true
    title: chooser.title
    color: theme.background
    flags: Qt.Dialog

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.background
    Material.foreground: theme.foreground

    readonly property var folder: backend.model
    readonly property bool isSave: chooser.mode === "save"
    readonly property bool isSaveFiles: chooser.mode === "saveFiles"
    readonly property bool pickingDir: chooser.directory || isSaveFiles
    readonly property bool typing: pathBar.editing || filterField.activeFocus
                                   || (isSave && saveNameInput.activeFocus)
                                   || newFolderDialog.visible || overwriteDialog.visible
    property string pendingOverwritePath: ""

    readonly property bool canAccept: {
        if (isSave)
            return saveNameInput.text.trim() !== "" && !saveNameInput.text.includes("/")
        if (pickingDir)
            return backend.path !== ""
        if (folder.selectedCount === 0)
            return false
        if (!chooser.multiple && folder.selectedCount > 1)
            return false
        return !folder.singleSelectedIsDir
    }

    function focusFiles() {
        if (viewLoader.item)
            (viewLoader.item as Item).forceActiveFocus()
    }

    function confirmSelection() {
        if (isSave) {
            const name = saveNameInput.text.trim()
            if (name === "" || name.includes("/"))
                return
            const dest = (backend.path === "/" ? "" : backend.path) + "/" + name
            if (chooser.fileExists(dest)) {
                pendingOverwritePath = dest
                overwriteDialog.open()
                return
            }
            chooser.acceptPaths([dest])
            return
        }
        if (isSaveFiles) {
            const base = backend.path === "/" ? "" : backend.path
            const out = []
            for (let i = 0; i < chooser.saveFiles.length; ++i)
                out.push(base + "/" + chooser.saveFiles[i])
            chooser.acceptPaths(out.length > 0 ? out : [backend.path])
            return
        }
        if (pickingDir) {
            if (folder.selectedCount === 1 && folder.singleSelectedIsDir) {
                chooser.acceptPaths([folder.firstSelectedPath])
            } else if (chooser.multiple && folder.selectedCount > 0) {
                const picked = folder.selectedPaths()
                chooser.acceptPaths(picked)
            } else {
                chooser.acceptPaths([backend.path])
            }
            return
        }
        const paths = folder.selectedPaths()
        if (paths.length === 0)
            return
        if (paths.length === 1 && folder.singleSelectedIsDir) {
            backend.goTo(paths[0])
            return
        }
        chooser.acceptPaths(chooser.multiple ? paths : [paths[0]])
    }

    function handleActivate(row) {
        if (row < 0) {
            if (canAccept)
                confirmSelection()
            return
        }
        if (folder.entryIsDir(row)) {
            backend.goTo(folder.entryPath(row))
            return
        }
        if (isSave) {
            saveNameInput.text = folder.entryName(row)
            confirmSelection()
        } else if (!pickingDir) {
            chooser.acceptPaths([folder.entryPath(row)])
        }
    }

    Component.onCompleted: {
        if (isSave) {
            saveNameInput.text = chooser.initialName
            Qt.callLater(function() {
                saveNameInput.forceActiveFocus()
                const dot = saveNameInput.text.lastIndexOf(".")
                saveNameInput.select(0, dot > 0 ? dot : saveNameInput.text.length)
            })
        } else {
            focusFiles()
        }
    }

    // Update save filename when clicking a file in save mode.
    Connections {
        target: folder
        function onSelectionChanged() {
            if (win.isSave && folder.selectedCount === 1 && !folder.singleSelectedIsDir) {
                const p = folder.firstSelectedPath
                const parts = p.split("/")
                if (parts.length > 0)
                    saveNameInput.text = parts[parts.length - 1]
            }
        }
    }

    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: chooser.cancel() }
    Shortcut { sequence: "Alt+Left"; onActivated: backend.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Up"; onActivated: backend.up() }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.up() }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.startEditing() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { filterField.forceActiveFocus(); filterField.selectAll() } }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: folder.showHidden = !folder.showHidden }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: { newFolderDialog.open() } }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Toolbar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 46
            color: theme.background

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                spacing: 4

                IconButton { glyph: "back"; tip: qsTr("Back"); enabled: backend.canGoBack; onClicked: backend.back() }
                IconButton { glyph: "forward"; tip: qsTr("Forward"); enabled: backend.canGoForward; onClicked: backend.forward() }
                IconButton { glyph: "up"; tip: qsTr("Up one folder"); enabled: backend.canGoUp; onClicked: backend.up() }

                PathBar {
                    id: pathBar
                    Layout.fillWidth: true
                    Layout.minimumWidth: 120
                    Layout.preferredHeight: 32
                    Layout.leftMargin: 4
                    onFinished: win.focusFiles()
                }

                Rectangle {
                    Layout.preferredWidth: filterField.activeFocus || filterField.text !== "" ? 190 : 140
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
                        anchors.fill: parent
                        anchors.leftMargin: 28
                        anchors.rightMargin: clearFilter.visible ? 24 : 8
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.foreground
                        selectionColor: theme.accent
                        selectedTextColor: theme.accentForeground
                        font.pixelSize: 13
                        clip: true
                        selectByMouse: true
                        onTextChanged: win.folder.filter = text
                        Keys.onEscapePressed: { text = ""; win.focusFiles() }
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
                        onClicked: { filterField.text = ""; win.focusFiles() }
                    }
                }

                IconButton {
                    visible: win.isSave || win.pickingDir
                    glyph: "newFolder"
                    tip: qsTr("New folder")
                    onClicked: newFolderDialog.open()
                }
                IconButton {
                    glyph: "eye"
                    tip: qsTr("Show hidden files")
                    active: win.folder.showHidden
                    onClicked: win.folder.showHidden = !win.folder.showHidden
                }
                Rectangle {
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
                            implicitWidth: 28; implicitHeight: 26; iconSize: 16
                            glyph: "list"; tip: qsTr("List view")
                            active: backend.viewMode === 0
                            onClicked: backend.viewMode = 0
                        }
                        IconButton {
                            implicitWidth: 28; implicitHeight: 26; iconSize: 16
                            glyph: "grid"; tip: qsTr("Icon view")
                            active: backend.viewMode === 1
                            onClicked: backend.viewMode = 1
                        }
                    }
                }
            }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: theme.line }
        }

        // Body: Places sidebar + file view
        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            PlacesPane {
                Layout.preferredWidth: 200
                Layout.fillHeight: true
            }
            Rectangle {
                Layout.preferredWidth: 1
                Layout.fillHeight: true
                color: theme.line
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Loader {
                    id: viewLoader
                    anchors.fill: parent
                    sourceComponent: backend.viewMode === 0 ? chooserList : chooserGrid
                }
                Component {
                    id: chooserList
                    FileList {
                        folder: backend.model
                        panePath: backend.path
                        paneIndex: 0
                        chooserMode: true
                        onItemActivated: row => win.handleActivate(row)
                    }
                }
                Component {
                    id: chooserGrid
                    FileGrid {
                        folder: backend.model
                        panePath: backend.path
                        paneIndex: 0
                        chooserMode: true
                        onItemActivated: row => win.handleActivate(row)
                    }
                }

                ColumnLayout {
                    visible: win.folder.count === 0 && !win.folder.loading
                    anchors.centerIn: parent
                    spacing: 8
                    Glyph {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        name: win.folder.error !== "" ? "warning" : "folder"
                        color: theme.dim
                        strokeWidth: 1.3
                    }
                    Label {
                        Layout.alignment: Qt.AlignHCenter
                        text: win.folder.error !== "" ? win.folder.error
                            : (win.folder.filter !== "" ? qsTr("Nothing matches that filter.") : qsTr("This folder is empty."))
                        color: theme.dim
                        font.pixelSize: 13
                    }
                }
            }
        }

        // Footer bar: save filename, filter selector, cancel & accept
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: win.isSave ? 94 : 52
            color: theme.surface

            Rectangle { anchors.top: parent.top; width: parent.width; height: 1; color: theme.line }

            ColumnLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                anchors.topMargin: 8
                anchors.bottomMargin: 8
                spacing: 8

                // Save filename bar
                RowLayout {
                    visible: win.isSave
                    Layout.fillWidth: true
                    spacing: 10
                    Label {
                        text: qsTr("File name")
                        font.pixelSize: 12
                        color: theme.dim
                    }
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 34
                        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
                        color: theme.background
                        border.color: saveNameInput.activeFocus ? theme.accent : theme.borderSubtle
                        border.width: 1
                        TextInput {
                            id: saveNameInput
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 10
                            verticalAlignment: TextInput.AlignVCenter
                            color: theme.foreground
                            selectionColor: theme.accent
                            selectedTextColor: theme.accentForeground
                            font.pixelSize: 13
                            clip: true
                            selectByMouse: true
                            onAccepted: if (win.canAccept) win.confirmSelection()
                            Keys.onEscapePressed: chooser.cancel()
                        }
                    }
                }

                // Bottom action row
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    // File filter selector
                    ComboBox {
                        visible: chooser.filters.length > 0 && !win.pickingDir
                        Layout.preferredWidth: Math.min(260, win.width * 0.42)
                        Layout.preferredHeight: 32
                        model: chooser.filters
                        textRole: "label"
                        currentIndex: chooser.activeFilter
                        font.pixelSize: 12
                        onActivated: idx => chooser.activeFilter = idx
                    }

                    Label {
                        Layout.fillWidth: true
                        font.pixelSize: 12
                        color: theme.dim
                        elide: Text.ElideRight
                        text: win.folder.selectedCount > 0
                              ? qsTr("%Ln selected", "", win.folder.selectedCount)
                              : qsTr("%Ln items", "", win.folder.count)
                    }

                    Button {
                        text: qsTr("Cancel")
                        flat: true
                        font.pixelSize: 13
                        Material.roundedScale: theme.radius
                        onClicked: chooser.cancel()
                    }
                    Rectangle {
                        Layout.preferredWidth: Math.max(82, acceptLbl.implicitWidth + 28)
                        Layout.preferredHeight: 34
                        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
                        color: win.canAccept ? theme.accent : theme.elevated
                        opacity: win.canAccept ? (acceptArea.pressed ? 0.85 : 1) : 0.45
                        Label {
                            id: acceptLbl
                            anchors.centerIn: parent
                            text: chooser.acceptLabel
                            font.pixelSize: 13
                            font.weight: Font.DemiBold
                            color: win.canAccept ? theme.accentForeground : theme.dim
                        }
                        MouseArea {
                            id: acceptArea
                            anchors.fill: parent
                            enabled: win.canAccept
                            cursorShape: Qt.PointingHandCursor
                            onClicked: win.confirmSelection()
                        }
                    }
                }
            }
        }
    }

    NameDialog {
        id: newFolderDialog
        heading: qsTr("New folder")
        okText: qsTr("Create")
        initial: qsTr("New Folder")
        original: ""
        isFolder: true
        onSubmitted: name => backend.newFolder(name)
        onClosed: win.focusFiles()
    }

    Dialog {
        id: overwriteDialog
        anchors.centerIn: Overlay.overlay
        modal: true
        focus: true
        padding: 20
        width: Math.min(400, Overlay.overlay ? Overlay.overlay.width - 32 : 400)
        title: qsTr("Replace existing file?")
        Material.roundedScale: theme.radius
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
                text: qsTr("Replace")
                flat: true
                Material.roundedScale: theme.radius
                Material.foreground: theme.colors.red
                onClicked: {
                    overwriteDialog.accept()
                    chooser.acceptPaths([win.pendingOverwritePath])
                }
            }
        }
        Label {
            width: parent.width
            wrapMode: Text.Wrap
            text: qsTr("%1 already exists in this folder.").arg(saveNameInput.text.trim())
        }
    }
}
