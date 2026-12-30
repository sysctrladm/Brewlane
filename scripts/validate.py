"""Static checks for the delivered version; native tests run separately on macOS."""
import ast
import pathlib
import re
import subprocess
import xml.etree.ElementTree as ET

root = pathlib.Path(__file__).resolve().parent.parent
version = (root / 'VERSION').read_text().strip()
assert re.fullmatch(r'[0-9]+\.[0-9]+\.[0-9]+', version)
assert int(version.split('.')[-1]) % 2 == 0
for script in ('build.sh', 'package.sh', 'smoke-launch.sh'):
    subprocess.run(['bash', '-n', str(root / 'scripts' / script)], check=True)
for script in ('layout.py','validate.py'):
    ast.parse((root / 'scripts' / script).read_text())
for mode, fg in [('light','#fafafa'),('dark','#050505')]:
    icon = ET.parse(root / 'assets' / f'icon-{mode}.svg').getroot()
    ns = {'s':'http://www.w3.org/2000/svg'}
    shell = icon.find('s:rect',ns).attrib
    assert (shell['x'],shell['width'],shell['rx']) == ('4','112','27')
    assert icon.find('s:g',ns).attrib['stroke'] == fg
    assert icon.attrib['viewBox'] == '-8.9655172414 -8.9655172414 137.9310344828 137.9310344828'
    assert icon.find('s:g/s:path',ns).attrib['stroke-width'] == '4.8'
background = (root / 'scripts/background.swift').read_text()
assert 'Install Brewlane' in background and 'Designed for your Mac.' in background
assert 'width = 600, height = 346' in background
layout = (root / 'scripts/layout.py').read_text()
assert '600, 346' in layout and '(150, 153)' in layout and '(450, 153)' in layout
workflow = (root / '.github/workflows/build.yml').read_text()
assert 'branches: [main]' in workflow
assert "github.ref == 'refs/heads/main'" in workflow
assert 'swift test' in workflow and 'sha256sum -c -' in workflow
assert 'Brewlane-Universal.dmg' in workflow
assert 'scripts/smoke-launch.sh' in workflow
assert 'BREWLANE_LAUNCH_OK' in (root / 'scripts/smoke-launch.sh').read_text()
build = (root / 'scripts/build.sh').read_text()
package = (root / 'scripts/package.sh').read_text()
assert 'lipo "$app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64' in build
assert 'lipo "$mount_dir/Brewlane.app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64' in package
assert not any(line.startswith('lipo -verify_arch') for script in (build, package) for line in script.splitlines())
assert 'ir.rootprompt.brewlane' in build
assert 'codesign --verify --strict' in build
assert '10#${version##*.} % 2 == 0' in build
app = (root / 'Sources/Brewlane/App.swift').read_text()
model = (root / 'Sources/Brewlane/Model.swift').read_text()
launcher = (root / 'Sources/Brewlane/Launcher.swift').read_text()
assert '"macwindow"' not in app
assert app.count('PackageKindIcon(kind:p.kind,size:') == 2
assert 'PackageKindIcon(kind:p.kind,size:Metrics.icon)' in app
assert 'PackageKindIcon(kind:p.kind,size:36)' in app
assert 'Image(systemName:"shippingbox").font(.system(size:size)).foregroundStyle(.secondary)' in app
assert 'formulaIcon.hidden()' in app
assert 'static let row = measure(size:Metrics.icon)' in app and 'static let inspector = measure(size:36)' in app
assert 'widthFraction:CGFloat(right-left+1)/CGFloat(width)' in app
assert 'heightFraction:CGFloat(inkHeight)/CGFloat(height)' in app
assert 'let height = extent.height * geometry.heightFraction * 0.92' in app
assert 'strokeFraction:stroke' in app
assert 'let dividerY = bounds.minY + bounds.height * 0.25' in app
assert 'context.stroke(outline,with:.color(.secondary)' in app
assert 'ImageRenderer(content:Image(systemName:"shippingbox")' in app
assert 'renderer.scale = 8' in app
assert 'bitmap.draw(glyph,in:CGRect' in app
assert 'Text("Notes")' not in app and 'model.note(' not in app
assert 'notes = read("notes.json"' in model
assert 'forResource:"IconLight",withExtension:"png"' in model
assert 'syncIcon(' not in launcher and 'syncIcon(' not in app
assert 'model.applyDockIcon()' in launcher
assert 'items:inspectorMenuItems(p)' in app and 'Button("Copy Brew Command")' in app
assert f'?? "{version}"' in model
assert 'button:"Review Full Cleanup"' in app
assert 'button:"Review All Cache and Old Versions"' not in app
assert 'model.previewCleanup("cache")' in app
# Guard distinct startup and manual application checks and Finder image metadata.
assert model.count('checkApp(manual:false)') == 1
assert 'lastAppCheck' not in model
assert 'if manual { release = nil }' in model and 'return found' in model
assert 'if !model.settingsOpen, let release = model.release' in app
assert 'struct ManualAppUpdateDialog: View' in app
manual = app.split('struct ManualAppUpdateDialog: View',1)[1]
assert 'NSSize(width:440,height:180)' in launcher
assert '.clipShape(RoundedRectangle(cornerRadius:10))' in launcher
assert all(label in manual for label in ('Release Notes', 'Close', 'Download'))
assert 'ManualUpdateButtonStyle' not in manual and 'Skip Version' not in manual
assert 'func skipAppUpdate(' not in model and 'self?.model.skipAppUpdate(release)' not in launcher
check = model.split('func checkApp(manual: Bool)',1)[1].split('func bundle(importing:',1)[0]
assert check.index('return found') < check.index('defaults.string(forKey:"skippedAppUpdateVersion")')
assert 'guard let found = await model.checkApp(manual:true)' in launcher
assert 'settingsWindow === parent' in launcher and 'closeManualAppUpdate()' in launcher
assert "store['.']['BKGD'] = ('blob', struct.pack('>4sII', b'PctB', len(alias), 0))" in layout
assert "store['.']['pict'] = ('blob', alias)" in layout
assert 'saved.target.cnid == current.target.cnid' in layout
# Exercise alias verification independently of the macOS-only alias generator.
from layout import BACKGROUND, verify_background_target
from types import SimpleNamespace
def alias_record(filename=BACKGROUND, target_path="/" + BACKGROUND, cnid=42, volume="Brewlane"):
    return SimpleNamespace(target=SimpleNamespace(filename=filename, posix_path=target_path, cnid=cnid),
                           volume=SimpleNamespace(name=volume))
verify_background_target(alias_record(), alias_record())
verify_background_target(alias_record(filename=BACKGROUND.encode(), target_path=BACKGROUND.encode(), volume=b"Brewlane"), alias_record())
for invalid in (alias_record(filename="other.tiff"), alias_record(target_path="/private/var/" + BACKGROUND),
                alias_record(target_path=None), alias_record(cnid=43), alias_record(volume="Another disk")):
    try:
        verify_background_target(invalid, alias_record())
    except RuntimeError:
        pass
    else:
        raise AssertionError("Invalid background alias accepted")
assert 'final-mount' in package and 'cmp "$work/stage/.background.tiff" "$mount_dir/.background.tiff"' in package
# Guard the approved popup geometry and overlay placement.
assert 'if let release = model.release { notice(release); Divider() }' not in app
assert 'func notice(' not in app
assert '.overlay(alignment:.bottomTrailing)' in app
assert 'AppUpdateNotice(release:release) { model.release = nil }' in app
assert '.padding(.trailing,AppUpdateNotice.edge)' in app
assert '.padding(.bottom,AppUpdateNotice.edge)' in app
assert app.index('AppUpdateNotice(release:release)') < app.index('                settingsFooter')
notice = app.split('private struct AppUpdateNotice: View',1)[1]
assert 'static let width: CGFloat = 310' in notice
assert 'static let edge: CGFloat = 10' in notice
assert '.frame(width:Self.width,alignment:.leading)' in notice
assert 'Text("Update Available")' in notice and 'Text("Release Notes")' in notice
assert 'Button("Download")' in notice and 'Button(action:dismiss)' in notice
# Updates-only action footer must be inside the bordered list, below scrolling rows.
package_view = app.split('var packageView: some View',1)[1].split('var emptyTitle:',1)[0]
upgrade = 'Button(chosen.isEmpty ? "Upgrade All" : "Upgrade Selected")'
assert package_view.count(upgrade) == 1
footer = package_view.split('if model.page == .updates {',1)[1]
assert package_view.index('ScrollViewReader') < package_view.index('if model.page == .updates {')
assert footer.index('Divider()') < footer.index(upgrade) < footer.index('.modifier(LaneFrame())')
assert 'model.propose("upgrade",(chosen.isEmpty ? model.updates : chosen).filter { !$0.pinned })' in footer
assert '.disabled(model.busy || (chosen.isEmpty ? model.updates : chosen).filter{ !$0.pinned }.isEmpty)' in footer
controls = (root / 'Sources/Brewlane/Controls.swift').read_text()
# Adaptive segmented filter: semibold sizing remains independent of selection.
segments = controls.split('struct LaneSegments: View {',1)[1].split('struct LaneNavRow:',1)[0]
assert 'private let horizontalPadding: CGFloat = 14' in segments
assert 'private let inset: CGFloat = 2' in segments
assert 'private let selectedRadius: CGFloat = 4' in segments
assert 'HStack(spacing:0)' in segments
assert 'Text(option.0).font(.system(size:Metrics.font,weight:.semibold))' in segments
assert '.hidden()' in segments and '.overlay {' in segments
assert '.padding(.horizontal,horizontalPadding)' in segments
assert '.frame(height:Metrics.control - 2 * inset)' in segments
assert '.frame(height:Metrics.control)' in segments and '.modifier(LaneFrame())' in segments
assert '.fixedSize(horizontal:true,vertical:false)' in segments
assert '.accessibilityAddTraits(isSelected ? .isSelected : [])' in segments
assert 'LaneSegments(selection:$filter,options:[("All","All"),("Formulae","Formula"),("Casks","Cask")])' in app
assert 'LaneSegments(selection:$filter,options:[("All","All"),("Formulae","Formula"),("Casks","Cask")]).frame' not in app
# Homebrew-only confirmation remains inside the executable field/menu.
settings = (root / 'Sources/Brewlane/Settings.swift').read_text()
homebrew = settings.split('private var homebrewPage:',1)[1].split('LaneSection(title:"Proxy")',1)[0]
assert 'Text("Homebrew executable").padding(.leading,2)' in homebrew
assert 'Text("Detected")' not in homebrew
assert 'let executableFound = !model.path.isEmpty && FileManager.default.isExecutableFile(atPath:model.path)' in homebrew
assert 'confirmation:confirmation,horizontalPadding:Metrics.compactHorizontalPadding,items:model.paths.map' in homebrew
assert 'if let confirmation {' in homebrew and 'Image(systemName:"checkmark.circle")' in homebrew
assert 'Button("Browse")' in homebrew and 'Button("Browse…")' not in homebrew
assert 'model.setPath(url.path)' in homebrew and 'model.setPath(path)' in homebrew
assert 'confirmation:String? = nil' in controls
assert 'accessibilityValue(menuAccessibilityValue)' in controls
# Software Update optical spacing and description-free Proxy section.
software_update = settings.split('private var softwareUpdatePreferences:',1)[1].split('private var packageUpdatePreferences:',1)[0]
assert 'VStack(alignment:.leading,spacing:10)' in software_update
assert 'VStack(alignment:.leading,spacing:8)' in software_update
assert 'setting("Current version")' not in software_update
assert 'Text("Current version")' in software_update and 'Text(Model.version)' in software_update
assert 'Text(model.appUpdateStatus)' in software_update
assert '}.padding(.leading,2)\n                Button("Check for Updates")' in software_update
assert 'Button("Check for Updates") { AppController.current?.requestManualAppUpdate() }' in software_update
assert '.buttonStyle(LaneButtonStyle(horizontalPadding:Metrics.compactHorizontalPadding)).disabled(model.checkingApp)' in software_update
assert 'static let compactHorizontalPadding: CGFloat = 8' in controls
assert 'horizontalPadding:CGFloat = 10' in controls
assert '.padding(.horizontal,Metrics.compactHorizontalPadding).frame(height:Metrics.control)' in homebrew
assert '.padding(.horizontal,horizontalPadding).frame(height:Metrics.control)' in controls
assert '}.font(.system(size:Metrics.font)).padding(.horizontal,horizontalPadding)' in controls
proxy_section = settings.split('LaneSection(title:"Proxy")',1)[1].split('private var shortcutsPage:',1)[0]
assert 'Use macOS static system proxy settings.' not in proxy_section
assert 'Use inherited environment proxy settings.' not in proxy_section
assert 'HTTP(S) proxy without credentials or PAC.' not in proxy_section
assert 'if proxyMode == "Custom" {' in proxy_section and 'Button("Apply")' in proxy_section
assert 'Enter an HTTP(S) proxy URL without credentials.' in proxy_section
assert 'class FlatMenuPanel: NSPanel' in controls
assert '.popover(' not in controls and 'LaneFrame(selected:expanded)' not in controls
assert 'let width = min(max(trigger.width,minimumPopupWidth ?? trigger.width),visible.width)' in controls
assert 'item.selected || hovered || keyboardFocused' in controls
assert 'NSEvent.removeMonitor(monitor)' in controls
# Approved operation notification and adaptive inspector actions.
toast = app.split('struct OperationCompletionNotice: View',1)[1].split('struct PlanReview:',1)[0]
assert '.frame(height:3)' in toast and 'RoundedRectangle(cornerRadius:9)' in toast
assert 'Divider().frame(height:26)' in toast
assert 'Button(expanded ? "Hide Details" : "Details")' in toast
assert 'paused:hovered || expanded || paused' in toast and '.task(id:timerKey)' in toast
assert 'let clock = ContinuousClock()' in toast
assert 'model.dismissOperationNotice(noticeID)' in app and '.id(noticeID)' in app
assert 'if !showsOperationNotice && (!model.operationSummary.isEmpty' in app
assert 'func dismissOperationNotice(_ id: UUID)' in model
assert 'guard operationNoticeID == id, operationCanAutoDismiss, operationSuccess == true' in model
assert model.count('operationCanAutoDismiss = false; operationNoticeID = UUID()') == 2
assert 'operationCanAutoDismiss = completed && !cancelQueue && !inventoryFailure && plan == nil && error == nil' in model
assert 'setting("Operation notification timeout")' in settings
assert 'OperationNoticeCountdown.choices.map' in settings
assert 'defaults.set(operationNotificationTimeout,forKey:"operationNotificationTimeout")' in model
core = (root / 'Sources/BrewlaneCore/Core.swift').read_text()
assert 'public static let choices = [5,10,15,30,0]' in core
assert 'public static let defaultSeconds = 10' in core
assert 'guard timed, !paused, elapsed.isFinite, elapsed > 0' in core
inspector = app.split('private func inspectorMenuItems(',1)[1].split('func inspector(',1)[0]
assert 'LaneMenu(title:"Actions",iconOnly:true,minimumPopupWidth:190' in inspector
assert '.help("Actions")' in inspector
assert 'iconOnly:Bool = false' in controls
icon_trigger = controls.split('if iconOnly {',1)[1].split('} else {',1)[0]
assert 'Image(systemName:"ellipsis")' in icon_trigger
assert '.frame(width:Metrics.control,height:Metrics.control)' in icon_trigger
assert 'Text(title)' not in icon_trigger
assert '.accessibilityLabel(title).accessibilityValue(menuAccessibilityValue)' in controls
assert 'if action != "reinstall"' in inspector
assert 'if primaryAction(p) == "upgrade"' in inspector
assert 'LaneMenuItem("Reinstall")' in inspector and 'LaneMenuItem("Uninstall",destructive:true)' in inspector
assert 'LaneMenuItem("Copy Brew Command")' in inspector and 'LaneMenuItem("Reveal in Finder")' in inspector
assert 'Text("Security Findings").fixedSize' in inspector
print('PASS: version, shell syntax, Python syntax, icon variants and release safeguards')
