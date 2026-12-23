import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// One line of a menu: icon, words, and the key that does the same.
MenuItem {
    id: mi
    property string glyph: ""
    property string shortcutText: ""
    property bool danger: false
    readonly property bool lit: enabled && (hovered || highlighted)
    readonly property color ink: danger ? theme.colors.red : theme.foreground

    hoverEnabled: true
    implicitHeight: visible ? 32 : 0
    height: implicitHeight
    padding: 0
    indicator: Item { implicitWidth: 0; implicitHeight: 0 }
    opacity: enabled ? 1 : 0.4

    background: Rectangle {
        radius: theme.controlRadius
        color: !mi.lit ? "transparent"
             : (mi.danger ? Qt.rgba(theme.colors.red.r, theme.colors.red.g, theme.colors.red.b, 0.16) : theme.line)
    }
    contentItem: RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 8
        anchors.rightMargin: 8
        spacing: 8

        Item {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            Glyph {
                anchors.fill: parent
                visible: mi.checkable ? mi.checked : mi.glyph !== ""
                name: mi.checkable ? "check" : mi.glyph
                color: mi.danger ? theme.colors.red : (mi.checkable ? theme.accentInk : (mi.lit ? theme.foreground : theme.dim))
            }
        }
        Label {
            Layout.fillWidth: true
            text: mi.text
            horizontalAlignment: Text.AlignLeft
            font.pixelSize: 13
            color: mi.ink
            elide: Text.ElideRight
            verticalAlignment: Text.AlignVCenter
        }
        Label {
            visible: mi.shortcutText !== "" && mi.width >= 190
            text: mi.shortcutText
            font.pixelSize: 12
            color: theme.dim
            verticalAlignment: Text.AlignVCenter
        }
    }
}
