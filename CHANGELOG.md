# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased] — 0.0.7

### Changed

About Minimon opens a native submenu in English or Ukrainian with the version,
a release or build date and a GitHub link. The GPU Dock icon fills the square
with blue cells. Zero usage lights one bottom cell and missing samples leave
gaps. On narrow drawing surfaces, adjacent peaks share a column to preserve
the full 80 seconds.

### Removed

The separate About window and its copyright line have been removed.

## [0.0.6] — 2026-12-19

### Version transition

Minimon uses a patch-only sequence starting with 0.0.6. Future release tags use `v0.0.N`, incrementing only N. About shows the same lowercase `v` prefix once. Bundle versions stay numeric.
The five earlier releases retain their original numbers and tags below. The public
`v0.1.0-rc3` candidate and `v0.1.0` share the same source tree and count
once. Local Minimon builds 0.2.1 and 0.2.2 were never published.

Version 0.0.6 sorts below 0.2.0 and those local builds. For a manual update,
quit the old app and replace it with the new bundle, keeping preferences.
The Homebrew `sysbar` cask remains at 0.2.0. Install Minimon manually from its release page.

### Added

- CPU graphs in the menu and Dock show User and System from the same peak sample. The menu orders the charts by CPU, GPU and RAM.
- The About Minimon menu item shows the running version.
- The Dock shows a filled CPU graph, blue GPU bars or a RAM gauge colored by memory pressure.
- Optional graphics-only Dock icon for CPU, GPU or RAM, with a saved selection independent of menu bar visibility.
- Five-minute CPU, GPU and RAM usage history, the current RAM percentage colored by macOS memory pressure, and swap usage. Missing readings leave gaps.
- A monochrome chip icon with an M-shaped trace.

### Changed

- Renamed the app to Minimon. The project, target and scheme use `minimon`. Release builds produce `minimon.app` and `minimon-<version>.zip`.
- `CFBundleIdentifier` is now `com.ihororlovskyi.minimon` (was `com.ihororlovskyi.sysbar`), and `UserDefaults` keys moved from `sysbar.*` to `minimon.*`. Unlike the previous rename, settings are migrated: on first launch the app copies metric visibility and the refresh interval from the old `com.ihororlovskyi.sysbar` domain once, unless the new domain already has its own values. The old domain is left untouched.
- The snapshot recording flag changed from `SYSBAR_SNAPSHOT_RECORD` to `MINIMON_SNAPSHOT_RECORD`.
- About shows the build date when stamped and reserves the release date for confirmed distribution metadata.
- GitHub repository renamed `ihororlovskyi/sysbar` → `ihororlovskyi/minimon`. The `About` panel link and the changelog links point at the new slug; GitHub still serves the old URL via redirect.
- Launch at Login requires re-enabling in Minimon. The published Homebrew cask remains `sysbar` until the tap migration.

## [0.2.0] — 2026-07-27

### Added

- `Launch at Login` toggle in the dropdown, backed by `SMAppService`. The row mirrors the real system state and is re-read every time the menu opens, so revoking the login item in System Settings is reflected immediately. When macOS reports that the registration is waiting for approval, the row reads `Launch at Login — Approval Required` and opens `System Settings → General → Login Items` instead of registering again.
- Release date is now stamped into the app bundle at build time (`SysbarReleaseDate`) and shown in the About panel. Local development builds fall back to the executable's modification date.

### Changed

- Renamed from `Chipbar` to `sysbar`: app name, bundle, target, scheme, folders, scripts, CI artifacts, and the Homebrew cask. The release bundle is `sysbar.app`, the release zip is `sysbar-<version>.zip`, and the cask is `sysbar`. Homebrew migrates existing installations automatically via `cask_renames.json`, so `brew upgrade` is enough; manual installs need the old `Chipbar.app` dragged to Trash.
- `CFBundleIdentifier` is now `com.ihororlovskyi.sysbar` (was `com.ihororlovskyi.chipbar`). The app requests no system permissions, so nothing is lost — but the change moves the `UserDefaults` domain, and settings are **not** migrated. After updating, metric visibility and the refresh interval return to their defaults: CPU and GPU visible, RAM hidden, 1 second cadence.
- `About` is no longer a submenu. `About sysbar` opens the standard macOS About panel with the app icon, `Version <version> (<build>)`, release date, a clickable `GitHub` link, and the copyright line.
- The old hero banner, screenshots, and demo are temporarily removed; they carry the old wordmark and UI, and return after refreshed captures and the new logo.
- Homebrew 6 requires trusting the third-party cask before installation: `brew trust --cask ihororlovskyi/tap/sysbar`. Because this ad-hoc-signed build remains quarantined, first launch from `/Applications` via right-click `sysbar.app` → `Open` is required for Homebrew and manual installs.
- `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` bumped to `0.2.0`.

## [0.1.3] — 2026-05-20

### Added

- Real `.icns` app icon bundled at `Sources/Chipbar/Resources/AppIcon.icns` (Mono Light variant: silver squircle, dark chip with `Chipbar` wordmark, monochrome CPU / GPU / RAM traces). Wired via `CFBundleIconFile` in `Info.plist` and rendered at every macOS size (16 / 32 / 128 / 256 / 512, 1x + 2x) so Finder / Dock / Cmd-Tab / Launchpad / "Open With" / Spotlight / About panel all show real artwork instead of the generic placeholder. The menu-bar item stays text-only — by design. README banner uses the animated hero SVG (`assets/img/chipbar-hero-animated.svg`).
- Refresh-interval picker exposes four cadences: `0.5 sec`, `1 sec` (default), `2 sec`, `5 sec`. UserDefaults key bumped from `chipbar.refreshIntervalSeconds` (`Int`) to `chipbar.refreshIntervalSecondsV2` (`Double`); the old value is read once and migrated on first launch so v0.1.2 users keep their cadence. Submenu title renamed `Update every` → `Interval`.
- Pixel-level `StatusBarView` snapshot tests under `Tests/ChipbarTests/__Snapshots__/` covering 1-, 2-, 3-cell layouts × representative CPU / GPU / RAM percentages. Replaces the visual portion of the manual smoke checklist; AppKit views are drawn offscreen into `NSImage` and byte-compared against reference PNGs.

### Changed

- Full rebrand back to `Chipbar`. The v0.1.1 / v0.1.2 path of migrating to `mchip` is reverted: app name, bundle, target, scheme, folders, scripts, CI artifacts, and Homebrew cask are all `Chipbar` / `chipbar` again. `CFBundleName` and `CFBundleDisplayName` are now a literal `Chipbar` (was `mchip-v$(MARKETING_VERSION)`); the release bundle is `Chipbar.app` (was `mchip-v<version>.app`); the release zip is `Chipbar-<version>.zip` (was `mchip-<version>.zip`); the GitHub release title is `Chipbar <tag>` (was `mchip <tag>`); the Homebrew cask in [`ihororlovskyi/homebrew-tap`](https://github.com/ihororlovskyi/homebrew-tap) is `chipbar` (was `mchip`). User-visible menu strings now read `Chipbar • v<version> • <dd MMM yy>` and `Quit Chipbar`. `CFBundleIdentifier` stays `com.ihororlovskyi.chipbar` to preserve LaunchServices identity and granted permissions; UserDefaults keys (`chipbar.show.*`, `chipbar.refreshIntervalSecondsV2`) also stay so v0.1.2 users keep their settings. Migration for existing users: `brew uninstall --cask mchip && brew install --cask chipbar` once; manual installs need to drag `mchip-v0.1.2.app` to Trash and install the new `Chipbar.app`.
- Internal rename to match the brand: Xcode project `mchip.xcodeproj` → `Chipbar.xcodeproj`, target / scheme `mchip` → `Chipbar`, source directory `Sources/mchip/` → `Sources/Chipbar/`, test target `mchipTests` → `ChipbarTests` (folder `Tests/mchipTests/` → `Tests/ChipbarTests/`), archive path `build/mchip.xcarchive` → `build/Chipbar.xcarchive`, binary inside the bundle `Contents/MacOS/mchip` → `Contents/MacOS/Chipbar`. `project.yml` regenerated via `xcodegen generate`.
- GitHub repository renamed `ihororlovskyi/mchip` → `ihororlovskyi/chipbar`. In-tree URL references updated: `StatusBarController.repositoryURL` (`About → GitHub` row) and `CHANGELOG.md` compare/release links now point at the canonical new slug. GitHub still serves the old URL via 301 redirect.
- `actions/checkout` bumped from `v4` to `v5` in `.github/workflows/release.yml` and `ci.yml`, ahead of GitHub's Node.js 20 deprecation.
- About submenu collapsed to a single inline info row `Chipbar • v<version> • <dd MMM yy>` above the clickable `GitHub` row. No "Leave feedback" CTA; the `GitHub` row is the only link out.
- `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` bumped to `0.1.3`.

## [0.1.2] — 2026-05-18

### Changed

- RAM cell is now hidden by default on fresh installs (`chipbar.show.ram` defaults to `false`). The menu-bar item ships as a two-cell `CPU` + `GPU` layout out of the box; users who already persisted a visibility value keep it. The all-off fallback also lands on CPU + GPU on, RAM off instead of re-enabling all three.
- In-tree references to the GitHub repository slug updated from `ihororlovskyi/chipbar` to `ihororlovskyi/mchip` to match the repository rename: `About → GitHub` row (`StatusBarController.repositoryURL`) and `CHANGELOG.md` compare/release links. GitHub still serves the old URL via 301 redirect, but the in-tree links now point at the canonical location.
- Homebrew cask renamed `chipbar` → `mchip` in [`ihororlovskyi/homebrew-tap`](https://github.com/ihororlovskyi/homebrew-tap) (`Casks/chipbar.rb` → `Casks/mchip.rb`; internal `cask`/`name`/`url`/`homepage` updated to the new slug). New install command is `brew install --cask mchip`; the cask `url` stanza now also sets `quarantine: false`, so future installs skip the Gatekeeper "Apple could not verify…" prompt on ad-hoc-signed builds. Users on the old cask: run `brew uninstall --cask chipbar && brew install --cask mchip` once to migrate.
- Release workflow points at the renamed cask (`homebrew-tap/Casks/mchip.rb`, commit message `mchip: <version>`) and the GitHub release title is now `mchip <tag>` instead of `Chip Bar <tag>`.
- The release `.app` bundle is now named `mchip-v<version>.app` (e.g. `mchip-v0.1.2.app`) instead of `Chipbar.app`. `CFBundleName` and `CFBundleDisplayName` resolve to the same string at build time via `mchip-v$(MARKETING_VERSION)`. `CFBundleIdentifier` stays `com.ihororlovskyi.chipbar`, so LaunchServices treats this as the same app and previously granted permissions are preserved. The cask now declares `app "mchip-v#{version}.app"`. Users on `brew install --cask mchip` will see the previous `/Applications/Chipbar.app` removed and `mchip-v0.1.2.app` installed in its place automatically on `brew upgrade`; manual installs need to drag the old `Chipbar.app` to Trash themselves. The Xcode target, scheme, and the binary inside the bundle (`Contents/MacOS/Chipbar`) are still called `Chipbar` — that rename is tracked for v0.1.3.
- `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` bumped to `0.1.2`.

## [0.1.1] — 2026-05-16

### Added

- Per-metric visibility toggles: `CPU` / `GPU` / `RAM` rows in the dropdown now act as checkboxes that hide or show the corresponding cell in the menu-bar item. Persisted as `chipbar.show.cpu` / `chipbar.show.gpu` / `chipbar.show.ram`. The last visible metric cannot be turned off; if all three are stored as `false`, the app falls back to showing all on next launch.
- `About` submenu in the dropdown, listing the app name (`mchip`), version (`v<CFBundleShortVersionString>`), build date (executable `mtime`, formatted `dd MMM yy`), and a `GitHub` entry that opens the repository (`https://github.com/ihororlovskyi/mchip`) in the default browser.

### Changed

- User-facing app name is now `mchip` (`CFBundleDisplayName`); menu quit item reads `Quit mchip`. Bundle identifier, scheme, target name, scripts, cask, and `UserDefaults` keys remain `chipbar`/`Chipbar` — no migration needed.
- Status-bar item width is now derived from the number of visible metrics instead of a fixed three-cell width.
- `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` bumped to `0.1.1`.
- `GPUReader` rewritten on top of public IOKit: enumerates `IOAccelerator` services and reads `Device Utilization %` from each one's `PerformanceStatistics` dictionary, taking the maximum across services. The private `libIOReport.dylib` `dlopen` bridge (`IOReportBridge`, `IOReportCopyChannelsInGroup` / `IOReportCreateSubscription` / `IOReportCreateSamples` / `IOReportCreateSamplesDelta`, `GPU Stats` channel filtering, `GPU Idle Residency` parsing, delta-based residency math, `primed`/`previousActive`/`previousTotal` state) is gone. Works on Apple Silicon (AGX) and Intel + AMD/NVIDIA discrete GPUs alike.

### Fixed

- GPU usage rendering on Apple Silicon: previously always reported `0%` under load. The new `IOAccelerator` / `Device Utilization %` path returns live utilisation.

## [0.1.0] — 2026-05-16

Initial release.

### Added

- macOS menu bar app showing CPU / GPU / RAM utilisation, refreshed every 1s or 2s.
- `CPUReader` using `host_cpu_load_info`.
- `GPUReader` using the private IOReport framework (`/usr/lib/libIOReport.dylib`), with fault-tolerant fallback to a zero reader when the API is unavailable (e.g. headless CI runners).
- `RAMReader` using `host_statistics64`.
- `MetricsSampler` actor with reschedulable interval.
- `Preferences` wrapper over UserDefaults with a publisher for refresh-interval changes.
- `StatusBarController` + `StatusBarView` two-row icon + percentage rendering with a click-through menu (interval picker + Quit).
- XcodeGen `project.yml` (arm64, manual ad-hoc signing).
- `xcodebuild` test suite (17 tests covering CPU, GPU, RAM, Sampler, Preferences, Snapshot).
- GitHub Actions: `ci` (tests on PR / push to main, `macos-15` runner) and `release` (tag-triggered build, sign, zip, GitHub release, Homebrew cask bump).
- `scripts/build-release.sh` — archive, export, ad-hoc sign, zip; stamps `MARKETING_VERSION` / `CURRENT_PROJECT_VERSION` into `Info.plist`.
- `scripts/update-cask.sh` — bumps `version` / `sha256` in the tap cask.
- Homebrew tap at [`ihororlovskyi/homebrew-tap`](https://github.com/ihororlovskyi/homebrew-tap), installable via `brew install --cask chipbar`.

[Unreleased]: https://github.com/ihororlovskyi/minimon/compare/v0.0.6...HEAD
[0.0.6]: https://github.com/ihororlovskyi/minimon/compare/v0.2.0...v0.0.6
[0.2.0]: https://github.com/ihororlovskyi/minimon/compare/v0.1.3...v0.2.0
[0.1.3]: https://github.com/ihororlovskyi/chipbar/compare/v0.1.2...v0.1.3
[0.1.2]: https://github.com/ihororlovskyi/chipbar/compare/v0.1.1...v0.1.2
[0.1.1]: https://github.com/ihororlovskyi/chipbar/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/ihororlovskyi/chipbar/releases/tag/v0.1.0
