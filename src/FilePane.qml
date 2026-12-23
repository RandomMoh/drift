import QtQuick
import QtQuick.Controls

// One sheet of files: the view that suits, what to say when it is empty, and
// in split view a heading that says which folder this side is.
Rectangle {
    id: root
    property int paneIndex: 0
    property var folder: backend.model
    property string panePath: backend.path
    property string renamingPath: ""
    property bool split: false
    readonly property bool front: !split || backend.activePane === paneIndex
    readonly property Item view: loader.item as Item
    signal menuRequested(int row, real mx, real my)
    signal renameFinished()
    signal newFolderWanted()
    signal filterCleared()
    signal closeWanted()
    // In a file dialog a double click answers it instead of opening the file.
    property bool chooserMode: false
    signal itemActivated(int row)

    function focusView() {
        if (view)
            view.forceActiveFocus()
    }

    color: theme.background
    radius: theme.panelRadius
    border.width: 1
    border.color: split && front ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.6) : theme.line
    Behavior on border.color { ColorAnimation { duration: 160 } }
    clip: true

    Item {
        id: heading
        visible: root.split
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? 36 : 0
        Label {
            anchors.left: parent.left
            anchors.leftMargin: 16
            anchors.right: closer.left
            anchors.verticalCenter: parent.verticalCenter
            text: root.panePath === "/" ? "/" : root.panePath.split("/").pop()
            horizontalAlignment: Text.AlignLeft
            font.pixelSize: 13
            font.weight: Font.Medium
            color: root.front ? theme.foreground : theme.dim
            elide: Text.ElideRight
        }
        TapHandler { onTapped: { backend.activePane = root.paneIndex; root.focusView() } }
        IconButton {
            id: closer
            visible: root.paneIndex === 1
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: 24
            implicitHeight: 24
            iconSize: 14
            glyph: "close"
            tip: qsTr("Close split pane")
            onClicked: root.closeWanted()
        }
    }

    Item {
        id: stage
        anchors.top: heading.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: 1
        clip: true

        Loader {
            id: loader
            anchors.fill: parent
            // A file dialog has no use for the map.
            sourceComponent: backend.viewMode === 1 ? gridView : (backend.viewMode === 2 && !root.chooserMode ? mapView : listView)
            onLoaded: if (root.front) root.focusView()
            transform: Translate { id: shift }
        }
        Component {
            id: listView
            FileList {
                folder: root.folder
                panePath: root.panePath
                paneIndex: root.paneIndex
                renamingPath: root.front ? root.renamingPath : ""
                onPaneFocused: p => backend.activePane = p
                onMenuRequested: (row, mx, my) => root.menuRequested(row, mx, my)
                onRenameFinished: root.renameFinished()
                chooserMode: root.chooserMode
                onItemActivated: row => root.itemActivated(row)
            }
        }
        Component {
            id: gridView
            FileGrid {
                folder: root.folder
                panePath: root.panePath
                paneIndex: root.paneIndex
                renamingPath: root.front ? root.renamingPath : ""
                onPaneFocused: p => backend.activePane = p
                onMenuRequested: (row, mx, my) => root.menuRequested(row, mx, my)
                onRenameFinished: root.renameFinished()
                chooserMode: root.chooserMode
                onItemActivated: row => root.itemActivated(row)
            }
        }

        Component {
            id: mapView
            SpaceMapView {
                folder: root.folder
                panePath: root.panePath
                paneIndex: root.paneIndex
                onPaneFocused: p => backend.activePane = p
                onMenuRequested: (row, mx, my) => root.menuRequested(row, mx, my)
            }
        }

        // Going into a folder comes from one side, coming out from the other.
        ParallelAnimation {
            id: turn
            property real from: 0
            NumberAnimation { target: shift; property: "x"; from: turn.from; to: 0; duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
            NumberAnimation { target: loader; property: "opacity"; from: 0.3; to: 1; duration: 160; easing.type: Easing.OutCubic }
        }
        function arrive(direction) {
            turn.from = direction * 16
            turn.restart()
        }
        Connections {
            target: backend
            enabled: root.paneIndex === 0
            function onPathChanged() {
                if (backend.navDirection !== 0 && backend.activePane === 0)
                    stage.arrive(backend.navDirection * (Qt.application.layoutDirection === Qt.RightToLeft ? -1 : 1))
            }
        }

        EmptyState {
            objectName: root.paneIndex === 0 ? "message" : "secondaryMessage"
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -16
            width: Math.min(360, parent.width - 32)
            trouble: root.folder.error !== ""
            text: root.folder.error !== "" ? root.folder.error
                : (root.folder.count === 0 && !root.folder.loading
                   ? (root.folder.filter !== "" ? qsTr("Nothing here matches “%1”").arg(root.folder.filter) : (backend.inTrash ? qsTr("The trash is empty") : qsTr("Nothing in here yet")))
                   : "")
            DriftButton {
                visible: root.folder.error === "" && root.folder.filter !== ""
                text: qsTr("Clear filter")
                onClicked: root.filterCleared()
            }
            DriftButton {
                visible: root.folder.error === "" && root.folder.filter === "" && !backend.inTrash && !root.chooserMode
                text: qsTr("New folder")
                glyph: "newFolder"
                onClicked: root.newFolderWanted()
            }
            DriftButton {
                visible: root.folder.error === "" && root.folder.filter === "" && backend.clipboardHasFiles && !backend.inTrash && !root.chooserMode
                text: qsTr("Paste")
                glyph: "paste"
                onClicked: { backend.activePane = root.paneIndex; backend.paste() }
            }
        }
    }
}
