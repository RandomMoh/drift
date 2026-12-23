import QtQuick
import QtQuick.Controls

// Says what just happened, for a few seconds, with a way to take it back.
Rectangle {
    id: root
    property real room: 480
    // Keeps its words while it fades out.
    property string shown
    property bool undoable: false

    Connections {
        target: backend
        function onNoticeChanged() {
            if (backend.notice !== "") {
                root.shown = backend.notice
                root.undoable = backend.toastCanUndo
            }
        }
    }

    width: Math.min(content.implicitWidth + 32, room)
    height: Math.max(40, words.height + 20)
    radius: theme.panelRadius
    color: theme.elevated
    border.width: 1
    border.color: backend.noticeIsError ? theme.colors.red : theme.line
    opacity: backend.notice !== "" ? 1 : 0
    visible: opacity > 0
    Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
    transform: Translate {
        y: backend.notice !== "" ? 0 : 8
        Behavior on y { NumberAnimation { duration: 220; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease } }
    }
    Accessible.role: Accessible.AlertMessage
    Accessible.name: shown

    // Presses don't fall through to the files behind.
    MouseArea { anchors.fill: parent; hoverEnabled: true }

    Row {
        id: content
        anchors.left: parent.left
        anchors.leftMargin: 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 12
        Glyph {
            anchors.verticalCenter: parent.verticalCenter
            width: 16
            height: 16
            name: backend.noticeIsError ? "warning" : "check"
            color: backend.noticeIsError ? theme.colors.red : theme.dim
        }
        Label {
            id: words
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, root.room - 60 - (undo.visible ? undo.width + 12 : 0))
            text: root.shown
            horizontalAlignment: Text.AlignLeft
            wrapMode: Text.Wrap
            font.pixelSize: 13
        }
        DriftButton {
            id: undo
            visible: root.undoable
            anchors.verticalCenter: parent.verticalCenter
            implicitHeight: 24
            tone: "quiet"
            text: qsTr("Undo")
            onClicked: backend.undoLastAction()
        }
    }
}
