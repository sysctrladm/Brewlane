#!/usr/bin/env python3
"""Write and verify Finder layout metadata on the actual mounted disk image."""
import argparse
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
    alias = Alias.for_file(str(root / BACKGROUND)).to_bytes()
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


def verify_layout(root):
    from ds_store import DSStore
    from mac_alias import Alias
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
        current = Alias.for_file(str(root / BACKGROUND))
        require(saved.target.filename == current.target.filename and
                saved.target.cnid == current.target.cnid and
                saved.target.posix_path == current.target.posix_path and
                saved.volume.name == current.volume.name, 'Background alias points outside the mounted image')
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
