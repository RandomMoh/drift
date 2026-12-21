import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// File or folder properties with semantic icon, executable permission toggle,
// trash metadata, and responsive clamping for small windows.
Dialog {
    id: dlg
    objectName: "propertiesDialog"
    property var info: ({})

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 20
    width: Math.min(460, Overlay.overlay ? Overlay.overlay.width - 32 : 460)
    height: Math.min(propCol.implicitHeight + 104, Overlay.overlay ? Overlay.overlay.height - 32 : 520)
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
            text: qsTr("Close")
            flat: true
            Material.roundedScale: theme.radius
            Material.foreground: theme.accent
            DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
        }
    }

    function show(values) {
        info = values
        if (values && values.isDir && values.path)
            backend.measureFolderSize(values.path)
        open()
    }

    readonly property string folderSizeText: {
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

    SmoothScroller { id: propScroller; view: propFlick }

    Flickable {
        id: propFlick
        anchors.fill: parent
        contentHeight: propCol.implicitHeight
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: DriftScrollBar {}

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => propScroller.wheel(event)
        }

        ColumnLayout {
            id: propCol
            width: parent.width
            spacing: 14
            LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
            LayoutMirroring.childrenInherit: true

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                FileIcon {
                    Layout.preferredWidth: 42
                    Layout.preferredHeight: 42
                    kind: dlg.info.kind || (dlg.info.isDir ? "folder" : "file")
                    path: dlg.info.path || ""
                    preview: true
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    Label {
                        Layout.fillWidth: true
                        text: dlg.info.name || ""
                        font.pixelSize: 16
                        font.weight: Font.DemiBold
                        wrapMode: Text.WrapAnywhere
                    }
                    Label {
                        Layout.fillWidth: true
                        text: dlg.info.type || ""
                        font.pixelSize: 12
                        color: theme.dim
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: theme.line
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: [
                        { label: qsTr("Size"), value: dlg.info.isDir ? dlg.folderSizeText : dlg.info.size, mono: true },
                        { label: qsTr("Contains"), value: dlg.info.contents, mono: false },
                        { label: qsTr("Location"), value: dlg.info.location, mono: true },
                        { label: qsTr("Original location"), value: dlg.info.trashOriginal, mono: true },
                        { label: qsTr("Deleted"), value: dlg.info.trashDeleted, mono: true },
                        { label: qsTr("Links to"), value: dlg.info.linkTarget, mono: true },
                        { label: qsTr("Modified"), value: dlg.info.modified, mono: false },
                        { label: qsTr("Owner"), value: dlg.info.owner, mono: true },
                        { label: qsTr("Permissions"), value: dlg.info.permissions, mono: true }
                    ]
                    delegate: RowLayout {
                        id: line
                        required property var modelData
                        visible: !!modelData.value
                        Layout.fillWidth: true
                        spacing: 16
                        Label {
                            Layout.preferredWidth: 112
                            Layout.alignment: Qt.AlignTop
                            text: line.modelData.label
                            font.pixelSize: 12
                            color: theme.dim
                        }
                        Label {
                            Layout.fillWidth: true
                            text: line.modelData.value || ""
                            font.family: line.modelData.mono ? theme.monoFont : font.family
                            font.pixelSize: 12
                            wrapMode: line.modelData.mono ? Text.WrapAnywhere : Text.WordWrap
                        }
                    }
                }
            }

            CheckBox {
                visible: !dlg.info.isDir && !!dlg.info.path
                text: qsTr("Allow executing as program")
                font.pixelSize: 12
                padding: 0
                checked: !!dlg.info.isExecutable
                onToggled: {
                    if (backend.setExecutable(dlg.info.path, checked))
                        dlg.info = backend.properties(dlg.info.path)
                }
            }
        }
    }
}
