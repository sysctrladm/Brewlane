# Validation — Brewlane 0.1.26

## v0.1.26

- Baseline: exact delivered v0.1.24 incremental patch. Static validation and clean incremental patch application checked locally.
- Restored manual update view and presentation function compare exactly against v0.1.20; native smoke check verifies 440 × 180 geometry, visibility and restoring parent interaction.
- Native acceptance: verify the 30 × 30 icon-only Actions trigger and wider menu in both themes for install, upgrade and installed formulae; confirm tooltips, accessibility labels, keyboard operation, screen-edge placement and all menu actions. Verify previously approved operation countdown and startup notification remain unchanged. Native macOS compilation, XCTest and visual checks require CI.

## v0.1.24

- Baseline: exact delivered v0.1.22 incremental patch.
- Static validation and clean incremental patch application checked locally. Countdown regression XCTest cases cover progress, pausing, expiry, Never, invalid preference and package-completion title formatting. Native XCTest and compilation require macOS CI.
- Native acceptance: exercise successful installation/reinstall/upgrade, long names, rapid consecutive operations, every timeout option, hover, expanded output, copying and closing, Settings and simultaneous startup notification. Verify bar decreases monotonically, resumes instead of restarting on hover/expand, and stale tasks cannot dismiss new notifications. Verify failures, reports, retries and follow-up reviews retain their visible operation panel.
- Check inspector in both themes for installed/up-to-date formulae and casks, uninstalled packages, pinned/outdated formulae and upgradable casks. Open the widened Actions menu near the screen edge, verify all applicable actions and menu keyboard handling. Native rendering and packaging remain unverified locally.

## v0.1.22

- Baseline: exact delivered v0.1.20 patch applied to reconstructed v0.1.18.
- Static validation, incremental patch application and startup view identity checked locally.
- Native acceptance: open the manual check dialog for an available version in both themes; check 420-point width, adaptive height, 14-point corners, alignment, button heights, release link and keyboard actions. Use Later, Skip Version and Download; manual checks must ignore a skipped version and future versions must remain eligible for the normal startup notice. Native smoke check verifies modal geometry, visibility and restoration of parent interaction; compilation, runtime and visual checks require macOS CI.
- Verify only the Current version/status group regains the 2-point inset while the button keeps its compact internal padding and previous vertical gaps.

## v0.1.20

- Baseline: reconstructed v0.1.18 from the delivered source and incremental patches.
- Static validation and clean incremental patch application checked locally.
- Native acceptance: verify the compact Check for Updates button and Homebrew executable label/field/menu in both themes, including single and multiple paths, without changes to heights, vertical gaps or interactions. Native compilation and visual checks require macOS CI.

## v0.1.18

- Baseline: delivered v0.1.16 with the packaging build fix applied.
- Static validation and clean incremental patch application checked locally.
- Native acceptance: compare cask and formula visible heights in both row and inspector at normal/Retina scale; verify the two Software Update gaps in both themes. The exact optical match remains unverified locally. No changes to package operations, update behavior or DMG packaging.

## v0.1.16 build repair

- GitHub Actions run 142092114044: all 14 XCTest tests passed; universal compilation, native launch verification and Retina/standard background generation passed. Packaging stopped at the added alias comparison before compression. The log does not identify which individual comparison failed.
- Resolve the native mount path, explicitly encode the known volume-relative picture path, compare decoded alias identities and report the precise field on mismatch. Keep the picture records, file identity and final-artwork verification. Regression cases cover bytes/text, optional leading slash and rejection of wrong path, filename, CNID and volume. Version remains 0.1.16.
- Clean patch application, Python regression tests and workflow syntax checks run locally. The repaired DMG packaging and Finder appearance still require macOS CI/visual verification.

## v0.1.16

- Baseline: exact delivered revised v0.1.14 patch, verified against the saved patch.
- Static validation, clean incremental patch application and workflow shell checks performed locally.
- Native acceptance (not run here): compare the Software Update text/button gaps with the approved preview in both themes, including a long error/status message. Confirm the version row has no 32-point minimum height, the button remains 30 points high and the toggle/divider stay unchanged. Select System, Inherited and Custom proxy modes; confirm descriptions are absent, the Custom field and Apply remain, invalid input still reports an error, and valid settings still persist.
- Startup update check is the only automatic application check; existing Homebrew update scheduling and startup reminder cooldown are preserved. Test startup notice, Settings opened while checking, manual newer/current/error responses, Escape and Close, and no duplicate card. CI smoke launch constructs and closes the manual dialog without a live release request.
- DMG: retain the 600×346 artwork and icon locations. Add the picture-background records, verify their shared alias target on a second mount path and verify final TIFF bytes. CI checks heading/footer ink in both artwork resolutions. Finder visual rendering and the root cause of the screenshot's blank background cannot be confirmed on Linux.
- Cask: measure the exact SwiftUI shippingbox glyph at both sizes; compare visible widths, heights and stroke on macOS.
- Swift compilation, XCTest, exact visual spacing, icon measurements, dialog behavior and DMG packaging remain unverified locally.

## v0.1.14

- Baseline: exact delivered v0.1.12 incremental patch; checked against the saved patch.
- Static validation, clean incremental patch application and workflow shell checks performed locally.
- Native acceptance (not run here): check Homebrew Settings with no executable, a single executable and multiple installations, including a manually browsed path. Confirm the checkmark is displayed only for an executable path, the dropdown arrow and selection work, labels are inset 4 points, Browse has no ellipsis, controls retain 30-point height, and both themes and accessibility work. The marker reflects the existing executable-file check, not a new Homebrew health check.
- Cask icon acceptance (not run here): compare neighboring Formulae and Cask rows and both inspector icons at normal and Retina scale in light/dark appearances. The cask uses the unchanged Formulae symbol layout and native alpha-bound/stroke measurements cached at the two sizes, with conservative fallback metrics if measurement fails. Check exact visual match, top divider and absence of dots on macOS.
- Swift compilation, XCTest, UI rendering and DMG packaging remain unverified locally.

## v0.1.12

- Baseline: the exact previously delivered revised v0.1.10 patch, including the update popup and package-list action footer. Verified the baseline diff against the saved patch.
- Static validation, clean incremental patch application and CI shell syntax checks are performed locally.
- Adaptive filters acceptance (not run here): on Installed, Updates and Discover, switch All, Formulae and Casks in light/dark appearances. Verify each label has equal horizontal padding, widths and search field position do not change on selection, the outer border is 30 points high, and keyboard/VoiceOver selected state is correct at minimum window size.
- Native Swift compilation, XCTest, rendering and DMG packaging are unverified locally and remain part of the existing GitHub workflow and macOS acceptance checks.

## v0.1.10

- Baseline: exact delivered v0.1.8 patch, verified by SHA-256, with the supplied v0.1.8 build-fix patch applied.
- Static validation, Git whitespace checks and application to a fresh baseline are performed locally. Update-check behavior and build workflow are unchanged.
- Native acceptance (not run here): trigger an available update on startup and manually; verify the popup in both themes at default/minimum window sizes and while resizing, with 310-point card width and 10-point right/bottom inset above the footer. Verify no list reflow, no clipping, release links and dismiss behavior, including with Homebrew absent or an operation panel visible. Check keyboard and VoiceOver navigation.
- Updates list footer acceptance (not run here): verify the count and existing 30-point Upgrade All / Upgrade Selected action stay inside the bottom border with zero, one and many packages, scrolling, filters and inspector toggling. Check disabled states for no eligible packages, pinned packages and active operations. Verify light/dark alignment and minimum window size, and that other package pages have no footer.
- Swift compilation, XCTest, native UI appearance, macOS launch and universal DMG verification are unverified here and remain the responsibility of the existing GitHub workflow and macOS acceptance checks.

## v0.1.8

- Verified v0.1.6 patch identity and built an incremental patch.
- Review covered shared dropdown lifecycle and focus, package matching, cache/log I/O, subprocess output, search cancellation and notifications.
- Added XCTest regression cases for indexed package matching, exact qualified update precedence and bounded command capture.
- Static validation and clean patch application are checked locally. Swift/XCTest, AppKit panel behavior, keyboard and VoiceOver, actual Homebrew commands and DMG packaging require native macOS verification; no Swift compiler is available here.
- Native UI checklist: open each Settings and main-window menu in both appearances; verify same-width panel without arrow or gray trigger, selected-row highlighting, keyboard selection, outside click and Escape; change appearance, close or move parent, switch apps and check dismissal; open More Actions and confirm Uninstall still opens the existing review. Check both display edges and multiple monitors.

## v0.1.6

- Incremental baseline recovered from v0.1.2 refinement and its build fix, plus the exact saved v0.1.4 patch.
- Reviewed AppKit lifecycle, SwiftUI controls and menus, package parser, subprocess execution, asynchronous work, settings, shortcuts, update notifications, mutation/cleanup previews, build and release workflow. Existing destructive-operation previews and native packaging safeguards retained.
- Existing notes storage and icon assets are unchanged. See release notes for the specific audit corrections.
- Added unit cases for catalog reconciliation and qualified outdated matching; native XCTest and Homebrew integration remain CI-only.
- Local static checks and fresh baseline patch application are performed; no native Swift compiler or macOS runtime is available in this workspace. Native UI/Dock appearance, XCTest, launch, real Homebrew mutations and DMG rendering are unverified locally.

## v0.1.2 refinement

- Baseline verified byte-for-byte against the delivered v0.1.0 redesign-repair patch; all work is incremental.
- Linux static checks and clean Git patch application are exercised before delivery. macOS Swift compilation, XCTest, UI appearance, modal/shortcut interaction, actual Homebrew mutation and mounted Finder rendering are not executed here.
- CI retains universal architecture/signature/DMG verification and launches the app, checking the titlebar-less Settings/About window and native shortcut menu construction. It also typechecks the native icon and DMG background generators.
- The installer is generated from the supplied Portlane screenshot proportions, with a 600×306 content area, 96-point Finder icons and the header/footer in both Retina and standard resolutions. Exact Finder visual appearance requires macOS review; Finder itself controls window placement and initial selection.
- Read-only command timeouts terminate a stuck read-only process; modifying commands are not forcibly timed out to avoid interrupting an installer. Complete uninstall uses Homebrew’s documented dry-run and zap support, with a separate cleanup preview after removal. It does not delete arbitrary user files or bypass dependency protections. Older Homebrew versions lacking uninstall dry-run report a preview failure rather than remove without review.
- Shortcut capture accepts printable keys with Command, Control or Option; standard native editing shortcuts and duplicate assignments are rejected. The OS may reserve additional shortcuts.
- See the native acceptance checklist below, including Settings placement, editable shortcuts, white/dark appearance, inspector loading, output expansion and uninstall/cleanup confirmation.

## v0.1.0 redesign and repair (after build-fix-02)

- Baseline: original v0.1.0 source archive with build-fix and build-fix-02 applied in that order; version unchanged.
- The supplied IPS shows repeated SwiftUI scene/command graph updates until stack exhaustion. AppKit now owns application lifetime, window creation and menu commands; settings/theme updates are separated from view construction. The specific native crash is not reproduced or confirmed fixed on Linux.
- Installed inventory is published before outdated checking and independently cross-checked with Homebrew's installed-list output. Empty, filtered and failed results are distinct; pending search/management requests are not silently discarded.
- Main, inspector, settings, about, operation output and app-owned dialogs use common 30-point fields/buttons, 32-point rows, 6-point corners, 13-point text, 15-point icons and monochrome surfaces. The OS retains its own native menu, dialog, file-picker and progress rendering.
- Onyx reference: outer 112-unit shell, 137.931-unit canvas, 27-unit radius, inset screen, and 7.65/6.8-unit stroke weights. The distinctive cube is retained with comparable symbol width and inverted theme colors. Finder/unlaunched bundle icons cannot change dynamically.
- DMG: reused the actual generic Portlane source arrow assets and adapted its exact verified Finder layout. The uploaded older installer screenshot shows additional header/footer text from a different implementation; the recovered Portlane source is arrow-only and is the reference used here.
- CI launches the signed app, constructs real windows and native menus, performs read-only inventory startup and waits for a success marker before DMG packaging. Native GUI checks still require macOS.

## Prior build repair

GitHub Actions run 141837705365 compiled both release architectures successfully and passed all five XCTest tests. Packaging stopped at universal binary verification because the lipo input file followed the architecture list. Both verification commands are corrected. Static checks and a clean patch application passed; native packaging remains pending CI. The version remains 0.1.0.

## Source review scope

- Portlane: reviewed the user's saved v0.2.22 build-fix-01 source archive, including README, Swift settings/appearance organization and workflow/DMG packaging. Adopted its main-only verified release policy, pinned build-only Finder-layout libraries, and native layout approach.
- Mailane: reviewed source changes in the user's saved v1.0.16 startup/theme and v1.0.32 in-window notification patches, including About metadata. Used the nonmodal, theme-aware notification and no app-controlled startup animation principles.
- The live GitHub repositories could not be accessed from the preparation environment, so the full current source of either reference repository was not reviewed. Brewlane is independently implemented, rather than a fork of any competing package manager.
- Checked Homebrew documented JSON inventory, service, Brewfile, cleanup and vulnerability command interfaces. The installed Homebrew version determines available functionality.

## Executed during source preparation (Linux)

- PASS: Python static validation of even patch number, script syntax, icon SVGs, release safeguards and universal verification commands.
- PASS: YAML workflow parsing and Bash syntax of every workflow shell block.
- PASS: recovered archive and both incremental patches; verified clean baseline and incremental patch application. Portlane DMG artwork hashes and dimensions compared against source.
- NOT RUN: Swift compile, Swift XCTest, native Homebrew integration, AppKit/SwiftUI launch, macOS GUI acceptance, signing, DMG creation/mount and GitHub publishing. Swift and macOS SDKs were unavailable.

## GitHub checks

The workflow runs XCTest, including a read-only Homebrew inventory parser integration test, then builds both architectures, runs the signed app launch smoke test, verifies signing and the Finder layout of the mounted DMG, and checks the release artifact digest before publishing. No release is published if these steps fail. The workflow and tests are supplied but have not been executed by the source-preparation environment.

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
- macOS Finder and the unlaunched application use the static bundle icon. About uses appearance-aware variants; the running Dock icon is fixed to the black variant in v0.1.6. Finder window positioning/opening is controlled by Finder; the old v0.1.0 DMG specified a 600×270 layout (v0.1.2 uses 600×306) but cannot guarantee exact physical screen centering.
- Homebrew commands requiring an interactive terminal or privileges are not automated. No credentials are stored by Brewlane. It does not support managing root-owned services.
- Security reports are provided as Homebrew's output, with an explicit coverage caveat; a fully empty or clean report is not a security guarantee. Reverse dependencies are based on inventory metadata, and Homebrew itself enforces removal constraints.
- Package details and disk sizes are loaded on demand. Maintenance shows cache size and Homebrew dry-run output rather than a separate calculated storage breakdown. The fixed Settings shortcuts list documents native key bindings; shortcuts are not custom-remappable.
- Source preparation is not equivalent to a successful macOS build. Verify the Actions result before distributing.
