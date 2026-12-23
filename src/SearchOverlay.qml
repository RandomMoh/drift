import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Finds files by name in this folder and everything under it (Ctrl+Shift+F).
OverlayPanel {
    id: pop
    objectName: "searchOverlay"
    inputName: "recursiveSearchInput"
    width: Math.min(640, Overlay.overlay ? Overlay.overlay.width - 32 : 640)
    height: Math.min(560, Overlay.overlay ? Overlay.overlay.height - 48 : 560)
    rowHeight: 44

    readonly property var searcher: backend.searcher
    readonly property string place: backend.activePath === "/" ? "/" : backend.activePath.split("/").pop()
    property string searchedRoot: ""

    hint: qsTr("Search in %1").arg(place)
    busy: searcher.running
    rows: searcher.results
    nothing: searcher.running ? "" : (query.trim() === "" ? qsTr("Finds files and folders by name, however deep they are") : qsTr("Nothing in %1 matches “%2”").arg(place).arg(query.trim()))
    foot: query.trim() === "" ? "" : (searcher.truncated ? qsTr("The first %Ln results", "", searcher.count)
                                                         : qsTr("%Ln results", "", searcher.count))

    function openSearch() {
        picked = 0
        open()
        input.forceActiveFocus()
        input.selectAll()
        if (searchedRoot !== backend.activePath) {
            searchedRoot = backend.activePath
            if (query.trim() !== "")
                debounce.restart()
            else
                searcher.clear()
        }
    }
    onClosed: searcher.cancel()
    onEdited: debounce.restart()
    onTaken: index => {
        const found = rows[index]
        close()
        if (found.isDir)
            backend.goTo(found.path)
        else
            backend.revealPath(found.path)
    }
    Timer {
        id: debounce
        interval: 180
        onTriggered: pop.searcher.search(backend.activePath, pop.query, backend.activeModel.showHidden)
    }

    row: PanelRow {
        id: line
        FileIcon {
            Layout.preferredWidth: 24
            Layout.preferredHeight: 24
            kind: line.entry.kind || "file"
            path: line.entry.path || ""
            preview: true
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0
            Label {
                Layout.fillWidth: true
                text: line.entry.name || ""
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 13
                elide: Text.ElideMiddle
            }
            Label {
                visible: !!line.entry.relativeDir
                Layout.fillWidth: true
                text: line.entry.relativeDir || ""
                horizontalAlignment: Text.AlignLeft
                font.pixelSize: 12
                color: theme.dim
                elide: Text.ElideLeft
            }
        }
    }
}
