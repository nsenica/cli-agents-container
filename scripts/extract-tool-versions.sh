#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Extract versions from the tested image with networking disabled.
set -euo pipefail

image=${1:?Usage: extract-tool-versions.sh IMAGE}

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

node_version=$(probe node node --version)
codex_version=$(probe codex codex --version)
claude_version=$(probe claude claude --version)
gemini_version=$(probe gemini gemini --version)
opencode_version=$(probe opencode opencode --version)
copilot_version=$(probe copilot copilot --version)
paco_version=$(probe paco paco version)
sg_version=$(probe sg ast-grep --version)
yq_version=$(probe yq yq --version)
gh_version=$(probe gh gh --version)
glab_version=$(probe glab glab --version)
kubectl_version=$(probe kubectl kubectl version --client)
stern_version=$(probe stern stern --version)
rg_version=$(probe rg rg --version)
fd_version=$(probe fd fd --version)
jq_version=$(probe jq jq --version)
shellcheck_version=$(probe shellcheck shellcheck --version)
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
	--arg node "$node_version" \
	--arg codex "$codex_version" \
	--arg claude "$claude_version" \
	--arg gemini "$gemini_version" \
	--arg opencode "$opencode_version" \
	--arg copilot "$copilot_version" \
	--arg paco "$paco_version" \
	--arg sg "$sg_version" \
	--arg yq "$yq_version" \
	--arg gh "$gh_version" \
	--arg glab "$glab_version" \
	--arg kubectl "$kubectl_version" \
	--arg stern "$stern_version" \
	--arg rg "$rg_version" \
	--arg fd "$fd_version" \
	--arg jq "$jq_version" \
	--arg shellcheck "$shellcheck_version" \
	--arg go "$go_version" \
	--arg python "$python_version" \
	--arg uv "$uv_version" \
	--arg ruff "$ruff_version" \
	--arg backlog "$backlog_version" \
	--arg playwright "$playwright_version" \
	--arg chromium "$chromium_version" \
	'{node:$node,codex:$codex,claude:$claude,gemini:$gemini,opencode:$opencode,copilot:$copilot,paco:$paco,sg:$sg,yq:$yq,gh:$gh,glab:$glab,kubectl:$kubectl,stern:$stern,rg:$rg,fd:$fd,jq:$jq,shellcheck:$shellcheck,go:$go,python:$python,uv:$uv,ruff:$ruff,backlog:$backlog,playwright:$playwright,chromium:$chromium}'
EOF
