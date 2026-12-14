#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Downstream changes by nsenica, 2026-12-14: verify the Ubuntu AMD64 image.
set -euo pipefail

fail() {
	echo "Smoke check failed: $*" >&2
	exit 1
}

[[ "$(id -un)" == aiuser ]] || fail "expected aiuser, got $(id -un)"
[[ "$(id -u)" != 0 ]] || fail "image is running as root"
[[ -w "$HOME" ]] || fail "home directory is not writable"

for license_file in \
	/usr/share/licenses/cli-agents-container/LICENSE \
	/usr/share/licenses/cli-agents-container/NOTICE \
	/usr/share/licenses/anthropic-claude-code/LICENSE \
	/usr/share/licenses/github-copilot-cli/LICENSE.md \
	/usr/share/licenses/uv/LICENSE-APACHE \
	/usr/share/licenses/uv/LICENSE-MIT \
	/usr/share/licenses/ruff/LICENSE \
	/usr/share/licenses/third-party/openai-codex/LICENSE \
	/usr/share/licenses/third-party/ast-grep/LICENSE \
	/usr/share/licenses/third-party/yq/LICENSE \
	/usr/share/licenses/third-party/glab/LICENSE \
	/usr/share/licenses/third-party/kubectl/LICENSE \
	/usr/share/licenses/third-party/stern/LICENSE \
	/usr/share/licenses/third-party/opencode/LICENSE \
	/usr/share/licenses/third-party/paco/LICENSE \
	/usr/share/licenses/third-party/chromium/LICENSE \
	/usr/share/licenses/third-party/python-build-standalone/LICENSE \
	/usr/share/licenses/third-party/python-build-standalone/LICENSE.cpython.txt; do
	[[ -s "$license_file" ]] || fail "missing license or notice: $license_file"
done

for tool in node codex claude gemini opencode copilot paco sg ast-grep yq gh glab kubectl stern rg fd jq shellcheck go python3 uv ruff backlog playwright; do
	command -v "$tool" >/dev/null || fail "$tool is not on PATH"
done

for tool in node codex claude gemini opencode copilot paco sg ast-grep yq gh glab kubectl stern rg fd jq shellcheck go python3 uv ruff backlog playwright; do
	case "$tool" in
		kubectl) output=$(kubectl version --client 2>&1) ;;
		paco) output=$(paco version 2>&1) ;;
		python3) output=$(python3 --version 2>&1) ;;
		go) output=$(go version 2>&1) ;;
		*) output=$("$tool" --version 2>&1) ;;
	esac
	[[ -n "$output" ]] || fail "$tool returned no version output"
done

python3 -c 'import sys; assert sys.implementation.name == "cpython"; print("CPython startup ok")'
uv run --offline --no-project --python "$(command -v python3)" python -c 'print("uv Python startup ok")'
printf 'print("ruff smoke")\n' | ruff check --stdin-filename smoke.py -

font=$(fc-match --format='%{family}\n' 'Liberation Sans')
[[ "$font" == *"Liberation Sans"* ]] || fail "Liberation Sans is unavailable: $font"

project_dir=$(mktemp -d)
(cd "$project_dir" && backlog init 'Container smoke test' --no-git >/dev/null)

NODE_PATH="$(npm root -g)" node - "$project_dir" <<'JS'
const fs = require('fs');
const path = require('path');
const { chromium } = require('playwright');

(async () => {
  const projectDir = process.argv[2];
  const browser = await chromium.launch({ headless: true });
  try {
    const context = await browser.newContext();
    await context.tracing.start({ screenshots: true, snapshots: true });
    const page = await context.newPage();
    await page.setContent('<main style="font-family: Liberation Sans">Offline browser smoke</main>');
    const text = await page.locator('main').textContent();
    const fontLoaded = await page.evaluate(() => document.fonts.check('16px "Liberation Sans"'));
    const screenshot = path.join(projectDir, 'screenshot.png');
    const trace = path.join(projectDir, 'trace.zip');
    await page.screenshot({ path: screenshot });
    await context.tracing.stop({ path: trace });
    if (text !== 'Offline browser smoke' || !fontLoaded) throw new Error('Chromium render/font check failed');
    if (!fs.statSync(screenshot).size || !fs.statSync(trace).size) throw new Error('Screenshot or trace is empty');
    console.log(`Chromium ${browser.version()} headless render, screenshot and trace ok`);
  } finally {
    await browser.close();
  }
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
JS

rm -rf "$project_dir"
echo "Smoke checks passed as $(id -un)"
