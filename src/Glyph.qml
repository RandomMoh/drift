import QtQuick
import QtQuick.Shapes

// A stroked icon on a 24-unit grid. Drawn procedurally so it takes any color
// from the Omarchy theme and stays crisp at every size.
Item {
    id: root
    property string name: "file"
    property color color: theme.foreground
    property color fill: "transparent"
    property real strokeWidth: 1.6
    implicitWidth: 18
    implicitHeight: 18

    readonly property var shapes: ({
        "back": "M19 12H5 M11 6l-6 6 6 6",
        "forward": "M5 12h14 M13 6l6 6-6 6",
        "up": "M12 19V5 M6 11l6-6 6 6",
        "chevron": "M9 6l6 6-6 6",
        "sortUp": "M7 14l5-5 5 5",
        "sortDown": "M7 10l5 5 5-5",
        "search": "M11 4a7 7 0 1 0 0 14a7 7 0 0 0 0-14z M20 20l-4.2-4.2",
        "grid": "M4 4h6.5v6.5H4z M13.5 4H20v6.5h-6.5z M4 13.5h6.5V20H4z M13.5 13.5H20V20h-6.5z",
        "list": "M8 6h12 M8 12h12 M8 18h12 M4 6h.01 M4 12h.01 M4 18h.01",
        "more": "M5 12h.01 M12 12h.01 M19 12h.01",
        "sidebar": "M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z M9 5v14",
        "preview": "M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z M15 5v14",
        "plus": "M12 5v14 M5 12h14",
        "minus": "M5 12h14",
        "close": "M6 6l12 12 M18 6L6 18",
        "bookmark": "M6 4h12v16l-6-4-6 4V4z",
        "link": "M10 14L19 5 M13 5h6v6",
        "restore": "M4 10h11a5 5 0 0 1 0 10H9 M8 6l-4 4 4 4",
        "terminal": "M4 6h16v12H4z M8 10l3 2.5L8 15 M13 15h3",
        "check": "M5 12.5l4.5 4.5L19 7.5",
        "eject": "M12 5l7 9H5z M5 18.5h14",
        "warning": "M12 4l9.5 16.5H2.5z M12 10v4.5 M12 17.5h.01",
        "branch": "M6 4v11 M18 9a9 9 0 0 1-9 9 M18 9a2.5 2.5 0 1 0 0-5a2.5 2.5 0 0 0 0 5z M6 20.500a2.500 2.500 0 1 0 0-5a2.500 2.500 0 0 0 0 5z",
        "folder": "M20 20a2 2 0 0 0 2-2V8.5a2 2 0 0 0-2-2h-7.8a2 2 0 0 1-1.66-.88L9.5 4.1A2 2 0 0 0 7.85 3.2H4a2 2 0 0 0-2 2V18a2 2 0 0 0 2 2z",
        "home": "M3 10.5L12 3l9 7.5 M5 9.5V20a1 1 0 0 0 1 1h4v-6h4v6h4a1 1 0 0 0 1-1V9.5",
        "desktop": "M3 4h18v12H3z M8 20h8 M12 16v4",
        "download": "M12 4v11 M7 11l5 5 5-5 M5 20h14",
        "drive": "M3 14h18 M5.5 5h13l2.5 9v4a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1v-4z M7 17h.01 M11 17h.01",
        "trash": "M4 7h16 M10 11v6 M14 11v6 M5 7l1 12a2 2 0 0 0 2 2h8a2 2 0 0 0 2-2l1-12 M9 7V4h6v3",
        "file": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5",
        "text": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5 M9 13h6 M9 17h4",
        "code": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5 M10 13l-2 2 2 2 M14 13l2 2-2 2",
        "exec": "M4 5h16v14H4z M8 9.5l3 2.5-3 2.5 M12.5 14.5h3.5",
        "image": "M5 4h14a2 2 0 0 1 2 2v12a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V6a2 2 0 0 1 2-2z M8.5 9h.01 M21 15.5l-5-5L5.5 20",
        "audio": "M9 18V5l12-2v13 M9 18a3 3 0 1 1-6 0a3 3 0 0 1 6 0z M21 16a3 3 0 1 1-6 0a3 3 0 0 1 6 0z",
        "video": "M22 8l-6 4 6 4V8z M3 6h11a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H3a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2z",
        "archive": "M3 6.5h18v4H3z M5 10.5v8a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1v-8 M10 14.5h4",
        "cut": "M6 6a2.5 2.5 0 1 0 0 5a2.5 2.5 0 0 0 0-5z M6 13a2.5 2.5 0 1 0 0 5a2.5 2.5 0 0 0 0-5z M20 5L8.2 14.2 M14.5 14.5L20 19 M8.2 9.8L12 12.5",
        "copy": "M9 9h10a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H9a1 1 0 0 1-1-1V10a1 1 0 0 1 1-1z M5 15H4a1 1 0 0 1-1-1V4a1 1 0 0 1 1-1h10a1 1 0 0 1 1 1v1",
        "paste": "M9 4h6v3H9z M9 5H6a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h12a1 1 0 0 0 1-1V6a1 1 0 0 0-1-1h-3",
        "rename": "M12 20h9 M16.5 3.5a2.1 2.1 0 0 1 3 3L7 19l-4 1 1-4z",
        "info": "M12 3a9 9 0 1 0 0 18a9 9 0 0 0 0-18z M12 11v5 M12 8h.01",
        "refresh": "M20 12a8 8 0 1 1-2.3-5.7L20 8.5 M20 4v4.5h-4.5",
        "eye": "M2.5 12s3.5-6 9.5-6 9.5 6 9.5 6-3.5 6-9.5 6-9.5-6-9.5-6z M12 9a3 3 0 1 0 0 6a3 3 0 0 0 0-6z",
        "newFolder": "M20 20a2 2 0 0 0 2-2V8.5a2 2 0 0 0-2-2h-7.8l-1.7-2.4A2 2 0 0 0 8.8 3.2H4a2 2 0 0 0-2 2V18a2 2 0 0 0 2 2z M12 10.5v6 M9 13.5h6",
        "newFile": "M14 3H7a2 2 0 0 0-2 2v14a2 2 0 0 0 2 2h10a2 2 0 0 0 2-2V8z M14 3v5h5 M12 11v6 M9 14h6",
        "external": "M14 4h6v6 M10 14L20 4 M18 13v6a1 1 0 0 1-1 1H5a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1h6",
        "tab": "M4 6h16a1 1 0 0 1 1 1v11a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z M3 10h18 M12 6v4",
        "keyboard": "M3 6h18a1 1 0 0 1 1 1v10a1 1 0 0 1-1 1H3a1 1 0 0 1-1-1V7a1 1 0 0 1 1-1z M6 10h.01 M10 10h.01 M14 10h.01 M18 10h.01 M8 14h8",
        "quit": "M10 17l5-5-5-5 M15 12H3 M13 4h6a1 1 0 0 1 1 1v14a1 1 0 0 1-1 1h-6",
        "split": "M4 5h16a1 1 0 0 1 1 1v12a1 1 0 0 1-1 1H4a1 1 0 0 1-1-1V6a1 1 0 0 1 1-1z M12 5v14",
        "network": "M12 3a9 9 0 1 0 0 18a9 9 0 0 0 0-18z M3 12h18 M12 3a14 14 0 0 1 0 18 M12 3a14 14 0 0 0 0 18",
        "undo": "M9 14L4 9l5-5 M4 9h10.5a5.5 5.5 0 0 1 0 11H11",
        "redo": "M15 14l5-5-5-5 M20 9H9.5a5.5 5.5 0 0 0 0 11H13",
        "textMark": "M4 7h16 M4 12h16 M4 17h10",
        "codeMark": "M9 6l-6 6 6 6 M15 6l6 6-6 6",
        "imageMark": "M3 19l6-8 4 5 3-3.500 5 6.500z M16.500 6.500h.01",
        "audioMark": "M9 18V6l11-2v12 M9 18a2.500 2.500 0 1 1-5 0a2.500 2.500 0 0 1 5 0z M20 16a2.500 2.500 0 1 1-5 0a2.500 2.500 0 0 1 5 0z",
        "videoMark": "M7 5l12 7-12 7z",
        "archiveMark": "M10 3h4 M10 7h4 M10 11h4 M9 15h6v5H9z",
        "execMark": "M4 6l6 6-6 6 M13 18h7",
        "play": "M8 5l11 7-11 7z",
        "map": "M4 4h16v16H4z M12.500 4v16 M12.500 13H20 M4 15h8.500",
        "shelf": "M4 15h16 M4 15v4 M20 15v4 M7 15V7h4v8 M13 15V5h4v10",
        "command": "M7 7a2 2 0 1 1 2 2H7V7z M15 7a2 2 0 1 1 2 2h-2V7z M7 15a2 2 0 1 1 2-2v2H7z M15 15a2 2 0 1 1 2-2h-2v2z M9 9h6v6H9z"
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
