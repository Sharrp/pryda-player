#!/bin/bash
# Regenerate PrydaPlayer.xcodeproj from project.yml.
#
# Use this instead of calling `xcodegen generate` directly. XcodeGen cannot express the xctest
# product file type, so a bare run reverts it and breaks running tests on a device. This script
# reapplies that, then verifies signing survived — the failure mode is otherwise silent until
# someone tries to build on hardware.
set -euo pipefail

cd "$(dirname "$0")/.."

PROJECT="PrydaPlayer.xcodeproj/project.pbxproj"
TEAM="YLHBNR4ACZ"

# Icon PNGs are deliberately untracked so personal artwork stays local.
if [ ! -f "PrydaPlayer/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024@1x.png" ]; then
  python3 scripts/generate-icon.py
fi

xcodegen generate

# XcodeGen writes lastKnownFileType; Xcode needs the product type pinned explicitly.
/usr/bin/sed -i '' \
  's|/\* PrydaPlayerTests.xctest \*/ = {isa = PBXFileReference; includeInIndex = 0; lastKnownFileType = wrapper.cfbundle;|/* PrydaPlayerTests.xctest */ = {isa = PBXFileReference; explicitFileType = wrapper.cfbundle; includeInIndex = 0;|' \
  "$PROJECT"

failed=0

if ! grep -q "explicitFileType = wrapper.cfbundle" "$PROJECT"; then
  echo "error: xctest product file type was not pinned — the sed pattern no longer matches." >&2
  failed=1
fi

# App and test targets, Debug and Release: four configurations must carry the team.
team_count=$(grep -c "DEVELOPMENT_TEAM = $TEAM;" "$PROJECT" || true)
if [ "$team_count" -lt 4 ]; then
  echo "error: only $team_count build configurations have DEVELOPMENT_TEAM = $TEAM (expected 4)." >&2
  echo "       Check that settings.base.DEVELOPMENT_TEAM in project.yml is set, not empty." >&2
  failed=1
fi

if [ "$failed" -ne 0 ]; then
  exit 1
fi

echo "Generated $PROJECT (signing verified: $team_count configurations)."
