import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Renames many at once: find and replace, text around the name, and numbers,
// with every name shown before and after.
DriftDialog {
    id: dlg
    objectName: "batchRenameDialog"
    property var targetPaths: []
    property var previewRows: []
    property int start: 1
    readonly property bool hasConflict: previewRows.some(r => !!r.conflict)
    readonly property int changes: previewRows.filter(r => !!r.changed).length

    title: qsTr("Rename %Ln items", "", targetPaths.length)
    subtitle: hasConflict ? qsTr("Two names would be the same") : ""
    wide: 560
    height: Math.min(560, Overlay.overlay ? Overlay.overlay.height - 32 : 560)

    function show(paths) {
        if (!paths || paths.length < 2)
            return
        targetPaths = paths
        for (const box of [findField, replaceField, prefixField, suffixField])
            box.text = ""
        numbered.checked = false
        start = 1
        refreshPreview()
        open()
        findField.focusInput()
    }
    function refreshPreview() {
        previewRows = backend.previewBatchRename(targetPaths, findField.text, replaceField.text,
                                                 prefixField.text, suffixField.text, numbered.checked, start)
    }
    function apply() {
        if (changes === 0 || hasConflict)
            return
        if (backend.applyBatchRename(targetPaths, findField.text, replaceField.text, prefixField.text,
                                     suffixField.text, numbered.checked, start) === "")
            accept()
    }

    actions: [
        DriftButton { text: qsTr("Cancel"); onClicked: dlg.reject() },
        DriftButton { text: qsTr("Rename"); tone: "primary"; enabled: dlg.changes > 0 && !dlg.hasConflict; onClicked: dlg.apply() }
    ]

    component Box: DriftField {
        Layout.fillWidth: true
        onEdited: dlg.refreshPreview()
        onAccepted: dlg.apply()
        onEscaped: dlg.reject()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        GridLayout {
            Layout.fillWidth: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8
            Box { id: findField; hint: qsTr("Find") }
            Box { id: replaceField; hint: qsTr("Replace with") }
            Box { id: prefixField; hint: qsTr("Before the name") }
            Box { id: suffixField; hint: qsTr("After the name") }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            spacing: 8
            DriftCheck {
                id: numbered
                text: qsTr("Number them")
                onToggled: dlg.refreshPreview()
            }
            Item { Layout.fillWidth: true }
            Label {
                visible: numbered.checked
                text: qsTr("Start at")
                font.pixelSize: 13
                color: theme.dim
            }
            Stepper {
                visible: numbered.checked
                value: dlg.start
                onStepped: to => { dlg.start = to; dlg.refreshPreview() }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: theme.controlRadius
            color: theme.background
            border.width: 1
            border.color: dlg.hasConflict ? theme.colors.red : theme.line

            SmoothScroller { id: scroller; view: names }
            ListView {
                id: names
                anchors.fill: parent
                anchors.margins: 8
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: dlg.previewRows
                ScrollBar.vertical: DriftScrollBar {}
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => scroller.wheel(event)
                }
                delegate: RowLayout {
                    id: pair
                    required property var modelData
                    width: ListView.view.width - 8
                    height: 28
                    spacing: 8
                    Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: pair.modelData.before
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 13
                        color: theme.dim
                        elide: Text.ElideMiddle
                    }
                    Glyph {
                        Layout.preferredWidth: 14
                        Layout.preferredHeight: 14
                        name: "forward"
                        color: pair.modelData.changed ? theme.dim : "transparent"
                    }
                    Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: 1
                        text: pair.modelData.after
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 13
                        color: pair.modelData.conflict ? theme.colors.red
                             : (pair.modelData.changed ? theme.foreground : theme.dim)
                        elide: Text.ElideMiddle
                    }
                }
            }
        }
    }
}
