import sys,tempfile
from pathlib import Path
sys.path.insert(0,'tools')
from channels import write,assets
from portable_release import prepare
from apple_release import reuse
with tempfile.TemporaryDirectory() as tmp:
    folder=Path(tmp)
    notes=Path('Updates/notes.md').read_text()
    for k in assets:write(folder,k,'2.9.0',notes)
    before={p:p.read_bytes() for p in folder.iterdir()}
    data={n:'sha256:'+'1'*64 for n in assets.values()}
    version=Path('Portable/build-version.txt').read_text().strip()
    for k in ['windows','android']:
        selected,sums=prepare(k,version,Path('Portable/packages'),data)
        assert selected==[k]
        other='android' if k=='windows' else 'windows'
        assert '1'*64+'  '+assets[other] in sums
        write(folder,k,'19.0.0','')
        assert [p.name for p in before if p.read_bytes()!=before[p]]==[k+'.txt']
        (folder/(k+'.txt')).write_bytes(before[folder/(k+'.txt')])
    assert not any(t in (folder/'ios.json').read_text() for t in ['Android','Windows','macOS'])
    for k in ['ios','macos']:
        assert set(reuse([k]))=={assets[x] for x in assets if x!=k}|{'SHA256SUMS'}
        write(folder,k,'19.0.0',notes)
        assert [p.name for p in before if p.read_bytes()!=before[p]]==[k+'.json']
        (folder/(k+'.json')).write_bytes(before[folder/(k+'.json')])
    print('Single-platform announcements and unchanged assets OK')
