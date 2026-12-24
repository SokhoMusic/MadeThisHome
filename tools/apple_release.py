"""Keep unselected apps byte-for-byte unchanged across Apple releases."""
import shutil, subprocess, json, hashlib, sys, re
from pathlib import Path
from channels import assets

def selected():
    platforms=Path('Updates/apple.txt').read_text().split()
    if not platforms or not set(platforms)<={'ios','macos'}: raise ValueError('Specify ios and/or macos')
    return platforms

def reuse(targets):
    return [name for k,name in assets.items() if k not in targets]+['SHA256SUMS']

def prepare():
    # A new Apple tag also serves the permanent Android and Windows links.
    # Always take non-target packages from the actual current release.
    release=json.loads(subprocess.check_output(['gh','api','repos/SokhoMusic/MadeThisHome/releases/latest']))
    previous=release['tag_name']
    if not re.fullmatch(r'v\d+\.\d+\.\d+',previous):raise ValueError(previous)
    published={a['name']:a['digest'] for a in release['assets']}
    combined=Path('Updates/combined.txt').read_text().strip()==Path('VERSION').read_text().strip()
    if combined:
        from portable_release import prepare as validate
        packages=Path('Portable/packages')
        validate('both',Path('VERSION').read_text().strip(),packages,published)
        for name in [assets['android'],assets['windows'],'SHA256SUMS']:
            shutil.copyfile(packages/name,Path('dist')/name)
    for name in reuse(selected()):
        if combined and name in (assets['android'],assets['windows'],'SHA256SUMS'):continue
        subprocess.run(['gh','release','download',previous,'--pattern',name,'--dir','dist','--clobber'],check=True)
        if 'sha256:'+hashlib.sha256((Path('dist')/name).read_bytes()).hexdigest()!=published[name]:
            raise RuntimeError('Unverified release file '+name)

if __name__=='__main__':prepare()
