import QtQuick

// A row of icons where exactly one is on; the plate under it slides across.
Rectangle {
    id: root
    // [{ glyph, tip }]
    property var choices: []
    property int current: 0
    signal picked(int index)

    readonly property int cell: 32
    implicitWidth: choices.length * cell + 4
    implicitHeight: 32
    radius: theme.controlRadius
    color: theme.hover

    Rectangle {
        id: plate
        property bool settled: false
        x: 2 + (LayoutMirroring.enabled ? root.choices.length - 1 - root.current : root.current) * root.cell
        y: 2
        width: root.cell
        height: parent.height - 4
        visible: root.current >= 0
        radius: Math.max(3, root.radius - 2)
        color: theme.light ? theme.background : theme.faint
        Behavior on x {
            enabled: plate.settled
            NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
        }
        Component.onCompleted: Qt.callLater(() => plate.settled = true)
    }
    Row {
        x: 2
        y: 2
        Repeater {
            model: root.choices
            delegate: Item {
                id: choice
                required property int index
                required property var modelData
                readonly property bool on: index === root.current
                width: root.cell
                height: root.height - 4
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData.tip
                Accessible.checked: on
                Glyph {
                    anchors.centerIn: parent
                    width: 16
                    height: 16
                    name: choice.modelData.glyph
                    color: choice.on || area.containsMouse ? theme.foreground : theme.dim
                    Behavior on color { ColorAnimation { duration: 120 } }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.picked(choice.index)
                }
                Loader {
                    active: area.containsMouse
                    anchors.fill: parent
                    sourceComponent: Item {
                        DriftTip { visible: true; text: choice.modelData.tip; y: parent.height + 6 }
                    }
                }
            }
        }
    }
}
