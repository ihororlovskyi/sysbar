# minimon

minimon - is a tiny macos monitor of apple silicon chip process

Formerly `sysbar`: the app, the Homebrew cask and the repository were renamed to `minimon`.

## Design
```md
CPU  GPU  RAM
 4%  20%  25%
```

## Install

You can install it from my homebrew tap
```zsh
brew tap ihororlovskyi/tap
brew trust --cask ihororlovskyi/tap/minimon
brew install --cask minimon
```
Or you can download the latest release manually:
1. Download and extract the zip file from the latest GitHub release.
2. Drag `minimon.app` into your computer's Applications folder.

For both Homebrew and manual installations, first launch minimon via `/Applications` → right-click `minimon.app` → "Open".

## Update

```zsh
brew update
brew upgrade --cask minimon
```

## Uninstall

```zsh
brew uninstall --cask minimon
```

See [CHANGELOG.md](CHANGELOG.md) for release notes.

Have fun ;)
