# Validation — Brewlane 0.1.0

## Build repair

GitHub Actions run 141837705365 compiled both release architectures successfully and passed all five XCTest tests. Packaging stopped at universal binary verification because the lipo input file followed the architecture list. Both verification commands are corrected. Static checks and a clean patch application passed; native packaging remains pending CI. The version remains 0.1.0.

## Source review scope

- Portlane: reviewed the user's saved v0.2.22 build-fix-01 source archive, including README, Swift settings/appearance organization and workflow/DMG packaging. Adopted its main-only verified release policy, pinned build-only Finder-layout libraries, and native layout approach.
- Mailane: reviewed source changes in the user's saved v1.0.16 startup/theme and v1.0.32 in-window notification patches, including About metadata. Used the nonmodal, theme-aware notification and no app-controlled startup animation principles.
- The live GitHub repositories could not be accessed from the preparation environment, so the full current source of either reference repository was not reviewed. Brewlane is independently implemented, rather than a fork of any competing package manager.
- Checked Homebrew documented JSON inventory, service, Brewfile, cleanup and vulnerability command interfaces. The installed Homebrew version determines available functionality.

## Executed during source preparation (Linux)

- PASS: Python static validation of even patch number, script syntax, icon SVGs, release safeguards and universal verification commands.
- PASS: YAML workflow parsing and Bash syntax of every workflow shell block.
- PASS: source archive integrity checks and extraction/file comparison performed before delivery.
- NOT RUN: Swift compile, Swift XCTest, native Homebrew integration, AppKit/SwiftUI launch, macOS GUI acceptance, signing, DMG creation/mount and GitHub publishing. Swift and macOS SDKs were unavailable.

## GitHub checks

The workflow runs XCTest, including a read-only Homebrew inventory parser integration test, then builds both architectures, verifies signing and the Finder layout of the mounted DMG, and checks the release artifact digest before publishing. No release is published if these steps fail. The workflow and tests are supplied but have not been executed by the source-preparation environment.

## Native acceptance checklist (not yet exercised)

- Open on a Mac with Homebrew and on one without; check custom installation selection.
- Check light, dark and system appearance, including live About and Dock icon changes, startup theme and saved window geometry.
- Test search, formula/cask installation, pinned upgrades, multi-selection, dependency removal protection, services and taps in a disposable Homebrew environment.
- Confirm queue cancellation after current operation and retry behavior.
- Review cleanup dry-run and confirm only deliberate actions affect the installation.
- Verify Brewfile export/import using a trusted file.
- Test diagnostics retention, menu bar, login item, and notifications.
- Test application update startup/manual paths using a newer release from the intended repository.
- Mount the DMG in Finder on both architectures; check installer placement and Gatekeeper behavior.

## Known limitations

- No real GUI screenshot is included because no native GUI was available.
- macOS Finder and the unlaunched application use the static bundle icon. About and the running Dock icon use appearance-aware variants. Finder window positioning/opening is controlled by Finder; the DMG specifies a 600×270 layout but cannot guarantee exact physical screen centering.
- Homebrew commands requiring an interactive terminal or privileges are not automated. No credentials are stored by Brewlane. It does not support managing root-owned services.
- Security reports are provided as Homebrew's output, with an explicit coverage caveat; a fully empty or clean report is not a security guarantee. Reverse dependencies are based on inventory metadata, and Homebrew itself enforces removal constraints.
- Package details and disk sizes are loaded on demand. Maintenance shows cache size and Homebrew dry-run output rather than a separate calculated storage breakdown. The fixed Settings shortcuts list documents native key bindings; shortcuts are not custom-remappable.
- Source preparation is not equivalent to a successful macOS build. Verify the Actions result before distributing.
