# Drift

![Drift file manager](docs/screenshot.png)

A fast point-and-click file manager for Omarchy (Arch, Hyprland). C++17 and Qt Quick 6, following the Omarchy theme, Hyprland corner radius, and desktop language live.

- **Drives and network mounts before they are opened.** Every local disk and partition appears in the sidebar via UDisks2, mounted or not, alongside active GVfs network mounts. Click to mount and open; right-click for actions or click eject to unmount.
- **Tabs, split view, and responsive layout.** Open folders in tabs (`Ctrl+T`, middle-click) with session restore across restarts, toggle dual-pane split view (`F3`) for side-by-side work, or tile down to narrow windows where the sidebar becomes an overlay drawer.
- **Inspector and disk-cached previews.** Images, videos (`ffmpegthumbnailer`/`ffmpeg`), and PDFs (`pdftoppm`) render cached thumbnails in the grid and inspector pane (`Ctrl+I`), alongside text/code previews and async recursive folder size calculation.
- **Safe transfers with progress, cancel, and undo.** Chunked copy/move jobs report live byte progress and speed, prompt on name conflicts (Keep both, Replace, Skip), can be cancelled mid-transfer, and feed an in-session Undo/Redo stack (`Ctrl+Z` / `Ctrl+Shift+Z`).
- **Inline and batch rename.** Press `F2` on one item to rename inline, or on multiple items for find/replace, prefix/suffix, and sequential numbering with live preview.
- **Real desktop trash, Open With, archives, and search.** Uses `gio trash` with `.trashinfo` restoration and undo, discovers `.desktop` apps for "Open with...", compresses/extracts archives via `bsdtar`, searches subfolders recursively (`Ctrl+Shift+F`), and jumps anywhere via the command palette (`Ctrl+K`).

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
| Ctrl+1 / Ctrl+2 | List view, icon view |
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
