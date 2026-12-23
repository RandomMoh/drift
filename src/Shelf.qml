import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Things put aside on the way: gather them from any folder, then copy or move
// them all to where you end up. Files can be dropped here and dragged off it.
Rectangle {
    id: root
    objectName: "shelf"
    readonly property bool holding: backend.shelf.length > 0
    readonly property bool roomy: width > 560
    implicitHeight: 48
    radius: theme.panelRadius
    color: catcher.containsDrag ? theme.selected : theme.elevated
    border.width: 1
    border.color: catcher.containsDrag ? theme.accent : theme.line
    Behavior on color { ColorAnimation { duration: 120 } }

    DropArea {
        id: catcher
        anchors.fill: parent
        onDropped: drop => {
            if (drop.hasUrls) {
                backend.shelve(drop.urls.map(u => u.toString()))
                drop.accept(Qt.CopyAction)
            }
        }
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 16
        anchors.rightMargin: 8
        spacing: 8

        Label {
            visible: root.roomy
            text: qsTr("Shelf")
            font.pixelSize: 13
            font.weight: Font.Medium
        }
        Label {
            visible: root.roomy
            Layout.rightMargin: 8
            text: backend.shelf.length
            font.pixelSize: 13
            font.features: ({ "tnum": 1 })
            color: theme.dim
        }
        ListView {
            id: row
            Layout.fillWidth: true
            Layout.fillHeight: true
            orientation: ListView.Horizontal
            spacing: 4
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: backend.shelf
            onCountChanged: Qt.callLater(positionViewAtEnd)
            delegate: Item {
                id: chip
                required property var modelData
                width: Math.min(160, 40 + label.implicitWidth + 12)
                height: ListView.view.height

                Item {
                    id: dragged
                    Drag.dragType: Drag.Automatic
                    Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
                    Drag.hotSpot.x: 24
                    Drag.hotSpot.y: 22
                    Drag.onDragFinished: dragged.Drag.active = false
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: 8
                    anchors.bottomMargin: 8
                    radius: theme.controlRadius
                    color: over.hovered ? theme.line : "transparent"
                }
                FileIcon {
                    id: icon
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    width: 24
                    height: 24
                    kind: chip.modelData.kind
                    path: chip.modelData.path
                    mark: chip.modelData.mark
                    preview: true
                }
                Label {
                    id: label
                    anchors.left: icon.right
                    anchors.leftMargin: 8
                    anchors.right: parent.right
                    anchors.rightMargin: over.hovered ? 28 : 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: chip.modelData.name
                    horizontalAlignment: Text.AlignLeft
                    font.pixelSize: 12
                    elide: Text.ElideMiddle
                }
                HoverHandler { id: over }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    drag.target: dragged
                    drag.threshold: 10
                    cursorShape: Qt.PointingHandCursor
                    onClicked: backend.revealPath(chip.modelData.path)
                    drag.onActiveChanged: {
                        if (drag.active) {
                            dragged.Drag.mimeData = { "text/uri-list": backend.uriListForPaths([chip.modelData.path]) }
                            dragged.Drag.imageSource = backend.dragPreviewSource([chip.modelData.path])
                        }
                        dragged.Drag.active = drag.active
                    }
                }
                IconButton {
                    visible: over.hovered
                    anchors.right: parent.right
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: 20
                    implicitHeight: 20
                    iconSize: 12
                    glyph: "close"
                    tip: qsTr("Take off the shelf")
                    onClicked: backend.unshelve(chip.modelData.path)
                }
            }
        }
        DriftButton {
            text: root.roomy ? qsTr("Copy here") : qsTr("Copy")
            enabled: root.holding && !backend.inTrash
            onClicked: backend.takeFromShelf(true)
        }
        DriftButton {
            text: root.roomy ? qsTr("Move here") : qsTr("Move")
            tone: "primary"
            enabled: root.holding && !backend.inTrash
            onClicked: backend.takeFromShelf(false)
        }
        IconButton {
            glyph: "close"
            tip: qsTr("Clear the shelf")
            onClicked: backend.clearShelf()
        }
    }
}
