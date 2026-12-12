#!/usr/bin/env bash
# Creates the android/ folder from the current Flutter template if it is
# missing, then applies SalesUp's settings (package id, minSdk 26, label).
# Once android/ is committed this script does nothing.
set -euo pipefail

if [ -f android/app/build.gradle.kts ] || [ -f android/app/build.gradle ]; then
  echo "android/ already present"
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

if grep -rq 'com.salesup.salesup' android; then
  echo "Package rename incomplete"; exit 1
fi
echo "android/ created for com.salesup.app"
