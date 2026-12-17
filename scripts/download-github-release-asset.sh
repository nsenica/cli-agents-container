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

asset_count=$(jq -er --arg asset "$asset" \
  '[.assets[]? | select(.name == $asset)] | length' <<<"$release")
if [[ "$asset_count" -eq 0 ]]; then
  echo "Release asset '$asset' not found in $repo@$tag" >&2
  exit 1
elif [[ "$asset_count" -gt 1 ]]; then
  echo "Multiple release assets named '$asset' found in $repo@$tag" >&2
  exit 1
fi

asset_json=$(jq -c --arg asset "$asset" \
  '[.assets[] | select(.name == $asset)][0]' <<<"$release")
if ! jq -e 'has("digest") and .digest != null' <<<"$asset_json" >/dev/null; then
  echo "SHA-256 checksum missing for release asset $repo@$tag/$asset" >&2
  exit 1
fi
if ! digest=$(jq -er '.digest | select(type == "string" and test("^sha256:[0-9a-f]{64}$")) | .[7:]' \
    <<<"$asset_json"); then
  echo "SHA-256 checksum invalid for release asset $repo@$tag/$asset (expected sha256:<64 lowercase hex characters>)" >&2
  exit 1
fi

curl -fsSL "https://github.com/$repo/releases/download/$tag/$asset" -o "$destination"
if ! printf '%s  %s\n' "$digest" "$destination" | sha256sum --check --status; then
  echo "SHA-256 verification failed for $repo/$tag/$asset" >&2
  exit 1
fi

printf '%s\n' "$tag"
