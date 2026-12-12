"""Write Finder presentation metadata without automating the user's Finder."""
import sys
import subprocess
from pathlib import Path
from ds_store import DSStore
from mac_alias import Alias, Bookmark

volume = Path(sys.argv[1])
background = Alias.for_file(str(volume / '.background/background.png')).to_bytes()
with DSStore.open(str(volume / '.DS_Store'), 'w+') as store:
    store['.']['bwsp'] = {
        'ShowStatusBar': False, 'ShowToolbar': False, 'ShowSidebar': False,
        'ShowPathbar': False, 'ShowTabView': False,
        'WindowBounds': '{{180, 140}, {720, 492}}',
    }
    store['.']['icvp'] = {
        'viewOptionsVersion': 1, 'backgroundType': 2,
        'backgroundImageAlias': background, 'iconSize': 88.0,
        'textSize': 13.0, 'labelOnBottom': True, 'arrangeBy': 'none',
        'scrollPositionX': 0.0, 'scrollPositionY': 0.0,
        'backgroundColorRed': 1.0, 'backgroundColorGreen': 1.0, 'backgroundColorBlue': 1.0,
        'gridOffsetX': 0.0, 'gridOffsetY': 0.0, 'gridSpacing': 100.0,
        'showItemInfo': False, 'showIconPreview': False,
    }
    store['.']['pBBk'] = Bookmark.from_bytes(subprocess.check_output([
        'swift', str(Path(__file__).with_name('dmg-bookmark.swift')),
        str(volume / '.background/background.png'),
    ]))
    store['.']['vSrn'] = ('long', 1)
    store['.']['icvl'] = ('type', b'icnv')
    store['GlanceDict.app']['Iloc'] = (210, 295)
    store['Applications']['Iloc'] = (510, 295)
