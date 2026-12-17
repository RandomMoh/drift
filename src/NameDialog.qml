import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Asks for a name: for a new folder, or to rename something. It says what is
// wrong with a name as it is typed, so OK is only there for one that works.
Dialog {
    id: dlg
    objectName: "nameDialog"
    property string heading
    property string okText
    property string initial
    // What is being renamed; empty when making something new.
    property string original
    property bool isFolder: false
    readonly property string problem: backend.nameError(field.text, original)
    signal submitted(string name)

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    title: heading
    padding: 20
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
        implicitWidth: 380
        spacing: 8
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        TextField {
            id: field
            objectName: "nameField"
            Layout.fillWidth: true
            placeholderText: qsTr("Name")
            Material.accent: theme.accent
            onAccepted: if (dlg.problem === "") dlg.accept()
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
