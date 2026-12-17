# Drift

![Drift showing a folder of holiday photos in the icon view](docs/screenshot.png)

A point-and-click file manager for Omarchy. A sidebar with your folders and drives, back/forward/up and a path bar on top, and your files in a list or as big tiles. Double-click opens, right-click gives the usual menu, and it follows the Omarchy theme and language.

- **Drives that are there before they are open.** Every disk and partition is listed in the sidebar, mounted or not. Click one and it mounts and opens (you get the system's password prompt, as in any file manager). The little button next to a mounted one unmounts it.
- **Two views.** A list with Name, Modified, Size and Type headings you can click to sort, and an icon view where pictures show themselves.
- **Never overwrites.** Pasting where a name is taken makes "name (copy)". Copy, cut and paste work with other apps' file managers, and nothing slow blocks the window.
- **Trash that is the real one.** Delete moves to the trash through `gio`, so Nautilus, Dolphin and friends see the same trash. Shift+Delete deletes for good, after asking.

```
drift [folder]
```

## Feel

Rows arrive one after another when a folder opens, and a folder you enter slides in from the side. Files that appear or disappear on disk animate where they happen instead of the list jumping. The mouse wheel glides, the sidebar highlight slides to the place you are in, and menus and dialogs ease in. Drag a box over empty space to select (hold Ctrl to add to the selection), or just start typing a name to jump to it.

## Keys

| Key | Does |
| --- | --- |
| Alt+← / Alt+→ / Alt+↑ or Backspace | Back, forward, up |
| Ctrl+L | Type a path |
| Ctrl+F | Filter this folder |
| Ctrl+1 / Ctrl+2 | List view, icon view |
| Ctrl+H | Show or hide hidden files |
| Ctrl+A, Ctrl+C / X / V | Select all, copy, cut, paste |
| F2 | Rename |
| Delete / Shift+Delete | Move to the trash / delete for good |
| Ctrl+Shift+N | New folder |
| F4 | Open a terminal here |
| F5 | Refresh |
| F1 | Every shortcut |
| Ctrl+Q | Quit |

## Build

```
bin/build      # builds into build/
bin/test       # builds, then runs the tests offscreen
cmake --install build --prefix ~/.local   # puts it in the app launcher
```

C++ and Qt Quick, like Omarchy's own apps. `src/foldermodel.*` reads a folder off the GUI thread, `src/drives.*` talks to UDisks2, `src/backend.*` is everything a click can do, and the `*.qml` files are the window.

## Not yet

Drag and drop between folders, "Open with…", restoring from the trash, and tabs.

MIT licensed.
