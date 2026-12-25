# Changelog

All notable changes are recorded here. The format follows [Keep a Changelog](https://keepachangelog.com/).

## [Unreleased]

### Changed
- New look for the Mac and iPhone apps. Every block says who started it: "started by you" or "started by claude".
- Statistics shows the last seven days as real time, with your blocks and your agents' blocks drawn differently. On iPhone, tap a day to see its blocks.
- Mac: Settings is a window with four pages, and every action has a key, listed in Settings > Shortcuts.
- Mac: Pomo shows a window at its first launch and whenever you open it again, so it can be reached when its menu bar icon is hidden.
- Mac: the menu bar icon has one colour and keeps its width while time passes.
- iPhone: two tabs, Timer and Stats. Settings and Devices open from the round button.

### Added
- iPhone: Pause and Resume on the Lock Screen and in the Dynamic Island.

### Fixed
- Text you typed is no longer lost when an agent starts a block, and never changes that block's label.
- iPhone: the Live Activity could freeze the app while it set its colours.

## [0.1.0] - unreleased

First public snapshot.

### Changed
- An agent's `start_focus` / `start_break` over a running block is refused unless it passes `replace: true`; the HTTP start body gains `if_idle` and `pomo start` gains `--if-idle`.
- Every `pomo` command now has a help description.
- Licence is MIT only (was MIT OR Apache-2.0); `LICENSE-MIT` is now `LICENSE` and `LICENSE-APACHE` is removed.
- Signed and notarised Mac release flow (`bundle.sh` with `SIGN_IDENTITY`, `release.sh`, Homebrew cask `hmrdkn-labs/tap/pomo`).
- `bundle.sh` stops early with a clear message when only the Command Line Tools are installed (full Xcode is required).
- Cargo.lock bumps to clear RUSTSEC advisories.

### Added
- Daily update check in the Mac app (Sparkle), off-switch in Settings; one request a day to GitHub for the appcast.
- Rust core: event log, pure timer reducer, SQLite store, statistics, normative test vectors (`spec/`).
- Peer-to-peer sync over iroh with single-use pairing tickets and device revocation.
- `pomod` daemon with a localhost HTTP API, `pomo` CLI, and an MCP server over stdio.
- Mac menu bar app (SwiftUI) with popover, stats, settings, device pairing and global shortcuts.
- iPhone app (SwiftUI) with Live Activity, widget, local notifications and QR pairing, plus an XCUITest
  end-to-end suite.
- "Paper and ink" design system and shared design tokens.

### Security
- Event and payload bounds, clock-skew handling, atomic ingest, single-instance lock, Host/Origin checks,
  stream and connection caps, token permission hardening (see `spec/events.md` and `SECURITY.md`).
