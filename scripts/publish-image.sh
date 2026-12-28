#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Downstream additions by nsenica, 2026-12-14: retain verified image versions and rollback references.
set -euo pipefail

mode=${1:?Usage: publish-image.sh compare IMAGE TESTED_IMAGE CANDIDATE_VERSIONS PREVIOUS_VERSIONS, publish IMAGE TESTED_IMAGE, or prune IMAGE LATEST PREVIOUS}
image=${2:?Registry image is required}
owner=${GITHUB_REPOSITORY_OWNER:?GITHUB_REPOSITORY_OWNER is required}
[[ "$image" == "ghcr.io/$owner/agents-image" ]] || { echo "Unexpected package: $image" >&2; exit 1; }
digest_pattern='^sha256:[0-9a-f]{64}$'
retained_tag_pattern='^backlog-[0-9]+\.[0-9]+\.[0-9]+-(qualified|rollback)-[0-9a-f]{7,40}$'

resolve_tag() {
  local tag=$1 digest
  digest=$(docker buildx imagetools inspect --format '{{.Manifest.Digest}}' "$image:$tag") || return 1
  [[ "$digest" =~ $digest_pattern ]] || return 1
  printf '%s\n' "$digest"
}

manifest_json() { docker buildx imagetools inspect --raw "$image@$1"; }

image_config() {
  manifest_json "$1" | jq -er '
    if (.manifests | type) == "array" then ""
    else .config.digest | select(type == "string" and test("^sha256:[0-9a-f]{64}$")) end'
}

image_label() {
  local target=$1 key=$2 value
  value=$(docker image inspect --format "{{ index .Config.Labels \"$key\" }}" "$target" 2>/dev/null) || return 1
  [[ "$value" != "<no value>" ]] || value=
  printf '%s' "$value"
}

installed_packages() {
  docker run --rm --platform linux/amd64 --network none "$1" \
    dpkg-query -W -f='${db:Status-Abbrev} ${binary:Package}=${Version}\n' |
    LC_ALL=C sort | sha256sum | cut -d' ' -f1
}

compare() {
  local tested=$1 candidate_versions=$2 previous_versions=$3
  local changed=false current previous current_packages previous_packages
  local -a reasons=()

  if jq -e 'type == "object" and ((has("updated") | not) or (.updated | type == "string")) and ((del(.updated) | length) > 0) and (del(.updated) | all(.[]; type == "string" and length > 0))' \
    "$candidate_versions" >/dev/null 2>&1 && \
    jq -e 'type == "object" and ((has("updated") | not) or (.updated | type == "string")) and ((del(.updated) | length) > 0) and (del(.updated) | all(.[]; type == "string" and length > 0))' \
    "$previous_versions" >/dev/null 2>&1; then
    if ! cmp -s \
      <(jq -S -c 'del(.updated)' "$candidate_versions") \
      <(jq -S -c 'del(.updated)' "$previous_versions"); then
      changed=true
      reasons+=("installed tool versions")
    fi
  else
    changed=true
    reasons+=("tool version data unavailable")
  fi

  for key in org.opencontainers.image.base.digest io.github.nsenica.image-inputs; do
    if ! current=$(image_label "$tested" "$key") || ! previous=$(image_label "$image:latest" "$key"); then
      changed=true
      [[ "$key" == *base.digest ]] && reasons+=("Ubuntu base image identity unavailable") || reasons+=("image input identity unavailable")
    elif [[ -z "$current" || -z "$previous" || "$current" != "$previous" ]]; then
      changed=true
      [[ "$key" == *base.digest ]] && reasons+=("Ubuntu base image") || reasons+=("image-producing inputs")
    fi
  done

  if ! current_packages=$(installed_packages "$tested" 2>/dev/null); then
    changed=true
    reasons+=("tested system package versions unavailable")
  elif ! previous_packages=$(installed_packages "$image:latest" 2>/dev/null); then
    changed=true
    reasons+=("published system package versions unavailable")
  elif [[ "$current_packages" != "$previous_packages" ]]; then
    changed=true
    reasons+=("installed system package versions")
  fi

  if [[ "$changed" == true ]]; then
    printf 'Changes detected: %s\n' "${reasons[*]}"
  else
    echo "No changes detected"
  fi

  if [[ -n "${GITHUB_OUTPUT:-}" ]]; then
    printf 'changed=%s\n' "$changed" >> "$GITHUB_OUTPUT"
  else
    printf 'changed=%s\n' "$changed"
  fi
}

verify_tags() {
  local latest=$1 previous=$2
  if [[ ! "$latest" =~ $digest_pattern || ! "$previous" =~ $digest_pattern || "$latest" == "$previous" ||
    "$(resolve_tag latest)" != "$latest" || "$(resolve_tag previous)" != "$previous" ]]; then
    echo "Could not verify two distinct retained image tags." >&2
    return 1
  fi
}

publish() {
  local tested=$1 tested_id latest previous old_config push_output
  latest=$(resolve_tag latest) || { echo "Could not resolve existing latest." >&2; return 1; }
  old_config=$(image_config "$latest")
  tested_id=$(docker image inspect --format '{{.Id}}' "$tested")
  [[ "$tested_id" =~ $digest_pattern ]] || return 1

  # Docker image stores can report either the manifest or the config as the image ID.
  if [[ "$tested_id" == "$latest" || "$tested_id" == "$old_config" ]]; then
    if ! previous=$(resolve_tag previous) || [[ "$previous" == "$latest" ]]; then
      echo "Latest already matches the tested image. There is no verified distinct previous image to retain."
      return 0
    fi
  else
    previous=$latest
    docker buildx imagetools create --prefer-index=false --tag "$image:previous" "$image@$previous"
    [[ "$(resolve_tag previous)" == "$previous" ]] || { echo "Previous tag verification failed." >&2; return 1; }
    docker tag "$tested" "$image:latest"
    if ! push_output=$(docker push "$image:latest" 2>&1); then
      printf '%s\n' "$push_output" >&2
      return 1
    fi
    printf '%s\n' "$push_output"
    latest=$(sed -nE 's/^latest: digest: (sha256:[0-9a-f]{64}) size: [0-9]+$/\1/p' <<<"$push_output")
    [[ "$latest" =~ $digest_pattern && ( "$latest" == "$tested_id" || "$(image_config "$latest")" == "$tested_id" ) ]] || {
      echo "Published image does not match the tested image ID." >&2
      return 1
    }
  fi

  verify_tags "$latest" "$previous"
  printf 'latest=%s\nprevious=%s\n' "$latest" "$previous" >> "$GITHUB_OUTPUT"
  printf 'Verified latest=%s and previous=%s\n' "$latest" "$previous"
}

declare -A protected=()
protect_manifest() {
  local digest=$1 children child
  [[ ${protected[$digest]+set} ]] && return 0
  protected[$digest]=1
  # Follow every descriptor in a retained index, including attestations.
  children=$(manifest_json "$digest" | jq -r '
    if has("manifests") then
      if (.manifests | type) == "array" and (.manifests | length) > 0 then
        .manifests[].digest | if type == "string" and test("^sha256:[0-9a-f]{64}$") then . else error("invalid manifest digest") end
      else error("invalid manifest index") end
    elif (.config.digest | type) == "string" then empty
    else error("invalid image manifest") end')
  while IFS= read -r child; do
    [[ -n "$child" ]] || continue
    protect_manifest "$child"
  done <<<"$children"
}

prune() {
  local latest=$1 previous=$2 endpoint keep ids version_id attempt
  verify_tags "$latest" "$previous"
  protect_manifest "$latest"
  protect_manifest "$previous"
  keep=$(jq -nc '$ARGS.positional' --args "${!protected[@]}")
  endpoint="users/$owner/packages/container/agents-image/versions"

  # The package API can lag the registry after a tag moves.
  for attempt in {1..5}; do
    if ids=$(gh api --paginate --slurp "$endpoint?per_page=100" | jq -r \
      --arg latest "$latest" --arg previous "$previous" --arg retained_tag_pattern "$retained_tag_pattern" \
      --argjson keep "$keep" '
      add |
      if type != "array" or ([.[].id] | unique | length) != length or any(.[];
        (.id | type) != "number" or (.id <= 0 or .id != (.id | floor)) or
        (.name | type) != "string" or (.name | test("^sha256:[0-9a-f]{64}$") | not) or
        (.metadata.container.tags | type) != "array") then error("invalid package version records")
      elif any(.[]; .name == $latest and (.metadata.container.tags | index("latest"))) and
           any(.[]; .name == $previous and (.metadata.container.tags | index("previous"))) then
        .[] | .name as $digest |
        select(($keep | index($digest)) == null and
          (.metadata.container.tags | index("latest") == null and index("previous") == null) and
          all(.metadata.container.tags[]; test($retained_tag_pattern) | not)) | .id
      else error("package API does not yet show both verified tag digests") end'); then
      break
    fi
    if (( attempt == 5 )); then return 1; fi
    sleep 3
  done

  verify_tags "$latest" "$previous"
  while IFS= read -r version_id; do
    [[ -n "$version_id" ]] || continue
    if ! gh api --method DELETE "$endpoint/$version_id"; then
      echo "Could not delete package version $version_id. Deletion with GITHUB_TOKEN requires Admin under Manage Actions access." >&2
      return 1
    fi
    printf 'Deleted obsolete package version %s\n' "$version_id"
  done <<<"$ids"
  verify_tags "$latest" "$previous"
}

case "$mode" in
  compare) compare "${3:?Tested local image is required}" "${4:?Candidate versions JSON is required}" "${5:?Previous versions JSON is required}" ;;
  publish) publish "${3:?Tested local image is required}" ;;
  prune) prune "${3:?Latest digest is required}" "${4:?Previous digest is required}" ;;
  *) echo "Unknown publication mode: $mode" >&2; exit 1 ;;
esac
