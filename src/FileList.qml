import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The folder as rows: name, when it changed, how big, what kind. Click the
// headings to sort.
FocusScope {
    id: root
    objectName: "fileListScope"
    signal menuRequested(int row)

    readonly property var folder: backend.model
    readonly property bool wide: width > 880

    function modifiersOf(mouse) {
        return (mouse.modifiers & Qt.ControlModifier) ? 1 : ((mouse.modifiers & Qt.ShiftModifier) ? 2 : 0)
    }

    component HeadingCell: Item {
        id: cell
        property string text
        property int column
        property bool alignRight: false
        implicitHeight: 34
        Row {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: cell.alignRight ? undefined : parent.left
            anchors.right: cell.alignRight ? parent.right : undefined
            spacing: 4
            Label {
                text: cell.text
                font.pixelSize: 12
                font.weight: Font.DemiBold
                color: root.folder.sortColumn === cell.column ? theme.foreground : theme.dim
                anchors.verticalCenter: parent.verticalCenter
            }
            Glyph {
                visible: root.folder.sortColumn === cell.column
                width: 12
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                name: root.folder.sortDescending ? "sortDown" : "sortUp"
                color: theme.foreground
                strokeWidth: 2.5
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.folder.sortBy(cell.column)
        }
    }

    Item {
        id: headings
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: 34
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 22
            anchors.rightMargin: 22
            spacing: 12
            Item { Layout.preferredWidth: 22 }
            HeadingCell { Layout.fillWidth: true; text: qsTr("Name"); column: 0 }
            HeadingCell { Layout.preferredWidth: 170; text: qsTr("Modified"); column: 1 }
            HeadingCell { Layout.preferredWidth: 80; text: qsTr("Size"); column: 2; alignRight: true }
            HeadingCell { Layout.preferredWidth: 170; text: qsTr("Type"); column: 3; visible: root.wide }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: 1
            color: theme.line
        }
    }

    ListView {
        id: list
        objectName: "fileList"
        anchors.top: headings.bottom
        anchors.bottom: parent.bottom
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 4
        clip: true
        model: root.folder
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        ScrollBar.vertical: ScrollBar {}

        // The empty space under the rows: a click there lets go of the
        // selection, a right click asks for the folder's own menu.
        TapHandler {
            acceptedButtons: Qt.LeftButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection() }
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: { root.forceActiveFocus(); root.folder.clearSelection(); root.menuRequested(-1) }
        }

        delegate: Item {
            id: row
            required property int index
            required property string name
            required property string path
            required property string kind
            required property string sizeText
            required property string modifiedText
            required property string typeText
            required property bool isDir
            required property bool selected
            required property bool hidden
            width: ListView.view.width
            height: 38

            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                radius: Math.min(6, theme.radius)
                color: row.selected ? theme.selected : (hover.hovered ? theme.hover : "transparent")
                Behavior on color { ColorAnimation { duration: 90 } }
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                spacing: 12
                opacity: row.hidden ? 0.55 : 1
                FileIcon {
                    Layout.preferredWidth: 22
                    Layout.preferredHeight: 22
                    kind: row.kind
                    path: row.path
                }
                Label {
                    Layout.fillWidth: true
                    text: row.name
                    elide: Text.ElideMiddle
                    font.pixelSize: 14
                }
                Label {
                    Layout.preferredWidth: 170
                    text: row.modifiedText
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    color: theme.dim
                }
                Label {
                    Layout.preferredWidth: 80
                    text: row.sizeText
                    horizontalAlignment: Text.AlignRight
                    font.pixelSize: 13
                    color: theme.dim
                }
                Label {
                    visible: root.wide
                    Layout.preferredWidth: 170
                    text: row.typeText
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    color: theme.dim
                }
            }
            HoverHandler { id: hover }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onPressed: mouse => {
                    root.forceActiveFocus()
                    if (mouse.button === Qt.RightButton) {
                        if (!row.selected)
                            root.folder.select(row.index, 0)
                        root.menuRequested(row.index)
                    } else {
                        root.folder.select(row.index, root.modifiersOf(mouse))
                    }
                }
                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) backend.activate(row.index) }
            }
        }
    }

    Connections {
        target: root.folder
        function onCurrentChanged() {
            const row = root.folder.currentRow
            if (row >= 0)
                list.positionViewAtIndex(row, ListView.Contain)
        }
    }

    Keys.onPressed: event => {
        const extend = (event.modifiers & Qt.ShiftModifier) !== 0
        const page = Math.max(1, Math.floor(list.height / 38) - 1)
        switch (event.key) {
        case Qt.Key_Down: root.folder.step(1, extend); break
        case Qt.Key_Up: root.folder.step(-1, extend); break
        case Qt.Key_PageDown: root.folder.step(page, extend); break
        case Qt.Key_PageUp: root.folder.step(-page, extend); break
        case Qt.Key_Home: root.folder.selectEdge(false, extend); break
        case Qt.Key_End: root.folder.selectEdge(true, extend); break
        case Qt.Key_Return:
        case Qt.Key_Enter: backend.openSelected(); break
        default: event.accepted = false; return
        }
        event.accepted = true
    }
}
