"""Generate both Xcode schemes from the same Swift sources."""
import json, plistlib, re, shutil
from pathlib import Path
build = Path('build')
build.mkdir(exist_ok=True)
version = Path('VERSION').read_text().strip()
assert re.fullmatch(r'\d+\.\d+\.\d+',version)
# The Apple demo is self-contained. Only local presentation helpers are shared.
import base64
ui=Path('Portable/ui')
helpers=(ui/'app.js').read_text().split('let seq=0')[0]
script=helpers+"\nconst brand='<div class=\"brand\">'+logo+'<span>Made This Home</span></div>';\n"+(ui/'demo.js').read_text()+"\nstartDemo(root,()=>window.webkit.messageHandlers.closeDemo.postMessage('exit'))"
html=(ui/'index.html').read_text().replace('__VERSION__',version).replace('__SCRIPT__',script).replace('__STYLE__',(ui/'style.css').read_text()).replace('__ICON__',base64.b64encode(Path('Media/Icon.png').read_bytes()).decode())
(build/'Demo.html').write_text(html)
variants = sorted(f.stem for f in Path("Media").glob("*.png") if f.stem != "Icon")
public = Path('Desktop/public.txt').read_text().strip()
oauth = Path("YandexClientID.txt")
client_id = oauth.read_text().strip() if oauth.is_file() else ""
if client_id: assert re.fullmatch(r"[a-zA-Z0-9_-]{16,80}",client_id)
project = dict(name='MadeThisHome', targets={}, schemes={},
    settings=dict(base=dict(SWIFT_VERSION='5.0', MARKETING_VERSION=version,
        CURRENT_PROJECT_VERSION=version, CODE_SIGN_STYLE='Automatic',
        SWIFT_COMPILATION_MODE='wholemodule', ENABLE_USER_SCRIPT_SANDBOXING='YES')))
for platform, app in [('iOS','Phone'),('macOS','Desktop')]:
    mobile = platform == 'iOS'
    props = dict(YandexClientID=client_id,CFBundleName='$(PRODUCT_NAME)',CFBundleDisplayName='Made This Home',
                 CFBundleExecutable='$(EXECUTABLE_NAME)', CFBundleIdentifier='$(PRODUCT_BUNDLE_IDENTIFIER)',
                 CFBundleVersion=version,CFBundleShortVersionString=version,CFBundleInfoDictionaryVersion='6.0',
                 CFBundleDevelopmentRegion='ru',CFBundlePackageType='APPL')
    settings = dict(PRODUCT_BUNDLE_IDENTIFIER=('home.madethis.phone' if mobile else 'home.madethis.app'),
                    INFOPLIST_FILE=f'build/{app}.plist', GENERATE_INFOPLIST_FILE='NO',
                    PRODUCT_NAME='MadeThisHome')
    if mobile: settings.update(TARGETED_DEVICE_FAMILY='1',SUPPORTS_MACCATALYST='NO')
    props.update(CFBundleURLTypes=[dict(CFBundleURLSchemes=['madethishome'],CFBundleURLName='MadeThisHome')])
    deps = []
    src = ['Sources','Apple','LICENSE','NOTICE.md',{'path':'build/Demo.html','buildPhase':'resources'}]
    if mobile:
        src.append('build/Phone.xcassets')
        props.update(
            NSLocationWhenInUseUsageDescription='Apple определит город. Для погоды, фона и времени восхода и заката отправим округлённые координаты в Open-Meteo. При настройке выключения света запомним зону дома.',
            NSLocationAlwaysAndWhenInUseUsageDescription='Выключать выбранные лампы при выходе из зоны дома, даже когда приложение закрыто.')
        settings.update(ASSETCATALOG_COMPILER_APPICON_NAME='AppIcon',ASSETCATALOG_COMPILER_ALTERNATE_APPICON_NAMES=' '.join(variants))
        props.update(UILaunchScreen={},UISupportedInterfaceOrientations=['UIInterfaceOrientationPortrait'],
            UIApplicationSceneManifest=dict(UIApplicationSupportsMultipleScenes=False))
    else:
        src.extend(['build/AppIcon.icns','Desktop/Updater.m','Desktop/Updater.h'])
        settings['SWIFT_OBJC_BRIDGING_HEADER']='Desktop/Updater.h'
        settings['CLANG_ENABLE_OBJC_ARC']='YES'
        props["NSLocationWhenInUseUsageDescription"]="Apple определит город. Для погоды, фона и времени восхода и заката отправим округлённые координаты в Open-Meteo."
        props.update(NSLocationUsageDescription="Apple определит город. Для погоды, фона и времени восхода и заката отправим округлённые координаты в Open-Meteo.",LSUIElement=True,CFBundleIconFile='AppIcon',LSMinimumSystemVersion='14.0',
            SUEnableAutomaticChecks=False, SUAllowsAutomaticUpdates=False,
            SUFeedURL='https://raw.githubusercontent.com/SokhoMusic/MadeThisHome/main/appcast.xml')
        if public: props['SUPublicEDKey']=public
        deps.append({'framework':'build/sparkle/Sparkle.framework','embed':True})
        settings.update(LD_RUNPATH_SEARCH_PATHS='$(inherited) @executable_path/../Frameworks')
    src.extend([{'path':'Media','type':'folder','buildPhase':'resources'}])
    Path(settings['INFOPLIST_FILE']).write_bytes(plistlib.dumps(props))
    project['targets'][app]=dict(type='application', platform=platform,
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

for variant in variants:
    alt = catalog/(variant+'.appiconset')
    alt.mkdir(exist_ok=True)
    shutil.copy(icons/'Contents.json',alt)
    shutil.copy('Media/'+variant+'.png',alt/'Icon.png')
