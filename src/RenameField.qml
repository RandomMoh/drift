import QtQuick

// The name of a file, open for typing right where it stands. Enter or a click
// elsewhere keeps the new name, Escape keeps the old one.
Rectangle {
    id: root
    property string name
    property string path
    property bool isDir: false
    property bool centered: false
    readonly property string problem: backend.nameError(line.text, name)
    signal finished()

    radius: theme.smallRadius
    color: theme.background
    border.color: problem !== "" ? theme.colors.red : theme.accent
    border.width: 1

    TextInput {
        id: line
        objectName: "inlineRenameField"
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 6
        verticalAlignment: TextInput.AlignVCenter
        horizontalAlignment: root.centered ? TextInput.AlignHCenter : TextInput.AlignLeft
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        font.pixelSize: root.centered ? 12 : 13
        clip: true
        selectByMouse: true
        text: root.name
        property bool committed: false
        property bool hadFocus: false
        Component.onCompleted: Qt.callLater(function() {
            if (!line)
                return
            line.forceActiveFocus()
            // A file's extension stays out of the selection, so typing keeps it.
            const dot = root.name.lastIndexOf(".")
            line.select(0, (!root.isDir && dot > 0) ? dot : root.name.length)
        })
        function finish(commit) {
            if (committed)
                return
            committed = true
            if (commit && root.problem === "" && text.trim() !== root.name)
                backend.rename(root.path, text.trim())
            root.finished()
        }
        onAccepted: finish(true)
        Keys.onEscapePressed: finish(false)
        onActiveFocusChanged: {
            if (activeFocus)
                hadFocus = true
            else if (hadFocus)
                finish(true)
        }
    }
}
