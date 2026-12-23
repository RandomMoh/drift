import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// The file itself, large, without opening anything (Space). The arrows go to
// the next one, so a folder can be leafed through.
Popup {
    id: root
    objectName: "quickLook"
    property var folder: backend.activeModel
    readonly property var info: backend.look
    readonly property string form: info.form || ""
    readonly property string wanted: folder.selectedCount > 0 ? folder.firstSelectedPath : ""
    // Read, or the last one while the next is on its way.
    readonly property bool ready: form !== ""

    function openLook() {
        if (folder.selectedCount === 0)
            folder.step(1, false)
        if (folder.selectedCount > 0)
            open()
    }
    // What scrolls in the form now shown, if anything does.
    property SmoothScroller scroller: null
    function turn(pages) {
        if (scroller)
            scroller.by(pages * scroller.view.height * 0.9)
    }
    function next(by) {
        folder.step(by, false)
    }
    onWantedChanged: {
        if (!opened)
            return
        if (wanted === "")
            close()
        else
            backend.lookAt(wanted)
    }
    onAboutToShow: backend.lookAt(wanted)
    onClosed: backend.lookAt("")

    parent: Overlay.overlay
    anchors.centerIn: parent
    width: parent ? Math.min(1040, parent.width - (parent.width > 720 ? 96 : 24)) : 800
    height: parent ? Math.min(820, parent.height - (parent.height > 560 ? 64 : 24)) : 600
    modal: true
    focus: true
    padding: 0
    Material.roundedScale: theme.panelRadius
    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 90; easing.type: Easing.InCubic }
        NumberAnimation { property: "scale"; to: 0.98; duration: 90; easing.type: Easing.InCubic }
    }
    Overlay.modal: Rectangle { color: Qt.rgba(0, 0, 0, theme.light ? 0.24 : 0.5) }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: theme.panelRadius
    }

    contentItem: Item {
        id: body
        focus: true
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        Keys.onPressed: event => {
            switch (event.key) {
            case Qt.Key_Space: case Qt.Key_Escape: root.close(); break
            case Qt.Key_Right: case Qt.Key_Down: root.next(1); break
            case Qt.Key_Left: case Qt.Key_Up: root.next(-1); break
            case Qt.Key_PageDown: root.turn(1); break
            case Qt.Key_PageUp: root.turn(-1); break
            case Qt.Key_Return: case Qt.Key_Enter: root.close(); backend.openSelected(); break
            default: return
            }
            event.accepted = true
        }

        RowLayout {
            id: head
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 20
            anchors.rightMargin: 8
            height: 56
            spacing: 4
            Column {
                Layout.fillWidth: true
                Label {
                    width: parent.width
                    text: root.info.name || ""
                    horizontalAlignment: Text.AlignLeft
                    font.pixelSize: 14
                    font.weight: Font.Medium
                    elide: Text.ElideMiddle
                }
                Label {
                    width: parent.width
                    text: root.info.facts || ""
                    horizontalAlignment: Text.AlignLeft
                    font.pixelSize: 12
                    font.features: ({ "tnum": 1 })
                    color: theme.dim
                    elide: Text.ElideRight
                }
            }
            IconButton { glyph: "back"; tip: qsTr("Previous"); enabled: root.folder.currentRow > 0; onClicked: root.next(-1) }
            IconButton { glyph: "forward"; tip: qsTr("Next"); enabled: root.folder.currentRow < root.folder.count - 1; onClicked: root.next(1) }
            DriftButton { Layout.leftMargin: 8; text: qsTr("Open"); onClicked: { root.close(); backend.openSelected() } }
            IconButton { Layout.leftMargin: 4; glyph: "close"; tip: qsTr("Close"); onClicked: root.close() }
        }

        // Where the file lies
        Rectangle {
            anchors.top: head.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 8
            anchors.topMargin: 0
            radius: Math.max(4, theme.panelRadius - 6)
            color: theme.background
            clip: true

            Loader {
                id: stage
                anchors.fill: parent
                sourceComponent: ({ picture: picture, pages: pages, text: words, list: list, film: thing, sound: thing, plain: thing })[root.form] || null
            }
        }
    }

    Component {
        id: picture
        Item {
            Image {
                id: still
                anchors.centerIn: parent
                // Never larger than it is
                width: Math.min(implicitWidth, parent.width - 32)
                height: Math.min(implicitHeight, parent.height - 32)
                visible: !root.info.moving
                asynchronous: true
                autoTransform: true
                cache: false
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(2048, 2048)
                source: root.info.moving ? "" : (root.info.source || "")
                opacity: status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
            }
            AnimatedImage {
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.width - 32)
                height: Math.min(implicitHeight, parent.height - 32)
                visible: !!root.info.moving
                fillMode: Image.PreserveAspectFit
                playing: visible
                source: root.info.moving ? root.info.source : ""
            }
        }
    }

    Component {
        id: pages
        Item {
            SmoothScroller { id: scroller; view: sheets; Component.onCompleted: root.scroller = scroller; Component.onDestruction: root.scroller = null }
            ListView {
                id: sheets
                anchors.fill: parent
                model: root.info.pages || 0
                spacing: 16
                topMargin: 16
                bottomMargin: 16
                interactive: false
                cacheBuffer: height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: DriftScrollBar {}
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => scroller.wheel(event)
                }
                delegate: Item {
                    id: leaf
                    required property int index
                    width: ListView.view.width
                    // A4 until the page itself says otherwise
                    height: side.status === Image.Ready ? side.width * side.implicitHeight / side.implicitWidth : side.width * 1.414
                    Rectangle { anchors.fill: side; color: "#ffffff" }
                    Image {
                        id: side
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(760, parent.width - 48)
                        height: parent.height
                        asynchronous: true
                        sourceSize: Qt.size(1600, 1600)
                        source: backend.pageSource(root.info.path, leaf.index + 1, root.info.stamp)
                    }
                }
            }
        }
    }

    Component {
        id: words
        Item {
            SmoothScroller { id: scroller; view: page; Component.onCompleted: root.scroller = scroller; Component.onDestruction: root.scroller = null }
            Flickable {
                id: page
                anchors.fill: parent
                contentHeight: written.height + tail.height + 32
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: DriftScrollBar {}
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => scroller.wheel(event)
                }
                TextEdit {
                    id: written
                    x: 24
                    y: 16
                    width: page.width - 48
                    readOnly: true
                    activeFocusOnPress: false
                    textFormat: TextEdit.PlainText
                    wrapMode: TextEdit.Wrap
                    text: root.info.text || ""
                    color: theme.soft
                    selectionColor: theme.accent
                    selectedTextColor: theme.accentForeground
                    font.family: theme.monoFont
                    font.pixelSize: 13
                    Component.onCompleted: tint()
                    function tint() {
                        const readable = c => Qt.tint(c, Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.3))
                        backend.tintCode(textDocument, root.info.kind === "code" ? root.info.suffix : "", theme.dim,
                                         readable(theme.colors.green), readable(theme.colors.magenta), theme.accentInk)
                    }
                    Connections {
                        target: backend
                        function onLookChanged() { page.contentY = 0; written.tint() }
                    }
                }
                Label {
                    id: tail
                    visible: !!root.info.cut
                    height: visible ? 48 : 0
                    x: 24
                    y: written.y + written.height
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("There is more of it; open it to see the rest")
                    font.pixelSize: 12
                    color: theme.dim
                }
            }
        }
    }

    Component {
        id: list
        Item {
            SmoothScroller { id: scroller; view: rows; Component.onCompleted: root.scroller = scroller; Component.onDestruction: root.scroller = null }
            ListView {
                id: rows
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                topMargin: 8
                bottomMargin: 8
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: root.info.entries || []
                ScrollBar.vertical: DriftScrollBar {}
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => scroller.wheel(event)
                }
                delegate: RowLayout {
                    id: line
                    required property var modelData
                    width: ListView.view.width
                    height: 36
                    spacing: 12
                    FileIcon {
                        Layout.leftMargin: 12
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 22
                        kind: line.modelData.kind
                        path: line.modelData.path || ""
                        preview: !!line.modelData.path
                    }
                    Label { Layout.fillWidth: true; text: line.modelData.name; font.pixelSize: 13; elide: Text.ElideMiddle }
                    Label {
                        Layout.rightMargin: 12
                        text: line.modelData.note
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: theme.dim
                    }
                }
                footer: Label {
                    visible: (root.info.more || 0) > 0
                    height: visible ? 36 : 0
                    leftPadding: 46
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("and %Ln more", "", root.info.more || 0)
                    font.pixelSize: 13
                    color: theme.dim
                }
            }
            Label {
                visible: rows.count === 0
                anchors.centerIn: parent
                text: qsTr("Nothing in it")
                font.pixelSize: 13
                color: theme.dim
            }
        }
    }

    // A frame of the film, or the thing it is when there is nothing to show.
    Component {
        id: thing
        Item {
            Image {
                id: frame
                anchors.fill: parent
                anchors.margins: 16
                asynchronous: true
                fillMode: Image.PreserveAspectFit
                sourceSize: Qt.size(1024, 1024)
                source: root.form === "film" ? backend.thumbSource(root.info.path, root.info.stamp) : ""
            }
            FileIcon {
                visible: frame.status !== Image.Ready && frame.status !== Image.Loading
                anchors.centerIn: parent
                width: 176
                height: 176
                kind: root.info.kind || "file"
                path: root.info.path || ""
            }
            AbstractButton {
                id: play
                visible: root.form === "film" && frame.status === Image.Ready
                anchors.centerIn: parent
                width: 64
                height: 64
                focusPolicy: Qt.NoFocus
                Accessible.name: qsTr("Play")
                onClicked: { root.close(); backend.openSelected() }
                scale: down ? 0.97 : 1
                HoverHandler { cursorShape: Qt.PointingHandCursor }
                background: Rectangle { radius: 32; color: Qt.rgba(0, 0, 0, play.hovered ? 0.76 : 0.6) }
                contentItem: Item {
                    Glyph { anchors.centerIn: parent; width: 28; height: 28; name: "play"; color: "#ffffff"; fill: "#ffffff" }
                }
            }
        }
    }
}
