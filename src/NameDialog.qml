import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Asks for a name, for a new folder or a new file, and says why one can't be used.
DriftDialog {
    id: dlg
    objectName: "nameDialog"
    property string heading
    property string okText
    property string initial
    property string original
    property bool isFolder: false
    readonly property string problem: backend.nameError(field.text, original)
    signal submitted(string name)

    title: heading
    height: implicitHeaderHeight + implicitFooterHeight + form.implicitHeight
    onOpened: {
        field.text = initial
        field.input.forceActiveFocus()
        // A file's extension stays out of the selection, so typing keeps it.
        const dot = initial.lastIndexOf(".")
        field.input.select(0, (!isFolder && dot > 0) ? dot : initial.length)
    }
    onAccepted: submitted(field.text.trim())

    actions: [
        DriftButton { text: qsTr("Cancel"); onClicked: dlg.reject() },
        DriftButton { text: dlg.okText; tone: "primary"; enabled: dlg.problem === ""; onClicked: dlg.accept() }
    ]

    ColumnLayout {
        id: form
        width: parent.width
        spacing: 8
        DriftField {
            id: field
            inputName: "nameField"
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            hint: qsTr("Name")
            wrong: text !== "" && dlg.problem !== ""
            onAccepted: if (dlg.problem === "") dlg.accept()
            onEscaped: dlg.reject()
        }
        // Its line is always there, so the dialog doesn't jump while typing.
        Label {
            Layout.fillWidth: true
            opacity: field.wrong ? 1 : 0
            text: field.wrong ? dlg.problem : " "
            horizontalAlignment: Text.AlignLeft
            elide: Text.ElideRight
            font.pixelSize: 12
            color: theme.colors.red
        }
    }
}
