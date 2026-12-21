import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Clickable breadcrumb bar that drops leading segments cleanly into an
// overflow button instead of slicing mid-word, supports middle-click new tab,
// drag-and-drop onto parent segments, and click/Ctrl+L path entry.
Item {
    id: root
    property bool editing: false
    signal finished()

    readonly property var allParts: backend.pathParts
    readonly property int maxVisibleCrumbs: {
        // Estimate how many trailing segments fit cleanly inside the bar width.
        const avail = Math.max(80, width - 38)
        let used = 0
        let keep = 0
        for (let i = allParts.length - 1; i >= 0; --i) {
            const nameLen = (allParts[i].name || "").length
            const est = Math.min(180, nameLen * 8 + (allParts[i].isHome ? 34 : 20)) + (keep > 0 ? 14 : 0)
            if (keep > 0 && used + est > avail)
                break
            used += est
            keep++
        }
        return Math.max(1, keep)
    }
    readonly property int startIndex: Math.max(0, allParts.length - maxVisibleCrumbs)
    readonly property bool hasOverflow: startIndex > 0
    readonly property var shownParts: allParts.slice(startIndex)

    function startEditing() {
        editing = true
        field.text = backend.activePath
        field.forceActiveFocus()
        field.selectAll()
    }

    Rectangle {
        anchors.fill: parent
        color: root.editing ? theme.elevated : theme.surface
        radius: Math.min(6, theme.radius > 0 ? theme.radius : 4)
        border.color: root.editing ? theme.accent : theme.borderSubtle
        border.width: 1
    }

    // Clicking empty bar area switches to path entry.
    MouseArea {
        anchors.fill: parent
        enabled: !root.editing
        onClicked: root.startEditing()
    }

    RowLayout {
        id: crumbsRow
        objectName: "crumbs"
        visible: !root.editing
        anchors.fill: parent
        anchors.leftMargin: 4
        anchors.rightMargin: 4
        spacing: 0

        // Overflow button for hidden parent segments (opens ancestor dropdown)
        Rectangle {
            id: ovBtn
            visible: root.hasOverflow
            Layout.preferredWidth: visible ? 26 : 0
            Layout.preferredHeight: 24
            Layout.alignment: Qt.AlignVCenter
            radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
            color: (ovHover.hovered || ovPopup.visible) ? theme.hover : "transparent"
            Behavior on color { ColorAnimation { duration: 90 } }
            Label {
                anchors.centerIn: parent
                text: "…"
                font.pixelSize: 13
                color: theme.dim
            }
            HoverHandler { id: ovHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                onClicked: mouse => {
                    if (mouse.button === Qt.MiddleButton) {
                        const parentPart = root.allParts[Math.max(0, root.startIndex - 1)]
                        if (parentPart)
                            backend.newTab(parentPart.path)
                    } else {
                        ovPopup.visible ? ovPopup.close() : ovPopup.open()
                    }
                }
            }

            Popup {
                id: ovPopup
                y: ovBtn.height + 6
                padding: 5
                width: Math.min(240, Math.max(160, root.width * 0.7))
                background: Rectangle {
                    color: theme.elevated
                    border.color: theme.line
                    border.width: 1
                    radius: Math.min(8, theme.radius > 0 ? theme.radius : 6)
                }
                enter: Transition {
                    NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 90; easing.type: Easing.OutCubic }
                }
                exit: Transition {
                    NumberAnimation { property: "opacity"; to: 0; duration: 70; easing.type: Easing.InCubic }
                }
                ColumnLayout {
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: root.allParts.slice(0, root.startIndex)
                        delegate: Rectangle {
                            id: ancRow
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 28
                            radius: Math.min(5, theme.radius > 0 ? theme.radius : 4)
                            color: ancHov.hovered ? theme.hover : "transparent"
                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                spacing: 7
                                Glyph {
                                    Layout.preferredWidth: 13
                                    Layout.preferredHeight: 13
                                    name: ancRow.modelData.isHome ? "home" : "folder"
                                    color: theme.dim
                                }
                                Label {
                                    Layout.fillWidth: true
                                    text: ancRow.modelData.name
                                    font.pixelSize: 12
                                    elide: Text.ElideMiddle
                                }
                            }
                            HoverHandler { id: ancHov }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                                onClicked: mouse => {
                                    ovPopup.close()
                                    if (mouse.button === Qt.MiddleButton)
                                        backend.newTab(ancRow.modelData.path)
                                    else
                                        backend.goTo(ancRow.modelData.path)
                                }
                            }
                        }
                    }
                }
            }
        }

        Repeater {
            model: root.shownParts
            delegate: RowLayout {
                id: crumb
                required property int index
                required property var modelData
                readonly property bool last: index === root.shownParts.length - 1
                spacing: 0
                Layout.fillWidth: false
                Layout.maximumWidth: last ? Math.max(72, root.width - (root.hasOverflow ? 46 : 16)) : 160

                Glyph {
                    visible: crumb.index > 0 || root.hasOverflow
                    Layout.preferredWidth: 12
                    Layout.preferredHeight: 12
                    Layout.alignment: Qt.AlignVCenter
                    name: "chevron"
                    color: theme.dim
                    strokeWidth: 1.8
                }

                Rectangle {
                    id: crumbPill
                    Layout.fillWidth: false
                    Layout.preferredWidth: Math.min(pillContent.implicitWidth + 12,
                                                    crumb.last ? Math.max(64, root.width - (root.hasOverflow ? 58 : 20)) : 148)
                    Layout.preferredHeight: 24
                    Layout.alignment: Qt.AlignVCenter
                    radius: Math.min(4, theme.radius > 0 ? theme.radius : 3)
                    color: dropZone.containsDrag ? theme.selected
                         : (crumbHover.hovered ? theme.hover : "transparent")
                    border.color: dropZone.containsDrag ? theme.accent : "transparent"
                    border.width: 1
                    Behavior on color { ColorAnimation { duration: 90 } }

                    RowLayout {
                        id: pillContent
                        anchors.centerIn: parent
                        width: Math.min(implicitWidth, parent.width - 10)
                        spacing: 5
                        Glyph {
                            visible: !!crumb.modelData.isHome
                            Layout.preferredWidth: 13
                            Layout.preferredHeight: 13
                            name: "home"
                            color: crumb.last ? theme.accent : theme.dim
                        }
                        Label {
                            Layout.fillWidth: true
                            text: crumb.modelData.name
                            elide: Text.ElideMiddle
                            font.pixelSize: 13
                            font.weight: crumb.last ? Font.DemiBold : Font.Normal
                            color: crumb.last ? theme.foreground : theme.dim
                        }
                    }
                    HoverHandler { id: crumbHover }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.MiddleButton)
                                backend.newTab(crumb.modelData.path)
                            else
                                backend.goTo(crumb.modelData.path)
                        }
                    }
                    DropArea {
                        id: dropZone
                        anchors.fill: parent
                        onDropped: drop => {
                            if (drop.hasUrls) {
                                const urls = []
                                for (let i = 0; i < drop.urls.length; ++i)
                                    urls.push(drop.urls[i].toString())
                                backend.dropPaths(urls, crumb.modelData.path, drop.proposedAction === Qt.CopyAction)
                                drop.accept()
                            }
                        }
                    }
                }
            }
        }

        // Trailing flexible empty spacer: clicking it enters path-editing mode
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true
            TapHandler { onTapped: root.startEditing() }
        }
    }

    TextInput {
        id: field
        visible: root.editing
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        verticalAlignment: TextInput.AlignVCenter
        color: theme.foreground
        selectionColor: theme.accent
        selectedTextColor: theme.accentForeground
        font.family: theme.monoFont
        font.pixelSize: 13
        clip: true
        selectByMouse: true
        onAccepted: {
            root.editing = false
            backend.goTo(text)
            root.finished()
        }
        Keys.onEscapePressed: {
            root.editing = false
            root.finished()
        }
        onActiveFocusChanged: if (!activeFocus) root.editing = false
    }
}
