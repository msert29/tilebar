<p align="center">
  <img src="docs/icon.png" width="112" height="112" alt="Tilebar icon">
</p>

<h1 align="center">Tilebar</h1>

<p align="center">
  A second Dock of live, interactive widgets for macOS 14 Sonoma and newer (Apple Silicon + Intel).
</p>

<p align="center">
  <a href="https://github.com/msert29/tilebar/releases/latest">Download v1.0.0</a> ·
  <a href="#quick-start">Quick Start</a> ·
  <a href="#features">Features</a> ·
  <a href="#github-and-jira-widgets">GitHub &amp; Jira</a> ·
  <a href="#building-from-source">Build from Source</a>
</p>

---

<p align="center">
  <img src="docs/screenshots/dock-daily.png" alt="Tilebar Daily Profile and Quick Toggles Popover" width="100%">
</p>

<p align="center">
  <img src="docs/screenshots/dock-developer.png" alt="Tilebar Developer Profile with GitHub PRs and Jira Active Sprint" width="100%">
</p>

## Quick Start

### Option 1: Download the prebuilt app (no Xcode needed)

1. Download **`Tilebar-v1.0.0-macOS-universal.zip`** from the [Latest Release](https://github.com/msert29/tilebar/releases/latest).
2. Unzip it and drag **`Tilebar.app`** into your **`/Applications`** folder.
3. Because this release is not notarized with an Apple Developer ID yet, run this once in Terminal before opening (or right-click `Tilebar.app` > **Open**):

```bash
xattr -cr /Applications/Tilebar.app
open -a /Applications/Tilebar.app
```

4. By default, Tilebar sits quietly as a subtle glass dot at the bottom of your screen. Move your pointer over the dot to expand the dock; move away to hide it again.

### Option 2: Build and install from source

Requires macOS 14+ and Xcode 16+.

```bash
git clone https://github.com/msert29/tilebar.git
cd tilebar
chmod +x scripts/install.sh
./scripts/install.sh
```

This runs all unit tests, builds a universal (`arm64` + `x86_64`) Release bundle, signs it, installs `/Applications/Tilebar.app`, and launches it.

### Option 3: Open in Xcode

```bash
open Tilebar.xcodeproj
```

Select the **Tilebar** scheme and press `Cmd+R`.

---

## Features

- **Never steals focus**: Borderless non-activating `NSPanel` so clicking Play, toggling Wi-Fi/Dark Mode, checking off a reminder, or switching audio outputs keeps your cursor right where you were typing.
- **Hover-from-dot and flexible placement**: Rests as a minimal dot at the bottom edge (Left, Center, or Right aligned — automatically aware of left- or bottom-mounted macOS Docks), or pin it to Top, Bottom, or Floating anywhere per display.
- **Switchable profiles**: Switch between **Daily**, **Developer**, **Founder**, or custom profiles in one click from the floating capsule switcher above the dock, with per-profile wallpapers and automatic switching rules.
- **75+ live widgets across 20 categories**:
  - **Clocks & Time**: Flip Clock, Analog Minimal/Classic, World Clock, Stopwatch, Timer, Pomodoro, Posture, Drink Water.
  - **Weather**: Auto current location or custom city via Open-Meteo (zero API key required), Forecast, Hourly, Wind compass, Sunrise & Sunset.
  - **Calendar & Tasks**: Today Agenda, Next Event, Next Meeting (with Meet/Zoom/Teams join link), Week strip, Reminders (check off inline), Quick Notes.
  - **Media & System**: Now Playing (Music & Spotify), Battery ring, CPU/RAM/Network sparklines, Storage ring, Audio Output switcher, Mic Mute, Quick Toggles popover, Screenshot Capture, File Shelf, AirDrop drop target, Clipboard, Color Picker, Calculator, Unit Converter.
  - **Developer, Finance & Business**: GitHub PRs, Jira Active Sprint, Stocks, Crypto, Stripe, Plausible, Resend, Dub, Supabase, and social stats.
- **Edit mode and Widget Gallery**: Long-press any tile to configure it, or enter Edit Mode (`Cmd+E` or right-click > **Edit Dock**) to drag-reorder, resize (`1x`/`2x`/`3x`), remove, or browse live previews in the `940x560` Widget Gallery.
- **Wallpaper Gallery**: 42 bundled high-resolution wallpapers plus custom folder support, with automatic dock tint adaptation for bright wallpapers.
- **Local-first and private**: Layouts are saved as versioned JSON in `~/Library/Application Support/Tilebar/`. Connected service tokens live strictly in your macOS Keychain. Zero analytics, zero accounts, zero third-party SwiftPM dependencies.

## GitHub and Jira widgets

- **GitHub PRs**: Click the tile (or long-press to configure) to connect via GitHub browser Device Login, GitHub CLI (`gh`), or a personal token. Filter by **All**, **Review**, **Tagged**, or **Mine** in the popover — the live dock tile automatically syncs to whichever tab you select.
- **Jira Active Sprint**: Click **Sign in with Atlassian (Browser)** for one-click Atlassian OAuth 2.1 browser sign-in (works even when your organization disables personal API tokens, with automatic token refresh). Displays `<KEY-123> <summary> <status>` rows and falls back cleanly to open assigned tickets on Kanban boards.

## Permissions

Tilebar never prompts at launch. Permissions are requested only when you click **Grant access** on a widget that needs them:

| Permission | Used by |
|---|---|
| **Calendar** | Today Agenda, Next Event, Next Meeting, Week strip |
| **Reminders** | Reminders & Todos |
| **Location** | Weather (optional; you can also type any city manually) |
| **Accessibility / Screen Recording** | App Switcher previews, Screenshot Capture |
| **Microphone** | Voice Memo, Mic Mute |
| **Photos** | Recent Photo |
| **Automation (Apple Events)** | Music/Spotify controls, Dark Mode toggle, Mail unread |

> **Tip for source builders**: If you rebuild frequently from source, create a local self-signed Code Signing certificate in Keychain Access (`Tilebar Local Dev`) so macOS keeps your Calendar/Reminders grants across rebuilds instead of resetting them on ad-hoc hashes. `scripts/install.sh` picks it up automatically.

## Building from source and tests

```bash
# Run all unit tests
swift test

# On Apple Silicon if your shell runs under Rosetta
arch -arm64 swift test --filter TilebarTests
```

### Architecture

- `Sources/TilebarCore`: Versioned JSON `ProfileStore` (with v1-to-v2 migration), pure `DockLayoutMath`, `KeychainStore`, on-demand `PermissionService`, subscriber-counted shared providers (`ClockTicker`, `SystemStatsProvider`, `NowPlayingProvider`, `CalendarProvider`, `RemindersProvider`, `WeatherProvider`, `QuotesProvider`, `AudioProvider`, `FilesProvider`, `ScreenshotProvider`, `ConnectedServicesProvider`, `GitHubAndJiraService`, `QuickTogglesController`), and `WallpaperService`.
- `Sources/TilebarApp`: Non-activating `TilebarDockPanel`, hover-from-dot state machine, 75+ widgets, Edit Mode, Profile Switcher, Widget Gallery, Popovers, Wallpaper Gallery, native System Settings window, and Onboarding.
- `Tests/TilebarTests`: Unit tests for dock/tile layout math, left-dock alignment, profile persistence/migration, provider throttling, permission state transitions, and GitHub/Jira parsing.

## License

MIT — see [LICENSE](LICENSE).
