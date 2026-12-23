import QtQuick

// Drift's one mark: a thin bar that always answers "how much of the whole?".
// A disk's use, a file next to the biggest one here, a transfer under way.
// A value below zero means the whole isn't known yet.
Item {
    id: root
    property real value: 0
    property color color: theme.accent
    property color track: theme.line
    // Slides to a new value, for one that changes while it is looked at.
    property bool lively: false
    implicitHeight: 3
    implicitWidth: 80

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.track
        clip: true

        Rectangle {
            id: fill
            readonly property real part: Math.max(0, Math.min(1, root.value))
            visible: root.value >= 0
            width: Math.max(part > 0 ? parent.height : 0, parent.width * part)
            height: parent.height
            radius: height / 2
            color: root.color
            anchors.left: parent.left
            Behavior on width {
                enabled: root.lively
                NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
            }
        }
        Rectangle {
            id: runner
            visible: root.value < 0
            width: parent.width * 0.3
            height: parent.height
            radius: height / 2
            color: root.color
            NumberAnimation on x {
                running: runner.visible && root.visible
                loops: Animation.Infinite
                from: -runner.width
                to: root.width
                duration: 1100
                easing.type: Easing.InOutSine
            }
        }
    }
}
