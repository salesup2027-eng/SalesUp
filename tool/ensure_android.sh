#!/usr/bin/env bash
# Creates the android/ folder from the current Flutter template if it is
# missing, then applies SalesUp's settings (package id, minSdk 26, label).
# Once android/ is committed this script does nothing.
set -euo pipefail

# Brand fonts (no-op when assets/fonts/ is already filled).
bash "$(dirname "$0")/fetch_fonts.sh"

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
echo "android/ created for com.salesup.app"
