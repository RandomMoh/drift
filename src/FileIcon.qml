import QtQuick
import QtQuick.Controls
import QtQuick.Shapes

// A file as the thing it is. A folder is solid, with its own papers standing
// up behind the front; a picture is the picture; a text file is a page with
// its first lines on it; the rest are sheets with a mark for their kind.
Item {
    id: root
    property string kind: "file"
    property string path
    // Tells versions of the file apart, so an edited one is drawn anew.
    property string stamp
    property string emblem
    // The color a person marked it with, if any.
    property string mark
    // Whether to look inside the file at all.
    property bool preview: false
    property bool isLink: false
    // Drawn as an empty folder, never asked what is inside.
    property bool bare: false
    // Raised by a hover or a drag over it: the papers come up a little.
    property bool lifted: false

    readonly property bool folder: kind === "folder"
    readonly property bool big: width > 32
    readonly property color hue: (mark !== "" && theme.marks[mark]) || theme.accent
    readonly property color kindColor: theme.kinds[kind] || theme.kinds.file
    readonly property bool pictured: preview && path !== "" && !folder
                                     && (kind === "image" || kind === "video" || path.toLowerCase().endsWith(".pdf"))
    readonly property bool paged: preview && big && path !== "" && !pictured && (kind === "text" || kind === "code")
    readonly property bool hasPicture: picture.status === Image.Ready && picture.implicitWidth > 1

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1)
    }

    component Outline: Shape {
        id: shape
        property alias color: line.fillColor
        property alias path: svg.path
        width: 100
        height: 100
        preferredRendererType: Shape.CurveRenderer
        transform: Scale { xScale: root.width / 100; yScale: root.height / 100 }
        ShapePath {
            id: line
            strokeColor: "transparent"
            strokeWidth: -1
            PathSvg { id: svg }
        }
    }

    // Folder
    Item {
        anchors.fill: parent
        visible: root.folder

        Outline {
            color: root.mix(theme.background, root.hue, theme.light ? 0.86 : 0.42)
            path: "M5 24a7 7 0 0 1 7-7h22a7 7 0 0 1 5.300 2.400l3.900 4.500a6 6 0 0 0 4.500 2.100h40.300a7 7 0 0 1 7 7v47a7 7 0 0 1-7 7h-76a7 7 0 0 1-7-7z"
        }
        Image {
            id: papers
            readonly property bool wanted: root.folder && root.preview && root.big && !root.bare && root.path !== ""
            x: root.width * 0.13
            y: root.height * (root.lifted ? 0.03 : 0.08)
            width: root.width * 0.74
            height: root.height * 0.72
            asynchronous: true
            sourceSize: Qt.size(192, 187)
            source: wanted ? backend.peekSource(root.path, true, theme.paper, theme.paperInk, root.stamp) : ""
            visible: status === Image.Ready && implicitWidth > 1
            opacity: visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease } }
        }
        Outline {
            color: root.mix(theme.background, root.hue, theme.light ? 0.66 : 0.62)
            path: "M5 48a7 7 0 0 1 7-7h76a7 7 0 0 1 7 7v32a7 7 0 0 1-7 7h-76a7 7 0 0 1-7-7z"
        }
        Glyph {
            visible: root.big && root.emblem !== ""
            x: (root.width - width) / 2
            y: root.height * 0.64 - height / 2
            width: Math.round(root.width * 0.26)
            height: width
            name: root.emblem || "text"
            color: root.mix(theme.background, root.hue, theme.light ? 0.98 : 0.3)
            strokeWidth: 2
        }
    }

    // Sheet of paper with a turned corner
    Item {
        id: sheet
        visible: !root.folder && !root.hasPicture
        anchors.fill: parent
        // Too small for its corner to be seen, a marked sheet is that color all over.
        readonly property color paper: root.mark !== "" ? root.mix(theme.paper, root.hue, root.big ? 0.14 : 0.5)
                                     : root.big ? theme.paper : root.mix(theme.paper, root.kindColor, 0.12)
        readonly property bool written: page.status === Image.Ready && page.implicitWidth > 1

        Outline {
            color: sheet.paper
            path: "M14 11a6 6 0 0 1 6-6h42l24 24v60a6 6 0 0 1-6 6h-60a6 6 0 0 1-6-6z"
        }
        Image {
            id: page
            x: root.width * 0.15
            y: root.height * 0.08
            width: root.width * 0.7
            height: root.height * 0.7
            asynchronous: true
            visible: sheet.written
            sourceSize: Qt.size(168, 168)
            source: root.paged ? backend.peekSource(root.path, false, sheet.paper, theme.paperInk, root.stamp) : ""
        }
        Outline {
            color: root.mark !== "" ? root.hue : root.mix(theme.background, theme.paperInk, theme.light ? 0.4 : 0.55)
            path: "M62 5l24 24h-18a6 6 0 0 1-6-6z"
        }
        Glyph {
            visible: !sheet.written && root.kind !== "file"
            anchors.horizontalCenter: parent.horizontalCenter
            y: root.height * 0.36
            width: Math.round(root.width * (root.big ? 0.34 : 0.5))
            height: width
            name: root.kind + "Mark"
            color: root.mix(root.kindColor, theme.paperInk, 0.3)
            strokeWidth: root.big ? 2 : 3
        }
        Label {
            visible: root.big && text !== ""
            x: root.width * 0.2
            y: root.height * 0.79
            width: root.width * 0.6
            text: {
                const name = root.path.slice(root.path.lastIndexOf("/") + 1)
                const dot = name.lastIndexOf(".")
                return dot > 0 && name.length - dot <= 6 ? name.slice(dot + 1).toUpperCase() : ""
            }
            font.pixelSize: Math.max(8, Math.round(root.width * 0.12))
            font.weight: Font.Medium
            color: root.mix(root.kindColor, theme.paperInk, 0.45)
            elide: Text.ElideRight
        }
    }

    // The picture itself, with a hairline so a white one keeps its edge
    Image {
        id: picture
        anchors.fill: parent
        anchors.margins: root.big ? Math.round(root.width * 0.02) : 1
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        sourceSize: root.big ? Qt.size(256, 256) : Qt.size(64, 64)
        source: root.pictured ? backend.thumbSource(root.path, root.stamp) : ""
        opacity: root.hasPicture ? 1 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

        Rectangle {
            id: edge
            readonly property real markSize: Math.max(8, root.width * 0.24)
            anchors.centerIn: parent
            width: picture.paintedWidth
            height: picture.paintedHeight
            color: "transparent"
            border.width: 1
            border.color: Qt.rgba(theme.foreground.r, theme.foreground.g, theme.foreground.b, 0.16)

            Shape {
                visible: root.mark !== ""
                anchors.right: parent.right
                width: edge.markSize
                height: width
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: root.hue
                    strokeColor: "transparent"
                    strokeWidth: -1
                    PathPolyline { path: [Qt.point(0, 0), Qt.point(edge.markSize, 0), Qt.point(edge.markSize, edge.markSize), Qt.point(0, 0)] }
                }
            }

            // A film frame doesn't look like a film until something says so.
            Rectangle {
                visible: root.kind === "video"
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: root.big ? 4 : 0
                width: root.big ? 20 : 10
                height: width
                radius: theme.smallRadius
                color: Qt.rgba(0, 0, 0, 0.6)
                Glyph {
                    anchors.centerIn: parent
                    width: parent.width * 0.6
                    height: width
                    name: "play"
                    color: "#ffffff"
                    fill: "#ffffff"
                }
            }
        }
    }

    // Symbolic link
    Rectangle {
        visible: root.isLink
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: root.big ? 18 : 11
        height: width
        radius: theme.smallRadius
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        Glyph {
            anchors.centerIn: parent
            width: parent.width - 4
            height: width
            name: "link"
            color: theme.foreground
            strokeWidth: 2.2
        }
    }
}
