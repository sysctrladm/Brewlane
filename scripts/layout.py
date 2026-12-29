#!/usr/bin/env python3
"""Write and verify Finder layout metadata on the actual mounted disk image."""
import argparse
import os
from pathlib import Path
import struct

WINDOW_WIDTH, WINDOW_HEIGHT = 600, 346
ICON_SIZE, LABEL_SIZE = 96.0, 14.0
POSITIONS = {'Brewlane.app': (150, 153), 'Applications': (450, 153)}
# Center on a conventional 1440×900 logical desktop; Finder may restore its own position.
BOUNDS = '{{%d, %d}, {%d, %d}}' % ((1440 - WINDOW_WIDTH) // 2, (900 - WINDOW_HEIGHT) // 2, WINDOW_WIDTH, WINDOW_HEIGHT)
BACKGROUND = '.background.tiff'


def write_layout(root):
    from ds_store import DSStore
    from mac_alias import Alias
    # macOS reports the mounted volume beneath /private/var even when the
    # shell passes /var. Resolve that symlink before constructing the alias.
    root = root.resolve(strict=True)
    picture = root / BACKGROUND
    alias = Alias.for_file(str(picture))
    # The target path in an alias is relative to the volume, not to the
    # temporary build directory. Encode the known root-level filename.
    target_path = "/" + picture.relative_to(root).as_posix()
    alias.target.posix_path = (os.fsencode(target_path)
                               if isinstance(alias.target.posix_path, bytes)
                               else target_path)
    alias = alias.to_bytes()
    with DSStore.open(str(root / '.DS_Store'), 'w+') as store:
        store['.']['vSrn'] = ('long', 1)
        store['.']['icvl'] = ('type', b'icnv')
        store['.']['bwsp'] = {
            'WindowBounds': BOUNDS, 'ShowToolbar': False,
            'ShowSidebar': False, 'ContainerShowSidebar': False,
            'ShowStatusBar': False, 'ShowPathbar': False,
            'ShowTabView': False, 'PreviewPaneVisibility': False,
            'SidebarWidth': 0,
        }
        # Finder's picture-background records accompany the icon-view plist.
        # Use the same volume-relative file alias in both representations.
        store['.']['BKGD'] = ('blob', struct.pack('>4sII', b'PctB', len(alias), 0))
        store['.']['pict'] = ('blob', alias)
        store['.']['icvp'] = {
            'viewOptionsVersion': 1, 'backgroundType': 2,
            'backgroundImageAlias': alias,
            'backgroundColorRed': 0.96, 'backgroundColorGreen': 0.96,
            'backgroundColorBlue': 0.96,
            'gridOffsetX': 0.0, 'gridOffsetY': 0.0, 'gridSpacing': 100.0,
            'arrangeBy': 'none', 'showIconPreview': False,
            'showItemInfo': False, 'labelOnBottom': True,
            'textSize': LABEL_SIZE, 'iconSize': ICON_SIZE,
            'scrollPositionX': 0.0, 'scrollPositionY': 0.0,
        }
        for name, position in POSITIONS.items():
            store[name]['Iloc'] = position


def require(condition, description):
    if not condition:
        raise RuntimeError(description)


def verify_background_target(saved, current):
    """Check the decoded alias against the mounted HFS+ file identity.

    mac_alias may return text or bytes for textual fields, and the
    volume-relative POSIX path may have an optional leading slash.
    """
    require(os.fsdecode(saved.target.filename) == BACKGROUND,
            f"Invalid background alias filename: {saved.target.filename!r}")
    require(saved.target.posix_path is not None and
            os.fsdecode(saved.target.posix_path) in (BACKGROUND, "/" + BACKGROUND),
            f"Invalid volume-relative background path: {saved.target.posix_path!r}")
    require(saved.target.cnid == current.target.cnid,
            f"Background alias CNID mismatch: {saved.target.cnid!r} != {current.target.cnid!r}")
    require(os.fsdecode(saved.volume.name) == os.fsdecode(current.volume.name),
            f"Background alias volume mismatch: {saved.volume.name!r} != {current.volume.name!r}")


def verify_layout(root):
    from ds_store import DSStore
    from mac_alias import Alias
    root = root.resolve(strict=True)
    require((root / 'Brewlane.app/Contents/MacOS/Brewlane').is_file(), 'Missing app')
    link = root / 'Applications'
    require(link.is_symlink() and str(link.readlink()) == '/Applications', 'Invalid Applications shortcut')
    require((root / BACKGROUND).stat().st_size > 0, 'Missing background')
    with DSStore.open(str(root / '.DS_Store'), 'r') as store:
        for name, position in POSITIONS.items():
            require(tuple(store[name]['Iloc']) == position, f'Invalid position: {name}')
        window = store['.']['bwsp']
        require(window['WindowBounds'] == BOUNDS, 'Invalid window bounds')
        for key in ('ShowToolbar', 'ShowSidebar', 'ShowStatusBar', 'ShowPathbar'):
            require(not window[key], f'Unexpected Finder control: {key}')
        view = store['.']['icvp']
        require(view['iconSize'] == ICON_SIZE and view['textSize'] == LABEL_SIZE and view['arrangeBy'] == 'none', 'Invalid icon view settings')
        require(view['backgroundType'] == 2 and bool(view['backgroundImageAlias']), 'Missing background alias')
        alias_bytes = view['backgroundImageAlias']
        background_type, background_record = store['.']['BKGD']
        picture_type, picture_alias = store['.']['pict']
        require(background_type in ('blob', b'blob') and background_record == struct.pack('>4sII', b'PctB', len(alias_bytes), 0), 'Invalid picture background record')
        require(picture_type in ('blob', b'blob') and picture_alias == alias_bytes, 'Inconsistent background aliases')
        saved = Alias.from_bytes(alias_bytes)
        # Compare decoded records rather than a decoded object against a
        # freshly constructed object, whose fields may use different types.
        current = Alias.from_bytes(Alias.for_file(str(root / BACKGROUND)).to_bytes())
        verify_background_target(saved, current)
    print('Finder layout, app and Applications shortcut verified.')


def verify_assets(root):
    """Validate both source resolutions before assembling the Finder TIFF."""
    for name, scale in [('background.png', 1), ('background@2x.png', 2)]:
        with (root / name).open('rb') as f:
            header = f.read(24)
        require(len(header) == 24 and header[:8] == b'\x89PNG\r\n\x1a\n' and header[12:16] == b'IHDR', f'Invalid PNG: {name}')
        require(struct.unpack('>II', header[16:24]) == (WINDOW_WIDTH * scale, WINDOW_HEIGHT * scale), f'Incorrect background dimensions: {name}')
    print('Standard and Retina DMG background dimensions verified.')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=('write', 'verify', 'check-assets'))
    parser.add_argument('volume', type=Path)
    args = parser.parse_args()
    if args.action == 'check-assets':
        verify_assets(args.volume)
    else:
        if args.action == 'write':
            write_layout(args.volume)
        verify_layout(args.volume)
