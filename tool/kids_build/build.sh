#!/bin/bash
# Builds Inner Beasties WITHOUT Firebase, Google sign-in, RevenueCat or the AI (it's
# for children: Apple's Kids Category and Play's Families rules).
#
# Flutter plug-ins are shared by every flavour, so the app is built from a
# copy (build/kids_app) without them; Mind Art and Inner Lands aren't touched.
# The finished app is then searched, and refused if any of it is still there.
#
# The breathing glasses are in (user, 29 Dec 2026), over Bluetooth, for its
# games: only their breath, with none of the readings and records.
#
#   tool/kids_build/build.sh apk | appbundle | ipa | ios --simulator --debug
#   tool/kids_build/build.sh check      makes the copy and analyses it; no build
set -euo pipefail
cd "$(dirname "$0")/../.."
ROOT=$PWD
APP=$ROOT/build/kids_app
WHAT=${1:?apk, appbundle, ipa, ios or check}; shift
MODE=(--release); [[ " $* " == *" --debug "* ]] && MODE=()

mkdir -p "$APP"
rsync -a --delete --exclude /build --exclude /.git --exclude /.dart_tool --exclude /functions --exclude /tmp \
  --exclude /test --exclude /store --exclude /assets/innerlands --exclude /ios/Pods --exclude /ios/.symlinks \
  --exclude /ios/Flutter/ephemeral --exclude /ios/Flutter/Generated.xcconfig --exclude /android/.gradle \
  --exclude swiftpm --exclude '*.log' "$ROOT/" "$APP/"
cp tool/kids_build/online.dart "$APP/lib/services/online.dart"
# the glasses' breath alone (not Inner Lands' readings and records)
cp tool/kids_build/glasses_online.dart "$APP/lib/services/glasses_online.dart"
rm -f "$APP/lib/firebase_options.dart" "$APP/firebase.json" "$APP/.firebaserc"
python3 - "$APP" "$ROOT" <<'PY'
import os, re, sys
app, root = sys.argv[1:]
def edit(name, f):
    s = open(f'{app}/{name}').read(); n = f(s)
    assert n != s, name
    open(f'{app}/{name}', 'w').write(n)
GONE = ('firebase_core', 'firebase_auth', 'cloud_functions', 'firebase_app_check', 'google_sign_in', 'purchases_flutter')
def pubspec(s):
    for g in GONE:
        s, n = re.subn(rf'^  {g}:.*\n', '', s, flags=re.M)
        assert n == 1, g
    for shared in ('glasses_kit', 'breath_activities'):
        s, n = re.subn(rf'(  {shared}:\n    path: )(.*)\n', lambda m: f'{m[1]}{os.path.normpath(os.path.join(root, m[2]))}\n', s)
        assert n == 1, shared
    # Inner Lands' own pictures aren't copied either
    return re.sub(r'    - path: assets/innerlands/.*\n      flavors:\n        - innerlands\n', '', s)
edit('pubspec.yaml', pubspec)
edit('ios/Runner/Info.plist', lambda s: re.sub(r'(<key>NSBluetoothAlwaysUsageDescription</key>\n\t<string>).*?(</string>)',
    r'\1Inner Beasties uses Bluetooth to connect to breathing glasses, so your breath can play its games.\2', s))
edit('android/app/build.gradle.kts', lambda s: re.sub(r'    // START: FlutterFire.*?// END: FlutterFire Configuration\n', '', s, flags=re.S))
edit('android/settings.gradle.kts', lambda s: re.sub(r'.*com\.google\.gms\.google-services.*\n', '', s))
PY

cd "$APP"
flutter pub get
if [ "$WHAT" = check ]; then flutter analyze --no-fatal-infos --no-fatal-warnings lib; exit; fi
flutter build "$WHAT" ${MODE[@]+"${MODE[@]}"} --flavor kids "$@"

# what came out, searched
case "$WHAT" in
  apk) OUT=$(ls -t build/app/outputs/flutter-apk/app-kids-*.apk | head -1) ;;
  appbundle) OUT=build/app/outputs/bundle/kidsRelease/app-kids-release.aab ;;
  ipa) OUT=build/ios/archive/Runner.xcarchive/Products/Applications/Runner.app ;;
  ios) OUT=$(ls -dt build/ios/iphone*/Runner.app | head -1) ;;
esac
python3 "$ROOT/tool/kids_build/check.py" "$OUT"
echo "Built: $APP/$OUT"
