# Drift handoff

Drift is a point-and-click file manager for Omarchy (Arch, Hyprland). C++17 and Qt Quick 6, Material style, built with CMake into one binary. It follows the Omarchy theme and language live. It exists because Folio 0.8.4 only listed mounted drives and was too keyboard-first.

## Where things are

| What | Where |
| --- | --- |
| Project | `~/Work/drift` (git, branch `main`, no remote) |
| Binary | `~/.local/bin/drift` |
| Launcher entry | `~/.local/share/applications/drift.desktop` |
| Icon | `~/.local/share/icons/hicolor/scalable/apps/drift.svg` |
| Default for folders | `inode/directory=drift.desktop` in `~/.config/mimeapps.list` |
| Shortcuts | end of `~/.config/hypr/bindings.lua`: Super+Shift+F opens Drift, Super+Alt+Shift+F opens it in the terminal's current directory |
| Backup of that file | `~/.config/hypr/bindings.lua.bak.1797505059` |
| Saved settings | QSettings `drift/drift` (view mode, hidden files, sort) |
| Build output | `build/` (ignored by git) |

Undo the system changes: delete the last three lines of `bindings.lua` and run `xdg-mime default folio.desktop inode/directory`.

## Source map

C++ (`src/`):
- `main.cpp` sets up the app, single-instance IPC (`QLocalServer`), and hands `backend`, `theme` and `translator` to QML.
- `backend.*` holds app state and actions: tabs + session restore, dual-pane split view, navigation history, pinned bookmarks, recent paths, clipboard, chunked transfer jobs with cancel/conflict policy, drag-drop, duplicate, undo/redo stack, trash/restore, batch rename, async folder size, archives, open-with, preview metadata, new folder/file, permissions, toasts.
- `foldermodel.*` is the list model for one folder: async read, disk watching, sorting, filter, selection, reactive selection properties, cut markers, type-ahead, drag-select.
- `searcher.*` runs cancellable async recursive filename searches across subfolders.
- `drives.*` lists and mounts disks over UDisks2 on D-Bus (with cached space metrics) and watches GVfs mounts under `/run/user/$UID/gvfs`.
- `desktopapps.*` discovers installed `.desktop` applications for "Open with..." and parses FreeDesktop `.trashinfo` files.
- `fileops.*` does chunked progress copy/move (preserving relative symlinks), recursive size measurement, remove, path joining, and unique names.
- `thumbnails.*` provides async disk-cached (`~/.cache/thumbnails/normal/`) image, video, and PDF thumbnails as `image://thumb/...`.
- `theme.*` reads the palette from Omarchy and derives the shades; `translator.*` follows the Omarchy language.

QML (`src/`, all listed in `resources.qrc`):
- `Main.qml` is the window, responsive toolbar, tab strip, dual-pane host, overlay drawer, trash banner, transfer popover, shortcuts, menus and dialogs.
- `FileList.qml` and `FileGrid.qml` are the two views (with inline rename and drag-drop). `PlacesPane.qml` is the sidebar. `PathBar.qml` is the breadcrumbs. `PreviewPane.qml` is the right-hand inspector.
- `NameDialog.qml`, `BatchRenameDialog.qml`, `PropertiesDialog.qml`, `OpenWithDialog.qml`, `SearchOverlay.qml`, and `CommandPalette.qml` are modals/overlays.
- `SmoothScroller.qml` (wheel glide) and `BandHandler.qml` (drag-select) are small helpers.
- `Glyph.qml`, `IconButton.qml` and `FileIcon.qml` are drawn icons and buttons.

Other:
- `tests/drift_tests.cpp` has 33 tests, including a real-window test.
- `src/i18n/en.json` is the string list; `da.json` is Danish.
- `share/` has the `.desktop` file and icon. `docs/screenshot.png` is the README image.
- `.github/workflows/test.yml` is CI.

## Not done

- Only English and Danish catalogs exist.
- Mounting a Windows drive needs the polkit password. If Windows hibernated (fast startup), NTFS can refuse to mount; the error shows in the toast.
- Not verified by hand: the Hyprland shortcuts being pressed, real polkit drive mounts, and drag-drop with external desktop apps.

## Rules

Read `CLAUDE.md`: commits go straight to `main`, 3 to 6 lowercase words, no filler.
