import QtQuick

// A small whole number with a button on either side. It can be typed too.
Rectangle {
    id: root
    property int value: 1
    property int from: 0
    property int to: 9999
    signal stepped(int to)
    function set(n) {
        const next = Math.max(from, Math.min(to, isNaN(n) ? value : n))
        if (next !== value)
            stepped(next)
        else
            box.text = String(value)
    }
    onValueChanged: if (box.text !== String(value)) box.text = String(value)

    implicitWidth: 112
    implicitHeight: 32
    radius: theme.controlRadius
    color: theme.background
    border.width: 1
    border.color: box.activeFocus ? theme.accent : theme.line

    IconButton {
        x: 2
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 28
        implicitHeight: 28
        glyph: "minus"
        tip: qsTr("Less")
        onClicked: root.set(root.value - 1)
    }
    TextInput {
        id: box
        anchors.fill: parent
        anchors.leftMargin: 32
        anchors.rightMargin: 32
        text: String(root.value)
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        font.pixelSize: 13
        font.features: ({ "tnum": 1 })
        selectByMouse: true
        validator: IntValidator { bottom: root.from; top: root.to }
        onEditingFinished: root.set(parseInt(text))
        Keys.onUpPressed: root.set(root.value + 1)
        Keys.onDownPressed: root.set(root.value - 1)
    }
    IconButton {
        x: parent.width - width - 2
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 28
        implicitHeight: 28
        glyph: "plus"
        tip: qsTr("More")
        onClicked: root.set(root.value + 1)
    }
}
