import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Right-hand inspector pane showing image/text previews, metadata, and quick actions.
Rectangle {
    id: root
    objectName: "previewPane"
    color: theme.surface
    signal openWithRequested(var paths)
    signal closeRequested()

    readonly property var folder: backend.activeModel
    readonly property int picked: folder.selectedCount
    readonly property string targetPath: picked === 1 ? folder.firstSelectedPath : (picked === 0 ? backend.activePath : "")
    readonly property var info: backend.previewInfo
    readonly property string totalSizeText: {
        if (!info.isDir || !info.path)
            return ""
        if (backend.measuredPath === info.path) {
            if (backend.measuringSize)
                return qsTr("Calculating…")
            if (backend.measuredBytes >= 0)
                return backend.formatSize(backend.measuredBytes) + " (" + qsTr("%Ln items", "", backend.measuredItems) + ")"
        }
        return ""
    }

    Timer {
        id: previewDebounce
        interval: 60
        onTriggered: {
            if (!root.visible)
                return
            backend.requestPreview(root.targetPath)
        }
    }

    Timer {
        id: measureDebounce
        interval: 140
        onTriggered: {
            if (root.visible && root.info.isDir && root.info.path && root.info.path === root.targetPath)
                backend.measureFolderSize(root.info.path)
        }
    }

    function scheduleRefresh() {
        if (!visible) {
            previewDebounce.stop()
            measureDebounce.stop()
            return
        }
        previewDebounce.restart()
    }

    onVisibleChanged: {
        if (visible)
            backend.requestPreview(targetPath)
        else {
            previewDebounce.stop()
            measureDebounce.stop()
        }
    }
    onTargetPathChanged: scheduleRefresh()
    Connections {
        target: backend
        function onPreviewInfoChanged() {
            if (root.visible && root.info.isDir && root.info.path === root.targetPath)
                measureDebounce.restart()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 8
                Label {
                    Layout.fillWidth: true
                    text: root.picked > 1 ? qsTr("%Ln selected", "", root.picked) : qsTr("Inspector")
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    color: theme.dim
                }
                IconButton {
                    implicitWidth: 26
                    implicitHeight: 26
                    iconSize: 14
                    glyph: "close"
                    tip: qsTr("Close")
                    onClicked: root.closeRequested()
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: theme.line
            }
        }

        SmoothScroller { id: prevScroller; view: prevFlick }

        // Body
        Flickable {
            id: prevFlick
            Layout.fillWidth: true
            Layout.fillHeight: true
            contentHeight: contentCol.implicitHeight + 24
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            ScrollBar.vertical: DriftScrollBar {}

            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => prevScroller.wheel(event)
            }

            ColumnLayout {
                id: contentCol
                width: parent.width - 28
                x: 14
                y: 12
                spacing: 12

                // Multi-selection summary
                ColumnLayout {
                    visible: root.picked > 1
                    Layout.fillWidth: true
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        text: qsTr("%Ln selected", "", root.picked)
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                    }
                    Label {
                        visible: root.folder.selectedBytes > 0
                        Layout.fillWidth: true
                        text: backend.formatSize(root.folder.selectedBytes)
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        color: theme.dim
                    }
                }

                // Single item or folder preview
                ColumnLayout {
                    visible: root.picked <= 1 && !!root.info.name
                    Layout.fillWidth: true
                    spacing: 12

                    // Visual preview box (image thumbnail, text snippet, or centered icon)
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: root.info.isImage ? 172 : (root.info.textSnippet ? 160 : 88)
                        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
                        color: theme.background
                        border.color: theme.borderSubtle
                        border.width: 1
                        clip: true

                        Image {
                            visible: !!root.info.isImage
                            anchors.fill: parent
                            anchors.margins: 6
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(width * 2, height * 2)
                            source: root.info.isImage && root.info.path ? backend.thumbSource(root.info.path) : ""
                        }

                        Label {
                            visible: !root.info.isImage && !!root.info.textSnippet
                            anchors.fill: parent
                            anchors.margins: 10
                            text: root.info.textSnippet || ""
                            font.family: theme.monoFont
                            font.pixelSize: 11
                            color: theme.dim
                            wrapMode: Text.WrapAnywhere
                            elide: Text.ElideRight
                        }

                        FileIcon {
                            visible: !root.info.isImage && !root.info.textSnippet
                            anchors.centerIn: parent
                            width: 44
                            height: 44
                            kind: root.info.kind || "file"
                            path: root.info.path || ""
                        }
                    }

                    // Name & type
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        Label {
                            Layout.fillWidth: true
                            text: root.info.name || ""
                            font.pixelSize: 14
                            font.weight: Font.DemiBold
                            wrapMode: Text.WrapAnywhere
                            maximumLineCount: 3
                            elide: Text.ElideMiddle
                        }
                        Label {
                            Layout.fillWidth: true
                            text: root.info.type || ""
                            font.pixelSize: 12
                            color: theme.dim
                            elide: Text.ElideRight
                        }
                    }

                    // Action pills
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        visible: root.picked === 1

                        component MiniAction: Rectangle {
                            id: btn
                            property string label
                            signal clicked()
                            width: btnLbl.implicitWidth + 18
                            height: 26
                            radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                            color: btnArea.pressed ? theme.line : (btnArea.containsMouse ? theme.hover : theme.elevated)
                            border.color: theme.line
                            border.width: 1
                            Behavior on color { ColorAnimation { duration: 90 } }
                            Label {
                                id: btnLbl
                                anchors.centerIn: parent
                                text: btn.label
                                font.pixelSize: 12
                            }
                            MouseArea {
                                id: btnArea
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: btn.clicked()
                            }
                        }

                        MiniAction {
                            label: qsTr("Open")
                            onClicked: backend.openSelected()
                        }
                        MiniAction {
                            visible: !root.info.isDir
                            label: qsTr("Open with…")
                            onClicked: root.openWithRequested([root.info.path])
                        }
                        MiniAction {
                            visible: backend.inTrash
                            label: qsTr("Restore")
                            onClicked: backend.restoreSelected()
                        }
                        MiniAction {
                            visible: !!root.info.isArchive && !backend.inTrash
                            label: qsTr("Extract here")
                            onClicked: backend.extractArchive(root.info.path)
                        }
                        MiniAction {
                            label: qsTr("Copy path")
                            onClicked: backend.copyPath(root.info.path)
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 1
                        color: theme.line
                    }

                    // Key-value metadata
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        Repeater {
                            model: [
                                { label: qsTr("Size"), value: root.info.isDir ? root.totalSizeText : root.info.size, mono: true },
                                { label: qsTr("Contains"), value: root.info.contents, mono: false },
                                { label: qsTr("Modified"), value: root.info.modified, mono: false },
                                { label: qsTr("Original location"), value: root.info.trashOriginal, mono: true },
                                { label: qsTr("Deleted"), value: root.info.trashDeleted, mono: true },
                                { label: qsTr("Links to"), value: root.info.linkTarget, mono: true },
                                { label: qsTr("Owner"), value: root.info.owner, mono: true },
                                { label: qsTr("Permissions"), value: root.info.permissions, mono: true }
                            ]
                            delegate: ColumnLayout {
                                id: metaRow
                                required property var modelData
                                visible: !!modelData.value
                                Layout.fillWidth: true
                                spacing: 1
                                Label {
                                    text: metaRow.modelData.label
                                    font.pixelSize: 11
                                    color: theme.dim
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: metaRow.modelData.value || ""
                                    font.family: metaRow.modelData.mono ? theme.monoFont : font.family
                                    font.pixelSize: 12
                                    wrapMode: metaRow.modelData.mono ? Text.WrapAnywhere : Text.WordWrap
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
