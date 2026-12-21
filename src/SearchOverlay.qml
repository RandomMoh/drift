import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Recursive subfolder search modal (Ctrl+Shift+F) backed by backend.searcher.
Popup {
    id: pop
    objectName: "searchOverlay"
    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 0
    width: Math.min(580, Overlay.overlay ? Overlay.overlay.width - 32 : 580)
    height: Math.min(480, Overlay.overlay ? Overlay.overlay.height - 48 : 480)
    Material.roundedScale: theme.radius

    property int selectedIndex: 0
    property string lastSearchRoot: ""
    readonly property var searcher: backend.searcher

    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 110; easing.type: Easing.OutCubic }
    }
    exit: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 80; easing.type: Easing.InCubic }
    }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
    }

    function openSearch() {
        selectedIndex = 0
        open()
        queryInput.forceActiveFocus()
        queryInput.selectAll()
        if (lastSearchRoot !== backend.activePath) {
            lastSearchRoot = backend.activePath
            if (queryInput.text.trim() !== "")
                debounce.restart()
            else
                searcher.clear()
        }
    }

    function activateResult(index) {
        if (index < 0 || index >= searcher.results.length)
            return
        const item = searcher.results[index]
        close()
        if (item.isDir)
            backend.goTo(item.path)
        else
            backend.revealPath(item.path)
    }

    onClosed: searcher.cancel()

    Timer {
        id: debounce
        interval: 180
        onTriggered: {
            pop.selectedIndex = 0
            pop.searcher.search(backend.activePath, queryInput.text, backend.activeModel.showHidden)
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        // Search input header
        Item {
            Layout.fillWidth: true
            Layout.preferredHeight: 46

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 10
                spacing: 10

                Glyph {
                    Layout.preferredWidth: 16
                    Layout.preferredHeight: 16
                    name: "search"
                    color: theme.accent
                }
                TextInput {
                    id: queryInput
                    objectName: "recursiveSearchInput"
                    Layout.fillWidth: true
                    color: theme.foreground
                    selectionColor: theme.accent
                    selectedTextColor: theme.accentForeground
                    font.pixelSize: 14
                    clip: true
                    selectByMouse: true
                    onTextChanged: debounce.restart()
                    onAccepted: pop.activateResult(pop.selectedIndex)
                    Keys.onEscapePressed: pop.close()
                    Keys.onDownPressed: {
                        if (pop.searcher.count > 0) {
                            pop.selectedIndex = Math.min(pop.searcher.count - 1, pop.selectedIndex + 1)
                            resList.positionViewAtIndex(pop.selectedIndex, ListView.Contain)
                        }
                    }
                    Keys.onUpPressed: {
                        if (pop.searcher.count > 0) {
                            pop.selectedIndex = Math.max(0, pop.selectedIndex - 1)
                            resList.positionViewAtIndex(pop.selectedIndex, ListView.Contain)
                        }
                    }
                    Label {
                        visible: !parent.text
                        anchors.verticalCenter: parent.verticalCenter
                        text: qsTr("Search inside %1…").arg(backend.activePath === "/" ? "/" : backend.activePath.split("/").pop())
                        color: theme.dim
                        font: parent.font
                    }
                }
                BusyIndicator {
                    visible: pop.searcher.running
                    running: visible
                    implicitWidth: 18
                    implicitHeight: 18
                    padding: 0
                }
                IconButton {
                    implicitWidth: 26
                    implicitHeight: 26
                    iconSize: 14
                    glyph: "close"
                    tip: qsTr("Close")
                    onClicked: pop.close()
                }
            }
            Rectangle {
                anchors.bottom: parent.bottom
                width: parent.width
                height: 1
                color: theme.line
            }
        }

        // Results list
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            SmoothScroller { id: resScroller; view: resList }

            ListView {
                id: resList
                anchors.fill: parent
                anchors.margins: 6
                clip: true
                interactive: false
                boundsBehavior: Flickable.StopAtBounds
                model: pop.searcher.results
                currentIndex: pop.selectedIndex
                spacing: 2
                ScrollBar.vertical: DriftScrollBar {}

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => resScroller.wheel(event)
                }

                delegate: Rectangle {
                    id: rowItem
                    required property int index
                    required property var modelData
                    readonly property bool picked: index === pop.selectedIndex
                    width: ListView.view.width
                    height: 38
                    radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                    color: picked ? theme.selected : (rowHov.hovered ? theme.hover : "transparent")

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        spacing: 10

                        FileIcon {
                            Layout.preferredWidth: 18
                            Layout.preferredHeight: 18
                            kind: rowItem.modelData.kind
                            path: rowItem.modelData.path
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            spacing: 0
                            Label {
                                Layout.fillWidth: true
                                text: rowItem.modelData.name
                                font.pixelSize: 13
                                font.weight: rowItem.picked ? Font.DemiBold : Font.Normal
                                elide: Text.ElideMiddle
                            }
                            Label {
                                visible: rowItem.modelData.relativeDir !== ""
                                Layout.fillWidth: true
                                text: rowItem.modelData.relativeDir
                                font.family: theme.monoFont
                                font.pixelSize: 11
                                color: theme.dim
                                elide: Text.ElideLeft
                            }
                        }
                    }
                    HoverHandler { id: rowHov }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: pop.activateResult(rowItem.index)
                    }
                }
            }

            Label {
                visible: !pop.searcher.running && pop.searcher.count === 0
                anchors.centerIn: parent
                text: queryInput.text.trim() === "" ? qsTr("Type to search subfolders") : qsTr("No files matched.")
                font.pixelSize: 13
                color: theme.dim
            }
        }

        // Footer bar
        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 28
            color: theme.surface
            Rectangle { width: parent.width; height: 1; color: theme.line }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                Label {
                    Layout.fillWidth: true
                    font.pixelSize: 11
                    color: theme.dim
                    text: pop.searcher.running
                          ? qsTr("Searching…")
                          : (pop.searcher.truncated
                             ? qsTr("Showing first %Ln results", "", pop.searcher.count)
                             : qsTr("%Ln results", "", pop.searcher.count))
                }
                Label {
                    font.family: theme.monoFont
                    font.pixelSize: 11
                    color: theme.dim
                    text: "↵ " + qsTr("Open")
                }
            }
        }
    }
}
