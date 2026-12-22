"""Validate release payloads on a Mac runner or after downloading both archives."""
from pathlib import Path
import plistlib, zipfile, struct
version = Path('VERSION').read_text().strip()
for phone in [True,False]:
    archive = Path('dist') / ('MadeThisHome.ipa' if phone else 'MadeThisHome-Mac.zip')
    app = 'Payload/MadeThisHome.app/' if phone else 'MadeThisHome.app/Contents/'
    widget = 'PhoneWidget' if phone else 'DesktopWidget'
    ext = app + 'PlugIns/' + widget + '.appex/' + ('' if phone else 'Contents/')
    with zipfile.ZipFile(archive) as z:
        assert z.testzip() is None
        info, extra = [plistlib.loads(z.read(root+'Info.plist')) for root in (app,ext)]
        assert extra['CFBundleIdentifier'] == info['CFBundleIdentifier']+'.widget'
        assert extra['NSExtension']['NSExtensionPointIdentifier']=='com.apple.widgetkit-extension'
        assert info.get('HomeGroup') == extra.get('HomeGroup')
        assert info['CFBundleURLTypes'][0]['CFBundleURLSchemes']==['madethishome']
        for root, data in [(app,info),(ext,extra)]:
            assert data['CFBundleShortVersionString']==version
            target=root+('' if phone else 'MacOS/')+data['CFBundleExecutable']
            with z.open(target) as f:
                magic, arch = struct.unpack('>II',f.read(8))
                if phone: assert (magic, arch)==(0xcffaedfe,0x0c000001),target
                else: assert magic in (0xcffaedfe,0xcafebabe,0xcafebabf),target
            print(target,version,z.getinfo(target).file_size)
        if phone:
            assert app+'Assets.car' in z.namelist()
            assert not any(n.endswith('.mobileprovision') for n in z.namelist())
        else:
            assert app+'Resources/AppIcon.icns' in z.namelist()
            assert any(n.endswith('/Versions/B/Sparkle') for n in z.namelist())
        assert info.get('HomeGroup')
        if phone:
            assert info['NSSupportsLiveActivities']
            assert info['NSLocationAlwaysAndWhenInUseUsageDescription']
            assert set(info['CFBundleIcons']['CFBundleAlternateIcons']) >= {'Midnight','Violet','Cream'}
        else:
            assert info['SUPublicEDKey']==Path('Desktop/public.txt').read_text().strip()
            assert info['SUFeedURL']=='https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/appcast.xml'
