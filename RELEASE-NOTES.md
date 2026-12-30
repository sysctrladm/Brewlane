# Brewlane v0.1.26

- Replace the compact inspector Actions text dropdown with a square 30-point ellipsis button, retaining a 190-point minimum menu width, accessible name and all actions. Give the adjacent primary or Security Findings button the remaining space.
- Restore the original v0.1.20 manual update dialog (440 × 180 points, Release Notes, Close and Download). Previously skipped release preferences remain honored by startup checking; manual checks still ignore them.
- Keep the startup update notification and operation completion notification unchanged.

# Brewlane v0.1.24

- Successful completed operations use bottom-center floating notifications: adaptive-width compact rounded box, green success icon, vertical divider, Details and dismiss controls, 9-point corners and a 3-point countdown bar.
- General → Notifications offers a persistent timeout of 5, 10 (default), 15 or 30 seconds, or Never. Countdown pauses on hover, while expanded or while Settings is open. Running commands, failed operations, retries, follow-up reviews and command reports retain their existing operation panel.
- Inspector actions adapt to package status. Install or Upgrade is paired with a compact Actions menu; up-to-date installed formulae show Security Findings and Actions, and installed casks show Actions. Reinstall, Pin/Unpin, applicable Security Findings, Copy Brew Command, Reveal in Finder and Uninstall remain available as appropriate. Expanded menu width is independent of its compact trigger.
- Preserve the existing update notification, manual update dialog, package command handling and status bar.

# Brewlane v0.1.22

- Match the manual Update Available dialog to the Mailane reference: 420-point width, content-adaptive height of at least 268 points, 14-point corners, 18-point interior margins, 1-point outline and 36-point action buttons.
- Add the What's New section with View Release Notes and Later, Skip Version and Download actions. Skip suppresses the selected version in the startup notice but does not prevent future manual checks or notifications for newer versions.
- Restore a 2-point leading inset on the Current version and update status text group only; retain the compact Check for Updates button and its vertical spacing.
- Preserve the startup notification's existing appearance, Homebrew field layout and all package actions.

# Brewlane v0.1.20

- Reduce horizontal insets in Check for Updates and the Homebrew executable field/menu from 10 to 8 points. Reduce the executable label leading inset from 4 to 2 points. Preserve control heights, vertical spacing, typography, border styles and behavior.

# Brewlane v0.1.18

- Shorten the Cask outline by 8% vertically, retaining its existing width, stroke, divider and centered alignment at both icon sizes.
- Increase the two Software Update text/button gaps by two points each, preserving typography, controls and margins.

# Brewlane v0.1.16

- Show the existing in-window update notification only after the startup check. Manual checks show a centered dialog only for an available update; current-version and error results remain inline in Settings. Keep package update scheduling unchanged.
- Match Cask visible bounds and stroke to the unchanged SwiftUI Formulae symbol, using the same rendered glyph rather than AppKit symbol dimensions.
- Preserve the branded installer art and dimensions; add matching Finder picture-background records and check their target and artwork in the final mounted image.

- Shorten the full cleanup review button label to “Review Full Cleanup” without changing the action, preview, confirmation or button dimensions.
- Software Update settings: use natural text-row heights and compact, optically balanced spacing between Current version, the update status and Check for Updates. Preserve the toggle, divider, typography, section margins and 30-point button height.
- Remove descriptive text below the Proxy mode selector in all modes. Preserve the mode choices, custom address field, Apply action, validation and saved settings.

# Brewlane v0.1.14

- Homebrew Settings: inset the executable label by 4 points, replace the separate Detected label with a monochrome checkmark inside the selected executable field, and rename Browse… to Browse.
- Preserve the existing executable check, custom path chooser, multiple-installation dropdown, 30-point control height and other settings.
- Replace the Cask macwindow symbol with a rounded window outline, a simple top divider and no dots. Match the Formulae symbol layout, measured ink bounds and stroke at the list and inspector sizes; leave Formulae and other icons unchanged.

# Brewlane v0.1.12

- Use one outlined segmented control for All, Formulae and Casks, with 30-point overall height, 14-point horizontal padding per label, 6-point outer corners and 4-point selected corners.
- Reserve each label's natural semibold width, avoiding layout shifts when selection changes. Retain the adaptive monochrome palette and current filtering behavior.

No changes to the existing v0.1.10 update popup, package action footer, Homebrew operations or build workflow.

# Brewlane v0.1.10

- Replace the full-width update banner with a compact Mailane-style notification inside the main window. It is 310 points wide with 10-point right and bottom margins above the status bar.
- Match the approved title, version message, Release Notes link, Download button and dismiss icon, using the existing light/dark palette. The card overlays the content without resizing the package list.
- Move the update count and Upgrade All / Upgrade Selected action into a fixed footer inside the Updates package list, below the scrolling rows. Existing button sizing, selection and pinned-package protections remain unchanged.
- Update checking, release links, reminder timing and all unrelated functionality are unchanged.

Native verification remains in GitHub Actions.

# Brewlane v0.1.8

- All app dropdowns now use the approved flat, arrowless menu with a monochrome selected-row highlight and an unchanged trigger background. The menu matches its trigger width, fits the visible screen, and dismisses on outside click, Escape, selection, window movement, or application deactivation. Keyboard arrows and Return are supported.
- The Homebrew installation chooser in the main header uses a fixed 230-point width so the menu can show the executable paths; other control sizes stay unchanged. Context menus remain native.
- Indexed installed and outdated package matching replaces repeated scans of the same arrays.
- Avoid intermediate full-cache writes during refresh; preserve immediate inventory display and persist the final result or failure.
- Trim diagnostic logs during a single read/write cycle rather than rewriting the same file twice.
- Bound streaming command-output allocations and final mutation-output capture; JSON queries and diagnostic reports retain full output.
- Skip obsolete Discover work between formula and cask commands, use one runner snapshot per search, and treat failed full-catalog commands as errors. Recheck notification preference after permission prompts.

No new dependencies, changes to icon assets, or changes to destructive-operation confirmations. Native verification remains in GitHub Actions.
