"""Announce only explicitly selected, already published packages."""
import hashlib, json, re, subprocess, sys
from pathlib import Path
assets={'ios':'MadeThisHome.ipa','macos':'MadeThisHome-Mac.zip','windows':'MadeThisHome-Windows.zip','android':'MadeThisHome.apk'}
def write(folder,platform,version,notes):
    if platform not in assets or not re.fullmatch(r'\d+\.\d+\.\d+',version): raise ValueError(platform)
    if platform in ('ios','macos'):
        blocks=re.split(r'^## (.+)$',notes,flags=re.M)
        body=dict(zip([k.lower() for k in blocks[1::2]],blocks[2::2]))[platform].strip()
        if not body: raise ValueError('Missing notes')
        doc=dict(platform=platform,tag_name='v'+version,body=body)
        (folder/(platform+'.json')).write_text(json.dumps(doc,ensure_ascii=False,indent=2)+'\n')
    else:
        (folder/(platform+'.txt')).write_text(version+'\n')
if __name__=='__main__':
    version=sys.argv[1]
    selected=sys.argv[2:]
    if not selected or not set(selected)<=assets.keys(): sys.exit('Specify platform(s)')
    release=json.loads(subprocess.check_output(['gh','api','repos/SokhoMusic/MadeThisHome/releases/latest']))
    published={a['name']:a['digest'] for a in release['assets']}
    for platform in selected:
        name=assets[platform]
        if platform in ('ios','macos') and release['tag_name']!='v'+version: sys.exit('Wrong Apple release')
        if published[name]!='sha256:'+hashlib.sha256((Path('dist')/name).read_bytes()).hexdigest(): sys.exit('Package mismatch')
    for platform in selected:
        write(Path('Updates'),platform,version,Path('Updates/notes.md').read_text())
