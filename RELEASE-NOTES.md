# Brewlane v0.1.6

- Native macwindow icon for Casks; Formula icons unchanged.
- Package inspector no longer repeats its primary action or Homepage in More Actions. Uninstalled packages show Copy Brew Command directly. The context menu retains useful actions.
- Notes UI removed; existing notes.json contents are neither deleted nor migrated.
- Dock icon permanently uses the original black shell and white cube; About retains its theme-aware icon.

Audit corrections:
- Discard inspection results invalidated by inventory refresh or installation changes. Clear pending inspection and retry state when switching Homebrew installations.
- Reconcile Discover installation state with current inventory; retain fetched details across repeat searches, avoid duplicate qualified/unqualified packages, and handle uniquely matched tapped packages in outdated results.
- Persist whether the last outdated check succeeded, rather than inferring success from an older timestamp. The menu bar no longer advertises unverified update counts.
- Only reveal an existing absolute installed location in Finder; prevent malformed relative paths from reaching disk-size inspection.
- Guard reports, cleanup and Brewfile import/export against conflicting pending plans. Disable uninstall review while an operation is busy.
- Do not publish automatic application update results if automatic checking was disabled while the request was in flight.

GitHub Actions remains responsible for native macOS tests, universal binaries, launch and DMG verification.
