import QtQuick

// What a row or tile shows for a file: a drawn icon for its kind, and for a
// picture its own preview once that has loaded.
Item {
    id: root
    property string kind: "file"
    property string path
    property bool preview: false

    Glyph {
        anchors.fill: parent
        // A loaded preview stands in for the drawn picture icon.
        visible: preview.status !== Image.Ready
        name: root.kind
        color: root.kind === "folder" ? theme.accent : theme.dim
        fill: root.kind === "folder" ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.18) : "transparent"
        strokeWidth: root.width > 40 ? 1.25 : 1.75
    }
    Image {
        id: preview
        anchors.fill: parent
        anchors.margins: 2
        visible: status === Image.Ready
        asynchronous: true
        fillMode: Image.PreserveAspectFit
        sourceSize: Qt.size(width * 2, height * 2)
        source: root.preview && root.kind === "image" ? backend.thumbSource(root.path) : ""
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 180 } }
    }
}
