#!/usr/bin/env bash
set -euo pipefail

repo_root=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
tmp_dir=$(mktemp -d "${TMPDIR:-/tmp}/publish-prune-test.XXXXXX")
mkdir "$tmp_dir/bin"
trap 'rm -f -- "$tmp_dir/bin/docker" "$tmp_dir/bin/gh" "$tmp_dir/records.json" "$tmp_dir/deleted"; rmdir -- "$tmp_dir/bin" "$tmp_dir"' EXIT

cat > "$tmp_dir/bin/docker" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail

if [[ "$1" == buildx && "$2" == imagetools && "$3" == inspect ]]; then
	case "$4" in
		--format)
			case "$6" in
				*:latest) printf '%s\n' 'sha256:1111111111111111111111111111111111111111111111111111111111111111' ;;
				*:previous) printf '%s\n' 'sha256:2222222222222222222222222222222222222222222222222222222222222222' ;;
				*) exit 1 ;;
			esac
			;;
		--raw)
			printf '%s\n' '{"schemaVersion":2,"config":{"digest":"sha256:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"},"layers":[]}'
			;;
		*) exit 1 ;;
	esac
	else
		printf 'unexpected docker arguments: %s\n' "$*" >&2
	exit 1
fi
STUB
chmod +x "$tmp_dir/bin/docker"

cat > "$tmp_dir/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail

if [[ "$1" == api && "$2" == --paginate && "$3" == --slurp ]]; then
	cat "$GH_TEST_RECORDS"
elif [[ "$1" == api && "$2" == --method && "$3" == DELETE ]]; then
	printf '%s\n' "${@: -1}" >> "$GH_TEST_DELETED"
else
	printf 'unexpected gh arguments: %s\n' "$*" >&2
	exit 1
fi
STUB
chmod +x "$tmp_dir/bin/gh"

cat > "$tmp_dir/records.json" <<'JSON'
[[
  {"id":1,"name":"sha256:1111111111111111111111111111111111111111111111111111111111111111","metadata":{"container":{"tags":["latest"]}}},
  {"id":2,"name":"sha256:2222222222222222222222222222222222222222222222222222222222222222","metadata":{"container":{"tags":["previous"]}}},
  {"id":3,"name":"sha256:3333333333333333333333333333333333333333333333333333333333333333","metadata":{"container":{"tags":["backlog-2.1.0-qualified-6381bff"]}}},
  {"id":4,"name":"sha256:4444444444444444444444444444444444444444444444444444444444444444","metadata":{"container":{"tags":["backlog-1.57.4-rollback-0e230619c973"]}}},
  {"id":5,"name":"sha256:5555555555555555555555555555555555555555555555555555555555555555","metadata":{"container":{"tags":["backlog-2.0.0-candidate-deadbee"]}}},
  {"id":6,"name":"sha256:6666666666666666666666666666666666666666666666666666666666666666","metadata":{"container":{"tags":[]}}}
]]
JSON

export PATH="$tmp_dir/bin:$PATH"
export GH_TEST_RECORDS="$tmp_dir/records.json"
export GH_TEST_DELETED="$tmp_dir/deleted"
export GITHUB_REPOSITORY_OWNER=nsenica

bash "$repo_root/scripts/publish-image.sh" prune \
	ghcr.io/nsenica/agents-image \
	sha256:1111111111111111111111111111111111111111111111111111111111111111 \
	sha256:2222222222222222222222222222222222222222222222222222222222222222

expected=$(printf 'users/nsenica/packages/container/agents-image/versions/5\nusers/nsenica/packages/container/agents-image/versions/6')
actual=$(cat "$GH_TEST_DELETED")
if [[ "$actual" != "$expected" ]]; then
	printf 'expected only unretained versions 5 and 6 to be deleted; got:\n%s\n' "$actual" >&2
	exit 1
fi

echo 'Publication retention checks passed.'
