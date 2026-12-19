#!/usr/bin/env bash
# Creates the android/ folder from the current Flutter template if it is
# missing, then applies SalesUp's settings (package id, minSdk 26, label).
# Once android/ is committed this script does nothing.
set -euo pipefail

# Brand fonts (no-op when assets/fonts/ is already filled).
bash "$(dirname "$0")/fetch_fonts.sh"

# Phase 2: microphone (voice notes + dictation) and the speech recognition
# service query (Android 11+ package visibility). Idempotent.
patch_manifest() {
  local m=android/app/src/main/AndroidManifest.xml
  [ -f "$m" ] || return 0
  if ! grep -q 'android.permission.RECORD_AUDIO' "$m"; then
    sed -i '0,/<application/s//<uses-permission android:name="android.permission.RECORD_AUDIO" \/>\n    <application/' "$m"
  fi
  if ! grep -q 'android.speech.RecognitionService' "$m"; then
    if grep -q '<queries>' "$m"; then
      sed -i '0,/<queries>/s//<queries>\n        <intent>\n            <action android:name="android.speech.RecognitionService" \/>\n        <\/intent>/' "$m"
    else
      sed -i 's#</manifest>#    <queries>\n        <intent>\n            <action android:name="android.speech.RecognitionService" />\n        </intent>\n    </queries>\n</manifest>#' "$m"
    fi
  fi
  # 0.4.1: call and WhatsApp buttons (url_launcher, Android 11+ visibility).
  if ! grep -q 'android.intent.action.DIAL' "$m"; then
    sed -i '0,/<queries>/s//<queries>\n        <intent>\n            <action android:name="android.intent.action.DIAL" \/>\n            <data android:scheme="tel" \/>\n        <\/intent>\n        <intent>\n            <action android:name="android.intent.action.VIEW" \/>\n            <data android:scheme="https" \/>\n        <\/intent>/' "$m"
  fi
  grep -q 'android.permission.RECORD_AUDIO' "$m" || { echo "RECORD_AUDIO missing"; exit 1; }
  grep -q 'android.intent.action.DIAL' "$m" || { echo "Dial query missing"; exit 1; }
  grep -q 'android.speech.RecognitionService' "$m" || { echo "Speech query missing"; exit 1; }
}

# 0.5.0: reminders (flutter_local_notifications). Offline scheduled
# notifications need: boot + exact-alarm permissions, the plugin's
# receivers, core library desugaring, and a small notification icon that
# R8 must keep. Idempotent; python3 is on the GitHub runner.
patch_notifications() {
  local m=android/app/src/main/AndroidManifest.xml
  [ -f "$m" ] || return 0
  python3 - "$m" <<'PY'
import sys
p = sys.argv[1]
s = open(p, encoding='utf-8').read()
perms = [
    '<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />',
    '<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED" />',
    '<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM" android:maxSdkVersion="32" />',
    '<uses-permission android:name="android.permission.USE_EXACT_ALARM" />',
    '<uses-permission android:name="android.permission.VIBRATE" />',
]
add = [x for x in perms if x.split('"')[1] not in s]
if add:
    i = s.index('<application')
    s = s[:i] + '\n    '.join(add) + '\n    ' + s[i:]
pkg = 'com.dexterous.flutterlocalnotifications.'
receivers = ''
if pkg + 'ScheduledNotificationReceiver' not in s:
    receivers += ('        <receiver android:exported="false" android:name="'
                  + pkg + 'ScheduledNotificationReceiver" />\n')
if pkg + 'ScheduledNotificationBootReceiver' not in s:
    receivers += ('        <receiver android:exported="false" android:name="'
                  + pkg + 'ScheduledNotificationBootReceiver">\n'
                  '            <intent-filter>\n'
                  '                <action android:name="android.intent.action.BOOT_COMPLETED" />\n'
                  '                <action android:name="android.intent.action.MY_PACKAGE_REPLACED" />\n'
                  '                <action android:name="android.intent.action.QUICKBOOT_POWERON" />\n'
                  '                <action android:name="com.htc.intent.action.QUICKBOOT_POWERON" />\n'
                  '            </intent-filter>\n'
                  '        </receiver>\n')
if pkg + 'ActionBroadcastReceiver' not in s:
    receivers += ('        <receiver android:exported="false" android:name="'
                  + pkg + 'ActionBroadcastReceiver" />\n')
if receivers:
    i = s.rindex('</application>')
    s = s[:i].rstrip(' ') + receivers + '    ' + s[i:]
open(p, 'w', encoding='utf-8').write(s)
PY
  for x in RECEIVE_BOOT_COMPLETED USE_EXACT_ALARM ScheduledNotificationReceiver \
      ScheduledNotificationBootReceiver ActionBroadcastReceiver; do
    grep -q "$x" "$m" || { echo "Notification setup missing: $x"; exit 1; }
  done

  local gradle=android/app/build.gradle.kts
  if [ -f "$gradle" ]; then
    if ! grep -q 'isCoreLibraryDesugaringEnabled' "$gradle"; then
      sed -i '0,/compileOptions {/s//compileOptions {\n        isCoreLibraryDesugaringEnabled = true/' "$gradle"
    fi
    if ! grep -q 'desugar_jdk_libs' "$gradle"; then
      printf '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n' >> "$gradle"
    fi
  elif [ -f android/app/build.gradle ]; then
    gradle=android/app/build.gradle
    if ! grep -q 'coreLibraryDesugaringEnabled' "$gradle"; then
      sed -i '0,/compileOptions {/s//compileOptions {\n        coreLibraryDesugaringEnabled true/' "$gradle"
    fi
    if ! grep -q 'desugar_jdk_libs' "$gradle"; then
      printf "\ndependencies {\n    coreLibraryDesugaring 'com.android.tools:desugar_jdk_libs:2.1.4'\n}\n" >> "$gradle"
    fi
  fi
  grep -q 'oreLibraryDesugaringEnabled' "$gradle" || { echo "Could not enable desugaring"; cat "$gradle"; exit 1; }
  grep -q 'desugar_jdk_libs' "$gradle" || { echo "Desugar library missing"; exit 1; }

  # 0.5.1: flutter_local_notifications 23 and androidx.core 1.19 need
  # compileSdk 37+. Raise compileSdk only (targetSdk and minSdk unchanged).
  if [ -f android/app/build.gradle.kts ]; then
    sed -i -E 's/compileSdk = flutter\.compileSdkVersion$/compileSdk = maxOf(flutter.compileSdkVersion, 37)/' android/app/build.gradle.kts
    grep -qE 'compileSdk = (maxOf\(flutter\.compileSdkVersion, 37\)|3[7-9]|[4-9][0-9])' android/app/build.gradle.kts \
      || { echo "Could not set compileSdk 37"; grep -n compileSdk android/app/build.gradle.kts; exit 1; }
  elif [ -f android/app/build.gradle ]; then
    sed -i -E 's/compileSdk(Version)? *=? *flutter\.compileSdkVersion$/compileSdk Math.max(flutter.compileSdkVersion, 37)/' android/app/build.gradle
    grep -qE 'compileSdk Math\.max|compileSdk(Version)? *=? *(3[7-9]|[4-9][0-9])' android/app/build.gradle \
      || { echo "Could not set compileSdk 37"; exit 1; }
  fi

  # Small notification icon (white up-arrow) and the R8 keep rule for it.
  local res=android/app/src/main/res
  mkdir -p "$res/drawable" "$res/raw"
  cat > "$res/drawable/ic_notification.xml" <<'EOF3'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:pathData="M12,3 L4,11 L7,11 L7,21 L17,21 L17,11 L20,11 Z"
        android:fillColor="#FFFFFFFF" />
</vector>
EOF3
  cat > "$res/raw/keep.xml" <<'EOF3'
<?xml version="1.0" encoding="utf-8"?>
<resources xmlns:tools="http://schemas.android.com/tools"
    tools:keep="@drawable/ic_notification,@drawable/ic_launcher_foreground" />
EOF3
}

# 0.6.1: one fixed signing key for every build (tool/signing/salesup.keystore).
# Before this, CI signed with a debug key kept only in the Actions cache;
# when that cache was lost a new key was made and Android refused the
# update ("App not installed"). The key now lives in the project, so every
# future APK installs over the previous one. Idempotent.
patch_signing() {
  local ks=tool/signing/salesup.keystore
  [ -f "$ks" ] || { echo "Signing key $ks missing"; exit 1; }
  # Same key where the Android Gradle plugin looks for the debug key.
  mkdir -p "$HOME/.android"
  cp "$ks" "$HOME/.android/debug.keystore"
  local gradle=android/app/build.gradle.kts
  if [ -f "$gradle" ]; then
    if ! grep -q 'salesup.keystore' "$gradle"; then
      sed -i '0,/^android {$/s//android {\n    signingConfigs {\n        getByName("debug") {\n            storeFile = file("..\/..\/tool\/signing\/salesup.keystore")\n            storePassword = "android"\n            keyAlias = "androiddebugkey"\n            keyPassword = "android"\n        }\n    }/' "$gradle"
    fi
    grep -q 'salesup.keystore' "$gradle" || { echo "Could not set signing key"; cat "$gradle"; exit 1; }
    grep -q 'signingConfig = signingConfigs.getByName("debug")' "$gradle" \
      || { echo "Release build is not signed with the SalesUp key"; grep -n signingConfig "$gradle"; exit 1; }
  elif [ -f android/app/build.gradle ]; then
    gradle=android/app/build.gradle
    if ! grep -q 'salesup.keystore' "$gradle"; then
      sed -i "0,/^android {\$/s//android {\n    signingConfigs {\n        debug {\n            storeFile file('..\/..\/tool\/signing\/salesup.keystore')\n            storePassword 'android'\n            keyAlias 'androiddebugkey'\n            keyPassword 'android'\n        }\n    }/" "$gradle"
    fi
    grep -q 'salesup.keystore' "$gradle" || { echo "Could not set signing key"; exit 1; }
  fi
}

# 0.8.0: app lock (local_auth). The fingerprint / face prompt needs a
# FragmentActivity, and on Android 8 an AppCompat theme for its dialog, so:
# MainActivity extends FlutterFragmentActivity, the launch and normal themes
# use AppCompat parents (same look: no title bar), and appcompat is added.
# Idempotent.
patch_local_auth() {
  local act
  act="$(find android/app/src/main -name MainActivity.kt | head -1)"
  [ -n "$act" ] || { echo "MainActivity.kt missing"; exit 1; }
  sed -i -E 's/\bFlutterActivity\b/FlutterFragmentActivity/g' "$act"
  grep -q 'FlutterFragmentActivity()' "$act" || { echo "Could not switch to FlutterFragmentActivity"; cat "$act"; exit 1; }
  local res=android/app/src/main/res
  for f in "$res/values/styles.xml" "$res/values-night/styles.xml"; do
    [ -f "$f" ] || continue
    sed -i -E 's#parent="@android:style/Theme\.Light\.NoTitleBar"#parent="Theme.AppCompat.Light.NoActionBar"#g; s#parent="@android:style/Theme\.Black\.NoTitleBar"#parent="Theme.AppCompat.NoActionBar"#g' "$f"
    if grep -q 'parent="@android:style/' "$f"; then
      echo "Unexpected theme parent in $f"; grep -n parent "$f"; exit 1
    fi
  done
  local gradle=android/app/build.gradle.kts
  if [ -f "$gradle" ]; then
    grep -q 'androidx.appcompat:appcompat' "$gradle" \
      || printf '\ndependencies {\n    implementation("androidx.appcompat:appcompat:1.7.1")\n}\n' >> "$gradle"
  elif [ -f android/app/build.gradle ]; then
    gradle=android/app/build.gradle
    grep -q 'androidx.appcompat:appcompat' "$gradle" \
      || printf "\ndependencies {\n    implementation 'androidx.appcompat:appcompat:1.7.1'\n}\n" >> "$gradle"
  fi
  grep -q 'androidx.appcompat:appcompat' "$gradle" || { echo "appcompat missing"; exit 1; }
}

if [ -f android/app/build.gradle.kts ] || [ -f android/app/build.gradle ]; then
  echo "android/ already present"
  patch_manifest
  patch_notifications
  patch_signing
  patch_local_auth
  exit 0
fi

tmp="$(mktemp -d)"
flutter create --platforms=android --org com.salesup --project-name salesup \
  --android-language kotlin "$tmp/salesup" >/dev/null
cp -r "$tmp/salesup/android" android
rm -rf "$tmp"

gradle=android/app/build.gradle.kts
[ -f "$gradle" ] || gradle=android/app/build.gradle

# Package id / namespace
grep -rl 'com.salesup.salesup' android | xargs sed -i 's/com\.salesup\.salesup/com.salesup.app/g'
src_dir="$(dirname "$(find android/app/src/main -name MainActivity.kt)")"
dst_dir=android/app/src/main/kotlin/com/salesup/app
if [ "$src_dir" != "$dst_dir" ]; then
  mkdir -p "$dst_dir"
  mv "$src_dir/MainActivity.kt" "$dst_dir/MainActivity.kt"
  rmdir -p "$src_dir" 2>/dev/null || true
fi

# minSdk 26 (Android 8.0)
sed -i -E 's/minSdk(Version)? *=? *flutter\.minSdkVersion/minSdk = 26/' "$gradle"
grep -q 'minSdk = 26' "$gradle" || { echo "Could not set minSdk"; cat "$gradle"; exit 1; }

# Launcher label: English + Arabic
manifest=android/app/src/main/AndroidManifest.xml
sed -i -E 's/android:label="[^"]*"/android:label="@string\/app_name"/' "$manifest"
mkdir -p android/app/src/main/res/values android/app/src/main/res/values-ar
cat > android/app/src/main/res/values/strings.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">SalesUp</string>
</resources>
EOF
cat > android/app/src/main/res/values-ar/strings.xml <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">سيلز أب</string>
</resources>
EOF

# SalesUp launcher icon: adaptive icon (Android 8+), brand green background,
# follow-up loop mark as a vector foreground; also used as the Android 13
# themed (monochrome) icon.
res=android/app/src/main/res
mkdir -p "$res/drawable" "$res/mipmap-anydpi-v26" "$res/values"
cat > "$res/values/ic_launcher_background.xml" <<'EOF2'
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#0B6E4F</color>
</resources>
EOF2
cat > "$res/drawable/ic_launcher_foreground.xml" <<'EOF2'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:translateX="26"
        android:translateY="26"
        android:scaleX="0.4667"
        android:scaleY="0.4667">
        <path
            android:pathData="M96,38 A44,44 0 1,0 100,72"
            android:strokeColor="#FFFFFF"
            android:strokeWidth="12"
            android:strokeLineCap="round"
            android:strokeLineJoin="round" />
        <path
            android:pathData="M84,30 L98,36 L96,20"
            android:strokeColor="#FFFFFF"
            android:strokeWidth="12"
            android:strokeLineCap="round"
            android:strokeLineJoin="round" />
        <path
            android:pathData="M60,82 L60,42 M44,56 L60,40 L76,56"
            android:strokeColor="#E8A317"
            android:strokeWidth="12"
            android:strokeLineCap="round"
            android:strokeLineJoin="round" />
    </group>
</vector>
EOF2
for name in ic_launcher ic_launcher_round; do
cat > "$res/mipmap-anydpi-v26/$name.xml" <<'EOF2'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_foreground" />
</adaptive-icon>
EOF2
done

if grep -rq 'com.salesup.salesup' android; then
  echo "Package rename incomplete"; exit 1
fi
patch_manifest
patch_notifications
patch_signing
patch_local_auth
echo "android/ created for com.salesup.app"
