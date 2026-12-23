import QtQuick

// Semantic file icon that uses Omarchy's palette, shows thumbnails in a crisp
// frame when requested, and marks symbolic links with a compact arrow badge.
Item {
    id: root
    property string kind: "file"
    property string path
    property bool preview: false
    property bool isLink: false
    // Drawn as an empty folder, never asked what is inside.
    property bool bare: false

    function tintFor(k) {
        switch (k) {
        case "folder": return theme.accent
        case "code": return theme.colors.blue || theme.dim
        case "text": return theme.colors.cyan || theme.dim
        case "image": return theme.colors.magenta || theme.dim
        case "audio": return theme.colors.green || theme.dim
        case "video": return theme.colors.orange || theme.dim
        case "archive": return theme.colors.yellow || theme.dim
        case "exec": return theme.colors.green || theme.dim
        default: return theme.dim
        }
    }

    readonly property color tint: tintFor(root.kind)
    readonly property bool thumbCapable: root.preview && root.path !== ""
                                         && (root.kind === "image" || root.kind === "video"
                                             || root.path.toLowerCase().endsWith(".pdf"))
    readonly property bool hasThumb: previewImage.status === Image.Ready

    Glyph {
        anchors.fill: parent
        visible: !root.hasThumb
        name: root.kind
        color: root.tint
        fill: root.kind === "folder"
              ? Qt.rgba(root.tint.r, root.tint.g, root.tint.b, theme.light ? 0.14 : 0.16)
              : (root.kind === "file" ? "transparent" : Qt.rgba(root.tint.r, root.tint.g, root.tint.b, 0.08))
        strokeWidth: root.width > 40 ? 1.35 : 1.65
    }

    Rectangle {
        anchors.fill: parent
        visible: root.hasThumb
        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
        color: theme.elevated
        border.color: theme.borderSubtle
        border.width: 1
        clip: true
        opacity: root.hasThumb ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutQuad } }

        Image {
            id: previewImage
            anchors.fill: parent
            anchors.margins: 2
            asynchronous: true
            fillMode: Image.PreserveAspectFit
            sourceSize: Qt.size(256, 256)
            source: root.thumbCapable ? backend.thumbSource(root.path) : ""
        }
    }

    // Compact symlink indicator at bottom-right.
    Rectangle {
        visible: root.isLink
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: root.width > 40 ? 16 : 11
        height: width
        radius: width / 2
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
