# Repository Guide

This repository builds one Ubuntu AMD64 development image with AI coding
assistants, development utilities, Go, Python, uv, Ruff, Backlog.md and
Playwright with its matching headless Chromium.

## Build and smoke test

```bash
make ubuntu
make smoke
```

`Dockerfile` installs the AI CLIs and base utilities. `scripts/install-addons.sh`
installs the additional development and browser tooling. The daily GitHub Actions
workflow builds and tests the local image, extracts versions from that tested
image, compares it with the published image, and only publishes meaningful
changes to the private GHCR package.

The image runs as `aiuser` (UID/GID 1000) with `/user` as its home directory.
`tests/smoke.sh` exercises the installed commands, licenses, Python tooling,
Backlog.md and offline headless Chromium rendering.
