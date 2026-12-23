import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// Where you are, as words you can press. Each arrow opens the folders beside
// the next step, a drop on a name moves files there, and pressing the empty
// part (or Ctrl+L) lets you type a path, with Tab to complete it.
Item {
    id: root
    property bool editing: false
    signal finished()

    readonly property var allParts: backend.pathParts
    readonly property int startIndex: {
        // Drops the first steps until the rest fit, never cutting a word.
        const room = Math.max(80, width - 48)
        let used = 0, keep = 0
        for (let i = allParts.length - 1; i >= 0; --i) {
            const need = Math.min(180, measure.advanceWidth(allParts[i].name || "") + 16) + 16
            if (keep > 0 && used + need > room)
                break
            used += need
            ++keep
        }
        return Math.max(0, allParts.length - Math.max(1, keep))
    }
    FontMetrics { id: measure; font.pixelSize: 14 }

    function startEditing() {
        editing = true
        field.text = backend.activePath + (backend.activePath === "/" ? "" : "/")
        field.input.forceActiveFocus()
        field.input.selectAll()
    }
    function openBranch(path, current, at) {
        branches.current = current
        branches.names = []
        branches.path = path
        branches.x = Math.max(0, Math.min(at, root.width - branches.width))
        backend.listFolders(path)
    }

    // The empty part turns into a field when it is pressed.
    Rectangle {
        anchors.fill: parent
        visible: !root.editing
        radius: theme.controlRadius
        color: blank.containsMouse ? theme.hover : "transparent"
        Behavior on color { ColorAnimation { duration: 120 } }
        MouseArea {
            id: blank
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.IBeamCursor
            onClicked: root.startEditing()
        }
    }

    Row {
        id: crumbs
        objectName: "crumbs"
        visible: !root.editing
        anchors.left: parent.left
        height: parent.height

        Repeater {
            model: root.allParts.slice(root.startIndex)
            delegate: Row {
                id: crumb
                required property int index
                required property var modelData
                readonly property int place: root.startIndex + index
                readonly property bool last: place === root.allParts.length - 1
                height: root.height

                // Opens the folders this step was chosen from.
                Item {
                    visible: crumb.place > 0
                    width: visible ? 20 : 0
                    height: parent.height
                    Rectangle {
                        anchors.centerIn: parent
                        width: 20
                        height: 24
                        radius: theme.smallRadius
                        color: twig.containsMouse ? theme.line : "transparent"
                    }
                    Glyph {
                        anchors.centerIn: parent
                        width: 12
                        height: 12
                        name: "chevron"
                        color: twig.containsMouse ? theme.foreground : theme.dim
                        strokeWidth: 2
                    }
                    MouseArea {
                        id: twig
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openBranch(root.allParts[crumb.place - 1].path, crumb.modelData.path,
                                                   twig.mapToItem(root, 0, 0).x)
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: name.width + 16
                    height: 28
                    radius: theme.controlRadius
                    color: dropZone.containsDrag ? theme.selected : (press.containsMouse && !crumb.last ? theme.line : "transparent")
                    border.width: dropZone.containsDrag ? 1 : 0
                    border.color: theme.accent
                    Label {
                        id: name
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, crumb.last ? Math.max(64, root.width - crumb.x - 40) : 164)
                        text: crumb.modelData.name
                        elide: Text.ElideMiddle
                        font.pixelSize: 14
                        font.weight: crumb.last ? Font.Medium : Font.Normal
                        color: crumb.last || press.containsMouse ? theme.foreground : theme.dim
                    }
                    MouseArea {
                        id: press
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => mouse.button === Qt.MiddleButton ? backend.newTab(crumb.modelData.path)
                                                                            : backend.goTo(crumb.modelData.path)
                    }
                    DropArea {
                        id: dropZone
                        anchors.fill: parent
                        onDropped: drop => {
                            if (!drop.hasUrls)
                                return
                            backend.dropPaths(drop.urls.map(u => u.toString()), crumb.modelData.path, drop.proposedAction === Qt.CopyAction)
                            drop.accept()
                        }
                    }
                }
            }
        }
    }

    Connections {
        target: backend
        function onFoldersListed(path, names) {
            if (path === branches.path && branches.path !== "") {
                branches.names = names
                branches.open()
            } else if (path === field.folderWanted) {
                field.complete(names)
            }
        }
    }

    Popup {
        id: branches
        objectName: "pathBranches"
        property string path: ""
        property string current: ""
        property var names: []
        y: root.height + 4
        width: 240
        height: Math.min(names.length * 32 + 8, 392, Overlay.overlay ? Overlay.overlay.height - 72 : 392)
        padding: 4
        focus: true
        Material.roundedScale: theme.panelRadius
        onOpened: list.currentIndex = Math.max(0, names.indexOf(current.split("/").pop()))
        onClosed: path = ""
        function go(name) {
            const to = (path === "/" ? "" : path) + "/" + name
            close()
            backend.goTo(to)
        }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
            NumberAnimation { property: "y"; from: root.height - 4; to: root.height + 4; duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
        }
        exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
        background: Rectangle {
            color: theme.elevated
            border.width: 1
            border.color: theme.line
            radius: theme.panelRadius
        }
        contentItem: ListView {
            id: list
            clip: true
            focus: true
            model: branches.names
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: DriftScrollBar {}
            Keys.onReturnPressed: branches.go(branches.names[currentIndex])
            delegate: Rectangle {
                id: leaf
                required property int index
                required property string modelData
                readonly property bool here: branches.current === (branches.path === "/" ? "" : branches.path) + "/" + modelData
                width: ListView.view.width
                height: 32
                radius: theme.controlRadius
                color: leafArea.containsMouse || ListView.isCurrentItem ? theme.line : "transparent"
                FileIcon {
                    x: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    kind: "folder"
                }
                Label {
                    x: 36
                    width: parent.width - 44
                    height: parent.height
                    verticalAlignment: Text.AlignVCenter
                    text: leaf.modelData
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideMiddle
                    font.pixelSize: 13
                    font.weight: leaf.here ? Font.Medium : Font.Normal
                }
                MouseArea {
                    id: leafArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: branches.go(leaf.modelData)
                }
            }
        }
    }

    DriftField {
        id: field
        // The folder whose names Tab is waiting for.
        property string folderWanted: ""
        function complete(names) {
            folderWanted = ""
            const cut = text.lastIndexOf("/") + 1
            const typed = text.slice(cut)
            const fits = names.filter(n => n.toLowerCase().startsWith(typed.toLowerCase()))
            if (fits.length === 0)
                return
            let common = fits[0]
            for (const n of fits)
                while (!n.toLowerCase().startsWith(common.toLowerCase()))
                    common = common.slice(0, -1)
            text = text.slice(0, cut) + common + (fits.length === 1 ? "/" : "")
        }
        inputName: "pathField"
        visible: root.editing
        anchors.fill: parent
        mono: true
        onAccepted: {
            root.editing = false
            backend.goTo(text)
            root.finished()
        }
        onEscaped: {
            root.editing = false
            root.finished()
        }
        onActiveChanged: if (!active) root.editing = false
        input.Keys.onTabPressed: {
            const cut = text.lastIndexOf("/")
            if (cut < 0)
                return
            let folder = text.slice(0, cut) || "/"
            if (folder.startsWith("~"))
                folder = backend.placePath("home") + folder.slice(1)
            folderWanted = folder
            backend.listFolders(folder)
        }
    }
}
