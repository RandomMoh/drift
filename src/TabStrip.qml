import QtQuick
import QtQuick.Controls

// The open folders as index tabs. The one in front is cut from the same sheet
// as the files under it, so it is plain which folder they belong to.
Item {
    id: root
    property color sheet: theme.background
    implicitHeight: 36

    ListView {
        id: strip
        anchors.left: parent.left
        anchors.right: plus.left
        anchors.rightMargin: 4
        height: parent.height
        orientation: ListView.Horizontal
        interactive: contentWidth > width
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        model: backend.tabs
        currentIndex: backend.activeTab
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: Item {
            id: tab
            required property int index
            required property var modelData
            readonly property bool front: !!modelData.active
            width: Math.min(208, Math.max(112, strip.width / Math.max(1, backend.tabCount)))
            height: strip.height

            // The foot runs past the strip, so the rounded lower corners never show.
            Item {
                anchors.fill: parent
                clip: true
                Rectangle {
                    width: parent.width - 2
                    height: parent.height + radius
                    y: 2
                    radius: theme.panelRadius
                    color: tab.front ? root.sheet : (over.hovered ? theme.hover : "transparent")
                    border.width: 1
                    border.color: tab.front ? theme.line : "transparent"
                    Behavior on color { enabled: !tab.front; ColorAnimation { duration: 120 } }
                }
            }
            Glyph {
                id: mark
                x: 12
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 1
                width: 14
                height: 14
                name: "folder"
                color: tab.front ? theme.accentInk : theme.dim
                fill: tab.front ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.4) : "transparent"
            }
            Label {
                anchors.left: mark.right
                anchors.leftMargin: 8
                anchors.right: shut.left
                anchors.rightMargin: 4
                anchors.verticalCenter: mark.verticalCenter
                text: tab.modelData.title
                horizontalAlignment: Text.AlignLeft
                elide: Text.ElideRight
                font.pixelSize: 13
                color: tab.front ? theme.foreground : theme.dim
            }
            TapHandler {
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onTapped: (point, button) => button === Qt.MiddleButton ? backend.closeTab(tab.index) : backend.switchTab(tab.index)
            }
            IconButton {
                id: shut
                anchors.right: parent.right
                anchors.rightMargin: 8
                anchors.verticalCenter: mark.verticalCenter
                implicitWidth: 20
                implicitHeight: 20
                iconSize: 12
                opacity: tab.front || over.hovered ? 1 : 0
                glyph: "close"
                tip: qsTr("Close tab")
                onClicked: backend.closeTab(tab.index)
            }
            HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
            // Holding a drag over a tab brings that folder to the front.
            DropArea {
                anchors.fill: parent
                onContainsDragChanged: containsDrag ? wait.start() : wait.stop()
                Timer { id: wait; interval: 450; onTriggered: backend.switchTab(tab.index) }
            }
        }
    }
    IconButton {
        id: plus
        x: Math.min(root.width - width, strip.contentWidth + 4)
        anchors.verticalCenter: parent.verticalCenter
        implicitWidth: 28
        implicitHeight: 28
        glyph: "plus"
        tip: qsTr("New tab")
        onClicked: backend.newTab()
    }
}
