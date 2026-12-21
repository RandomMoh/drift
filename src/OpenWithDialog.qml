import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Picks an installed desktop application to open the selected file(s) with,
// with live search filtering and optional default-app assignment.
Dialog {
    id: dlg
    objectName: "openWithDialog"
    property var targetPaths: []
    property var allApps: []
    property var filteredApps: []
    property int selectedIndex: -1

    anchors.centerIn: Overlay.overlay
    modal: true
    focus: true
    padding: 20
    width: Math.min(440, Overlay.overlay ? Overlay.overlay.width - 32 : 440)
    height: Math.min(480, Overlay.overlay ? Overlay.overlay.height - 32 : 480)
    title: qsTr("Open with")
    Material.roundedScale: theme.radius

    enter: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutCubic }
            NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 150; easing.type: Easing.OutCubic }
        }
    }
    exit: Transition {
        ParallelAnimation {
            NumberAnimation { property: "opacity"; to: 0; duration: 100; easing.type: Easing.InCubic }
            NumberAnimation { property: "scale"; to: 0.98; duration: 100; easing.type: Easing.InCubic }
        }
    }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
    }

    function show(paths) {
        if (!paths || paths.length === 0)
            return
        targetPaths = paths
        allApps = backend.appsForPath(paths[0])
        searchBox.text = ""
        defaultCheck.checked = false
        applyFilter()
        open()
        searchBox.forceActiveFocus()
    }

    function applyFilter() {
        const needle = searchBox.text.trim().toLowerCase()
        if (needle === "") {
            filteredApps = allApps
        } else {
            filteredApps = allApps.filter(a => a.name.toLowerCase().indexOf(needle) >= 0
                                               || (a.comment && a.comment.toLowerCase().indexOf(needle) >= 0))
        }
        selectedIndex = filteredApps.length > 0 ? 0 : -1
    }

    function launchSelected() {
        if (selectedIndex < 0 || selectedIndex >= filteredApps.length)
            return
        const app = filteredApps[selectedIndex]
        backend.openWith(app.desktopPath, app.id, targetPaths, defaultCheck.checked)
        accept()
    }

    footer: DialogButtonBox {
        alignment: Qt.AlignRight
        padding: 12
        background: Item {}
        Button {
            text: qsTr("Cancel")
            flat: true
            Material.roundedScale: theme.radius
            DialogButtonBox.buttonRole: DialogButtonBox.RejectRole
        }
        Button {
            text: qsTr("Open")
            flat: true
            enabled: dlg.selectedIndex >= 0
            Material.roundedScale: theme.radius
            Material.foreground: theme.accent
            onClicked: dlg.launchSelected()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10
        LayoutMirroring.enabled: Qt.application.layoutDirection === Qt.RightToLeft
        LayoutMirroring.childrenInherit: true

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 34
            radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
            color: theme.background
            border.color: searchBox.activeFocus ? theme.accent : theme.borderSubtle
            border.width: 1

            Glyph {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                width: 14
                height: 14
                name: "search"
                color: theme.dim
            }
            TextInput {
                id: searchBox
                anchors.fill: parent
                anchors.leftMargin: 32
                anchors.rightMargin: 10
                verticalAlignment: TextInput.AlignVCenter
                color: theme.foreground
                selectionColor: theme.accent
                selectedTextColor: theme.accentForeground
                font.pixelSize: 13
                clip: true
                selectByMouse: true
                onTextChanged: dlg.applyFilter()
                onAccepted: dlg.launchSelected()
                Keys.onEscapePressed: dlg.reject()
                Keys.onDownPressed: {
                    if (dlg.filteredApps.length > 0) {
                        dlg.selectedIndex = Math.min(dlg.filteredApps.length - 1, dlg.selectedIndex + 1)
                        appList.positionViewAtIndex(dlg.selectedIndex, ListView.Contain)
                    }
                }
                Keys.onUpPressed: {
                    if (dlg.filteredApps.length > 0) {
                        dlg.selectedIndex = Math.max(0, dlg.selectedIndex - 1)
                        appList.positionViewAtIndex(dlg.selectedIndex, ListView.Contain)
                    }
                }
                Label {
                    visible: !parent.text
                    anchors.verticalCenter: parent.verticalCenter
                    text: qsTr("Search applications…")
                    color: theme.dim
                    font: parent.font
                }
            }
        }

        SmoothScroller { id: appScroller; view: appList }

        ListView {
            id: appList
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
                onWheel: event => appScroller.wheel(event)
            }

            delegate: Rectangle {
                id: appRow
                required property int index
                required property var modelData
                readonly property bool picked: index === dlg.selectedIndex
                width: ListView.view.width
                height: modelData.comment ? 46 : 34
                radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                color: picked ? theme.selected : (rowHover.hovered ? theme.hover : "transparent")
                border.color: picked ? Qt.rgba(theme.accent.r, theme.accent.g, theme.accent.b, 0.45) : "transparent"
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1
                        Label {
                            Layout.fillWidth: true
                            text: appRow.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: 13
                            font.weight: appRow.picked ? Font.DemiBold : Font.Normal
                        }
                        Label {
                            visible: !!appRow.modelData.comment
                            Layout.fillWidth: true
                            text: appRow.modelData.comment || ""
                            elide: Text.ElideRight
                            font.pixelSize: 11
                            color: theme.dim
                        }
                    }
                    Rectangle {
                        visible: !!appRow.modelData.recommended
                        Layout.preferredWidth: recLabel.implicitWidth + 12
                        Layout.preferredHeight: 20
                        radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
                        color: theme.surface
                        border.color: theme.borderSubtle
                        Label {
                            id: recLabel
                            anchors.centerIn: parent
                            text: qsTr("Recommended")
                            font.pixelSize: 11
                            color: theme.accent
                        }
                    }
                }
                HoverHandler { id: rowHover }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: dlg.selectedIndex = appRow.index
                    onDoubleClicked: { dlg.selectedIndex = appRow.index; dlg.launchSelected() }
                }
            }
        }

        CheckBox {
            id: defaultCheck
            text: qsTr("Set as default for this file type")
            font.pixelSize: 12
            padding: 0
        }
    }
}
