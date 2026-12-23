import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material

// The frame every dialog shares: a title with room around it, the content,
// and a row of buttons at the end.
Dialog {
    id: dlg
    property int wide: 420
    property string subtitle: ""
    default property alias body: slot.data
    property alias actions: buttons.data

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 20
    topPadding: 0
    bottomPadding: 0
    width: Math.min(wide, Overlay.overlay ? Overlay.overlay.width - 32 : wide)
    Material.roundedScale: theme.panelRadius

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 200; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
        }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
    }
    Overlay.modal: Rectangle {
        color: Qt.rgba(0, 0, 0, theme.light ? 0.24 : 0.5)
        Behavior on opacity { NumberAnimation { duration: 140 } }
    }
    background: Rectangle {
        color: theme.elevated
        border.width: 1
        border.color: theme.line
        radius: theme.panelRadius
    }
    header: Item {
        implicitHeight: heading.implicitHeight + 36
        visible: dlg.title !== ""
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        Column {
            id: heading
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 20
            anchors.rightMargin: 20
            anchors.top: parent.top
            anchors.topMargin: 20
            spacing: 4
            Label {
                width: parent.width
                text: dlg.title
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 15
                font.weight: Font.Medium
                elide: Text.ElideMiddle
            }
            Label {
                visible: dlg.subtitle !== ""
                width: parent.width
                text: dlg.subtitle
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 13
                color: theme.dim
                wrapMode: Text.Wrap
            }
        }
    }
    footer: Item {
        implicitHeight: 72
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
        Row {
            id: buttons
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
        }
    }

    Item {
        id: slot
        anchors.fill: parent
        implicitHeight: children.length > 0 ? children[0].implicitHeight : 0
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true
    }
}
