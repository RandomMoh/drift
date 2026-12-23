import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// Everything Drift can do and every place it knows, by a few letters of the
// name (Ctrl+K). A path typed in full can be gone to as well.
OverlayPanel {
    id: pop
    objectName: "commandPalette"
    inputName: "commandPaletteInput"
    glyph: "terminal"
    hint: qsTr("Go to a folder or run a command")
    nothing: qsTr("Nothing by that name")
    foot: qsTr("%Ln results", "", rows.length)

    signal actionTriggered(string actionId, var payload)

    property var entries: []

    headingFor: index => {
        if (query.trim() !== "" || index >= rows.length)
            return ""
        return index === 0 || rows[index - 1].group !== rows[index].group ? rows[index].group : ""
    }

    function openPalette() {
        const list = []
        const home = backend.placePath("home")
        const tidy = path => path === home ? "~" : (path.startsWith(home + "/") ? "~" + path.slice(home.length) : path)
        const place = (title, path, glyph, group) => list.push({ title: title, subtitle: tidy(path), group: group, glyph: glyph, id: "goTo", payload: path })
        const nameOf = path => path === "/" ? "/" : path.split("/").pop()

        for (const path of backend.recentPaths.slice(0, 6))
            if (path !== backend.activePath)
                place(nameOf(path), path, "folder", qsTr("Recent"))
        for (const pin of backend.bookmarks)
            place(pin.name, pin.path, "bookmark", qsTr("Places"))
        const homes = [["home", qsTr("Home"), "home"], ["desktop", qsTr("Desktop"), "desktop"], ["documents", qsTr("Documents"), "text"],
                       ["downloads", qsTr("Downloads"), "download"], ["pictures", qsTr("Pictures"), "image"],
                       ["music", qsTr("Music"), "audio"], ["videos", qsTr("Videos"), "video"], ["trash", qsTr("Trash"), "trash"]]
        for (const [id, title, glyph] of homes)
            if (backend.placePath(id) !== "")
                place(title, backend.placePath(id), glyph, qsTr("Places"))
        for (const drive of backend.drives.mountedDrives())
            place(drive.name, drive.path, "drive", qsTr("Drives"))
        for (const mount of backend.drives.networkMounts)
            place(mount.name, mount.path, "network", qsTr("Network"))

        const act = (id, title, keys, glyph) => list.push({ title: title, group: qsTr("Commands"), shortcut: keys, glyph: glyph, id: id })
        act("newTab", qsTr("New tab"), "Ctrl+T", "tab")
        act("newFolder", qsTr("New folder"), "Ctrl+Shift+N", "newFolder")
        act("newFile", qsTr("New file"), "Ctrl+Alt+N", "newFile")
        act("recursiveSearch", qsTr("Search subfolders"), "Ctrl+Shift+F", "search")
        act("viewList", qsTr("View as list"), "Ctrl+1", "list")
        act("viewIcons", qsTr("View as icons"), "Ctrl+2", "grid")
        act("viewMap", qsTr("View as space map"), "Ctrl+3", "map")
        act("quickLook", qsTr("Quick look"), "Space", "eye")
        act("toggleSplit", qsTr("Split view"), "F3", "split")
        act("togglePreview", qsTr("Inspector"), "Ctrl+I", "preview")
        act("toggleSidebar", qsTr("Sidebar"), "Ctrl+B", "sidebar")
        act("toggleHidden", qsTr("Show hidden files"), "Ctrl+H", "eye")
        act("shelve", qsTr("Put on the shelf"), "Ctrl+S", "shelf")
        act("toggleBookmark", qsTr("Pin or unpin folder"), "Ctrl+D", "bookmark")
        act("openTerminal", qsTr("Open terminal here"), "F4", "terminal")
        if (backend.canUndo)
            act("undo", qsTr("Undo"), "Ctrl+Z", "undo")
        if (backend.canRedo)
            act("redo", qsTr("Redo"), "Ctrl+Shift+Z", "redo")
        act("help", qsTr("Keyboard shortcuts"), "F1", "keyboard")

        entries = list
        query = ""
        refresh()
        open()
        input.forceActiveFocus()
    }

    function refresh() {
        const found = backend.rankEntries(query, entries, theme.accentInk.toString())
        const typed = query.trim()
        if (typed.startsWith("/") || typed.startsWith("~"))
            found.unshift({ title: typed, marked: "", subtitle: qsTr("Go to this path"), glyph: "forward", id: "goTo", payload: typed })
        rows = found
        picked = 0
    }

    onEdited: refresh()
    onTaken: index => {
        const entry = rows[index]
        close()
        actionTriggered(entry.id, entry.payload)
    }

    row: PanelRow {
        id: line
        Glyph {
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            name: line.entry.glyph || "command"
            color: theme.dim
        }
        Label {
            text: line.entry.marked || line.entry.title || ""
            horizontalAlignment: Text.AlignLeft
            textFormat: line.entry.marked ? Text.StyledText : Text.PlainText
            font.pixelSize: 13
            elide: Text.ElideRight
            Layout.maximumWidth: line.width * 0.6
        }
        Label {
            Layout.fillWidth: true
            text: line.entry.subtitle || ""
            horizontalAlignment: Text.AlignLeft
            font.pixelSize: 12
            color: theme.dim
            elide: Text.ElideMiddle
        }
        Keycaps {
            visible: !!line.entry.shortcut
            keys: line.entry.shortcut || ""
        }
    }
}
