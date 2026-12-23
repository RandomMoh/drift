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
    color: theme.surface
    flags: Qt.Dialog

    Material.theme: theme.light ? Material.Light : Material.Dark
    Material.accent: theme.accent
    Material.background: theme.surface
    Material.foreground: theme.foreground

    readonly property var folder: backend.model
    readonly property bool isSave: chooser.mode === "save"
    readonly property bool isSaveFiles: chooser.mode === "saveFiles"
    readonly property bool pickingDir: chooser.directory || isSaveFiles
    readonly property bool typing: pathBar.editing || filterField.active
                                   || (isSave && saveName.active)
                                   || newFolderDialog.visible || overwriteDialog.visible
    property string pendingOverwritePath: ""

    readonly property bool canAccept: {
        if (isSave)
            return saveName.text.trim() !== "" && !saveName.text.includes("/")
        if (pickingDir)
            return backend.path !== ""
        if (folder.selectedCount === 0)
            return false
        if (!chooser.multiple && folder.selectedCount > 1)
            return false
        return !folder.singleSelectedIsDir
    }

    function focusFiles() {
        pane.focusView()
    }

    function confirmSelection() {
        if (isSave) {
            const name = saveName.text.trim()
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
            saveName.text = folder.entryName(row)
            confirmSelection()
        } else if (!pickingDir) {
            chooser.acceptPaths([folder.entryPath(row)])
        }
    }

    Component.onCompleted: {
        if (isSave) {
            saveName.text = chooser.initialName
            Qt.callLater(function() {
                saveName.input.forceActiveFocus()
                const dot = saveName.text.lastIndexOf(".")
                saveName.input.select(0, dot > 0 ? dot : saveName.text.length)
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
                    saveName.text = parts[parts.length - 1]
            }
        }
    }

    Shortcut { sequence: "Escape"; enabled: !win.typing; onActivated: chooser.cancel() }
    Shortcut { sequence: "Alt+Left"; onActivated: backend.back() }
    Shortcut { sequence: "Alt+Right"; onActivated: backend.forward() }
    Shortcut { sequence: "Alt+Up"; onActivated: backend.up() }
    Shortcut { sequence: "Backspace"; enabled: !win.typing; onActivated: backend.up() }
    Shortcut { sequence: "Ctrl+L"; onActivated: pathBar.startEditing() }
    Shortcut { sequence: "Ctrl+F"; onActivated: filterField.focusInput() }
    Shortcut { sequence: "Ctrl+H"; enabled: !win.typing; onActivated: folder.showHidden = !folder.showHidden }
    Shortcut { sequence: "Ctrl+Shift+N"; enabled: !win.typing; onActivated: { newFolderDialog.open() } }
    Shortcut { sequence: "Ctrl+1"; onActivated: backend.viewMode = 0 }
    Shortcut { sequence: "Ctrl+2"; onActivated: backend.viewMode = 1 }
    Shortcut { sequence: "F5"; onActivated: backend.refresh() }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 52
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 0

            IconButton { glyph: "back"; tip: qsTr("Back"); enabled: backend.canGoBack; onClicked: backend.back() }
            IconButton { glyph: "forward"; tip: qsTr("Forward"); enabled: backend.canGoForward; onClicked: backend.forward() }
            IconButton { glyph: "up"; tip: qsTr("Up one folder"); enabled: backend.canGoUp; onClicked: backend.up() }
            PathBar {
                id: pathBar
                Layout.fillWidth: true
                Layout.minimumWidth: 120
                Layout.preferredHeight: 32
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                onFinished: win.focusFiles()
            }
            DriftField {
                id: filterField
                Layout.preferredWidth: 160
                glyph: "search"
                hint: qsTr("Filter")
                clearable: true
                onEdited: win.folder.filter = text
                onEscaped: { text = ""; win.focusFiles() }
                onAccepted: win.focusFiles()
                onMoved: by => { if (by > 0) win.focusFiles() }
            }
            SegmentedSwitch {
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                current: backend.viewMode === 1 ? 1 : 0
                choices: [{ glyph: "list", tip: qsTr("List") }, { glyph: "grid", tip: qsTr("Icons") }]
                onPicked: index => backend.viewMode = index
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
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.rightMargin: 8
            spacing: 8
            PlacesPane {
                Layout.preferredWidth: 200
                Layout.fillHeight: true
            }
            FilePane {
                id: pane
                Layout.fillWidth: true
                Layout.fillHeight: true
                chooserMode: true
                onItemActivated: row => win.handleActivate(row)
                onNewFolderWanted: newFolderDialog.open()
                onFilterCleared: { filterField.text = ""; win.focusFiles() }
            }
        }

        // What it will be called, which files to show, and the answer
        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 60
            Layout.leftMargin: 16
            Layout.rightMargin: 8
            spacing: 8

            DriftField {
                id: saveName
                visible: win.isSave
                Layout.fillWidth: true
                Layout.preferredHeight: 36
                hint: qsTr("File name")
                onAccepted: if (win.canAccept) win.confirmSelection()
                onEscaped: chooser.cancel()
            }
            Label {
                visible: !win.isSave
                Layout.fillWidth: true
                font.pixelSize: 12
                color: theme.dim
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                text: win.folder.selectedCount > 0 ? qsTr("%Ln selected", "", win.folder.selectedCount)
                                                   : qsTr("%Ln items", "", win.folder.count)
            }
            DriftButton {
                id: kinds
                visible: chooser.filters.length > 0 && !win.pickingDir
                Layout.maximumWidth: Math.min(240, win.width * 0.3)
                implicitHeight: 36
                text: chooser.filters.length > chooser.activeFilter && chooser.activeFilter >= 0 ? chooser.filters[chooser.activeFilter].label : ""
                onClicked: kindMenu.popup(kinds, 0, -kindMenu.height - 4)
                DriftMenu {
                    id: kindMenu
                    Repeater {
                        model: chooser.filters
                        delegate: DriftMenuItem {
                            required property int index
                            required property var modelData
                            text: modelData.label
                            checkable: true
                            checked: chooser.activeFilter === index
                            onTriggered: chooser.activeFilter = index
                        }
                    }
                }
            }
            DriftButton { implicitHeight: 36; text: qsTr("Cancel"); onClicked: chooser.cancel() }
            DriftButton {
                implicitHeight: 36
                tone: "primary"
                text: chooser.acceptLabel
                enabled: win.canAccept
                onClicked: win.confirmSelection()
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

    DriftDialog {
        id: overwriteDialog
        title: qsTr("%1 is already here").arg(saveName.text.trim())
        subtitle: qsTr("Saving replaces it.")
        onClosed: saveName.input.forceActiveFocus()
        actions: [
            DriftButton { text: qsTr("Cancel"); onClicked: overwriteDialog.reject() },
            DriftButton {
                text: qsTr("Replace")
                tone: "danger"
                onClicked: { overwriteDialog.accept(); chooser.acceptPaths([win.pendingOverwritePath]) }
            }
        ]
    }
}
