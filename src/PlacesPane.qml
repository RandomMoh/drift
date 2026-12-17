import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The sidebar: the usual folders, then every drive. A drive that isn't
// mounted yet is listed too; clicking it mounts it and opens it.
Rectangle {
    id: root
    color: theme.surface

    // The row the highlight rests on; it glides to a new one.
    property Item currentRow: null

    readonly property var places: [
        { id: "home", name: qsTr("Home"), glyph: "home" },
        { id: "desktop", name: qsTr("Desktop"), glyph: "desktop" },
        { id: "documents", name: qsTr("Documents"), glyph: "text" },
        { id: "downloads", name: qsTr("Downloads"), glyph: "download" },
        { id: "music", name: qsTr("Music"), glyph: "audio" },
        { id: "pictures", name: qsTr("Pictures"), glyph: "image" },
        { id: "videos", name: qsTr("Videos"), glyph: "video" },
        { id: "trash", name: qsTr("Trash"), glyph: "trash" }
    ]

    component Heading: Label {
        Layout.leftMargin: 20
        Layout.topMargin: 14
        Layout.bottomMargin: 4
        font.pixelSize: 11
        font.weight: Font.DemiBold
        font.capitalization: Font.AllUppercase
        font.letterSpacing: 0.8
        color: theme.dim
    }

    component PlaceRow: Rectangle {
        id: row
        property string glyph
        property string label
        property string subtitle
        // How full a drive is, 0 to 1; below zero draws no bar.
        property real usage: -1
        property bool current: false
        default property alias extra: slot.data
        signal clicked()

        Layout.fillWidth: true
        Layout.leftMargin: 8
        Layout.rightMargin: 8
        Layout.preferredHeight: 38
        radius: Math.min(6, theme.radius)
        // The current place is lit by the sliding highlight behind the rows.
        color: current ? "transparent" : (hover.hovered ? theme.hover : "transparent")
        Behavior on color { ColorAnimation { duration: 110 } }
        Accessible.role: Accessible.Button
        Accessible.name: row.label

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 12
            anchors.rightMargin: 8
            spacing: 12
            Glyph {
                Layout.preferredWidth: 20
                Layout.preferredHeight: 20
                name: row.glyph
                color: row.current ? theme.accent : theme.dim
                scale: hover.hovered ? 1.12 : 1
                Behavior on color { ColorAnimation { duration: 160 } }
                Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutBack } }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                Label {
                    Layout.fillWidth: true
                    text: row.label
                    elide: Text.ElideRight
                    font.pixelSize: 14
                    font.weight: row.current ? Font.DemiBold : Font.Normal
                }
                Label {
                    Layout.fillWidth: true
                    visible: row.subtitle !== ""
                    text: row.subtitle
                    elide: Text.ElideRight
                    font.pixelSize: 11
                    color: theme.dim
                }
                Rectangle {
                    Layout.fillWidth: true
                    Layout.topMargin: 3
                    visible: row.usage >= 0
                    Layout.preferredHeight: 3
                    radius: Math.min(2, theme.radius)
                    color: theme.line
                    Rectangle {
                        width: parent.width * Math.max(0, Math.min(1, row.usage))
                        height: parent.height
                        radius: parent.radius
                        color: row.usage > 0.9 ? theme.colors.red : theme.accent
                    }
                }
            }
            Item {
                id: slot
                Layout.preferredWidth: childrenRect.width
                Layout.preferredHeight: 28
            }
        }
        HoverHandler { id: hover }
        TapHandler { onTapped: row.clicked() }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: column.implicitHeight + 16
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        Rectangle {
            id: pill
            x: 8
            width: column.width - 16
            y: root.currentRow ? root.currentRow.y : 0
            height: root.currentRow ? root.currentRow.height : 0
            opacity: root.currentRow ? 1 : 0
            radius: Math.min(6, theme.radius)
            color: theme.selected
            Behavior on y { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 180 } }
            Rectangle {
                width: 3
                height: parent.height - 16
                anchors.verticalCenter: parent.verticalCenter
                radius: Math.min(2, theme.radius)
                color: theme.accent
            }
        }

        ColumnLayout {
            id: column
            width: parent.width
            spacing: 2

            Heading { text: qsTr("Places") }
            Repeater {
                model: root.places
                delegate: PlaceRow {
                    id: place
                    required property var modelData
                    readonly property string target: backend.placePath(modelData.id)
                    visible: target !== ""
                    Layout.preferredHeight: visible ? 38 : 0
                    glyph: modelData.glyph
                    label: modelData.name
                    current: backend.path === target
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = place
                        else if (root.currentRow === place)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = place
                    onClicked: backend.goTo(target)
                }
            }

            Heading { text: qsTr("Drives"); visible: backend.drives.count > 0 }
            Repeater {
                model: backend.drives
                delegate: PlaceRow {
                    id: drive
                    required property int index
                    required property string name
                    required property string sizeText
                    required property string freeText
                    required property string mountPath
                    required property bool mounted
                    required property bool busy
                    required property double used
                    Layout.preferredHeight: 54
                    glyph: "drive"
                    label: name
                    subtitle: mounted ? qsTr("%1 free of %2").arg(freeText).arg(sizeText) : sizeText
                    usage: used
                    current: mounted && (backend.path === mountPath || backend.path.startsWith(mountPath + "/"))
                    onCurrentChanged: {
                        if (current)
                            root.currentRow = drive
                        else if (root.currentRow === drive)
                            root.currentRow = null
                    }
                    Component.onCompleted: if (current) root.currentRow = drive
                    onClicked: backend.drives.open(index)

                    BusyIndicator {
                        visible: drive.busy
                        running: visible
                        implicitWidth: 22
                        implicitHeight: 22
                        padding: 0
                    }
                    IconButton {
                        visible: drive.mounted && !drive.busy
                        implicitWidth: 28
                        implicitHeight: 28
                        iconSize: 16
                        glyph: "eject"
                        tip: qsTr("Unmount")
                        onClicked: backend.drives.unmount(drive.index)
                    }
                }
            }
            Item { Layout.preferredHeight: 8 }
        }
    }
}
