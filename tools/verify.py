"""Validate release payloads on a Mac runner or after downloading both archives."""
from pathlib import Path
import plistlib, zipfile, struct
version = Path('VERSION').read_text().strip()
for phone in [True,False]:
    archive = Path('dist') / ('MadeThisHome.ipa' if phone else 'MadeThisHome-Mac.zip')
    app = 'Payload/MadeThisHome.app/' if phone else 'MadeThisHome.app/Contents/'
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        assert not any('.appex/' in name for name in z.namelist())
        info = plistlib.loads(z.read(app+'Info.plist'))
        assert 'HomeGroup' not in info and 'NSSupportsLiveActivities' not in info
        assert info['CFBundleURLTypes'][0]['CFBundleURLSchemes']==['madethishome']
        assert 'Open-Meteo' in info['NSLocationWhenInUseUsageDescription' if phone else 'NSLocationUsageDescription']
        assert info['CFBundleShortVersionString']==version
        if Path('YandexClientID.txt').exists():
            assert info['YandexClientID'] == Path('YandexClientID.txt').read_text().strip() and info['YandexClientID']
        target=app+('' if phone else 'MacOS/')+info['CFBundleExecutable']
        with z.open(target) as f:
            magic, arch = struct.unpack('>II',f.read(8))
            if phone: assert (magic, arch)==(0xcffaedfe,0x0c000001),target
            else: assert magic in (0xcffaedfe,0xcafebabe,0xcafebabf),target
        print(target,version,z.getinfo(target).file_size)
        art = app + ('' if phone else 'Resources/') + 'Media/'
        assert b"function startDemo" in z.read(app+("" if phone else "Resources/")+"Demo.html")
        assert len({z.read(art+key+".jpg") for key in ["Spring","Summer","Autumn","Winter"]}) == 4
        variants = ['Icon']+sorted(f.stem for f in Path('Media').glob('*.png') if f.stem!='Icon')
        assert len({z.read(art+key+'.png') for key in variants}) == len(variants) == 18
        if phone:
            icons = info['CFBundleIcons']['CFBundleAlternateIcons']
            for key in variants[1:]:
                assert icons[key]['CFBundleIconName'] == key
                assert icons[key]['CFBundleIconFiles'] == [key+'60x60']
                for scale in (2,3):
                    png = z.read(app+key+f'60x60@{scale}x.png')
                    assert struct.unpack('>II',png[16:24]) == (60*scale,60*scale)
            assert app+'Assets.car' in z.namelist()
            assert not any(n.endswith('.mobileprovision') for n in z.namelist())
        else:
            assert app+'Resources/AppIcon.icns' in z.namelist()
            assert any(n.endswith('/Versions/B/Sparkle') for n in z.namelist())
        if phone:
            assert info['NSLocationAlwaysAndWhenInUseUsageDescription']
            assert set(info['CFBundleIcons']['CFBundleAlternateIcons']) == set(variants[1:])
        else:
            assert info['SUPublicEDKey']==Path('Desktop/public.txt').read_text().strip()
            assert info['SUFeedURL']=='https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/appcast.xml'
