import QtQuick
import QtQuick.Controls

// A single line of input: an optional icon, a hint while it is empty, a clear
// button once it isn't, and a red edge when what it holds can't be used.
Rectangle {
    id: root
    property alias text: line.text
    property alias input: line
    property string inputName: ""
    property string glyph: ""
    property string hint: ""
    property bool mono: false
    property bool clearable: false
    property bool wrong: false
    readonly property bool active: line.activeFocus
    signal edited()
    signal accepted()
    signal escaped()
    // The arrow keys, for the list a search field drives: -1 up, 1 down.
    signal moved(int by)

    function focusInput() {
        line.forceActiveFocus()
        line.selectAll()
    }

    implicitWidth: 200
    implicitHeight: 32
    radius: theme.controlRadius
    color: theme.background
    border.width: 1
    border.color: wrong ? theme.colors.red : (active ? theme.accent : theme.line)
    Behavior on border.color { ColorAnimation { duration: 120 } }

    Glyph {
        id: lead
        visible: root.glyph !== ""
        anchors.left: parent.left
        anchors.leftMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 16
        height: 16
        name: root.glyph || "search"
        color: root.active ? theme.soft : theme.dim
    }
    TextInput {
        id: line
        objectName: root.inputName
        anchors.fill: parent
        anchors.leftMargin: lead.visible ? 32 : 10
        anchors.rightMargin: clear.visible ? 28 : 10
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        font.pixelSize: 13
        font.family: root.mono ? theme.monoFont : theme.uiFont
        clip: true
        selectByMouse: true
        onTextChanged: root.edited()
        onAccepted: root.accepted()
        Keys.onEscapePressed: root.escaped()
        Keys.onDownPressed: root.moved(1)
        Keys.onUpPressed: root.moved(-1)

        Label {
            visible: !line.text
            anchors.fill: parent
            verticalAlignment: Text.AlignVCenter
            text: root.hint
            horizontalAlignment: Text.AlignLeft
            color: theme.dim
            font: line.font
            elide: Text.ElideRight
        }
    }
    IconButton {
        id: clear
        visible: root.clearable && line.text !== ""
        anchors.right: parent.right
        anchors.rightMargin: 4
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 24
        implicitHeight: 24
        iconSize: 12
        glyph: "close"
        tip: qsTr("Clear")
        onClicked: { line.text = ""; line.forceActiveFocus() }
    }
}
