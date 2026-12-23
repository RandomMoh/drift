# Drift

![Drift file manager](docs/screenshot.png)

A fast point-and-click file manager for Omarchy (Arch, Hyprland). C++17 and Qt Quick 6, following the Omarchy theme, Hyprland corner radius, and desktop language live.

- **Folders that show what's inside.** A folder wears its own photos and pages, documents show their first lines, and a git folder names its branch in the status bar.
- **Space map.** `Ctrl+3` draws the folder by weight, two levels deep and colored by kind of file, hidden files included. It stays on one disk and updates when files change.
- **Quick look.** `Space` opens a picture, PDF, text file, archive or folder without starting an app. The arrow keys go to the next file.
- **Shelf.** `Ctrl+S` puts files on a shelf that stays while you browse. Copy or move them all once you reach the right folder.
- **Colors.** Mark files and folders with one of six colors from the right-click menu. The mark is stored on the file, so it survives renames, moves and copies on disks with extended attributes.
- **Every disk in the sidebar.** Partitions appear through UDisks2 whether or not they are mounted, next to GVfs network mounts. Click to mount and open.
- **Transfers that lose nothing.** Copies and moves show progress, ask about name conflicts (keep both, replace, skip), can be cancelled, and can be undone with `Ctrl+Z`.
- **Tabs and split view.** Tabs come back after a restart, `F3` puts two folders side by side, and narrow windows turn the sidebar into a drawer.
- **Rename one or many.** `F2` renames in place, or opens find and replace with numbering and a preview when several files are selected.
- **The rest of the desktop.** Drift can be the system's file dialog and answers "show in folder" from other apps. It uses the desktop trash, "Open with" and archives through `bsdtar`.

![A home folder drawn as a space map](docs/space-map.png)

```
drift [--new-window] [folder]
```

## Keys

| Key | Does |
| --- | --- |
| Ctrl+K | Command palette |
| Ctrl+Shift+F | Search subfolders |
| F3 / Ctrl+\\ | Toggle split view |
| Alt+← / Alt+→ / Mouse Back/Forward | Back and forward |
| Alt+↑ / Backspace | Up one folder |
| Ctrl+T / Ctrl+W / Ctrl+Tab | New tab, close tab, switch tabs |
| Ctrl+B / Ctrl+I | Toggle sidebar, toggle inspector |
| Ctrl+L | Type a path |
| Ctrl+F | Filter this folder |
| Space | Quick look |
| Ctrl+S | Put on the shelf |
| Ctrl+1 / Ctrl+2 / Ctrl+3 | List, icons, space map |
| Ctrl++ / Ctrl+- / Ctrl+0 | Resize grid icons |
| Ctrl+H | Show or hide hidden files |
| Ctrl+D | Pin or unpin folder in sidebar |
| Ctrl+Z / Ctrl+Shift+Z | Undo and redo |
| Ctrl+A, Ctrl+C / X / V | Select all, copy, cut, paste |
| Ctrl+Shift+C / Ctrl+Shift+D | Copy path, duplicate |
| F2 | Inline rename (1 item) or batch rename (2+ items) |
| F6 | Move selection to other pane |
| Delete / Shift+Delete | Move to the trash / delete for good |
| Ctrl+Shift+N / Ctrl+Alt+N | New folder / new file |
| Alt+Enter | Properties |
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

MIT licensed.
