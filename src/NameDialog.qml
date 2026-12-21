import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Asks for a name: for a new folder, new file, or rename. Validates live and
// clamps cleanly to narrow windows.
Dialog {
    id: dlg
    objectName: "nameDialog"
    property string heading
    property string okText
    property string initial
    property string original
    property bool isFolder: false
    readonly property string problem: backend.nameError(field.text, original)
    signal submitted(string name)

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    title: heading
    padding: 20
    width: Math.min(420, Overlay.overlay ? Overlay.overlay.width - 32 : 420)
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

    onOpened: {
        field.text = initial
        field.forceActiveFocus()
        // A file's extension stays out of the selection, so typing keeps it.
        const dot = initial.lastIndexOf(".")
        field.select(0, (!isFolder && dot > 0) ? dot : initial.length)
    }
    onAccepted: submitted(field.text.trim())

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
            text: dlg.okText
            flat: true
            enabled: dlg.problem === ""
            Material.roundedScale: theme.radius
            Material.foreground: theme.accent
            DialogButtonBox.buttonRole: DialogButtonBox.AcceptRole
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: 8
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
            color: theme.background
            border.color: field.text !== "" && dlg.problem !== ""
                          ? theme.colors.red
                          : (field.activeFocus ? theme.accent : theme.borderSubtle)
            border.width: 1
            Behavior on border.color { ColorAnimation { duration: 100 } }

            TextInput {
                id: field
                objectName: "nameField"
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
                onAccepted: if (dlg.problem === "") dlg.accept()
                Keys.onEscapePressed: dlg.reject()
                Label {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Name")
                    color: theme.dim
                    font: parent.font
                }
            }
        }
        Label {
            Layout.fillWidth: true
            visible: field.text !== "" && dlg.problem !== ""
            text: dlg.problem
            wrapMode: Text.Wrap
            font.pixelSize: 12
            color: theme.colors.red
        }
    }
}
