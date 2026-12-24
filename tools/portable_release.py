"""Publish only requested Android/Windows assets. Preserve GitHub latest and Apple feeds."""
import subprocess, sys, re, json, time, hashlib
from pathlib import Path
from zipfile import ZipFile
from channels import assets, write

def prepare(choice,version,folder,remote):
    if not re.fullmatch(r'\d+\.\d+\.\d+',version): raise ValueError('invalid version')
    selected={'windows':['windows'],'android':['android'],'both':['windows','android']}[choice]
    digests={k:remote[assets[k]].removeprefix('sha256:') for k in ['windows','android']}
    for k in selected:
        path=folder/assets[k]
        with ZipFile(path) as z:
            code=z.read('assets/app.html' if k=='android' else 'MadeThisHome.exe')
            if f"const version='{version}'".encode() not in code or z.testzip(): raise ValueError('wrong package or version')
        digests[k]=hashlib.sha256(path.read_bytes()).hexdigest()
    sums=''.join(f'{v}  {assets[k]}\n' for k,v in digests.items())
    return selected,sums

def release():
    def gh(*args):return subprocess.check_output(['gh',*args],text=True).strip()
    def info():
        data=json.loads(gh('api','repos/SokhoMusic/MadeThisHome/releases/latest'))
        return data['tag_name'],{a['name']:a['digest'] for a in data['assets']}
    folder=Path('Portable/packages')
    tag,before=info()
    version=Path('Portable/build-version.txt').read_text().strip()
    selected,sums=prepare(sys.argv[1],version,folder,before)
    for k in selected:
        prev=Path('Updates',k+'.txt')
        if prev.exists() and tuple(map(int,version.split('.')))<=tuple(map(int,prev.read_text().strip().split('.'))):
            raise ValueError('Increase build-version.txt for '+k)
    checks=folder/'SHA256SUMS'
    checks.write_text(sums)
    gh('release','upload',tag,*(str(folder/assets[k]) for k in selected),str(checks),'--clobber')
    expected=before.copy()
    for n in [assets[k] for k in selected]+['SHA256SUMS']:
        expected[n]='sha256:'+hashlib.sha256((folder/n).read_bytes()).hexdigest()
    for _ in range(10):
        if info()==(tag,expected):break
        time.sleep(3)
    else: raise RuntimeError('Release assets do not match')
    for k in selected: write(Path('Updates'),k,version,'')
if __name__=='__main__':release()
