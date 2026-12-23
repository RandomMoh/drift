# Drift: rules for working here

## Commits

- Many small commits, one idea each.
- Commit straight to `main`. No feature branches, no pull requests.
- The message is 3 to 6 words, all lowercase, plain and specific. No full stop, no prefixes like `feat:`.
- No filler or marketing words (polish, enhance, streamline, robust, seamless, leverage).
- No trailers: no `Co-Authored-By`, no "generated with" lines.
- Good: `fix sidebar highlight jump`, `add rename shortcut`, `speed up folder load`.
- Bad: `Polish Drift with motion and enhance the experience`.

## Working loop

1. `bin/build`, then `bin/test` (offscreen, must stay green).
2. `/usr/lib/qt6/bin/qmllint --unqualified disable src/*.qml` (only the `layoutDirection` warning is expected).
3. Look at the window: `omarchy agent look app --out shot.png -- ./build/drift <folder>`. Never launch the GUI from a shell.
4. `cmake --install build --prefix ~/.local` so the launcher and default file manager get the change.
5. Commit to `main`.

Every new `qsTr()` or `tr()` string must be added to `src/i18n/en.json`; the tests fail if it differs.
See `HANDOFF.md` for the layout of the project.
