import QtQuick
import QtQuick.Shapes

// Turns while something is under way whose length isn't known.
Item {
    id: root
    property bool running: true
    property color color: theme.dim
    implicitWidth: 16
    implicitHeight: 16
    visible: running

    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color
            strokeWidth: 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: root.width / 2
                centerY: root.height / 2
                radiusX: root.width / 2 - 2
                radiusY: root.height / 2 - 2
                startAngle: 0
                sweepAngle: 250
            }
        }
        RotationAnimator on rotation {
            running: root.visible && root.running
            loops: Animation.Infinite
            from: 0
            to: 360
            duration: 900
        }
    }
}
