# syntax=docker/dockerfile:1
# Downstream additions by nsenica, 2026-12-14: Ubuntu AMD64 add-on tooling and notices.
# Multi-stage Dockerfile for AI Tools on Ubuntu (rolling)
# Packages: @openai/codex, @anthropic-ai/claude-code, @google/gemini-cli, opencode, @github/copilot
# Platform: linux/amd64, linux/arm64

ARG UBUNTU_IMAGE=ubuntu:rolling

FROM ${UBUNTU_IMAGE} AS builder

# Build arguments for multi-platform support
ARG TARGETARCH
ARG NODE_MAJOR=20

# Environment variables
ENV DEBIAN_FRONTEND=noninteractive \
    NODE_ENV=production

# Install Node.js and build dependencies
RUN apt-get update && \
    apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        git \
        wget \
        vim-tiny \
        xz-utils && \
    rm -rf /var/lib/apt/lists/*

# Install developer utility tools
RUN apt-get update && \
    apt-get install -y \
        ripgrep \
        fd-find \
        make \
        jq \
        unzip \
        shellcheck && \
    ln -sf /usr/bin/fdfind /usr/local/bin/fd && \
    rm -rf /var/lib/apt/lists/*

# Install GitHub CLI via official apt repo
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        | dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg && \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        | tee /etc/apt/sources.list.d/github-cli.list && \
    apt-get update && \
    apt-get install -y gh && \
    rm -rf /var/lib/apt/lists/*

# Install Node.js from official binary (supports both AMD64 and ARM64)
ARG TARGETARCH
RUN NODE_VERSION="20.19.1" && \
    if [ "$TARGETARCH" = "amd64" ]; then ARCH="x64"; elif [ "$TARGETARCH" = "arm64" ]; then ARCH="arm64"; fi && \
    curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${ARCH}.tar.xz" | \
    tar -xJ -C /usr/local --strip-components=1 && \
    node --version && npm --version

ARG CACHEBUST

# Install ast-grep (sg) from GitHub releases
RUN ASG_ARCH=$([ "$TARGETARCH" = "amd64" ] && echo "x86_64" || echo "aarch64") && \
    ASG_VERSION=$(curl -fsSL "https://api.github.com/repos/ast-grep/ast-grep/releases/latest" | \
        jq -r '.tag_name') && \
    echo "Installing ast-grep ${ASG_VERSION}" && \
    curl -fsSL "https://github.com/ast-grep/ast-grep/releases/download/${ASG_VERSION}/app-${ASG_ARCH}-unknown-linux-gnu.zip" \
        -o /tmp/ast-grep.zip && \
    unzip -o /tmp/ast-grep.zip sg ast-grep -d /usr/local/bin && \
    rm /tmp/ast-grep.zip && \
    chmod +x /usr/local/bin/sg /usr/local/bin/ast-grep && \
    mkdir -p /usr/share/licenses/third-party/ast-grep && \
    curl -fsSL "https://raw.githubusercontent.com/ast-grep/ast-grep/${ASG_VERSION}/LICENSE" \
        -o /usr/share/licenses/third-party/ast-grep/LICENSE

# Install yq from GitHub releases
RUN TARGETARCH_VAL=$([ "$TARGETARCH" = "amd64" ] && echo "amd64" || echo "arm64") && \
    YQ_TAG=$(curl -fsSL "https://api.github.com/repos/mikefarah/yq/releases/latest" | \
        jq -r '.tag_name') && \
    echo "Installing yq ${YQ_TAG}" && \
    curl -fsSL "https://github.com/mikefarah/yq/releases/download/${YQ_TAG}/yq_linux_${TARGETARCH_VAL}" \
        -o /usr/local/bin/yq && \
    chmod +x /usr/local/bin/yq && \
    mkdir -p /usr/share/licenses/third-party/yq && \
    curl -fsSL "https://raw.githubusercontent.com/mikefarah/yq/${YQ_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/yq/LICENSE

# Install glab (GitLab CLI) from GitLab releases
RUN TARGETARCH_VAL=$([ "$TARGETARCH" = "amd64" ] && echo "amd64" || echo "arm64") && \
    GLAB_TAG=$(curl -fsSL "https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases?per_page=1" | \
        jq -r '.[0].tag_name') && \
    GLAB_VERSION=${GLAB_TAG#v} && \
    echo "Installing glab v${GLAB_VERSION}" && \
    curl -fsSL "https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/packages/generic/glab/${GLAB_VERSION}/glab_${GLAB_VERSION}_linux_${TARGETARCH_VAL}.tar.gz" | \
    tar -xz -C /usr/local/bin --strip-components=1 bin/glab && \
    chmod +x /usr/local/bin/glab && \
    mkdir -p /usr/share/licenses/third-party/glab && \
    curl -fsSL "https://gitlab.com/gitlab-org/cli/-/raw/${GLAB_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/glab/LICENSE

# Install kubectl from official release
RUN TARGETARCH_VAL=$([ "$TARGETARCH" = "amd64" ] && echo "amd64" || echo "arm64") && \
    KUBECTL_VERSION=$(curl -fsSL "https://dl.k8s.io/release/stable.txt") && \
    echo "Installing kubectl ${KUBECTL_VERSION}" && \
    curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH_VAL}/kubectl" \
        -o /usr/local/bin/kubectl && \
    chmod +x /usr/local/bin/kubectl && \
    mkdir -p /usr/share/licenses/third-party/kubectl && \
    curl -fsSL "https://raw.githubusercontent.com/kubernetes/kubernetes/${KUBECTL_VERSION}/LICENSE" \
        -o /usr/share/licenses/third-party/kubectl/LICENSE

# Install stern (multi-pod log tailing) from GitHub releases
RUN TARGETARCH_VAL=$([ "$TARGETARCH" = "amd64" ] && echo "amd64" || echo "arm64") && \
    STERN_TAG=$(curl -fsSL "https://api.github.com/repos/stern/stern/releases/latest" | \
        jq -r '.tag_name') && \
    STERN_VERSION=${STERN_TAG#v} && \
    echo "Installing stern ${STERN_TAG}" && \
    curl -fsSL "https://github.com/stern/stern/releases/download/${STERN_TAG}/stern_${STERN_VERSION}_linux_${TARGETARCH_VAL}.tar.gz" | \
    tar -xz -C /usr/local/bin stern && \
    chmod +x /usr/local/bin/stern && \
    mkdir -p /usr/share/licenses/third-party/stern && \
    curl -fsSL "https://raw.githubusercontent.com/stern/stern/${STERN_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/stern/LICENSE

# Install npm-based AI tools globally
RUN npm install -g \
    @openai/codex \
    @google/gemini-cli \
    @github/copilot && \
    npm cache clean --force

# Install Claude Code via official install script
RUN curl -fsSL https://claude.ai/install.sh | bash && \
    cp /root/.local/bin/claude /usr/local/bin/claude && \
    chmod +x /usr/local/bin/claude && \
    claude --version

# Install OpenCode from GitHub releases (platform-specific binary, latest version)
RUN if [ "$TARGETARCH" = "amd64" ]; then \
        OPENCODE_ARCH="x64"; \
    elif [ "$TARGETARCH" = "arm64" ]; then \
        OPENCODE_ARCH="arm64"; \
    else \
        echo "Unsupported architecture: $TARGETARCH" && exit 1; \
    fi && \
    OPENCODE_TAG=$(curl -fsSL "https://api.github.com/repos/anomalyco/opencode/releases/latest" | \
        jq -r '.tag_name') && \
    echo "Installing opencode ${OPENCODE_TAG}" && \
    curl -fsSL "https://github.com/anomalyco/opencode/releases/download/${OPENCODE_TAG}/opencode-linux-${OPENCODE_ARCH}.tar.gz" | \
    tar -xz -C /usr/local/bin && \
    chmod +x /usr/local/bin/opencode && \
    mkdir -p /usr/share/licenses/third-party/opencode && \
    curl -fsSL "https://raw.githubusercontent.com/anomalyco/opencode/${OPENCODE_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/opencode/LICENSE

# Install paco (Paco AI code reviewer CLI) from GitHub releases
RUN TARGETARCH_VAL=$([ "$TARGETARCH" = "amd64" ] && echo "amd64" || echo "arm64") && \
    PACO_TAG=$(curl -fsSL "https://api.github.com/repos/pipelines-as-code/paco-cli/releases/latest" | \
        jq -r '.tag_name') && \
    PACO_VERSION=${PACO_TAG#v} && \
    echo "Installing paco ${PACO_TAG}" && \
    curl -fsSL "https://github.com/pipelines-as-code/paco-cli/releases/download/${PACO_TAG}/paco_${PACO_VERSION}_linux_${TARGETARCH_VAL}.tar.gz" | \
    tar -xz -C /usr/local/bin paco && \
    chmod +x /usr/local/bin/paco && \
    mkdir -p /usr/share/licenses/third-party/paco && \
    curl -fsSL "https://raw.githubusercontent.com/pipelines-as-code/paco-cli/${PACO_TAG}/LICENSE" \
        -o /usr/share/licenses/third-party/paco/LICENSE

# Verify installations
RUN codex --version && \
    claude --version && \
    gemini --version && \
    opencode --version && \
    paco version && \
    copilot --version && \
    sg --version && \
    yq --version && \
    gh --version && \
    glab --version && \
    kubectl version --client && \
    stern --version && \
    rg --version && \
    fd --version && \
    make --version && \
    jq --version && \
    shellcheck --version

# Final runtime stage
FROM ${UBUNTU_IMAGE}

ARG CACHEBUST

# Build arguments
ARG NODE_MAJOR=20

# Environment variables
ENV DEBIAN_FRONTEND=noninteractive \
    NODE_ENV=production \
    GOPATH=/go \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    PATH="/usr/local/go/bin:/opt/python/bin:/user/.local/bin:${PATH}"

# Install minimal runtime dependencies
RUN apt-get update && \
    apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        git \
        xz-utils && \
    rm -rf /var/lib/apt/lists/*

# Install developer utility tools
RUN apt-get update && \
    apt-get install -y \
        ripgrep \
        fd-find \
        make \
        jq \
        shellcheck && \
    ln -sf /usr/bin/fdfind /usr/local/bin/fd && \
    rm -rf /var/lib/apt/lists/*

# Install GitHub CLI via official apt repo
RUN curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg \
        | dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg && \
    echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" \
        | tee /etc/apt/sources.list.d/github-cli.list && \
    apt-get update && \
    apt-get install -y gh && \
    rm -rf /var/lib/apt/lists/*

# Install Node.js from official binary (supports both AMD64 and ARM64)
ARG TARGETARCH
RUN NODE_VERSION="20.19.1" && \
    if [ "$TARGETARCH" = "amd64" ]; then ARCH="x64"; elif [ "$TARGETARCH" = "arm64" ]; then ARCH="arm64"; fi && \
    curl -fsSL "https://nodejs.org/dist/v${NODE_VERSION}/node-v${NODE_VERSION}-linux-${ARCH}.tar.xz" | \
    tar -xJ -C /usr/local --strip-components=1

# Copy installed tools from builder stage
COPY --from=builder /usr/local/lib/node_modules /usr/local/lib/node_modules
COPY --from=builder /usr/local/bin /usr/local/bin
COPY --from=builder /usr/share/licenses/third-party /usr/share/licenses/third-party

COPY scripts/install-addons.sh /tmp/install-addons.sh
RUN echo "Build cache key: ${CACHEBUST}" && \
    bash /tmp/install-addons.sh && \
    rm /tmp/install-addons.sh

COPY LICENSE NOTICE /usr/share/licenses/cli-agents-container/
COPY licenses/anthropic-claude-code/LICENSE /usr/share/licenses/anthropic-claude-code/LICENSE

RUN install -D -m 0644 /usr/local/lib/node_modules/@github/copilot/LICENSE.md \
        /usr/share/licenses/github-copilot-cli/LICENSE.md

# Remove ubuntu user if it exists from base image, then create aiuser with UID/GID 1000
RUN (userdel -r ubuntu 2>/dev/null || true) && \
    groupadd -g 1000 aiuser && \
    useradd -m -u 1000 -g 1000 -d /user -s /bin/bash aiuser && \
    chown -R aiuser:aiuser /user /go

# Set default user
USER aiuser
WORKDIR /user

# Add labels for GitHub Container Registry
LABEL org.opencontainers.image.source="https://github.com/nsenica/cli-agents-container"
LABEL org.opencontainers.image.description="Ubuntu AMD64 development image with AI coding assistants, Go and Python tooling, and Playwright Chromium"
LABEL org.opencontainers.image.licenses="Apache-2.0"

# Default command
CMD ["/bin/bash"]
