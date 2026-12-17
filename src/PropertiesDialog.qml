import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// What a file or folder is: its kind, size, place, dates and permissions.
Dialog {
    id: dlg
    objectName: "propertiesDialog"
    property var info: ({})

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 24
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
    standardButtons: Dialog.Close

    function show(values) {
        info = values
        open()
    }

    ColumnLayout {
        implicitWidth: 420
        spacing: 16
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        RowLayout {
            spacing: 14
            FileIcon {
                Layout.preferredWidth: 40
                Layout.preferredHeight: 40
                kind: dlg.info.isDir ? "folder" : "file"
            }
            Label {
                Layout.fillWidth: true
                text: dlg.info.name || ""
                font.pixelSize: 18
                font.weight: Font.DemiBold
                wrapMode: Text.WrapAnywhere
            }
        }

        GridLayout {
            columns: 2
            columnSpacing: 20
            rowSpacing: 8
            Repeater {
                model: [
                    { label: qsTr("Type"), value: dlg.info.type },
                    { label: qsTr("Size"), value: dlg.info.size },
                    { label: qsTr("Contains"), value: dlg.info.contents },
                    { label: qsTr("Location"), value: dlg.info.location },
                    { label: qsTr("Links to"), value: dlg.info.linkTarget },
                    { label: qsTr("Modified"), value: dlg.info.modified },
                    { label: qsTr("Owner"), value: dlg.info.owner },
                    { label: qsTr("Permissions"), value: dlg.info.permissions }
                ]
                delegate: RowLayout {
                    id: line
                    required property var modelData
                    visible: !!modelData.value
                    Layout.columnSpan: 2
                    Layout.fillWidth: true
                    spacing: 20
                    Label {
                        Layout.preferredWidth: 90
                        Layout.alignment: Qt.AlignTop
                        text: line.modelData.label
                        color: theme.dim
                    }
                    Label {
                        Layout.fillWidth: true
                        text: line.modelData.value || ""
                        wrapMode: Text.WrapAnywhere
                    }
                }
            }
        }
    }
}
