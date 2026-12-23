import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// What a file or folder is, in full, with a switch for whether it can run.
DriftDialog {
    id: dlg
    objectName: "propertiesDialog"
    property var info: ({})
    wide: 460
    height: Math.min(facts.implicitHeight + 92, Overlay.overlay ? Overlay.overlay.height - 32 : 520)
    topPadding: 20

    actions: DriftButton { text: qsTr("Close"); onClicked: dlg.reject() }

    function show(values) {
        info = values
        if (values && values.isDir && values.path)
            backend.measureFolderSize(values.path)
        open()
    }

    readonly property string folderSizeText: {
        if (!info.isDir || !info.path || backend.measuredPath !== info.path)
            return ""
        if (backend.measuringSize)
            return qsTr("Calculating…")
        return backend.measuredBytes >= 0
               ? backend.formatSize(backend.measuredBytes) + " (" + qsTr("%Ln items", "", backend.measuredItems) + ")" : ""
    }

    SmoothScroller { id: scroller; view: flick }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: facts.implicitHeight
        clip: true
        interactive: false
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: DriftScrollBar {}
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        ColumnLayout {
            id: facts
            width: parent.width
            spacing: 16

            RowLayout {
                Layout.fillWidth: true
                spacing: 16
                FileIcon {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    kind: dlg.info.kind || (dlg.info.isDir ? "folder" : "file")
                    path: dlg.info.path || ""
                    preview: true
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 4
                    Label {
                        Layout.fillWidth: true
                        text: dlg.info.name || ""
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 15
                        font.weight: Font.Medium
                        wrapMode: Text.WrapAnywhere
                        maximumLineCount: 3
                        elide: Text.ElideMiddle
                    }
                    Label {
                        Layout.fillWidth: true
                        text: dlg.info.type || ""
                        horizontalAlignment: Text.AlignLeft
                        color: theme.dim
                        elide: Text.ElideRight
                    }
                }
            }

            FactList {
                Layout.fillWidth: true
                facts: [
                    { label: qsTr("Size"), value: dlg.info.isDir ? dlg.folderSizeText : dlg.info.size },
                    { label: qsTr("Contains"), value: dlg.info.contents },
                    { label: qsTr("Location"), value: dlg.info.location, mono: true },
                    { label: qsTr("Original location"), value: dlg.info.trashOriginal, mono: true },
                    { label: qsTr("Deleted"), value: dlg.info.trashDeleted },
                    { label: qsTr("Links to"), value: dlg.info.linkTarget, mono: true },
                    { label: qsTr("Modified"), value: dlg.info.modified },
                    { label: qsTr("Owner"), value: dlg.info.owner },
                    { label: qsTr("Permissions"), value: dlg.info.permissions, mono: true }
                ]
            }

            DriftCheck {
                visible: !dlg.info.isDir && !!dlg.info.path
                text: qsTr("Allow executing as program")
                checked: !!dlg.info.isExecutable
                onToggled: {
                    if (backend.setExecutable(dlg.info.path, checked))
                        dlg.info = backend.properties(dlg.info.path)
                }
            }
        }
    }
}
