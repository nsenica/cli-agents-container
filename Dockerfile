# syntax=docker/dockerfile:1

ARG UBUNTU_IMAGE=ubuntu:rolling

FROM ${UBUNTU_IMAGE} AS builder

ARG TARGETARCH
ARG CACHEBUST

RUN echo "Build cache key: ${CACHEBUST}"

ENV DEBIAN_FRONTEND=noninteractive \
    NODE_ENV=production

RUN test "$TARGETARCH" = amd64 && \
    apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
        g++ \
        jq \
        make \
        python3 \
        unzip \
        xz-utils && \
    rm -rf /var/lib/apt/lists/*

COPY scripts/download-github-release-asset.sh /tmp/download-github-release-asset.sh

# Install the current Node.js 24 LTS release and verify it against the official checksums.
RUN NODE_VERSION=$(curl -fsSL https://nodejs.org/dist/index.json | \
        jq -er '[.[] | select((.version | startswith("v24.")) and (.lts != false))][0].version') && \
    NODE_ARCHIVE="node-${NODE_VERSION}-linux-x64.tar.xz" && \
    curl -fsSL "https://nodejs.org/dist/${NODE_VERSION}/SHASUMS256.txt" -o /tmp/node-shasums && \
    curl -fsSL "https://nodejs.org/dist/${NODE_VERSION}/${NODE_ARCHIVE}" -o "/tmp/${NODE_ARCHIVE}" && \
    NODE_CHECKSUM_LINE=$(awk -v file="$NODE_ARCHIVE" \
        '$2 == file { print; count++ } END { if (count != 1) exit 1 }' /tmp/node-shasums) && \
    (cd /tmp && printf '%s\n' "$NODE_CHECKSUM_LINE" | sha256sum --check --status) && \
    tar -xJ -C /usr/local --strip-components=1 -f "/tmp/${NODE_ARCHIVE}" && \
    rm -f /tmp/node-shasums "/tmp/${NODE_ARCHIVE}" && \
    node --version && npm --version

# Install ast-grep (sg) from GitHub releases.
RUN ASG_TAG=$(bash /tmp/download-github-release-asset.sh ast-grep/ast-grep \
        app-x86_64-unknown-linux-gnu.zip /tmp/ast-grep.zip) && \
    unzip -o /tmp/ast-grep.zip sg ast-grep -d /usr/local/bin && \
    rm /tmp/ast-grep.zip && \
    chmod +x /usr/local/bin/sg /usr/local/bin/ast-grep && \
    mkdir -p /usr/share/licenses/third-party/ast-grep && \
    curl -fsSL "https://raw.githubusercontent.com/ast-grep/ast-grep/${ASG_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/ast-grep/LICENSE

# Install yq from GitHub releases.
RUN YQ_TAG=$(bash /tmp/download-github-release-asset.sh mikefarah/yq \
        yq_linux_amd64 /usr/local/bin/yq) && \
    chmod +x /usr/local/bin/yq && \
    mkdir -p /usr/share/licenses/third-party/yq && \
    curl -fsSL "https://raw.githubusercontent.com/mikefarah/yq/${YQ_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/yq/LICENSE

# Install glab from GitLab releases and verify the official checksums file.
RUN GLAB_RELEASE=$(curl -fsSL "https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases?per_page=1") && \
    GLAB_TAG=$(printf '%s' "$GLAB_RELEASE" | jq -er '.[0].tag_name') && \
    GLAB_VERSION=${GLAB_TAG#v} && \
    GLAB_ASSET="glab_${GLAB_VERSION}_linux_amd64.tar.gz" && \
    GLAB_URL=$(printf '%s' "$GLAB_RELEASE" | jq -er --arg name "$GLAB_ASSET" \
        '.[0].assets.links[] | select(.name == $name) | .url') && \
    GLAB_CHECKSUMS_URL=$(printf '%s' "$GLAB_RELEASE" | jq -er \
        '.[0].assets.links[] | select(.name == "checksums.txt") | .url') && \
    curl -fsSL "$GLAB_URL" -o "/tmp/${GLAB_ASSET}" && \
    curl -fsSL "$GLAB_CHECKSUMS_URL" -o /tmp/glab-checksums.txt && \
    GLAB_CHECKSUM_LINE=$(awk -v file="$GLAB_ASSET" \
        '$2 == file { print; count++ } END { if (count != 1) exit 1 }' /tmp/glab-checksums.txt) && \
    (cd /tmp && printf '%s\n' "$GLAB_CHECKSUM_LINE" | sha256sum --check --status) && \
    tar -xzf "/tmp/${GLAB_ASSET}" -C /usr/local/bin --strip-components=1 bin/glab && \
    rm -f "/tmp/${GLAB_ASSET}" /tmp/glab-checksums.txt && \
    chmod +x /usr/local/bin/glab && \
    mkdir -p /usr/share/licenses/third-party/glab && \
    curl -fsSL "https://gitlab.com/gitlab-org/cli/-/raw/${GLAB_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/glab/LICENSE

# Install kubectl from the official release and checksum sidecar.
RUN KUBECTL_VERSION=$(curl -fsSL https://dl.k8s.io/release/stable.txt) && \
    KUBECTL_URL="https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl" && \
    curl -fsSL "$KUBECTL_URL" -o /usr/local/bin/kubectl && \
    KUBECTL_SHA=$(curl -fsSL "${KUBECTL_URL}.sha256") && \
    printf '%s\n' "$KUBECTL_SHA" | grep -Eq '^[0-9a-f]{64}$' && \
    printf '%s  %s\n' "$KUBECTL_SHA" /usr/local/bin/kubectl | sha256sum --check --status && \
    chmod +x /usr/local/bin/kubectl && \
    mkdir -p /usr/share/licenses/third-party/kubectl && \
    curl -fsSL "https://raw.githubusercontent.com/kubernetes/kubernetes/${KUBECTL_VERSION}/LICENSE" \
        -o /usr/share/licenses/third-party/kubectl/LICENSE

# Install stern from GitHub releases.
RUN STERN_TAG=$(curl -fsSL https://api.github.com/repos/stern/stern/releases/latest | \
        jq -er '.tag_name') && \
    STERN_VERSION=${STERN_TAG#v} && \
    STERN_ASSET="stern_${STERN_VERSION}_linux_amd64.tar.gz" && \
    bash /tmp/download-github-release-asset.sh stern/stern \
        "$STERN_ASSET" /tmp/stern.tar.gz "$STERN_TAG" >/dev/null && \
    tar -xzf /tmp/stern.tar.gz -C /usr/local/bin stern && \
    rm /tmp/stern.tar.gz && \
    chmod +x /usr/local/bin/stern && \
    mkdir -p /usr/share/licenses/third-party/stern && \
    curl -fsSL "https://raw.githubusercontent.com/stern/stern/${STERN_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/stern/LICENSE

# Install npm-based AI tools globally.
# Allow only the reviewed native builds at their inspected versions; fail on new scripts.
RUN npm install -g --allow-scripts=@github/keytar@7.10.6,node-pty@1.0.0 --strict-allow-scripts \
        @openai/codex \
        @google/gemini-cli \
        @github/copilot && \
    npm cache clean --force

# Install the current stable Claude Code release after verifying its signed manifest.
RUN CLAUDE_VERSION=$(curl -fsSL https://downloads.claude.ai/claude-code-releases/stable) && \
    printf '%s\n' "$CLAUDE_VERSION" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' && \
    GNUPGHOME=$(mktemp -d) && export GNUPGHOME && \
    chmod 700 "$GNUPGHOME" && \
    curl -fsSL https://downloads.claude.ai/keys/claude-code.asc -o /tmp/claude-code.asc && \
    gpg --batch --import /tmp/claude-code.asc && \
    CLAUDE_FINGERPRINT=$(gpg --batch --with-colons --fingerprint security@anthropic.com | \
        awk -F: '$1 == "fpr" { print $10; exit }') && \
    test "$CLAUDE_FINGERPRINT" = 31DDDE24DDFAB679F42D7BD2BAA929FF1A7ECACE && \
    curl -fsSL "https://downloads.claude.ai/claude-code-releases/${CLAUDE_VERSION}/manifest.json" \
        -o /tmp/claude-manifest.json && \
    curl -fsSL "https://downloads.claude.ai/claude-code-releases/${CLAUDE_VERSION}/manifest.json.sig" \
        -o /tmp/claude-manifest.json.sig && \
    if ! gpg --batch --status-fd=1 --verify /tmp/claude-manifest.json.sig \
        /tmp/claude-manifest.json > /tmp/claude-signature.status 2>/tmp/claude-signature.log; then \
        cat /tmp/claude-signature.log >&2; exit 1; \
    fi && \
    cat /tmp/claude-signature.log && \
    awk -v fingerprint="$CLAUDE_FINGERPRINT" \
        '$1 == "[GNUPG:]" && $2 == "VALIDSIG" && ($3 == fingerprint || $NF == fingerprint) { valid = 1 } END { exit !valid }' \
        /tmp/claude-signature.status && \
    cp /tmp/claude-manifest.json /tmp/claude-manifest-tampered.json && \
    printf '\n' >> /tmp/claude-manifest-tampered.json && \
    if gpg --batch --verify /tmp/claude-manifest.json.sig /tmp/claude-manifest-tampered.json >/dev/null 2>&1; then \
        echo "Tampered Claude manifest unexpectedly verified" >&2; exit 1; \
    fi && \
    echo "Pinned Claude signer accepted; tampered manifest rejected" && \
    CLAUDE_SHA=$(jq -er '.platforms["linux-x64"].checksum | select(test("^[0-9a-f]{64}$"))' \
        /tmp/claude-manifest.json) && \
    curl -fsSL "https://downloads.claude.ai/claude-code-releases/${CLAUDE_VERSION}/linux-x64/claude" \
        -o /tmp/claude-code && \
    printf '%s  %s\n' "$CLAUDE_SHA" /tmp/claude-code | sha256sum --check --status && \
    chmod +x /tmp/claude-code && \
    (cd /tmp && ./claude-code install "$CLAUDE_VERSION") && \
    CLAUDE_BINARY=$(readlink -f /root/.local/bin/claude) && \
    printf '%s  %s\n' "$CLAUDE_SHA" "$CLAUDE_BINARY" | sha256sum --check --status && \
    cp "$CLAUDE_BINARY" /usr/local/bin/claude && \
    chmod +x /usr/local/bin/claude && \
    rm -rf "$GNUPGHOME" /tmp/claude-code.asc /tmp/claude-manifest.json \
        /tmp/claude-manifest.json.sig /tmp/claude-manifest-tampered.json \
        /tmp/claude-signature.status /tmp/claude-signature.log /tmp/claude-code

# Install OpenCode from GitHub releases.
RUN OPENCODE_TAG=$(curl -fsSL "https://api.github.com/repos/anomalyco/opencode/releases?per_page=100" | \
        jq -er '[.[] | select(.draft == false and .prerelease == false) | \
            .tag_name as $tag | \
            select($tag | strings | test("^v[0-9]+\\.[0-9]+\\.[0-9]+$")) | \
            {tag: $tag, version: ($tag[1:] | split(".") | map(tonumber))}] | \
            if length == 0 then error("no stable OpenCode CLI version tags found") \
            else sort_by(.version) | last | .tag end') && \
    bash /tmp/download-github-release-asset.sh anomalyco/opencode \
        opencode-linux-x64.tar.gz /tmp/opencode.tar.gz "$OPENCODE_TAG" >/dev/null && \
    tar -xz -C /usr/local/bin -f /tmp/opencode.tar.gz && \
    rm /tmp/opencode.tar.gz && \
    chmod +x /usr/local/bin/opencode && \
    mkdir -p /usr/share/licenses/third-party/opencode && \
    curl -fsSL "https://raw.githubusercontent.com/anomalyco/opencode/${OPENCODE_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/opencode/LICENSE

# Install paco from GitHub releases.
RUN PACO_TAG=$(curl -fsSL https://api.github.com/repos/pipelines-as-code/paco-cli/releases/latest | \
        jq -er '.tag_name') && \
    PACO_VERSION=${PACO_TAG#v} && \
    PACO_ASSET="paco_${PACO_VERSION}_linux_amd64.tar.gz" && \
    bash /tmp/download-github-release-asset.sh pipelines-as-code/paco-cli \
        "$PACO_ASSET" /tmp/paco.tar.gz "$PACO_TAG" >/dev/null && \
    tar -xz -C /usr/local/bin -f /tmp/paco.tar.gz paco && \
    rm /tmp/paco.tar.gz && \
    chmod +x /usr/local/bin/paco && \
    mkdir -p /usr/share/licenses/third-party/paco && \
    curl -fsSL "https://raw.githubusercontent.com/pipelines-as-code/paco-cli/${PACO_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/paco/LICENSE

FROM ${UBUNTU_IMAGE}

ARG CACHEBUST

RUN echo "Build cache key: ${CACHEBUST}"

ENV DEBIAN_FRONTEND=noninteractive \
    NODE_ENV=production \
    GOPATH=/go \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    PATH="/usr/local/go/bin:/opt/python/bin:/user/.local/bin:${PATH}"

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        gnupg \
        git \
        libsecret-1-0 \
        xz-utils && \
    rm -rf /var/lib/apt/lists/*

RUN apt-get update && \
    apt-get install -y --no-install-recommends \
        ripgrep \
        fd-find \
        make \
        jq \
        shellcheck && \
    ln -sf /usr/bin/fdfind /usr/local/bin/fd && \
    rm -rf /var/lib/apt/lists/*

# Install GitHub CLI using its official keyring and published SHA-256 checksum.
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        -o /tmp/githubcli-archive-keyring.gpg && \
    printf '%s  %s\n' \
        6084d5d7bd8e288441e0e94fc6275570895da18e6751f70f057485dc2d1a811b \
        /tmp/githubcli-archive-keyring.gpg | sha256sum --check --status && \
    install -m 0644 /tmp/githubcli-archive-keyring.gpg /usr/share/keyrings/githubcli-archive-keyring.gpg && \
    rm /tmp/githubcli-archive-keyring.gpg && \
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        > /etc/apt/sources.list.d/github-cli.list && \
    apt-get update && \
    apt-get install -y --no-install-recommends gh && \
    rm -rf /var/lib/apt/lists/*

# Copy the verified AI CLIs and notices from the builder.
COPY --from=builder /usr/local/bin /usr/local/bin
COPY --from=builder /usr/local/include/node /usr/local/include/node
COPY --from=builder /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=builder /usr/local/LICENSE /usr/local/LICENSE
COPY --from=builder /usr/share/licenses/third-party /usr/share/licenses/third-party

COPY scripts/download-github-release-asset.sh /tmp/download-github-release-asset.sh
COPY scripts/install-addons.sh /tmp/install-addons.sh
RUN bash /tmp/install-addons.sh && \
    rm -f /tmp/install-addons.sh /tmp/download-github-release-asset.sh

COPY LICENSE NOTICE /usr/share/licenses/cli-agents-container/
COPY licenses/anthropic-claude-code/LICENSE /usr/share/licenses/anthropic-claude-code/LICENSE

RUN install -D -m 0644 /usr/local/lib/node_modules/@github/copilot/LICENSE.md \
        /usr/share/licenses/github-copilot-cli/LICENSE.md

RUN (userdel -r ubuntu 2>/dev/null || true) && \
    groupadd -g 1000 aiuser && \
    useradd -m -u 1000 -g 1000 -d /user -s /bin/bash aiuser && \
    chown -R aiuser:aiuser /user /go

USER aiuser
WORKDIR /user

LABEL org.opencontainers.image.source="https://github.com/nsenica/cli-agents-container"
LABEL org.opencontainers.image.description="Ubuntu AMD64 development image with AI coding assistants, Go and Python tooling, and Playwright Chromium"
LABEL org.opencontainers.image.licenses="Apache-2.0"

CMD ["/bin/bash"]
