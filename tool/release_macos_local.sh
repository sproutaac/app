#!/usr/bin/env bash
# release_macos_local.sh vX.Y.Z [--dry-run]
#
# The fallback for when the release workflow's macOS job sits queued with no
# GitHub runner: builds the release on this Mac the same way the workflow
# does, from a clean checkout of the pushed tag (never this working copy),
# with the pinned Flutter version, tests first, then publishes the GitHub
# release with the CHANGELOG notes and both zips (or attaches them, if the
# release already exists).
#
#   FLUTTER=~/development/bin/flutter tool/release_macos_local.sh v0.3.0
#
# Cancel the stuck macOS run first (Actions → Release → Cancel), so it can't
# publish a second time later. --dry-run builds and zips but publishes
# nothing. The workflow's Linux job (release branch, milestone) runs on the
# tag push either way.
set -euo pipefail

TAG=${1:?usage: tool/release_macos_local.sh vX.Y.Z [--dry-run]}
DRY_RUN=${2:-}
FLUTTER=${FLUTTER:-flutter}
ROOT=$(git rev-parse --show-toplevel)
cd "$ROOT"

die() { echo "error: $*" >&2; exit 1; }

# Same Flutter as the workflow, CI and local development
pinned=$(sed -n "s/.*flutter-version: *'\([^']*\)'.*/\1/p" .github/workflows/release.yml | head -1)
have=$("$FLUTTER" --version --machine | python3 -c 'import json,sys; print(json.load(sys.stdin)["frameworkVersion"])')
[ "$have" = "$pinned" ] || die "Flutter $have here, but releases use $pinned (set FLUTTER=...)"
DART="$(dirname "$(command -v "$FLUTTER")")/dart"

gh auth status >/dev/null 2>&1 || die "gh isn't signed in (gh auth login)"

# The tag must be pushed: the release is built from what's on GitHub
git ls-remote --exit-code --tags origin "refs/tags/$TAG" >/dev/null \
  || die "$TAG isn't on GitHub yet (git push origin $TAG)"
git fetch -q origin "refs/tags/$TAG:refs/tags/$TAG" --force

# A macOS run still waiting could publish the release a second time
if [ "$DRY_RUN" != "--dry-run" ]; then
  waiting=$(gh run list --workflow release.yml --branch "$TAG" --json databaseId,status \
    --jq '[.[] | select(.status != "completed")] | map(.databaseId) | join(" ")')
  [ -z "$waiting" ] || die "release run $waiting for $TAG hasn't finished; cancel it first (gh run cancel $waiting)"
fi

# A clean copy of the tag, so nothing uncommitted here ends up in the app
WORK=$(mktemp -d)
cleanup() { cd "$ROOT"; git worktree remove --force "$WORK" 2>/dev/null || rm -rf "$WORK"; }
trap cleanup EXIT
git worktree add -q --detach "$WORK" "$TAG"
cd "$WORK"

v=$(sed -n 's/^version: *\([^+]*\).*/\1/p' pubspec.yaml)
[ "$TAG" = "v$v" ] || die "tag $TAG doesn't match pubspec version v$v"

"$ROOT/tool/release_notes.sh" "$TAG"
echo "Title: $(cat release-title.txt)"

"$FLUTTER" pub get
"$DART" run build_runner build
"$FLUTTER" test
"$FLUTTER" build macos --release

# ditto keeps the app bundle's symlinks and permissions, which zip doesn't
ditto -c -k --sequesterRsrc --keepParent \
  "build/macos/Build/Products/Release/Sprout AAC.app" "SproutAAC-$TAG-macos.zip"
cp "SproutAAC-$TAG-macos.zip" SproutAAC-macos.zip

if [ "$DRY_RUN" = "--dry-run" ]; then
  mkdir -p "$ROOT/build"
  cp "SproutAAC-$TAG-macos.zip" "$ROOT/build/"
  echo "Dry run: built $ROOT/build/SproutAAC-$TAG-macos.zip; nothing published."
  exit 0
fi

if gh release view "$TAG" >/dev/null 2>&1; then
  gh release upload "$TAG" "SproutAAC-$TAG-macos.zip" SproutAAC-macos.zip --clobber
else
  gh release create "$TAG" "SproutAAC-$TAG-macos.zip" SproutAAC-macos.zip \
    --title "$(cat release-title.txt)" --notes-file release-notes.md --verify-tag
fi
gh release view "$TAG" --json url --jq .url
