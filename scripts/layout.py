"""Finder icon layout, written and verified on a mounted image."""
import sys
from pathlib import Path
from ds_store import DSStore
from mac_alias import Alias

mode, name = sys.argv[1:]
root = Path(name)
bounds = '{{400, 250}, {600, 270}}'
positions = {'Brewlane.app': (150, 105), 'Applications': (450, 105)}
if mode == 'write':
    with DSStore.open(str(root / '.DS_Store'), 'w+') as ds:
        ds['.']['vSrn'] = ('long', 1)
        ds['.']['icvl'] = ('type', b'icnv')
        ds['.']['bwsp'] = {'WindowBounds':bounds,'ShowStatusBar':False,'ShowToolbar':False,
                           'ShowSidebar':False,'ShowPathbar':False,'ShowTabView':False,'ContainerShowSidebar':False}
        ds['.']['icvp'] = {'viewOptionsVersion':1,'iconSize':96.0,'textSize':14.0,'arrangeBy':'none',
                           'gridSpacing':100.0,'gridOffsetX':0.0,'gridOffsetY':0.0,'showIconPreview':False,
                           'showItemInfo':False,'labelOnBottom':True,'backgroundType':2,
                           'backgroundImageAlias':Alias.for_file(str(root / '.background.tiff')).to_bytes(),
                           'scrollPositionX':0.0,'scrollPositionY':0.0}
        for item, position in positions.items():
            ds[item]['Iloc'] = position
with DSStore.open(str(root / '.DS_Store'), 'r') as ds:
    assert ds['.']['bwsp']['WindowBounds'] == bounds
    assert ds['.']['icvp']['iconSize'] == 96.0
    assert ds['.']['icvp']['backgroundType'] == 2
    Alias.from_bytes(ds['.']['icvp']['backgroundImageAlias'])
    for item, position in positions.items():
        assert tuple(ds[item]['Iloc']) == position
assert (root / 'Applications').readlink() == Path('/Applications')
assert (root / 'Brewlane.app/Contents/MacOS/Brewlane').is_file()
