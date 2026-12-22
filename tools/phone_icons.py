"""Preserve the asset catalog and supply legacy icon file entries for repackaged IPAs."""
import plistlib, subprocess, sys
from pathlib import Path
app = Path(sys.argv[1])
path = app / 'Info.plist'
info = plistlib.loads(path.read_bytes())
icons = info['CFBundleIcons']['CFBundleAlternateIcons']
for key in ('Midnight','Violet','Cream'):
    name = key+'60x60'
    for scale in (2,3):
        subprocess.run(['sips','-Z',str(60*scale),'Media/'+key+'.png','--out',
                        str(app/f'{name}@{scale}x.png')],check=True)
    icons[key]['CFBundleIconFiles'] = [name]
path.write_bytes(plistlib.dumps(info,fmt=plistlib.FMT_BINARY))
