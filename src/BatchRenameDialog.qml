import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Multi-file batch rename dialog with find/replace, prefix/suffix, sequential
// numbering, and live before -> after preview with conflict detection.
Dialog {
    id: dlg
    objectName: "batchRenameDialog"
    property var targetPaths: []
    property var previewRows: []
    readonly property bool hasConflict: previewRows.some(r => !!r.conflict)
    readonly property bool hasChanges: previewRows.some(r => !!r.changed)

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 20
    width: Math.min(540, Overlay.overlay ? Overlay.overlay.width - 32 : 540)
    height: Math.min(520, Overlay.overlay ? Overlay.overlay.height - 32 : 520)
    title: qsTr("Batch rename")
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

    function show(paths) {
        if (!paths || paths.length < 2)
            return
        targetPaths = paths
        findField.text = ""
        replaceField.text = ""
        prefixField.text = ""
        suffixField.text = ""
        numberCheck.checked = false
        startSpin.value = 1
        refreshPreview()
        open()
        findField.forceActiveFocus()
    }

    function refreshPreview() {
        previewRows = backend.previewBatchRename(targetPaths, findField.text, replaceField.text,
                                                 prefixField.text, suffixField.text,
                                                 numberCheck.checked, startSpin.value)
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
            text: qsTr("Rename")
            flat: true
            enabled: dlg.hasChanges && !dlg.hasConflict
            Material.roundedScale: theme.radius
            Material.foreground: theme.accent
            onClicked: {
                const err = backend.applyBatchRename(dlg.targetPaths, findField.text, replaceField.text,
                                                     prefixField.text, suffixField.text,
                                                     numberCheck.checked, startSpin.value)
                if (err === "")
                    dlg.accept()
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 8

            TextField {
                id: findField
                Layout.fillWidth: true
                placeholderText: qsTr("Find")
                font.pixelSize: 13
                onTextChanged: dlg.refreshPreview()
            }
            TextField {
                id: replaceField
                Layout.fillWidth: true
                placeholderText: qsTr("Replace with")
                font.pixelSize: 13
                onTextChanged: dlg.refreshPreview()
            }
            TextField {
                id: prefixField
                Layout.fillWidth: true
                placeholderText: qsTr("Prefix")
                font.pixelSize: 13
                onTextChanged: dlg.refreshPreview()
            }
            TextField {
                id: suffixField
                Layout.fillWidth: true
                placeholderText: qsTr("Suffix")
                font.pixelSize: 13
                onTextChanged: dlg.refreshPreview()
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 12
            CheckBox {
                id: numberCheck
                text: qsTr("Add sequential number")
                font.pixelSize: 12
                padding: 0
                onToggled: dlg.refreshPreview()
            }
            Item { Layout.fillWidth: true }
            Label {
                visible: numberCheck.checked
                text: qsTr("Start at")
                font.pixelSize: 12
                color: theme.dim
            }
            SpinBox {
                id: startSpin
                visible: numberCheck.checked
                from: 0
                to: 9999
                value: 1
                editable: true
                onValueChanged: dlg.refreshPreview()
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
            color: theme.background
            border.color: dlg.hasConflict ? theme.colors.red : theme.borderSubtle
            border.width: 1

            ListView {
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                model: dlg.previewRows
                spacing: 2
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                delegate: RowLayout {
                    required property var modelData
                    width: ListView.view.width
                    height: 24
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        text: modelData.before
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        color: theme.dim
                        elide: Text.ElideMiddle
                    }
                    Label {
                        text: "->"
                        font.family: theme.monoFont
                        font.pixelSize: 11
                        color: theme.dim
                    }
                    Label {
                        Layout.fillWidth: true
                        text: modelData.after
                        font.family: theme.monoFont
                        font.pixelSize: 12
                        color: modelData.conflict ? theme.colors.red
                             : (modelData.changed ? theme.accent : theme.foreground)
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }
}
