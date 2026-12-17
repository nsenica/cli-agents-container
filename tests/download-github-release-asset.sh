#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
set -euo pipefail

fail() {
  echo "Release download test failed: $*" >&2
  exit 1
}

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
helper="$repo_root/scripts/download-github-release-asset.sh"
work=$(mktemp -d)
cleanup() {
  rm -f "$work"/bin/curl "$work"/*.json "$work"/download "$work"/error
  rmdir "$work/bin" "$work" 2>/dev/null || true
}
trap cleanup EXIT
mkdir "$work/bin"

cat > "$work/bin/curl" <<'CURL'
#!/usr/bin/env bash
set -euo pipefail
destination=
url=
while (($#)); do
  case "$1" in
    -o) destination=$2; shift 2 ;;
    -*) shift ;;
    *) url=$1; shift ;;
  esac
done
case "$url" in
  https://api.github.com/repos/test/repo/releases/tags/*)
    requested_tag=${url##*/tags/}
    fixture_tag=$(jq -r '.tag_name' "$RELEASE_FIXTURE")
    [[ "$requested_tag" == "$fixture_tag" ]] || {
      echo "Requested $requested_tag but fixture contains $fixture_tag" >&2
      exit 2
    }
    cat "$RELEASE_FIXTURE"
    ;;
  https://github.com/test/repo/releases/download/*) printf '%s' "$DOWNLOAD_BODY" > "$destination" ;;
  *) echo "Unexpected URL: $url" >&2; exit 2 ;;
esac
CURL
chmod +x "$work/bin/curl"

payload='verified release asset'
checksum=$(printf '%s' "$payload" | sha256sum | cut -d' ' -f1)
run_download() {
  local fixture=$1 tag=${2:-v1}
  RELEASE_FIXTURE="$1" DOWNLOAD_BODY="$payload" PATH="$work/bin:$PATH" \
    bash "$helper" test/repo required.tar.gz "$work/download" "$tag"
}
expect_error() {
  local fixture=$1 expected=$2 tag=${3:-v1} output
  if output=$(run_download "$fixture" "$tag" 2>&1); then
    fail "download unexpectedly passed; expected: $expected"
  fi
  [[ "$output" == *"$expected"* ]] || fail "expected '$expected', got: $output"
}

jq -n '{tag_name:"v1",assets:[{name:"other.tar.gz"}]}' > "$work/missing-asset.json"
expect_error "$work/missing-asset.json" "Release asset 'required.tar.gz' not found"

jq -n '{tag_name:"v1",assets:[{name:"required.tar.gz"}]}' > "$work/missing-checksum.json"
expect_error "$work/missing-checksum.json" 'SHA-256 checksum missing'

jq -n '{tag_name:"v1",assets:[{name:"required.tar.gz",digest:"sha256:bad"}]}' \
  > "$work/invalid-checksum.json"
expect_error "$work/invalid-checksum.json" 'SHA-256 checksum invalid'

jq -n --arg digest "sha256:$checksum" \
  '{tag_name:"v1",assets:[{name:"required.tar.gz",digest:$digest}]}' > "$work/valid.json"
[[ "$(run_download "$work/valid.json")" == v1 ]]
[[ "$(cat "$work/download")" == "$payload" ]]

jq -n --arg digest "sha256:$(printf '%064d' 0)" \
  '{tag_name:"v1",assets:[{name:"required.tar.gz",digest:$digest}]}' > "$work/mismatch.json"
if run_download "$work/mismatch.json" > "$work/download" 2> "$work/error"; then
  fail 'download with a mismatched SHA-256 checksum was accepted'
fi
[[ "$(cat "$work/error")" == *'SHA-256 verification failed'* ]]

jq -n '[
  {tag_name:"process-daemon-v0.6.1",draft:false,prerelease:false,assets:[{name:"opencode-pty.tar.gz"}]},
  {tag_name:"v2.9.9",draft:false,prerelease:false,assets:[{name:"opencode-linux-x64.tar.gz"}]},
  {tag_name:"v2.10.0-rc.1",draft:false,prerelease:true,assets:[{name:"opencode-linux-x64.tar.gz"}]},
  {tag_name:"v2.8.0",draft:false,prerelease:false,assets:[{name:"opencode-linux-x64.tar.gz"}]},
  {tag_name:"v2.10.0",draft:false,prerelease:false,assets:[{name:"other-asset.tar.gz"}]}
]' > "$work/releases.json"
tag=$(jq -er '
  [.[] | select(.draft == false and .prerelease == false) |
    .tag_name as $tag |
    select($tag | strings | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) |
    {tag: $tag, version: ($tag[1:] | split(".") | map(tonumber))}] |
    if length == 0 then error("no stable OpenCode CLI version tags found")
    else sort_by(.version) | last | .tag end
' "$work/releases.json")
[[ "$tag" == v2.10.0 ]] || fail "selected $tag instead of the newest stable CLI version tag"
jq -n '{tag_name:"v2.10.0",assets:[{name:"other-asset.tar.gz"}]}' > "$work/newest-missing-archive.json"
expect_error "$work/newest-missing-archive.json" \
  "Release asset 'required.tar.gz' not found" "$tag"

echo 'OpenCode version-tag selection and GitHub asset verification tests passed'
