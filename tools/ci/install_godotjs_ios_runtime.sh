#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <godotjs-ext-quickjs-ng-ios-arm64.zip>" >&2
  exit 2
fi

archive="$1"
if [[ ! -f "$archive" ]]; then
  echo "iOS GodotJS artifact not found: $archive" >&2
  exit 1
fi

repo_root="$(cd "$(dirname "$0")/../.." && pwd)"
temp_dir="$(mktemp -d)"
trap 'rm -rf "$temp_dir"' EXIT

unzip -q "$archive" -d "$temp_dir"
framework="$(find "$temp_dir" -type d -name 'godotjs-ext.ios.template_release.xcframework' -print -quit)"
if [[ -z "$framework" || ! -f "$framework/Info.plist" ]]; then
  echo "Artifact does not contain godotjs-ext.ios.template_release.xcframework" >&2
  find "$temp_dir" -maxdepth 4 -print >&2
  exit 1
fi

destination="$repo_root/addons/godotjs-ext/bin/ios/godotjs-ext.ios.template_release.xcframework"
mkdir -p "$(dirname "$destination")"
rm -rf "$destination"
cp -R "$framework" "$destination"
echo "Installed iOS QuickJS-NG XCFramework at: $destination"
