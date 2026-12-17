import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The folder as rows: name, when it changed, how big, what kind. Click the
// headings to sort; drag a box over empty space to select.
FocusScope {
    id: root
    objectName: "fileListScope"
    signal menuRequested(int row)

    readonly property var folder: backend.model
    readonly property bool wide: width > 820
    readonly property int rowHeight: 38

    function modifiersOf(mouse) {
        return (mouse.modifiers & Qt.ControlModifier) ? 1 : ((mouse.modifiers & Qt.ShiftModifier) ? 2 : 0)
    }
    // The rows a box (in content coordinates) reaches.
    function rowsIn(x, y, w, h) {
        const rows = []
        const first = Math.max(0, Math.floor(y / rowHeight))
        const last = Math.min(list.count - 1, Math.floor((y + h) / rowHeight))
        for (let i = first; i <= last; ++i)
            rows.push(i)
        return rows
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
                Behavior on color { ColorAnimation { duration: 120 } }
                anchors.verticalCenter: parent.verticalCenter
            }
            // The arrow turns over when the order does.
            Glyph {
                width: 12
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                opacity: root.folder.sortColumn === cell.column ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                name: "sortUp"
                rotation: root.folder.sortDescending ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 220; easing.type: Easing.OutBack } }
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

    SmoothScroller { id: scroller; view: list }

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
        // Dragging on empty space selects, so the view doesn't also scroll
        // under the pointer; the wheel and the scroll bar do the scrolling.
        interactive: false
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => scroller.wheel(event)
        }

        // A new folder's rows arrive one after another; later changes (a
        // file added, removed, renamed) animate where they happen.
        populate: Transition {
            SequentialAnimation {
                PauseAnimation { duration: Math.min(Math.max(0, ViewTransition.index), 16) * 18 }
                ParallelAnimation {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 240; easing.type: Easing.OutCubic }
                    NumberAnimation { property: "y"; from: ViewTransition.destination.y + 14; duration: 300; easing.type: Easing.OutCubic }
                }
            }
        }
        add: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
                NumberAnimation { property: "scale"; from: 0.94; to: 1; duration: 260; easing.type: Easing.OutBack }
            }
        }
        remove: Transition {
            ParallelAnimation {
                NumberAnimation { property: "opacity"; to: 0; duration: 160 }
                NumberAnimation { property: "scale"; to: 0.94; duration: 160 }
            }
        }
        displaced: Transition {
            NumberAnimation { properties: "x,y"; duration: 240; easing.type: Easing.OutCubic }
        }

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
        BandHandler { view: list; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.NoModifier }
        BandHandler { view: list; box: band; rowsIn: root.rowsIn; acceptedModifiers: Qt.ControlModifier; additive: true }

        // The box drawn while dragging; it lives in the content, so it
        // scrolls with the rows.
        Rectangle {
            id: band
            visible: false
            z: 10
            color: Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.14)
            border.color: theme.accent
            border.width: 1
            radius: Math.min(4, theme.radius)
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
            height: root.rowHeight

            Rectangle {
                id: plate
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                anchors.topMargin: 1
                anchors.bottomMargin: 1
                radius: Math.min(6, theme.radius)
                color: row.selected ? theme.selected : (hover.hovered ? theme.hover : "transparent")
                Behavior on color { ColorAnimation { duration: 110 } }
                // A thin accent edge grows in on a selected row.
                Rectangle {
                    width: 3
                    height: row.selected ? parent.height - 14 : 0
                    anchors.verticalCenter: parent.verticalCenter
                    radius: Math.min(2, theme.radius)
                    color: theme.accent
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                }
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
                    scale: hover.hovered ? 1.1 : 1
                    Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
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
                scroller.reveal(row * root.rowHeight, (row + 1) * root.rowHeight)
        }
    }

    Keys.onPressed: event => {
        const extend = (event.modifiers & Qt.ShiftModifier) !== 0
        const page = Math.max(1, Math.floor(list.height / root.rowHeight) - 1)
        switch (event.key) {
        case Qt.Key_Down: root.folder.step(1, extend); break
        case Qt.Key_Up: root.folder.step(-1, extend); break
        case Qt.Key_PageDown: root.folder.step(page, extend); break
        case Qt.Key_PageUp: root.folder.step(-page, extend); break
        case Qt.Key_Home: root.folder.selectEdge(false, extend); break
        case Qt.Key_End: root.folder.selectEdge(true, extend); break
        case Qt.Key_Return:
        case Qt.Key_Enter: backend.openSelected(); break
        default:
            // Typing letters jumps to the file that starts with them.
            if (event.text.length > 0 && event.text.charCodeAt(0) >= 32
                    && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
                root.folder.typeAhead(event.text)
                break
            }
            event.accepted = false
            return
        }
        event.accepted = true
    }
}
