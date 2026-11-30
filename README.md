# Web Stats for macOS

Web Stats is a native macOS app and desktop widget for checking your Cloudflare Web Analytics visits at a glance. The small widget shows a visit total and daily chart. The medium widgets add a list of the five busiest countries or pages.

![Small and medium widget layouts in light and dark appearance](widget-preview.png)

## Requirements

- macOS 14 or newer
- Python 3 (standard library only; no additional packages required)
- Swift compiler on `PATH` (including a toolchain managed by [swiftly](https://www.swift.org/install/))
- macOS Command Line Tools (`xcode-select --install`)
- A Cloudflare Web Analytics account ID and API token with **Account Analytics Read** permission

No full Xcode installation or Apple Developer account is required.

## Install and set up

From this repository's root folder, run:

```sh
make install
open /Applications/WebStats.app
```

1. Enter your **Account ID**, **API token**, and optional **Hostname** in the app.
2. Choose **Save and refresh** and check that your visits appear.
3. Open **Edit Widgets** on your desktop and find **Web Stats**. Add the small widget, the medium countries widget, or the medium **Web Stats: Top Pages** widget.

Leave Hostname empty to show all sites in the account. To filter one site, enter its exact hostname, such as `greg76.github.io` or `www.example.com`, without a scheme or path.

Use the installed app rather than alternating between it and the copy in `build/`, which can cause ambiguity in widget discovery. To update, quit Web Stats, run `make install` again, and reopen the installed app. Installation copies and verifies the new bundle before replacing the old installation; the local build is kept.

If `/Applications` is not writable by your user, install to your own Applications folder instead of running the build as root:

```sh
make install INSTALL_DIR="$HOME/Applications"
open "$HOME/Applications/WebStats.app"
```

## Understanding the statistics

The app reads [**Cloudflare Web Analytics**](https://developers.cloudflare.com/web-analytics/) visits, not general Cloudflare proxy request counts.

- **Total:** visits over the rolling previous 168 hours.
- **Chart:** daily visits grouped by UTC calendar day, including today's partial count. Its calendar-day range differs from the rolling total.
- **Countries:** the five busiest countries during the same rolling 168 hours, shown in the medium widget.
- **Pages:** the five pages with the most visits during the same rolling 168 hours. When Hostname is empty, the list includes the hostname so that matching paths on different sites are distinguishable.

The app refreshes when opened. The widget requests updates about every 30 minutes, but macOS controls the actual schedule. Changes may not appear immediately.

## Privacy and storage

**The API token is stored locally without encryption, not in Keychain.** The app and widget share these files:

| Data | Location |
| --- | --- |
| Account ID, API token, and hostname | `~/Library/Application Support/WebStats/settings.plist` |
| Cached statistics | `~/Library/Caches/com.greg.webstat/stats.json` |

The app sets the shared directories to user-only access (`0700`) and the files to user-only read/write (`0600`). These permissions do not encrypt the token. Do not share the settings file or include it in a public repository.

## Widget troubleshooting

If the widget is missing or appears to use the wrong app copy, quit Web Stats, then inspect and reset registrations:

```sh
make widget-status
make unregister
open /Applications/WebStats.app
```

`make unregister` discovers all registered copies of this app's widget and unregisters them and their containing apps. No installation path is needed. Open the copy you want to use afterward; macOS normally discovers its embedded widget when opening the app. For a per-user installation, open `"$HOME/Applications/WebStats.app"` instead.

An existing desktop widget may need to be removed and added again through **Edit Widgets**. These commands do not delete settings, clear system caches, or restart processes. Other app copies still on disk may be rediscovered later.

## Development

### Build commands

| Command | Action |
| --- | --- |
| `make` or `make build` | Build and sign `build/WebStats.app`. |
| `make run` | Build and open the local app. |
| `make install` | Build and copy the app to `/Applications/WebStats.app`. |
| `make clean` | Remove build output and generated editor metadata, keeping settings, cached statistics, and the build-version counter. |
| `make widget-status` | List registered widget copies, including duplicate and disabled entries. |
| `make unregister` | Unregister all discovered copies of this app's widget and their containing apps. |

The Makefile wraps `scripts/build.py`, which invokes the Swift compiler from `PATH`, uses the macOS SDK directly, and ad-hoc signs both bundles by default. Each build increments the build version and replaces the previous local app bundle. You can also run `python3 scripts/build.py` directly.

To use an available Apple development signing identity:

```sh
make build SIGN='Apple Development: Your Name (IDENTIFIER)'
```

The same `SIGN` option works with `make install`.

### Editor support

`scripts/build.py` generates `compile_commands.json` in the repository root after a successful compilation and signature verification, using the actual compiler arguments for each Swift source file. SourceKit-LSP, the Swift language server used by editors such as Zed, reads it to resolve types across files with the correct SDK and target settings. If an already-open editor still reports missing shared types, restart its language server.

### Source layout and sandboxing

- `WebStats/App`: SwiftUI application.
- `WebStats/Widget`: WidgetKit extension.
- `WebStats/Shared`: shared data models, storage, Cloudflare client, and views.
- `scripts/`: build, installation, and widget unregistration helpers.

Each target keeps its own `Info.plist` and entitlements file alongside its sources. Both targets are sandboxed and use narrowly scoped file-access exceptions for the shared Library directories. This supports the current ad-hoc build without App Groups. A distribution-ready storage design should use properly signed App Groups and Keychain storage.

### App icon

Normal builds copy the checked-in `WebStats/Assets/WebStatsIcon.icns` into both bundles; they do not generate icons. The separate `WebStats/Assets.xcassets` catalog retains the PNG artwork but is not used by the build. Refer to [icon maintenance](icon-maintenance.md) before changing the icon.
