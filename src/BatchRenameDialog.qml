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
        findField.focusInput()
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

        component BatchInput: Rectangle {
            id: inpBox
            property alias text: inp.text
            property string placeholder: ""
            signal edited()
            function focusInput() { inp.forceActiveFocus() }

            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
            color: theme.background
            border.color: inp.activeFocus ? theme.accent : theme.borderSubtle
            border.width: 1
            Behavior on border.color { ColorAnimation { duration: 100 } }

            TextInput {
                id: inp
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: theme.foreground
                selectionColor: theme.accent
                selectedTextColor: theme.accentForeground
                font.pixelSize: 13
                clip: true
                selectByMouse: true
                onTextChanged: inpBox.edited()
                Keys.onEscapePressed: dlg.reject()
                Label {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: inpBox.placeholder
                    color: theme.dim
                    font: parent.font
                }
            }
        }

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 10
            rowSpacing: 8

            BatchInput { id: findField; placeholder: qsTr("Find"); onEdited: dlg.refreshPreview() }
            BatchInput { id: replaceField; placeholder: qsTr("Replace with"); onEdited: dlg.refreshPreview() }
            BatchInput { id: prefixField; placeholder: qsTr("Prefix"); onEdited: dlg.refreshPreview() }
            BatchInput { id: suffixField; placeholder: qsTr("Suffix"); onEdited: dlg.refreshPreview() }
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

            SmoothScroller { id: batchScroller; view: batchList }

            ListView {
                id: batchList
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: dlg.previewRows
                spacing: 2
                ScrollBar.vertical: DriftScrollBar {}

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => batchScroller.wheel(event)
                }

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
