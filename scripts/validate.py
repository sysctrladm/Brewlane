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
for script in ('build.sh', 'package.sh'):
    subprocess.run(['bash', '-n', str(root / 'scripts' / script)], check=True)
for script in ('layout.py','validate.py'):
    ast.parse((root / 'scripts' / script).read_text())
for mode, bg, fg in [('light','#151515','#ffffff'),('dark','#ffffff','#151515')]:
    icon = ET.parse(root / 'assets' / f'icon-{mode}.svg').getroot()
    ns = {'s':'http://www.w3.org/2000/svg'}
    assert icon.find('s:rect',ns).attrib['fill'] == bg
    assert icon.find('s:g',ns).attrib['stroke'] == fg
workflow = (root / '.github/workflows/build.yml').read_text()
assert 'branches: [main]' in workflow
assert "github.ref == 'refs/heads/main'" in workflow
assert 'swift test' in workflow and 'sha256sum -c -' in workflow
assert 'Brewlane-Universal.dmg' in workflow
build = (root / 'scripts/build.sh').read_text()
package = (root / 'scripts/package.sh').read_text()
assert 'lipo "$app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64' in build
assert 'lipo "$mount/Brewlane.app/Contents/MacOS/Brewlane" -verify_arch arm64 x86_64' in package
assert not any(line.startswith('lipo -verify_arch') for script in (build, package) for line in script.splitlines())
assert 'ir.rootprompt.brewlane' in build
assert 'codesign --verify --strict' in build
assert '10#${version##*.} % 2 == 0' in build
print('PASS: version, shell syntax, Python syntax, icon variants and release safeguards')
