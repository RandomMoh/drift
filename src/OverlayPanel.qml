import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// A line to type in with a list under it, over the window: the shared body of
// the command palette and of search. The arrows pick a row, Enter takes it.
Popup {
    id: pop
    property alias query: line.text
    property alias input: line
    property string inputName
    property string hint
    property string glyph: "search"
    property bool busy: false
    property var rows: []
    property int picked: 0
    property int rowHeight: 40
    // What stands above a row that opens a new group, or nothing.
    property var headingFor: index => ""
    // Drawn in every row; it is handed the row's data as `entry`.
    property Component row
    property string foot
    property string nothing
    signal edited()
    signal taken(int index)

    function take(index) {
        if (index >= 0 && index < rows.length)
            taken(index)
    }
    function move(by) {
        if (rows.length === 0)
            return
        picked = (picked + by + rows.length) % rows.length
        list.positionViewAtIndex(picked, ListView.Contain)
        // The first row brings its heading along.
        if (picked === 0)
            list.positionViewAtBeginning()
    }

    x: Math.round(((Overlay.overlay ? Overlay.overlay.width : width) - width) / 2)
    y: Math.min(72, Overlay.overlay ? Math.max(12, (Overlay.overlay.height - height) / 2) : 72)
    width: Math.min(600, Overlay.overlay ? Overlay.overlay.width - 32 : 600)
    height: Math.min(480, Overlay.overlay ? Overlay.overlay.height - 48 : 480)
    modal: true
    focus: true
    padding: 0
    Material.roundedScale: theme.panelRadius

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.98; to: 1; duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80; easing.type: Easing.InCubic } }
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.24 : 0.5) }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: theme.panelRadius
    }

    Item {
        anchors.fill: parent
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Glyph {
            id: lead
            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.verticalCenter: line.verticalCenter
            width: 18
            height: 18
            name: pop.glyph
            color: theme.dim
        }
        TextInput {
            id: line
            objectName: pop.inputName
            anchors.left: lead.right
            anchors.leftMargin: 12
            anchors.right: wait.left
            anchors.rightMargin: 12
            anchors.top: parent.top
            height: 56
            verticalAlignment: TextInput.AlignVCenter
            color: theme.foreground
            selectionColor: theme.accent
            selectedTextColor: theme.accentForeground
            font.pixelSize: 16
            clip: true
            selectByMouse: true
            onTextChanged: { pop.picked = 0; pop.edited() }
            onAccepted: pop.take(pop.picked)
            Keys.onEscapePressed: pop.close()
            Keys.onDownPressed: pop.move(1)
            Keys.onUpPressed: pop.move(-1)
            Label {
                visible: !parent.text
                anchors.fill: parent
                verticalAlignment: Text.AlignVCenter
                text: pop.hint
                horizontalAlignment: Text.AlignLeft
                color: theme.dim
                font: parent.font
                elide: Text.ElideRight
            }
        }
        Spinner {
            id: wait
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: line.verticalCenter
            running: pop.busy
        }
        Rectangle {
            id: rule
            anchors.top: line.bottom
            width: parent.width
            height: 1
            color: theme.line
        }

        SmoothScroller { id: scroller; view: list }
        ListView {
            id: list
            anchors.top: rule.bottom
            anchors.bottom: base.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            topMargin: 8
            bottomMargin: 8
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: pop.rows
            currentIndex: pop.picked
            highlightFollowsCurrentItem: false
            ScrollBar.vertical: DriftScrollBar {}
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => scroller.wheel(event)
            }

            delegate: Item {
                id: cell
                required property int index
                required property var modelData
                readonly property string heading: pop.headingFor(index)
                width: ListView.view.width
                height: pop.rowHeight + title.height

                Label {
                    id: title
                    visible: cell.heading !== ""
                    height: visible ? (cell.index === 0 ? 28 : 40) : 0
                    x: 12
                    width: parent.width - 24
                    bottomPadding: 8
                    verticalAlignment: Text.AlignBottom
                    text: cell.heading
                    font.pixelSize: 12
                    color: theme.dim
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.topMargin: title.height
                    radius: theme.controlRadius
                    color: cell.index === pop.picked ? theme.line : (over.hovered ? theme.hover : "transparent")
                    Loader {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        sourceComponent: pop.row
                        onLoaded: (item as PanelRow).entry = Qt.binding(() => cell.modelData)
                    }
                    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                    TapHandler { onTapped: { pop.picked = cell.index; pop.take(cell.index) } }
                }
            }
        }
        Label {
            visible: pop.rows.length === 0 && text !== ""
            anchors.centerIn: list
            width: parent.width - 48
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: pop.nothing
            font.pixelSize: 13
            color: theme.dim
        }

        Item {
            id: base
            anchors.bottom: parent.bottom
            width: parent.width
            height: 40
            Rectangle { width: parent.width; height: 1; color: theme.line }
            Label {
                anchors.left: parent.left
                anchors.leftMargin: 20
                anchors.right: keys.left
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                text: pop.foot
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 12
                font.features: ({ "tnum": 1 })
                color: theme.dim
                elide: Text.ElideRight
            }
            Row {
                id: keys
                anchors.right: parent.right
                anchors.rightMargin: 20
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Pick"); font.pixelSize: 12; color: theme.dim }
                Keycaps { keys: "↑+↓" }
                Item { width: 4; height: 1 }
                Label { anchors.verticalCenter: parent.verticalCenter; text: qsTr("Open"); font.pixelSize: 12; color: theme.dim }
                Keycaps { keys: "Enter" }
            }
        }
    }
}
