import QtQuick
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Layouts

// Every transfer under way: what it is on now, how far it got, and a way to stop it.
Popup {
    id: root
    padding: 16
    Material.roundedScale: theme.panelRadius
    transformOrigin: Popup.BottomRight
    enter: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 120; easing.type: Easing.OutCubic }
        NumberAnimation { property: "scale"; from: 0.97; to: 1; duration: 180; easing.type: Easing.BezierSpline; easing.bezierCurve: theme.ease }
    }
    exit: Transition { NumberAnimation { property: "opacity"; to: 0; duration: 80 } }
    background: Rectangle {
        color: theme.elevated
        border.color: theme.line
        border.width: 1
        radius: theme.panelRadius
    }
    // The last one finished, so there is nothing left to show.
    Connections {
        target: backend
        function onJobsChanged() { if (backend.jobCount === 0) root.close() }
    }

    ColumnLayout {
        width: parent.width
        spacing: 16
        Repeater {
            model: backend.jobs
            delegate: ColumnLayout {
                id: job
                required property var modelData
                Layout.fillWidth: true
                spacing: 8
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        Label {
                            Layout.fillWidth: true
                            text: job.modelData.label
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: 13
                            font.weight: Font.Medium
                            elide: Text.ElideMiddle
                        }
                        Label {
                            Layout.fillWidth: true
                            visible: !!job.modelData.currentFile
                            text: job.modelData.currentFile || ""
                            horizontalAlignment: Text.AlignLeft
                            font.pixelSize: 12
                            color: theme.dim
                            elide: Text.ElideMiddle
                        }
                    }
                    IconButton {
                        visible: !!job.modelData.cancellable
                        implicitWidth: 28
                        implicitHeight: 28
                        iconSize: 14
                        glyph: "close"
                        tip: qsTr("Cancel")
                        onClicked: backend.cancelJob(job.modelData.id)
                    }
                }
                LevelBar {
                    Layout.fillWidth: true
                    value: job.modelData.progress
                    lively: true
                }
                RowLayout {
                    Layout.fillWidth: true
                    Label {
                        Layout.fillWidth: true
                        text: job.modelData.totalText ? qsTr("%1 of %2").arg(job.modelData.doneText).arg(job.modelData.totalText) : (job.modelData.doneText || "")
                        horizontalAlignment: Text.AlignLeft
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: theme.dim
                    }
                    Label {
                        text: job.modelData.speedText || ""
                        font.pixelSize: 12
                        font.features: ({ "tnum": 1 })
                        color: theme.dim
                    }
                }
            }
        }
    }
}
