#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
app_bundle="$repo_root/build/DragonCodexBoot.app"

"$repo_root/scripts/build-macos.sh"
"$app_bundle/Contents/MacOS/DragonCodexBootMac" --self-test
plutil -lint "$app_bundle/Contents/Info.plist"
codesign --verify --deep --strict "$app_bundle"
cmp "$repo_root/media/startup.mp4" "$app_bundle/Contents/Resources/media/startup.mp4"
cmp "$repo_root/media/MEDIA_NOTICE.md" "$app_bundle/Contents/Resources/MEDIA_NOTICE.md"
resources="$app_bundle/Contents/Resources/StartupScreen"
diff -r -x voice "$repo_root/macos/Sources/DragonCodexBootMac/StartupScreen" "$resources"
full_sequence=voice
for clip in "$repo_root"/.local/startup-voice/line-{1..6}.mp3; do
  if [[ -f "$clip" ]]; then
    cmp "$clip" "$resources/voice/${clip##*/}"
  else
    full_sequence=run
  fi
done
file "$app_bundle/Contents/MacOS/DragonCodexBootMac"

if [[ "${1:-}" = --webview ]]; then
  test_dir="$(mktemp -d)"
  swiftc -parse-as-library -module-cache-path "$repo_root/build/macos/module-cache" \
    -framework AppKit -framework WebKit \
    "$repo_root/macos/Sources/DragonCodexBootMac/StartupWebView.swift" \
    "$repo_root/tests/macos-webview/SmokeTest.swift" -o "$test_dir/webview-smoke"
  escape_scenario=escape
  if [[ "$full_sequence" = voice ]]; then escape_scenario=voice-escape; fi
  for scenario in "$full_sequence" skip "$escape_scenario"; do
    "$test_dir/webview-smoke" "$resources" "$scenario"
  done
  mkdir -p "$test_dir/incomplete"
  cp "$resources/index.html" "$resources/bridge.js" "$test_dir/incomplete/"
  "$test_dir/webview-smoke" "$test_dir/incomplete" fail
fi
