import QtQuick
import QtQuick.Controls

// A tooltip in the theme's own colors.
ToolTip {
    id: tip
    delay: 600
    padding: 0
    leftPadding: 8
    rightPadding: 8
    topPadding: 5
    bottomPadding: 5
    margins: 8
    enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic } }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
    background: Rectangle {
        radius: theme.smallRadius
        color: theme.elevated
        border.width: 1
        border.color: theme.line
    }
    contentItem: Label {
        text: tip.text
        font.pixelSize: 12
        color: theme.foreground
        wrapMode: Text.Wrap
    }
}
