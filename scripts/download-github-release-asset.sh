#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Verify a GitHub release asset against GitHub's published SHA-256 digest.
set -euo pipefail

repo=${1:?Usage: download-github-release-asset.sh OWNER/REPO ASSET DESTINATION [TAG]}
asset=${2:?Release asset name is required}
destination=${3:?Download destination is required}
tag=${4:-}

if [[ -z "$tag" ]]; then
  release=$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest")
  tag=$(jq -er '.tag_name | select(type == "string" and length > 0)' <<<"$release")
else
  release=$(curl -fsSL "https://api.github.com/repos/$repo/releases/tags/$tag")
fi
digest=$(jq -er --arg asset "$asset" '
  [.assets[] | select(.name == $asset) | .digest] |
  if length == 1 and (.[0] | type == "string" and test("^sha256:[0-9a-f]{64}$")) then
    .[0][7:]
  else
    error("release asset SHA-256 digest unavailable")
  end
' <<<"$release")

curl -fsSL "https://github.com/$repo/releases/download/$tag/$asset" -o "$destination"
if ! printf '%s  %s\n' "$digest" "$destination" | sha256sum --check --status; then
  echo "SHA-256 verification failed for $repo/$tag/$asset" >&2
  exit 1
fi

printf '%s\n' "$tag"
