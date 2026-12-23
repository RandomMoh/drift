# Drift handoff

Drift is a point-and-click file manager for Omarchy (Arch, Hyprland). C++17 and Qt Quick 6, Material style, built with CMake into one binary. It follows the Omarchy theme and language live. It exists because Folio 0.8.4 only listed mounted drives and was too keyboard-first.

## Where things are

| What | Where |
| --- | --- |
| Project | `~/Work/drift` (git, branch `main`, remote `origin` on GitHub, public) |
| Binary | `~/.local/bin/drift` |
| Launcher entry | `~/.local/share/applications/drift.desktop` |
| Icon | `~/.local/share/icons/hicolor/scalable/apps/drift.svg` |
| Default for folders | `inode/directory=drift.desktop` in `~/.config/mimeapps.list` |
| Shortcuts | end of `~/.config/hypr/bindings.lua`: Super+Shift+F opens Drift, Super+Alt+Shift+F opens it in the terminal's current directory |
| Backup of that file | `~/.config/hypr/bindings.lua.bak.1797505059` |
| Saved settings | QSettings `drift/drift` (view, sort, tabs, pins, shelf) |
| Build output | `build/` (ignored by git) |

Undo the system changes: delete the last three lines of `bindings.lua` and run `xdg-mime default folio.desktop inode/directory`.

## Source map

C++ (`src/`):
- `main.cpp` sets up the app, single-instance IPC (`QLocalServer`), and hands `backend`, `theme` and `translator` to QML.
- `backend.*` holds app state and actions: tabs + session restore, dual-pane split view, navigation history, pinned bookmarks, recent paths, clipboard, chunked transfer jobs with cancel/conflict policy, drag-drop, duplicate, undo/redo stack, trash/restore, batch rename, async folder size, archives, open-with, preview metadata, new folder/file, permissions, toasts.
- `foldermodel.*` is the list model for one folder: async read, disk watching, sorting, filter, selection, reactive selection properties, cut markers, type-ahead, drag-select.
- `searcher.*` runs cancellable recursive filename searches.
- `spacemap.*` weighs a folder off the GUI thread and cuts it into blocks for the space map.
- `look.*` reads what quick look shows (`Look::read`), draws PDF pages (`image://page/...`) and colors code.
- `peek.*` draws what sticks out of folders and the first lines on pages (`image://peek/...`).
- `thumbnails.*` caches image, video and PDF previews in `~/.cache/thumbnails` (`image://thumb/...`).
- `dragpreview.*` draws the card under the pointer while dragging (`image://drag/...`).
- `kinds.*` is the one place that says what kind a file is. `marks.*` keeps the color of a file in the `user.drift.color` attribute. `fuzzy.*` matches a few letters to a name.
- `drives.*` lists and mounts disks over UDisks2 and watches GVfs mounts.
- `desktopapps.*` finds apps for "Open with" and reads `.trashinfo` files.
- `fileops.*` copies, moves, measures and removes files.
- `portal.*` is the system file dialog (xdg-desktop-portal) and `org.freedesktop.FileManager1`.
- `theme.*` reads the Omarchy palette and names every shade used in QML. `translator.*` follows the Omarchy language.

QML (`src/`, all listed in `resources.qrc`):
- Windows: `Main.qml`, and `ChooserWindow.qml` for the file dialog.
- Views: `FilePane.qml` holds one of `FileList`, `FileGrid` or `SpaceMapView`. Around it are `PlacesPane` (sidebar), `PathBar`, `TabStrip`, `PreviewPane` (inspector) and `Shelf`.
- Over the window: `QuickLook`, `CommandPalette` and `SearchOverlay` (both on `OverlayPanel` and `PanelRow`), `HelpSheet`, `JobsPopup`, `Toast`.
- Dialogs: `NameDialog`, `BatchRenameDialog`, `PropertiesDialog`, `OpenWithDialog` and the questions in `Main.qml`, all on `DriftDialog`.
- Controls: `DriftButton`, `DriftField`, `DriftCheck`, `DriftSlider`, `DriftMenu`, `DriftTip`, `IconButton`, `SegmentedSwitch`, `Stepper`, `Keycaps`, `Spinner`, `LevelBar`, `MakeupBar`, `FactList`, `MarkRow`, `RenameField`, `DriftScrollBar`, `EmptyState`. `SmoothScroller` glides the wheel and `BandHandler` selects by dragging. Use these rather than Material's own.
- Drawn things: `Glyph` (line icons), `FileIcon` (folders and sheets).

The look: a drawer of files. One neutral ramp, one accent used rarely, hairlines instead of shadows. The thin level bar always means "how much of the whole". Color belongs to files, not to buttons.

Other:
- `tests/drift_tests.cpp` has every test. Each case is its own `ctest` entry, so they run side by side; `Rig` opens the real window.
- `src/i18n/en.json` is the string list; `da.json` is Danish.
- `share/` has the `.desktop` file and icon. `docs/` has the README images, taken with made-up files.
- `.github/workflows/test.yml` is CI. It lists its Arch packages itself.

## Not done

- Only English and Danish catalogs exist.
- Mounting a Windows drive needs the polkit password. If Windows hibernated (fast startup), NTFS can refuse to mount; the error shows in the toast.
- Not verified by hand: the Hyprland shortcuts being pressed, real polkit drive mounts, and drag-drop with external desktop apps.

## Rules

Read `CLAUDE.md`: commits go straight to `main`, 3 to 6 lowercase words, no filler.
