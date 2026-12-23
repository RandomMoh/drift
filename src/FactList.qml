import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Label and value pairs in two columns. A pair without a value isn't shown.
ColumnLayout {
    id: root
    property var facts: []
    property int labelWidth: 112
    spacing: 8

    Repeater {
        model: root.facts
        delegate: RowLayout {
            id: fact
            required property var modelData
            visible: !!modelData.value
            Layout.fillWidth: true
            spacing: 12
            Label {
                Layout.preferredWidth: root.labelWidth
                Layout.alignment: Qt.AlignTop
                text: fact.modelData.label
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 12
                color: theme.dim
                wrapMode: Text.Wrap
            }
            Label {
                Layout.fillWidth: true
                text: fact.modelData.value || ""
                horizontalAlignment: Text.AlignLeft
                font.family: fact.modelData.mono ? theme.monoFont : theme.uiFont
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                wrapMode: fact.modelData.mono ? Text.WrapAnywhere : Text.Wrap
            }
        }
    }
}
