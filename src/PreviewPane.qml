import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The inspector: what the selected file looks like and what is known about
// it, or what the open folder is made of when nothing is selected.
Item {
    id: root
    objectName: "previewPane"
    signal openWithRequested(var paths)

    readonly property var folder: backend.activeModel
    readonly property int picked: folder.selectedCount
    readonly property string targetPath: picked === 1 ? folder.firstSelectedPath : (picked === 0 ? backend.activePath : "")
    readonly property var info: backend.previewInfo
    readonly property bool measured: !!info.isDir && !!info.path && backend.measuredPath === info.path
    readonly property string sizeText: {
        if (!info.isDir)
            return info.size || ""
        if (!measured)
            return ""
        return backend.measuringSize ? qsTr("Calculating…")
                                     : (backend.measuredBytes >= 0 ? backend.formatSize(backend.measuredBytes) : "")
    }

    Timer {
        id: previewDebounce
        interval: 60
        onTriggered: if (root.visible) backend.requestPreview(root.targetPath)
    }
    Timer {
        id: measureDebounce
        interval: 140
        onTriggered: {
            if (root.visible && root.info.isDir && root.info.path && root.info.path === root.targetPath)
                backend.measureFolderSize(root.info.path)
        }
    }
    onVisibleChanged: {
        previewDebounce.stop()
        measureDebounce.stop()
        if (visible)
            backend.requestPreview(targetPath)
    }
    onTargetPathChanged: if (visible) previewDebounce.restart()
    Connections {
        target: backend
        function onPreviewInfoChanged() {
            if (root.visible && root.info.isDir && root.info.path === root.targetPath)
                measureDebounce.restart()
        }
    }

    SmoothScroller { id: scroller; view: flick }
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: content.implicitHeight + 16
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: DriftScrollBar {}
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        // Several selected
        ColumnLayout {
            visible: root.picked > 1
            x: 16
            width: parent.width - 32
            spacing: 4
            Label {
                Layout.fillWidth: true
                Layout.topMargin: 8
                text: qsTr("%Ln selected", "", root.picked)
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 15
                font.weight: Font.Medium
            }
            Label {
                visible: root.folder.selectedBytes > 0
                Layout.fillWidth: true
                text: backend.formatSize(root.folder.selectedBytes)
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 13
                font.features: ({ "tnum": 1 })
                color: theme.dim
            }
        }

        // One file, or a folder
        ColumnLayout {
            id: content
            visible: root.picked <= 1 && !!root.info.name
            x: 16
            width: parent.width - 32
            spacing: 16

            // The thing itself
            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: root.info.textSnippet ? 216 : (root.info.isImage ? Math.min(width, 216) : 128)

                Image {
                    id: shot
                    visible: !!root.info.isImage
                    anchors.fill: parent
                    asynchronous: true
                    fillMode: Image.PreserveAspectFit
                    sourceSize: Qt.size(512, 512)
                    source: root.info.isImage && root.info.path ? backend.thumbSource(root.info.path, root.info.stamp || "") : ""
                    Rectangle {
                        anchors.centerIn: parent
                        width: shot.paintedWidth
                        height: shot.paintedHeight
                        visible: shot.status === Image.Ready
                        color: "transparent"
                        border.width: 1
                        border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.16)
                    }
                }
                Rectangle {
                    visible: !root.info.isImage && !!root.info.textSnippet
                    anchors.fill: parent
                    radius: theme.controlRadius
                    color: theme.paper
                    Label {
                        anchors.fill: parent
                        anchors.margins: 12
                        text: root.info.textSnippet || ""
                        textFormat: Text.PlainText
                        font.family: theme.monoFont
                        font.pixelSize: 11
                        color: theme.light ? theme.paperInk : theme.soft
                        wrapMode: Text.WrapAnywhere
                        elide: Text.ElideRight
                        lineHeight: 1.3
                    }
                }
                FileIcon {
                    visible: !root.info.isImage && !root.info.textSnippet
                    anchors.centerIn: parent
                    width: 112
                    height: 112
                    kind: root.info.kind || "file"
                    path: root.info.path || ""
                    emblem: root.info.emblem || ""
                    stamp: root.info.stamp || ""
                    preview: true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                Label {
                    Layout.fillWidth: true
                    text: root.info.name || ""
                    horizontalAlignment: Text.AlignLeft
                    font.pixelSize: 15
                    font.weight: Font.Medium
                    wrapMode: Text.Wrap
                    maximumLineCount: 3
                    elide: Text.ElideRight
                }
                Label {
                    Layout.fillWidth: true
                    text: root.info.type || ""
                    horizontalAlignment: Text.AlignLeft
                    font.pixelSize: 13
                    color: theme.dim
                    elide: Text.ElideRight
                }
            }

            Flow {
                Layout.fillWidth: true
                spacing: 8
                visible: root.picked === 1
                component Act: DriftButton { implicitHeight: 28; implicitWidth: Math.max(56, implicitContentWidth + 24) }
                Act { text: qsTr("Open"); onClicked: backend.openSelected() }
                Act { visible: !root.info.isDir; text: qsTr("Open with…"); onClicked: root.openWithRequested([root.info.path]) }
                Act { visible: backend.inTrash; text: qsTr("Restore"); onClicked: backend.restoreSelected() }
                Act { visible: !!root.info.isArchive && !backend.inTrash; text: qsTr("Extract here"); onClicked: backend.extractArchive(root.info.path) }
            }

            MakeupBar {
                visible: root.measured && !backend.measuringSize && backend.measuredKinds.length > 0
                Layout.fillWidth: true
                parts: root.measured ? backend.measuredKinds : []
            }

            FactList {
                Layout.fillWidth: true
                labelWidth: 80
                facts: [
                    { label: qsTr("Size"), value: root.sizeText },
                    { label: qsTr("Contains"), value: root.info.contents },
                    { label: qsTr("Modified"), value: root.info.modified },
                    { label: qsTr("Original location"), value: root.info.trashOriginal, mono: true },
                    { label: qsTr("Deleted"), value: root.info.trashDeleted },
                    { label: qsTr("Links to"), value: root.info.linkTarget, mono: true },
                    { label: qsTr("Owner"), value: root.info.owner },
                    { label: qsTr("Permissions"), value: root.info.permissions, mono: true }
                ]
            }
        }
    }
}
