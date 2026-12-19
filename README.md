<img src="assets/AppIcon.svg" width="96" alt="Minimon chip icon">

# Minimon

Minimon shows CPU, GPU and RAM usage in the menu bar on Apple Silicon Macs running macOS 14 or later.

## Read the charts

Open the menu for the last five minutes of system-wide CPU, GPU and RAM usage. Each segment shows the highest sample in five seconds, with the newest on the right. The text shows the latest reading. Unfilled segments indicate missing samples, including time before launch. History stays in memory.

- **RAM** shows memory usage. Indigo bars track the same used-memory ratio as the current percentage. Missing readings leave gaps. The percentage stays neutral when macOS reports normal or unavailable memory pressure. Yellow indicates a warning and red indicates critical pressure. High usage alone does not trigger a warning.
- **Swap used** shows the amount of swap currently in use.
- **CPU** shows total utilization across all cores, even when the menu bar hides CPU or the Dock shows RAM. Green represents User (including nice time) and red represents System. Both layers come from the same peak sample. The first reading needs two samples. Missing readings leave gaps.
- **GPU** uses the utilization counter supplied by the graphics driver. A blue baseline indicates a measured zero. Missing counters show “Unavailable” in the menu and a dash in the menu bar.

Click the CPU, GPU or RAM row to toggle its menu bar indicator. The rows and graphs stay visible regardless of the checkmarks. Choose an interval from 0.5 to 5 seconds.

## Show a live metric in the Dock

Open **Dock Icon** in the menu bar and enable **Show in Dock**. Choose **CPU**, **GPU** or **RAM** to display one graph or gauge. The Dock icon has no text. Its accessibility label includes the metric and value. A gray slashed circle means the reading is unavailable. The Dock follows the refresh interval even when its metric is hidden in the menu bar.

CPU uses a filled graph and GPU uses blue vertical bars. Both show the last 80 seconds of five-second peaks. The RAM gauge turns yellow for Warning and red for Critical based on macOS memory pressure.

The Dock icon starts off. Minimon remembers both the switch and the selected metric across launches.

## Install the current release

The [latest published build](https://github.com/ihororlovskyi/minimon/releases/latest) is still named `sysbar`. The Minimon name and charts are on the development branch pending release.

```zsh
brew tap ihororlovskyi/tap
brew trust --cask ihororlovskyi/tap/sysbar
brew install --cask ihororlovskyi/tap/sysbar
```

Trust persists on your Mac. To update, run `brew update` and `brew upgrade --cask sysbar`. To uninstall, run `brew uninstall --cask sysbar`.

For manual installation, extract the release zip and drag `sysbar.app` to Applications. On first launch, right-click the app and choose Open.

## Moving to Minimon

Quit SysBar before launching `minimon.app`. Minimon copies the SysBar refresh interval and visibility settings once, preserving any existing Minimon choices. The old settings stay intact. Disable Launch at Login in SysBar and enable it again in Minimon if needed. Homebrew migration requires the new release and cask to be published.

See [CHANGELOG.md](CHANGELOG.md) for release notes.
