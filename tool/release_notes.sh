#!/usr/bin/env bash
# release_notes.sh vX.Y.Z — writes release-title.txt and release-notes.md
# from that version's CHANGELOG.md section ("## vX.Y.Z — Title" up to the
# next "## v" heading), plus the download notes. Run from the repo root.
# Used by the release workflow and by tool/release_macos_local.sh, so both
# publish the same notes.
set -euo pipefail
TAG=${1:?usage: tool/release_notes.sh vX.Y.Z}

awk -v tag="## $TAG " '
  index($0, tag) == 1 { on = 1; sub(/^## /, ""); print > "release-title.txt"; next }
  on && /^## v/ { exit }
  on { print }
' CHANGELOG.md > release-notes.md
[ -s release-notes.md ] || { echo "No CHANGELOG.md section for $TAG" >&2; exit 1; }

cat >> release-notes.md <<NOTES

### Download
- **macOS:** \`SproutAAC-$TAG-macos.zip\` below. Unzip it and move **Sprout AAC** to Applications. It isn't notarized yet, so the first time, right-click it and choose **Open**.
- **iPad, iPhone and Android:** test builds come with v1.0.
NOTES
