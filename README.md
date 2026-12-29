<div align="center">
<picture>
  <source media="(prefers-color-scheme: dark)" srcset="assets/icon-dark.svg">
  <img src="assets/icon-light.svg" width="104" alt="Brewlane icon">
</picture>

# Brewlane

**Your packages. One workspace.**

A native Homebrew manager for macOS.

[Download](https://github.com/sysctrladm/brewlane/releases/latest) · [Report an issue](https://github.com/sysctrladm/brewlane/issues) · [RootPrompt](https://rootprompt.ir)

macOS 14+ · Apple Silicon & Intel · Homebrew required

</div>

Brewlane brings package management, updates, services and maintenance into a single lightweight workspace. Built with SwiftUI, AppKit and your existing Homebrew installation. No account, telemetry or bundled third-party runtime.

## Features

| | |
|---|---|
| Packages | Inspect, install, upgrade, reinstall, pin and remove formulae and casks where supported |
| Updates | Review outdated packages and run a sequential, selectable queue |
| Discover | Search for formulae and casks, including an offline cached catalog |
| Services | Start, stop and restart current-user Homebrew services |
| Taps | Add and remove trusted repositories |
| Maintenance | Dry-run cleanup, unused dependencies, Homebrew Doctor and supported formula vulnerability findings |
| Backup | Brewfile import and export |
| Workspace | Package notes, operation history, diagnostics, optional menu bar, System/Light/Dark |

## Install

Download `Brewlane-Universal.dmg` from [Releases](https://github.com/sysctrladm/brewlane/releases). Open the disk image and drag Brewlane into Applications. Quit any old version before replacing it.

The app is ad-hoc signed, not notarized. If macOS blocks the app, use the built-in Privacy & Security approval for this specific application after verifying its source. Do not disable Gatekeeper globally.

Homebrew must already be installed. Brewlane detects both standard prefixes and supports choosing an existing custom executable in Settings. Packages requiring interactive terminal or administrator authentication may need to be managed separately in Terminal; Brewlane does not escalate privileges or collect passwords.

## Build on GitHub

Create an empty GitHub repository named `sysctrladm/brewlane`, without initializing a README or license. Extract the source archive on your Mac, open Terminal in the extracted Brewlane directory and run:

```sh
git init -b main
git add .
git commit -m "Brewlane v0.1.2"
git remote add origin https://github.com/sysctrladm/brewlane.git
git push -u origin main
```

GitHub Actions compiles and tests the application on macOS, builds both architectures, signs the universal app, verifies that the application launches and loads the inventory, creates and verifies the DMG, and publishes the release from main only. No Xcode, Python, Rust, Node.js, GitHub CLI or additional toolchain is required on your Mac. GitHub's built-in token is used for publishing. Repository/organization permissions must permit workflows to create releases.

The only manually uploaded release asset is the universal DMG; GitHub supplies its own source archives. Existing releases are not overwritten. Future versions use even patch numbers only (0.1.2, 0.1.4, etc.).

## Use

- Select a package to load details automatically; use More Actions or the contextual menu for package actions.
- Search Discover by typing in the search field (the query is debounced); Return also submits the query. Refresh checks the installation; the Updates page refresh explicitly updates Homebrew metadata.
- To see automatically installed dependencies, choose Show All in Installed or disable Hide dependencies in Installed under Settings > General.
- Upgrade Selected honors pinned formulae; Homebrew itself may upgrade additional dependencies required by an operation. Cancel Queue stops after the current command completes; it does not kill a running installer.
- Uninstall offers cask zap (declared leftovers), unused dependencies and package-specific cache cleanup. Review Homebrew’s dry-run output before removal; cleanup is previewed again after successful uninstall and requires separate confirmation. Zap can remove preferences and shared files; files unknown to Homebrew are not deleted.
- Settings opens centered on General; About, software update status and editable keyboard shortcuts are available there.
- Maintenance offers live dry-run output before cleanup. Standard cleanup can remove old versions and stale downloads; the all-cache option is more aggressive. Homebrew ultimately determines what it can remove.
- Security Findings uses the installed Homebrew version's `brew vulns --json` command. Older versions without this command will show an error. It covers supported formulae, not casks, unsupported sources, all installed artifacts or malware. Review the returned coverage information.
- Brewfile imports can execute Ruby; only select a file you trust. Imports do not request cleanup or upgrades.
- Settings allows a custom HTTP(S) proxy without credentials, the inherited environment or static macOS system proxy. PAC and authenticated proxy configuration are not implemented. macOS system networking handles the GitHub release request.
- Update notifications never install the application automatically. Application and package updates remain independent.

## Privacy and security

No telemetry. Inventory, catalog, notes, operation history and structured logs stay in your local Application Support/Brewlane folder. Logs are capped at 2,000 events with seven-day default retention; raw command output is displayed in memory, not saved to diagnostics. Operation history includes operation names. Package changes use Homebrew directly, without shell interpolation or root escalation. Homebrew and trusted third-party taps retain their own security model.

## Verification status

See [VALIDATION.md](VALIDATION.md) for checks completed during source preparation and the native acceptance checklist. GitHub Actions must pass before a DMG can be released.

---

<div align="center">

Developed by Mohammad Naeim · [RootPrompt](https://rootprompt.ir)

© 2026 RootPrompt

</div>
