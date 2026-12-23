import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Picks an installed application to open the selection with.
DriftDialog {
    id: dlg
    objectName: "openWithDialog"
    property var targetPaths: []
    property var allApps: []
    property var filteredApps: []
    property int selectedIndex: -1

    title: qsTr("Open with")
    subtitle: targetPaths.length === 1 ? targetPaths[0].split("/").pop() : qsTr("%Ln selected", "", targetPaths.length)
    wide: 440
    height: Math.min(520, Overlay.overlay ? Overlay.overlay.height - 32 : 520)

    function show(paths) {
        if (!paths || paths.length === 0)
            return
        targetPaths = paths
        allApps = backend.appsForPath(paths[0])
        search.text = ""
        always.checked = false
        applyFilter()
        open()
        search.focusInput()
    }
    function applyFilter() {
        const needle = search.text.trim().toLowerCase()
        filteredApps = needle === "" ? allApps
            : allApps.filter(a => a.name.toLowerCase().indexOf(needle) >= 0
                                  || (a.comment && a.comment.toLowerCase().indexOf(needle) >= 0))
        selectedIndex = filteredApps.length > 0 ? 0 : -1
    }
    function launchSelected() {
        if (selectedIndex < 0 || selectedIndex >= filteredApps.length)
            return
        const app = filteredApps[selectedIndex]
        backend.openWith(app.desktopPath, app.id, targetPaths, always.checked)
        accept()
    }

    actions: [
        DriftButton { text: qsTr("Cancel"); onClicked: dlg.reject() },
        DriftButton { text: qsTr("Open"); tone: "primary"; enabled: dlg.selectedIndex >= 0; onClicked: dlg.launchSelected() }
    ]

    ColumnLayout {
        anchors.fill: parent
        spacing: 12

        DriftField {
            id: search
            Layout.fillWidth: true
            Layout.preferredHeight: 36
            glyph: "search"
            hint: qsTr("Search applications")
            onEdited: dlg.applyFilter()
            onAccepted: dlg.launchSelected()
            onEscaped: dlg.reject()
            onMoved: by => {
                if (dlg.filteredApps.length === 0)
                    return
                dlg.selectedIndex = Math.max(0, Math.min(dlg.filteredApps.length - 1, dlg.selectedIndex + by))
                apps.positionViewAtIndex(dlg.selectedIndex, ListView.Contain)
            }
        }

        SmoothScroller { id: scroller; view: apps }

        ListView {
            id: apps
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            interactive: false
            boundsBehavior: Flickable.StopAtBounds
            model: dlg.filteredApps
            spacing: 2
            ScrollBar.vertical: DriftScrollBar {}
            WheelHandler {
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                onWheel: event => scroller.wheel(event)
            }

            delegate: Rectangle {
                id: app
                required property int index
                required property var modelData
                readonly property bool picked: index === dlg.selectedIndex
                width: ListView.view.width
                height: 44
                radius: theme.controlRadius
                color: picked ? theme.selected : (over.hovered ? theme.hover : "transparent")

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 12
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            text: app.modelData.name
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            font.pixelSize: 13
                        }
                        Label {
                            visible: !!app.modelData.comment
                            Layout.fillWidth: true
                            text: app.modelData.comment || ""
                            horizontalAlignment: Text.AlignLeft
                            elide: Text.ElideRight
                            font.pixelSize: 12
                            color: theme.dim
                        }
                    }
                    Label {
                        visible: !!app.modelData.recommended
                        text: qsTr("Recommended")
                        font.pixelSize: 12
                        color: theme.dim
                    }
                }
                HoverHandler { id: over; cursorShape: Qt.PointingHandCursor }
                TapHandler {
                    onTapped: dlg.selectedIndex = app.index
                    onDoubleTapped: { dlg.selectedIndex = app.index; dlg.launchSelected() }
                }
            }
        }
        DriftCheck {
            id: always
            text: qsTr("Set as default for this file type")
        }
    }
}
