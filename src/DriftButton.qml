import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The one push button. `tone` says what it does: "plain", "primary" for the
// single main action, "danger" for what can't be taken back, "quiet" for one
// that sits inside running text.
AbstractButton {
    id: root
    property string tone: "plain"
    property string glyph: ""
    readonly property bool lit: hovered || visualFocus

    implicitHeight: 32
    implicitWidth: Math.max(tone === "quiet" ? 0 : 72, row.implicitWidth + leftPadding + rightPadding)
    leftPadding: tone === "quiet" ? 8 : 12
    rightPadding: leftPadding
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    opacity: enabled ? 1 : 0.4
    Accessible.name: text
    Keys.onReturnPressed: if (enabled) clicked()
    Keys.onEnterPressed: if (enabled) clicked()

    HoverHandler { cursorShape: Qt.PointingHandCursor }

    background: Rectangle {
        radius: theme.controlRadius
        color: {
            const red = theme.colors.red
            if (root.tone === "primary")
                return root.lit ? Qt.lighter(theme.accent, 1.08) : theme.accent
            if (root.tone === "danger")
                return Qt.rgba(red.r, red.g, red.b, root.lit ? 0.26 : 0.16)
            if (root.tone === "quiet")
                return root.lit ? theme.hover : "transparent"
            return root.lit ? theme.line : theme.hover
        }
        Behavior on color { ColorAnimation { duration: 120 } }

        // Only the keyboard draws the ring.
        Rectangle {
            visible: root.visualFocus
            anchors.fill: parent
            anchors.margins: -3
            radius: parent.radius + 3
            color: "transparent"
            border.width: 2
            border.color: theme.accent
        }
    }

    contentItem: Item {
        RowLayout {
            id: row
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width)
            spacing: 8
            scale: root.down ? 0.97 : 1
            Behavior on scale { NumberAnimation { duration: 90; easing.type: Easing.OutCubic } }
            Glyph {
                visible: root.glyph !== ""
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                name: root.glyph
                color: caption.color
            }
            Label {
                id: caption
                Layout.fillWidth: true
                text: root.text
                elide: Text.ElideRight
                font.pixelSize: 13
                font.weight: Font.Medium
                color: root.tone === "primary" ? theme.accentForeground
                     : root.tone === "danger" ? Qt.tint(theme.colors.red, Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.25))
                     : root.tone === "quiet" ? theme.accentInk : theme.foreground
            }
        }
    }
}
