# fvm_menubar

Menu bar / tray app that shows and switches the Flutter / Dart versions
managed by [fvm](https://fvm.app).

```
Flutter 3.50.2         [3.51.0 available]  ← version set with `fvm global`;
Dart 3.14.2                                   green pill if a newer stable
                                              release is not downloaded yet
────────────────────────
INSTALLED VERSIONS
✓ 3.50.2                            ← installed locally, active version has a check mark
  stable (3.50.2)
────────────────────────
Install Version ▸  beta / master / …  ← only versions that are not installed yet
                   Stable releases ▸ 3.50.x ▸ 3.50.1 …
────────────────────────
Refresh
Settings…                           ← window: show / change / pick the path to fvm
Quit FVM Menubar
```

* Click an installed version → `fvm global <version>`
* Click an available version → `fvm install <version>`
* The icon is the Flutter logo, **grey** when fvm cannot be found, and with a
  green **+** when a newer stable release than the global version is available
  but not downloaded yet.
* fvm is searched for in: setting → `PATH` → Homebrew, `~/.pub-cache/bin`,
  `~/.fvm_flutter/bin`, Chocolatey, Scoop …
* Settings: `~/.fvm_menubar/settings.json`
* Settings → **Launch at startup** starts the app when you log in. macOS uses
  `SMAppService` (macOS 13+; the app then appears under System Settings →
  General → Login Items), Windows a value in
  `HKCU\Software\Microsoft\Windows\CurrentVersion\Run`. The switch shows
  what the system reports; nothing is stored in `settings.json`.

## Structure (pub workspace + melos)

| Directory | Contents |
| --- | --- |
| `packages/fvm_menubar_core` | Almost all of the functionality: fvm access, cubits, menu model, tray controller, settings window, `runFvmMenubar()` |
| `apps/fvm_menubar_macos` | Thin macOS app (`main` only calls `runFvmMenubar()`), `LSUIElement`, no sandbox; the menu is drawn natively by `TrayBridge.swift` |
| `apps/fvm_menubar_windows` | Thin Windows app, the window starts hidden |

State management: `flutter_bloc` / cubits (`FvmCubit`, `SettingsCubit`).
Tray and menus: `nativeapi` on Windows; on macOS a Swift `TrayBridge` that
draws custom two-line menu rows. Projects created with `very_good_cli`.

## Getting started

```sh
dart pub global activate melos     # once
dart pub get
melos bootstrap
melos run run:macos                # on a Mac
melos run run:windows              # on Windows
```

## melos commands

| Command | Purpose |
| --- | --- |
| `melos bootstrap` | Fetch the dependencies of all packages, synchronise shared versions |
| `melos run upgrade` / `upgrade:major` | Upgrade the dependencies of all packages (+ bootstrap) |
| `melos run outdated` | Show outdated dependencies |
| `melos run sync` | bootstrap + `dart fix` + format |
| `melos run analyze` | `flutter analyze --fatal-infos` in all packages |
| `melos run format` / `format:check` | Format / check formatting |
| `melos run fix` | `dart fix --apply` in all packages |
| `melos run test` | Tests of all packages |
| `melos run check` | format:check + analyze + test (like CI) |
| `melos run build:macos` / `build:windows` | Release builds |
| `melos run clean:all` | Delete build outputs |

## Windows build

Flutter cannot cross-compile, so the `.exe` has to be built on Windows:

```sh
melos run build:windows
# → apps/fvm_menubar_windows/build/windows/x64/runner/Release/ (the whole folder is the app)
```

Without a Windows machine, run the **build_windows** workflow
(`.github/workflows/build_windows.yaml`) from the Actions tab: it uploads
`fvm_menubar_windows.zip` as an artifact. Pushing a `v*` tag also attaches the
zip to a GitHub release.

## Notes

* The macOS app is **not** in the App Sandbox, because it starts fvm as a
  process and reads `~/fvm`.
* On Linux the core package can only be tested with the GTK / X11 headers
  installed (`cnativeapi` builds native parts there). Not needed on
  macOS / Windows.
