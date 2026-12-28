#!/usr/bin/env bash
# Copyright 2026 nsenica. Licensed under Apache-2.0; see ../LICENSE.
# Downstream additions by nsenica, 2026-12-14: install Ubuntu development tooling.
set -euo pipefail

export DEBIAN_FRONTEND=noninteractive
export GOPATH=/go
export PLAYWRIGHT_BROWSERS_PATH=/ms-playwright
export PATH="/usr/local/go/bin:/opt/python/bin:/user/.local/bin:${PATH}"

tmp_dir=$(mktemp -d)
trap 'rm -rf "$tmp_dir"' EXIT

apt-get update
apt-get install -y --no-install-recommends \
	libnss3 \
	libnspr4 \
	libatk1.0-0t64 \
	libatk-bridge2.0-0t64 \
	libdrm2 \
	libxkbcommon0 \
	libxcomposite1 \
	libxdamage1 \
	libxfixes3 \
	libxrandr2 \
	libgbm1 \
	libasound2t64 \
	libcups2t64 \
	libpango-1.0-0 \
	libcairo2 \
	libglib2.0-0t64 \
	fontconfig \
	fonts-liberation
apt-get clean
rm -rf /var/lib/apt/lists/*

GO_RELEASES=$(curl -fsSL 'https://go.dev/dl/?mode=json')
GO_VERSION=$(jq -er '[.[] | select(.stable == true)][0].version' <<<"$GO_RELEASES")
GO_ARCHIVE="${GO_VERSION}.linux-amd64.tar.gz"
GO_SHA=$(jq -er --arg version "$GO_VERSION" --arg file "$GO_ARCHIVE" \
	'[.[] | select(.version == $version) | .files[] | select(.filename == $file)][0].sha256 | select(test("^[0-9a-f]{64}$"))' \
	<<<"$GO_RELEASES")
curl -fsSL "https://go.dev/dl/${GO_ARCHIVE}" -o "$tmp_dir/$GO_ARCHIVE"
printf '%s  %s\n' "$GO_SHA" "$tmp_dir/$GO_ARCHIVE" | sha256sum --check --status
tar -xzf "$tmp_dir/$GO_ARCHIVE" -C /usr/local
mkdir -p /go

PYTHON_RELEASE=$(curl -fsSL 'https://api.github.com/repos/astral-sh/python-build-standalone/releases/latest')
PYTHON_TAG=$(jq -er '.tag_name' <<<"$PYTHON_RELEASE")
PYTHON_ASSET=$(jq -r '.assets[].name | select(test("^cpython-[0-9]+\\.[0-9]+\\.[0-9]+\\+[0-9]+-x86_64-unknown-linux-gnu-install_only_stripped\\.tar\\.gz$"))' \
	<<<"$PYTHON_RELEASE" | sort -V | tail -1)
test -n "$PYTHON_ASSET"
bash /tmp/download-github-release-asset.sh astral-sh/python-build-standalone \
	"$PYTHON_ASSET" "$tmp_dir/$PYTHON_ASSET" "$PYTHON_TAG" >/dev/null
mkdir -p /opt/python
tar -xzf "$tmp_dir/$PYTHON_ASSET" -C /opt/python --strip-components=1
mkdir -p /usr/share/licenses/third-party/python-build-standalone
curl -fsSL "https://raw.githubusercontent.com/astral-sh/python-build-standalone/${PYTHON_TAG}/LICENSE" \
	-o /usr/share/licenses/third-party/python-build-standalone/LICENSE
curl -fsSL "https://raw.githubusercontent.com/astral-sh/python-build-standalone/${PYTHON_TAG}/LICENSE.cpython.txt" \
	-o /usr/share/licenses/third-party/python-build-standalone/LICENSE.cpython.txt

UV_TAG=$(bash /tmp/download-github-release-asset.sh astral-sh/uv \
	uv-x86_64-unknown-linux-gnu.tar.gz "$tmp_dir/uv.tar.gz")
tar -xzf "$tmp_dir/uv.tar.gz" --strip-components=1 -C /usr/local/bin uv-x86_64-unknown-linux-gnu/uv
RUFF_TAG=$(bash /tmp/download-github-release-asset.sh astral-sh/ruff \
	ruff-x86_64-unknown-linux-gnu.tar.gz "$tmp_dir/ruff.tar.gz")
tar -xzf "$tmp_dir/ruff.tar.gz" --strip-components=1 -C /usr/local/bin ruff-x86_64-unknown-linux-gnu/ruff
chmod +x /usr/local/bin/uv /usr/local/bin/ruff
mkdir -p /usr/share/licenses/uv /usr/share/licenses/ruff
curl -fsSL "https://raw.githubusercontent.com/astral-sh/uv/${UV_TAG}/LICENSE-APACHE" \
	-o /usr/share/licenses/uv/LICENSE-APACHE
curl -fsSL "https://raw.githubusercontent.com/astral-sh/uv/${UV_TAG}/LICENSE-MIT" \
	-o /usr/share/licenses/uv/LICENSE-MIT
curl -fsSL "https://raw.githubusercontent.com/astral-sh/ruff/${RUFF_TAG}/LICENSE" \
	-o /usr/share/licenses/ruff/LICENSE

# Install the official Backlog.md CLI using its compatible 2.x release range.
npm install -g 'backlog.md@^2.1.1' playwright
backlog_version=$(backlog --version)
if [[ ! "$backlog_version" =~ ^2\.([0-9]+)\.([0-9]+)$ ]]; then
	echo "Backlog.md version $backlog_version is outside the supported range >=2.1.1 <3.0.0" >&2
	exit 1
fi
backlog_minor=$((10#${BASH_REMATCH[1]}))
backlog_patch=$((10#${BASH_REMATCH[2]}))
if ((backlog_minor < 1 || (backlog_minor == 1 && backlog_patch < 1))); then
	echo "Backlog.md version $backlog_version is outside the supported range >=2.1.1 <3.0.0" >&2
	exit 1
fi
echo "Installed compatible Backlog.md $backlog_version"
mkdir -p /usr/share/licenses/third-party/backlog
install -m 0644 "$(npm root -g)/backlog.md/LICENSE" /usr/share/licenses/third-party/backlog/LICENSE

npm cache clean --force
playwright install --only-shell chromium
find /ms-playwright -mindepth 1 -maxdepth 1 -type d -name 'ffmpeg-*' -exec rm -rf {} +
find /ms-playwright -iname '*widevine*' -prune -exec rm -rf {} +
chmod -R a+rX /ms-playwright

CODEX_VERSION=$(node -p "require('/usr/local/lib/node_modules/@openai/codex/package.json').version")
mkdir -p /usr/share/licenses/third-party/{openai-codex,chromium}
curl -fsSL "https://raw.githubusercontent.com/openai/codex/rust-v${CODEX_VERSION}/LICENSE" \
	-o /usr/share/licenses/third-party/openai-codex/LICENSE
chromium_license=$(find /ms-playwright -name 'LICENSE.headless_shell' -print -quit)
test -n "$chromium_license"
cp "$chromium_license" /usr/share/licenses/third-party/chromium/LICENSE
