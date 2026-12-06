#!/bin/bash
set -euo pipefail

repo_root=$(cd "$(dirname "$0")/.." && pwd)
cd "$repo_root"
mkdir -p dist
work_dir=$(mktemp -d "$repo_root/dist/.package.XXXXXXXX")
trap 'if [[ -d "$work_dir" ]]; then /bin/rm -rf -- "$work_dir"; fi' EXIT

xcodebuild -project OlympiadLab.xcodeproj -scheme OlympiadLab -configuration Release \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath DerivedData \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=YES build

app_path="$work_dir/OlympiadLab.app"
ditto DerivedData/Build/Products/Release/OlympiadLab.app "$app_path"
/usr/bin/python3 - "$app_path/Contents/Resources/ContestArchive/index.json" <<'PY'
import json
import sys

with open(sys.argv[1], encoding="utf-8") as index:
    if not json.load(index):
        sys.exit("No personal contest booklets were found under output.")
PY
codesign --verify --deep --strict "$app_path"
archive_name=OlympiadLab-AppleSilicon-Personal.zip
ditto -c -k --sequesterRsrc --keepParent "$app_path" "$work_dir/$archive_name"
unzip -tq "$work_dir/$archive_name"
mv -f "$work_dir/$archive_name" "dist/$archive_name"
printf 'Created %s\n' "$repo_root/dist/$archive_name"
