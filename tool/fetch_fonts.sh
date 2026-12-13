#!/usr/bin/env bash
# Downloads the SalesUp brand fonts (SIL Open Font License) from the
# google/fonts repository into assets/fonts/, where pubspec.yaml expects them.
# Skips files that are already present.
set -euo pipefail

base="https://raw.githubusercontent.com/google/fonts/main/ofl"
dir=assets/fonts
mkdir -p "$dir"

fetch() { # <url> <file>
  if [ -s "$dir/$2" ]; then return; fi
  curl -fsSL --retry 4 --retry-delay 3 -o "$dir/$2" "$1"
  echo "fetched $2"
}

fetch "$base/inter/Inter%5Bopsz,wght%5D.ttf" Inter.ttf
fetch "$base/spacegrotesk/SpaceGrotesk%5Bwght%5D.ttf" SpaceGrotesk.ttf
for w in Regular Medium SemiBold Bold; do
  fetch "$base/ibmplexsansarabic/IBMPlexSansArabic-$w.ttf" "IBMPlexSansArabic-$w.ttf"
done
fetch "$base/inter/OFL.txt" OFL-Inter.txt
fetch "$base/spacegrotesk/OFL.txt" OFL-SpaceGrotesk.txt
fetch "$base/ibmplexsansarabic/OFL.txt" OFL-IBMPlexSansArabic.txt
