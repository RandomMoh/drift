import QtQuick
import QtQuick.Controls

// A shortcut drawn as the keys to press. "Ctrl+K" is two caps, and a " / "
// stands between two ways to do the same thing.
Row {
    id: root
    property string keys
    spacing: 4

    Repeater {
        model: {
            const out = []
            const ways = root.keys.split(" / ")
            for (let i = 0; i < ways.length; ++i) {
                if (i > 0)
                    out.push({ text: "/", cap: false })
                // A plus that is itself the key ends the shortcut.
                const parts = ways[i].endsWith("++") ? [ways[i].slice(0, -2), "+"] : ways[i].split("+")
                for (let j = 0; j < parts.length; ++j)
                    out.push({ text: parts[j], cap: true })
            }
            return out
        }
        delegate: Rectangle {
            id: cap
            required property var modelData
            width: modelData.cap ? Math.max(20, legend.implicitWidth + 10) : legend.implicitWidth + 4
            height: 20
            radius: theme.smallRadius
            color: modelData.cap ? theme.hover : "transparent"
            border.width: modelData.cap ? 1 : 0
            border.color: theme.line
            Label {
                id: legend
                anchors.centerIn: parent
                text: cap.modelData.text
                font.family: theme.monoFont
                font.pixelSize: 11
                color: cap.modelData.cap ? theme.soft : theme.dim
            }
        }
    }
}
