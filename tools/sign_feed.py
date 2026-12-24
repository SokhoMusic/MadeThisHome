"""Publish the resulting appcast.xml on main after verifying the GitHub release."""
import base64, os, sys, re, hashlib, json
from pathlib import Path
from urllib.request import urlopen
from cryptography.hazmat.primitives.asymmetric.ed25519 import Ed25519PrivateKey
from cryptography.hazmat.primitives.serialization import Encoding, PublicFormat
if 'macos' not in Path('Updates/apple.txt').read_text().split(): sys.exit('macOS not selected')
version = Path('VERSION').read_text().strip()
assert re.fullmatch(r'\d+\.\d+\.\d+',version)
key = Ed25519PrivateKey.from_private_bytes(base64.b64decode(Path(sys.argv[1]).read_bytes()))
public = key.public_key().public_bytes(Encoding.Raw,PublicFormat.Raw)
assert base64.b64encode(public).decode()==Path('Desktop/public.txt').read_text().strip()
repo = 'SokhoMusic/MadeThisHome'
name='MadeThisHome-Mac.zip'
data = (Path('dist')/name).read_bytes()
with urlopen(f'https://api.github.com/repos/{repo}/releases/tags/v{version}') as response:
    asset=next(a for a in json.load(response)['assets'] if a['name']==name)
assert 'sha256:'+hashlib.sha256(data).hexdigest()==asset['digest']
signature = key.sign(data)
key.public_key().verify(signature,data)
Path('appcast.xml').write_text(f'''<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
<channel><title>Made This Home</title><item>
<title>Made This Home {version}</title>
<sparkle:version>{version}</sparkle:version>
<sparkle:shortVersionString>{version}</sparkle:shortVersionString>
<sparkle:minimumSystemVersion>14.0</sparkle:minimumSystemVersion>
<enclosure url="https://github.com/{repo}/releases/download/v{version}/{name}" sparkle:edSignature="{base64.b64encode(signature).decode()}" length="{len(data)}" type="application/octet-stream"/>
</item></channel></rss>
''')
