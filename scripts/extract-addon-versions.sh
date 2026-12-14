#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Downstream additions by nsenica, 2026-12-14: report add-on tool versions.
set -euo pipefail

image=${1:?Usage: extract-addon-versions.sh IMAGE}

docker run --rm -i --platform linux/amd64 --network none "$image" bash -s <<'EOF'
set -euo pipefail

probe() {
	local name=$1 output
	shift
	output=$("$@" 2>&1)
	[[ "$output" =~ ([0-9]+\.[0-9]+(\.[0-9]+(\.[0-9]+)?)?) ]] || {
		echo "Version probe failed for $name: $output" >&2
		exit 1
	}
	printf '%s' "${BASH_REMATCH[1]}"
}

go_version=$(probe go go version)
python_version=$(probe python python3 --version)
uv_version=$(probe uv uv --version)
ruff_version=$(probe ruff ruff --version)
backlog_version=$(probe backlog backlog --version)
playwright_version=$(probe playwright playwright --version)

chromium_version=$(NODE_PATH="$(npm root -g)" node - <<'JS'
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({headless: true});
  process.stdout.write(browser.version());
  await browser.close();
})().catch(error => { console.error(error); process.exit(1); });
JS
)
[[ "$chromium_version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || {
	echo "Version probe failed for chromium: $chromium_version" >&2
	exit 1
}

jq -n \
	--arg go "$go_version" \
	--arg python "$python_version" \
	--arg uv "$uv_version" \
	--arg ruff "$ruff_version" \
	--arg backlog "$backlog_version" \
	--arg playwright "$playwright_version" \
	--arg chromium "$chromium_version" \
	'{go:$go,python:$python,uv:$uv,ruff:$ruff,backlog:$backlog,playwright:$playwright,chromium:$chromium}'
EOF
