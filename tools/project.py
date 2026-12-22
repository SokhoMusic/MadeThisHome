"""Generate both Xcode schemes from the same Swift sources."""
import os, json, plistlib, re, shutil
from pathlib import Path
build = Path('build')
build.mkdir(exist_ok=True)
version = Path('VERSION').read_text().strip()
assert re.fullmatch(r'\d+\.\d+\.\d+',version)
public = Path('Desktop/public.txt').read_text().strip()
project = dict(name='MadeThisHome', targets={}, schemes={},
    settings=dict(base=dict(SWIFT_VERSION='5.0', MARKETING_VERSION=version,
        CURRENT_PROJECT_VERSION=version, CODE_SIGN_STYLE='Automatic',
        SWIFT_COMPILATION_MODE='wholemodule', ENABLE_USER_SCRIPT_SANDBOXING='YES')))
for platform, app, group in [('iOS','Phone',os.getenv('IOS_GROUP') or 'group.home.madethis.phone'),('macOS','Desktop',os.getenv('MAC_GROUP') or 'group.home.madethis.phone')]:
    mobile = platform == 'iOS'
    extension = app+'Widget'
    for widget in [False, True]:
        name = extension if widget else app
        props = dict(CFBundleName='$(PRODUCT_NAME)',CFBundleDisplayName='Made This Home',
                     CFBundleExecutable='$(EXECUTABLE_NAME)', CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',
                     CFBundleVersion=version,CFBundleShortVersionString=version,CFBundleInfoDictionaryVersion='6.0',
                     CFBundleDevelopmentRegion='ru',CFBundlePackageType='XPC!' if widget else 'APPL',
                     HomeGroup=group)
        settings = dict(PRODUCT_BUNDLE_IDENTIFIER=('home.madethis.phone' if mobile else 'home.madethis.app')+('.widget' if widget else ''),
                        INFOPLIST_FILE=f'build/{name}.plist', GENERATE_INFOPLIST_FILE='NO',
                        PRODUCT_NAME=extension if widget else 'MadeThisHome')
        if mobile: settings.update(TARGETED_DEVICE_FAMILY='1',SUPPORTS_MACCATALYST='NO')
        ent = {}
        if group: ent['com.apple.security.application-groups'] = [group]
        if widget:
            props.update(NSExtension=dict(NSExtensionPointIdentifier='com.apple.widgetkit-extension'))
            settings.update(SKIP_INSTALL='YES',APPLICATION_EXTENSION_API_ONLY='YES')
            if not mobile: ent['com.apple.security.app-sandbox'] = True
            deps = []
            src = ['Widget','Apple/Shared.swift','Apple/Board.swift','Apple/Actions.swift','Apple/MacBridge.swift']
            settings['SWIFT_ACTIVE_COMPILATION_CONDITIONS']='$(inherited) HOME_EXTENSION'
            if not mobile: ent['com.apple.security.network.client'] = True
        else:
            props.update(CFBundleURLTypes=[dict(CFBundleURLSchemes=['madethishome'],CFBundleURLName='MadeThisHome')])
            deps = [{'target':extension,'embed':True}]
            src = ['Sources','Apple','LICENSE','NOTICE.md']
            if mobile:
                src.append('build/Phone.xcassets')
                props.update(NSSupportsLiveActivities=True,
                    NSLocationWhenInUseUsageDescription='Определить выбранное вами место для выключения света при выходе.',
                    NSLocationAlwaysAndWhenInUseUsageDescription='Выключать выбранные лампы при выходе из зоны дома, даже когда приложение закрыто.')
                settings.update(ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES='Midnight Violet Cream')
                props.update(UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientationPortrait'],
                    UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False))
            else:
                src.extend(['build/AppIcon.icns','Desktop/Updater.m','Desktop/Updater.h'])
                settings['SWIFT_OBJC_BRIDGING_HEADER']='Desktop/Updater.h'
                settings['CLANG_ENABLE_OBJC_ARC']='YES'
                props.update(LSUIElement=True,CFBundleIconFile='AppIcon',LSMinimumSystemVersion='14.0',
                    SUEnableAutomaticChecks=False, SUAllowsAutomaticUpdates=False,
                    SUFeedURL='https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/appcast.xml')
                if public: props['SUPublicEDKey']=public
                deps.append({'framework':'build/sparkle/Sparkle.framework','embed':True})
                settings.update(LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/../Frameworks')
        if not widget:
            src.extend([{'path':'Media','type':'folder','buildPhase':'resources'}])
        if ent:
            settings['CODE_SIGN_ENTITLEMENTS']=f'build/{name}.entitlements'
            Path(settings['CODE_SIGN_ENTITLEMENTS']).write_bytes(plistlib.dumps(ent))
        Path(settings['INFOPLIST_FILE']).write_bytes(plistlib.dumps(props))
        project['targets'][name]=dict(type='app-extension' if widget else 'application', platform=platform,
                deploymentTarget='17.0' if mobile else '14.0',sources=src,settings=dict(base=settings),dependencies=deps)
    project['schemes'][app]=dict(build=dict(targets={app:'all'}),run=dict(config='Debug'))
catalog = build/'Phone.xcassets'
icons = catalog/'AppIcon.appiconset'
icons.mkdir(parents=True,exist_ok=True)
info=dict(version=1,author='xcode')
(catalog/'Contents.json').write_text(json.dumps(dict(info=info)))
(icons/'Contents.json').write_text(json.dumps(dict(info=info,images=[dict(idiom='universal',platform='ios',size='1024x1024',filename='Icon.png')])))
shutil.copy('Media/Icon.png',icons)
Path('project.json').write_text(json.dumps(project,indent=2))

for variant in ['Midnight','Violet','Cream']:
    alt = catalog/(variant+'.appiconset')
    alt.mkdir(exist_ok=True)
    shutil.copy(icons/'Contents.json',alt)
    shutil.copy('Media/'+variant+'.png',alt/'Icon.png')
