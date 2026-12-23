import QtQuick
import QtQuick.Controls

// The colors a file can be marked with, as one line of a menu. Pressing the
// one it already has takes it off.
MenuItem {
    id: root
    property string current: ""
    signal picked(string color)

    implicitHeight: visible ? 40 : 0
    height: implicitHeight
    padding: 0
    indicator: Item {}
    hoverEnabled: false
    background: Item {}
    contentItem: Item {
        Row {
            x: 4
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            Repeater {
                model: ["red", "orange", "yellow", "green", "blue", "purple"]
                delegate: Item {
                    id: swatch
                    required property string modelData
                    readonly property bool on: root.current === modelData
                    width: 28
                    height: 28
                    Accessible.role: Accessible.Button
                    Accessible.name: names[modelData]
                    readonly property var names: ({ red: qsTr("Red"), orange: qsTr("Orange"), yellow: qsTr("Yellow"),
                                                    green: qsTr("Green"), blue: qsTr("Blue"), purple: qsTr("Purple") })
                    Rectangle {
                        anchors.centerIn: parent
                        width: 24
                        height: 24
                        radius: 12
                        color: "transparent"
                        border.width: swatch.on ? 2 : (over.hovered ? 1 : 0)
                        border.color: swatch.on ? theme.foreground : theme.faint
                    }
                    Rectangle {
                        anchors.centerIn: parent
                        width: 16
                        height: 16
                        radius: 8
                        color: theme.marks[swatch.modelData]
                    }
                    HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                    TapHandler {
                        onTapped: {
                            root.picked(swatch.on ? "" : swatch.modelData)
                            if (root.menu)
                                root.menu.close()
                        }
                    }
                }
            }
        }
    }
}
