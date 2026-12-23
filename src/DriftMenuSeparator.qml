import QtQuick
import QtQuick.Controls

MenuSeparator {
    implicitHeight: visible ? 9 : 0
    height: implicitHeight
    padding: 0
    topPadding: 4
    bottomPadding: 4
    leftPadding: 8
    rightPadding: 8
    background: Item {}
    contentItem: Rectangle {
        implicitHeight: 1
        color: theme.line
    }
}
