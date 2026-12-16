import QtQuick
import QtQuick.Shapes

// A stroked icon on a 24-unit grid. It is drawn, not loaded, so it takes any
// color the theme gives it and stays sharp at every size.
Item {
    id: root
    property string name: "file"
    property color color: theme.foreground
    property color fill: "transparent"
    property real strokeWidth: 1.75
    implicitWidth: 20
    implicitHeight: 20

    readonly property var shapes: ({
        "back": "M19 12H5 M11 6l-6 6 6 6",
        "forward": "M5 12h14 M13 6l6 6-6 6",
        "up": "M12 19V5 M6 11l6-6 6 6",
        "chevron": "M9 6l6 6-6 6",
        "sortUp": "M6 15l6-6 6 6",
        "sortDown": "M6 9l6 6 6-6",
        "search": "M11 4a7 7 0 1 0 0 14a7 7 0 0 0 0-14z M20 20l-4-4",
        "grid": "M4 4h6v6H4z M14 4h6v6h-6z M4 14h6v6H4z M14 14h6v6h-6z",
        "list": "M8 6h12 M8 12h12 M8 18h12 M4 6h.01 M4 12h.01 M4 18h.01",
        "more": "M5 12h.01 M12 12h.01 M19 12h.01",
        "eject": "M12 4l8 10H4z M5 19h14",
        "warning": "M12 4l10 17H2z M12 10v5 M12 18h.01",
        "folder": "M20 20a2 2 0 0 0 2-2V8a2 2 0 0 0-2-2h-7.9a2 2 0 0 1-1.69-.9L9.6 3.9A2 2 0 0 0 7.93 3H4a2 2 0 0 0-2 2v13a2 2 0 0 0 2 2z",
        "home": "M3 10.5L12 3l9 7.5 M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5",
        "desktop": "M3 4h18v12H3z M8 20h8 M12 16v4",
        "download": "M12 4v11 M7 11l5 5 5-5 M5 20h14",
        "drive": "M3 14h18 M5.5 5h13l2.5 9v4a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-4z M7 17h.01 M11 17h.01",
        "trash": "M4 7h16 M10 11v6 M14 11v6 M5 7l1 12a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2l1-12 M9 7V4h6v3",
        "file": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5",
        "text": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5 M9 13h6 M9 17h6",
        "image": "M5 3h14a2 2 0 0 1 2 2v14a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V5a2 2 0 0 1 2-2z M8.5 8.5h.01 M21 15l-5-5L5 21",
        "audio": "M9 18V5l12-2v13 M9 18a3 3 0 1 1-6 0a3 3 0 0 1 6 0z M21 16a3 3 0 1 1-6 0a3 3 0 0 1 6 0z",
        "video": "M22 8l-6 4 6 4V8z M3 6h11a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z",
        "archive": "M3 7h18v4H3z M5 11v8a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-8 M10 15h4"
    })

    Shape {
        anchors.centerIn: parent
        width: 24
        height: 24
        scale: Math.min(root.width, root.height) / 24
        preferredRendererType: Shape.CurveRenderer
        // Arrows and chevrons point the way the reading direction goes.
        transform: Scale {
            origin.x: 12
            xScale: Qt.application.layoutDirection === Qt.RightToLeft && ["back", "forward", "chevron"].indexOf(root.name) >= 0 ? -1 : 1
        }

        ShapePath {
            strokeColor: root.color
            strokeWidth: root.strokeWidth
            fillColor: root.fill
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.shapes[root.name] || root.shapes.file }
        }
    }
}
