#!/usr/bin/env python3
from pathlib import Path
import argparse,os,sys,subprocess,tempfile,shutil,plistlib,json,re,xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1];os.chdir(ROOT)
p=argparse.ArgumentParser();p.add_argument('platform',choices=['android','ios']);a=p.parse_args();platform=a.platform
app_id='com.codepic.nsrsvp_mobile';enable=os.environ.get('NSRSVP_FIREBASE','false').lower()=='true'
android_firebase=None
if platform=='android' and enable:
 from firebase_android_config import load_android_config
 try:
  android_firebase, config_source=load_android_config(ROOT,os.environ,app_id)
 except ValueError as e:
  sys.exit('Firebase Android configuration error: '+str(e))
 print('Firebase Android client configuration validated ('+config_source+').')
if not Path(platform).exists():
 with tempfile.TemporaryDirectory() as td:
  project=Path(td)/'nsrsvp_mobile';subprocess.run(['flutter','create','--no-pub','--platforms='+platform,'--org','com.codepic','--project-name','nsrsvp_mobile',str(project)],check=True);shutil.copytree(project/platform,platform)
# CodeMagic receives only public Firebase client config through secured env var; never service account key.

if platform=='android':
 ns='http://schemas.android.com/apk/res/android';ET.register_namespace('android',ns);A=lambda x:'{'+ns+'}'+x
 mf=Path('android/app/src/main/AndroidManifest.xml');tree=ET.parse(mf);root=tree.getroot();app=root.find('application');app.set(A('label'),'Smart RSVP');app.set(A('allowBackup'),'false');app.set(A('usesCleartextTraffic'),'false')
 for perm in ['INTERNET','CAMERA','READ_CONTACTS','POST_NOTIFICATIONS']:
  if not any(x.get(A('name'))=='android.permission.'+perm for x in root.findall('uses-permission')):root.insert(0,ET.Element('uses-permission',{A('name'):'android.permission.'+perm}))
 for feature in ['android.hardware.camera','android.hardware.camera.autofocus']:
  if not any(x.get(A('name'))==feature for x in root.findall('uses-feature')):root.insert(0,ET.Element('uses-feature',{A('name'):feature,A('required'):'false'}))
 for name,value in [('com.google.firebase.messaging.default_notification_icon','@drawable/nsrsvp_notification'),('com.google.firebase.messaging.default_notification_channel_id','nsrsvp_alerts')]:
  node=next((x for x in app.findall('meta-data') if x.get(A('name'))==name),None)
  if node is None:node=ET.SubElement(app,'meta-data',{A('name'):name})
  node.set(A('resource') if value.startswith('@') else A('value'),value)
 tree.write(mf,encoding='unicode')
 drawable=Path('android/app/src/main/res/drawable');drawable.mkdir(parents=True,exist_ok=True);shutil.copyfile('assets/notification-icon.png',drawable/'nsrsvp_notification.png')
 shutil.copyfile('assets/app-icon.png',drawable/'nsrsvp_launch.png')
 for launch in Path('android/app/src/main/res').glob('drawable*/launch_background.xml'):
  launch.write_text('<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@android:color/white"/><item android:width="180dp" android:height="180dp" android:gravity="center" android:drawable="@drawable/nsrsvp_launch"/></layer-list>')
 for folder in ['values-v31','values-night-v31']:
  dest=Path('android/app/src/main/res')/folder/'styles.xml';dest.parent.mkdir(parents=True,exist_ok=True)
  dest.write_text('<resources><style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar"><item name="android:windowSplashScreenBackground">#FFFFFF</item><item name="android:windowSplashScreenAnimatedIcon">@drawable/nsrsvp_launch</item></style><style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar"><item name="android:windowBackground">?android:colorBackground</item></style></resources>')
 # PNG icon can be scaled using sips available on CodeMagic macOS; no dependency on third-party icon tool.
 for folder,size in [('mdpi',48),('hdpi',72),('xhdpi',96),('xxhdpi',144),('xxxhdpi',192)]:
  dest=Path(f'android/app/src/main/res/mipmap-{folder}/ic_launcher.png');dest.parent.mkdir(parents=True,exist_ok=True);subprocess.run(['sips','-z',str(size),str(size),'assets/app-icon.png','--out',str(dest)],check=True,stdout=subprocess.DEVNULL)
 g=Path('android/app/build.gradle.kts');s=g.read_text();s=re.sub(r'\bminSdk\s*=\s*(?:flutter\.minSdkVersion|\d+)', 'minSdk = 24', s);s=re.sub(r'\bcompileSdk\s*=\s*(?:flutter\.compileSdkVersion|\d+)', 'compileSdk = 36', s);s=re.sub(r'\btargetSdk\s*=\s*(?:flutter\.targetSdkVersion|\d+)', 'targetSdk = 36', s)
 if 'isCoreLibraryDesugaringEnabled' not in s:s=s.replace('compileOptions {','compileOptions {\n        isCoreLibraryDesugaringEnabled = true',1);s+='\ndependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4") }\n'
 # Prevent production using debug signing. Codemagic Android release workflow supplies CM_* from secured keystore integration.
 if 'NSRSVP_RELEASE_SIGNING' not in s:
  s=s.replace('    buildTypes {','''    // NSRSVP_RELEASE_SIGNING
    signingConfigs { create("release") {
        System.getenv("CM_KEYSTORE_PATH")?.let { storeFile = file(it) }
        storePassword = System.getenv("CM_KEYSTORE_PASSWORD")
        keyAlias = System.getenv("CM_KEY_ALIAS")
        keyPassword = System.getenv("CM_KEY_PASSWORD")
    } }
    buildTypes {''',1).replace('signingConfig = signingConfigs.getByName("debug")','signingConfig = signingConfigs.getByName("release")')
  assert 'signingConfig = signingConfigs.getByName("release")' in s
  s+='\ngradle.taskGraph.whenReady { if (allTasks.any { it.project == project && it.name.contains("Release", ignoreCase = true) }) { require(listOf("CM_KEYSTORE_PATH", "CM_KEYSTORE_PASSWORD", "CM_KEY_ALIAS", "CM_KEY_PASSWORD").all { !System.getenv(it).isNullOrBlank() }) { "Release signing credentials required" } } }\n'
 if enable:
  cfg=android_firebase
  Path('android/app/google-services.json').write_text(json.dumps(cfg));settings=Path('android/settings.gradle.kts');ss=settings.read_text();
  if 'com.google.gms.google-services' not in ss:ss=ss.replace('plugins {','plugins {\n    id("com.google.gms.google-services") version "4.4.2" apply false',1);settings.write_text(ss)
  if 'com.google.gms.google-services' not in s:s=s.replace('plugins {','plugins {\n    id("com.google.gms.google-services")',1)
 assert 'compileSdk = 36' in s and 'targetSdk = 36' in s, 'API 36 required for Play release'
 g.write_text(s)
else:
 info=Path('ios/Runner/Info.plist');d=plistlib.loads(info.read_bytes());d.update({'CFBundleDisplayName':'Smart RSVP','NSContactsUsageDescription':'Select phone contacts to import into your RSVP account.','NSCameraUsageDescription':'Scan guest QR passes and capture invitation media.','NSPhotoLibraryUsageDescription':'Select invitation photos and media.','NSMicrophoneUsageDescription':'Record audio when you explicitly capture an invitation video.'});info.write_bytes(plistlib.dumps(d))
 # Replace template icons by reading the original sizes; preserve slot names and Contents.json.
 icons=Path('ios/Runner/Assets.xcassets/AppIcon.appiconset');
 for item in json.loads((icons/'Contents.json').read_text())['images']:
  name=item.get('filename');size=item.get('size');scale=item.get('scale','1x')
  if name and size:
   n=round(float(size.split('x')[0])*float(scale.rstrip('x')));subprocess.run(['sips','-z',str(n),str(n),'assets/app-icon.png','--out',str(icons/name)],check=True,stdout=subprocess.DEVNULL)
 launch=Path('ios/Runner/Assets.xcassets/LaunchImage.imageset');
 if launch.exists():
  for item in json.loads((launch/'Contents.json').read_text())['images']:
   if item.get('filename'):
    n=180*int(item.get('scale','1x').rstrip('x'));subprocess.run(['sips','-z',str(n),str(n),'assets/app-icon.png','--out',str(launch/item['filename'])],check=True,stdout=subprocess.DEVNULL)
 # iOS 13 deployment floor. Flutter generates Podfile during build if not present.
 proj=Path('ios/Runner.xcodeproj/project.pbxproj');s=proj.read_text();s=re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = (?:1[012](?:\.\d+)?|9\.0);','IPHONEOS_DEPLOYMENT_TARGET = 13.0;',s);proj.write_text(s)
 pod=Path('ios/Podfile');
 if pod.exists():pod.write_text(re.sub(r'(?m)^\s*#?\s*platform :ios, .*$',"platform :ios, '13.0'",pod.read_text()))
 if enable:
  import base64
  raw=base64.b64decode(os.environ['NSRSVP_GOOGLE_SERVICE_INFO_BASE64'],validate=True);cfg=plistlib.loads(raw);assert cfg.get('BUNDLE_ID')==app_id and cfg.get('GOOGLE_APP_ID') and 'private_key' not in cfg
  Path('ios/Runner/GoogleService-Info.plist').write_bytes(raw)
  # xcodeproj is installed with CocoaPods on the macOS build machine.
  subprocess.run(['ruby','-e','''require 'xcodeproj'; p=Xcodeproj::Project.open('ios/Runner.xcodeproj'); t=p.targets.find{|x| x.name=='Runner'}; g=p.main_group.find_subpath('Runner',true); f=g.files.find{|x| x.path=='GoogleService-Info.plist'} || g.new_file('GoogleService-Info.plist'); t.add_resources([f]) unless t.resources_build_phase.files_references.include?(f); t.build_configurations.each{|c| c.build_settings['CODE_SIGN_ENTITLEMENTS']='Runner/Runner.entitlements'}; p.save'''],check=True)
  Path('ios/Runner/Runner.entitlements').write_bytes(plistlib.dumps({'aps-environment':'production' if os.environ.get('NSRSVP_IOS_RELEASE')=='true' else 'development'}))
  d=plistlib.loads(info.read_bytes());d['UIBackgroundModes']=list(set(d.get('UIBackgroundModes',[])+['remote-notification']));info.write_bytes(plistlib.dumps(d))
print('Platform configured:',platform,'Firebase:',enable)
