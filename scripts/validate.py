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
assert app.count('? "shippingbox" : "macwindow"') == 2
assert 'Text("Notes")' not in app and 'model.note(' not in app
assert 'notes = read("notes.json"' in model
assert 'forResource:"IconLight",withExtension:"png"' in model
assert 'syncIcon(' not in launcher and 'syncIcon(' not in app
assert 'model.applyDockIcon()' in launcher
assert 'items:inspectorMenuItems(p)' in app and 'Button("Copy Brew Command")' in app
assert f'?? "{version}"' in model
controls = (root / 'Sources/Brewlane/Controls.swift').read_text()
assert 'class FlatMenuPanel: NSPanel' in controls
assert '.popover(' not in controls and 'LaneFrame(selected:expanded)' not in controls
assert 'let width = min(trigger.width,visible.width)' in controls
assert 'item.selected || hovered || keyboardFocused' in controls
assert 'NSEvent.removeMonitor(monitor)' in controls
print('PASS: version, shell syntax, Python syntax, icon variants and release safeguards')
