# AI Agents Auto-Build Docker Image
<!-- Downstream additions by nsenica, 2026-12-14: documents Ubuntu AMD64 add-on tools. -->

Automated daily builds of an Ubuntu-based Docker image with popular AI coding assistants pre-installed.

## Included Tools

- **@openai/codex** - OpenAI Codex CLI coding agent
- **@anthropic-ai/claude-code** - Anthropic Claude Code CLI
- **@google/gemini-cli** - Google Gemini CLI
- **GitHub Copilot CLI** - GitHub's Copilot command-line client
- **opencode** - OpenCode AI assistant
- **Paco** - command-line code review utility
- **Go** - Go compiler and standard toolchain
- **CPython** - latest stable Python 3 interpreter
- **uv** - Python package and project manager
- **Ruff** - Python linter and formatter
- **Backlog.md** - local-first task CLI
- **Playwright** - browser automation library with its matching Chromium build
- **GitHub CLI, GitLab CLI, kubectl, stern, yq, ast-grep, ripgrep, fd, jq, make and ShellCheck** - general development and repository utilities

## Current Versions

<!-- versions-start -->
| Tool | Version |
|------|---------|
| node | 24.24.0 |
| codex | 0.180.0 |
| claude | 2.1.352 |
| gemini | 0.74.1 |
| opencode | 2.6.7 |
| copilot | 1.0.129 |
| paco | 0.3.0 |
| sg | 0.51.4 |
| yq | 4.55.1 |
| gh | 2.108.0 |
| glab | 1.141.0 |
| kubectl | 1.38.0 |
| stern | 1.35.0 |
| rg | 15.2.0 |
| fd | 10.4.2 |
| jq | 1.8.2 |
| shellcheck | 0.11.0 |
| go | 1.27.5 |
| python | 3.15.3 |
| uv | 0.14.0 |
| ruff | 0.17.8 |
| backlog | 1.57.4 |
| playwright | 1.66.1 |
| chromium | 161.0.8219.4 |

_Last updated: 2026-12-23T08:18:09Z_
<!-- versions-end -->

## Usage

### Pull from GitHub Container Registry

```bash
docker pull ghcr.io/nsenica/agents-image:latest
```

### Run the container

```bash
docker run -it ghcr.io/nsenica/agents-image:latest
```

### Run a specific tool

```bash
# Run Codex
docker run -it ghcr.io/nsenica/agents-image:latest codex --help

# Run Gemini
docker run -it ghcr.io/nsenica/agents-image:latest gemini --help

# Run Claude
docker run -it ghcr.io/nsenica/agents-image:latest claude --help

# Run OpenCode
docker run -it ghcr.io/nsenica/agents-image:latest opencode --help
```

Playwright and its matching Chromium headless shell are installed globally.
Chromium supports headless interaction, screenshots and tracing. Backlog.md
2.x uses its CLI for task and document operations. This example initializes
a disposable project inside the container.

```bash
docker run --rm ghcr.io/nsenica/agents-image:latest playwright --version
docker run --rm ghcr.io/nsenica/agents-image:latest bash -c \
  'project=$(mktemp -d) && cd "$project" && backlog init "Disposable project" --defaults --no-git && backlog task list --json'
```

### Install additional npm packages

The image includes Node.js, so you can install additional npm packages globally:

```bash
docker run -it ghcr.io/nsenica/agents-image:latest bash
# Inside container:
npm install -g <package-name>
```

## Build Locally

```bash
make ubuntu
```

Run the offline smoke checks as the image's default non-root user:

```bash
make smoke
```

The Ubuntu Dockerfile discovers current stable releases during the build.

## Automated Builds

This image is automatically built and pushed to GitHub Container Registry:

- **Daily**: Every day at 2 AM UTC
- **Manual**: Via GitHub Actions workflow dispatch

The workflow builds one Ubuntu AMD64 image, runs offline non-root smoke checks
and extracts tool versions from that same local image before publishing it.

## Architecture Support

- `linux/amd64` (x86_64)

## Image Size Optimization

The Dockerfile uses multi-stage builds to minimize the final image size while keeping essential tools and Node.js runtime for package management.

## Base Image

Built on **Ubuntu rolling** for:

- A current package base for the daily rebuilt toolchain
- Current Ubuntu development packages and runtime dependencies

## User Configuration

The container runs as a non-root user for better security:

- **Username**: `aiuser`
- **UID/GID**: 1000:1000
- **Home directory**: `/user`

### Volume Mounting Example

```bash
# Mount your project directory with correct permissions
docker run -it -v $(pwd):/workspace ghcr.io/nsenica/agents-image:latest
```

## License and third-party software

Repository contributions are licensed under the [Apache License 2.0](./LICENSE).
Third-party packages retain their own licenses and notices alongside their
package files or under `/usr/share/licenses`. See [NOTICE](./NOTICE) for
upstream attribution and outstanding redistribution considerations.
