# dwmc

dwmc is a lightweight dwm desktop on Debian Bookworm with TigerVNC, browsers, and a pinned development toolchain. It targets Apple Silicon and the native container framework there, giving you a full remote coding environment reachable from any VNC client.

## Quick start

CI-published images are available from GHCR at `ghcr.io/malikbenkirane/dwmc`; use the per-image `latest` tags (`core`, `golang`) for a ready-made desktop:

```sh
container image pull ghcr.io/malikbenkirane/dwmc:golang-latest
container run --rm -d --name dwmc --memory 8G --cpus 8 --shm-size 2g \
  ghcr.io/malikbenkirane/dwmc:golang-latest
container ls  # read the container IP from here; connect any VNC client to it on port 5900
```

Images are arm64 Linux (Debian Bookworm); local builds with the Apple container framework produce equivalent images. `dwmc:tools` and `dwmc:bookworm` are internal build stages, you normally only pull `core` or `golang`.

## Architecture

Four images built in sequence:

| Image | Dockerfile | Description |
|-------|-----------|-------------|
| `dwmc:tools` | `tools/Dockerfile` | Pre-built binaries (crush, jj, helix, ripgrep, gh) downloaded as tarballs, plus Git compiled from source in a `rust:1-bookworm` builder stage |
| `dwmc:bookworm` | `Dockerfile` | Base desktop: TigerVNC, dwm (patched for kitty), kitty, Chromium, Firefox |
| `dwmc:core` | `core/Dockerfile` | Full dev environment: fonts, gcloud CLI, SSH, Helix, ripgrep, gh, Git, and tools from `dwmc:tools` |
| `dwmc:golang` | `golang/Dockerfile` | Go 1.27, gopls, golangci-lint, dlv layered on `dwmc:core` via three parallel builder stages |

## Building

```sh
./build.sh
```

This builds all four images in order. The `CONTAINER_RUNTIME` environment variable defaults to `container` and can be overridden:

```sh
CONTAINER_RUNTIME=docker ./build.sh
```

### Continuous integration

GitHub Actions builds and publishes the images on push: merges to `pre` publish `:sha-<short>` and rolling `:pre` tags, merges to `main` publish `:latest` and `:main-<short>` tags. Images are hosted as a single GitHub Packages repository (`ghcr.io/malikbenkirane/dwmc`) with per-image tags (`tools-*`, `bookworm-*`, `core-*`, `golang-*`). Pull requests touching the Dockerfiles, patch files, or `build.sh` get a cache-only build check that publishes nothing.

CI runs on GitHub-hosted `ubuntu-24.04-arm` runners with Docker. Apple's container framework is not available in hosted CI; it remains a local-only path for building and running the images. If you prefer building with `container` on your Mac, run `./build.sh` locally; the resulting images are equivalent to the CI builds since both use the same Dockerfiles on arm64.

To make published images public (they are private by package default until you change it), set visibility in the package settings on GitHub after the first successful push.

### Customizing tool versions

The tools image downloads pre-built binaries at pinned versions. Override them with `--build-arg` when building the tools image directly:

| Build arg | Default | Tool |
|-----------|---------|------|
| `GIT_VERSION` | `2.55.0` | Git (compiled from source in `rust:1-bookworm` builder stage) |
| `CRUSH_VERSION` | `0.90.0` | Crush |
| `JJ_VERSION` | `0.44.0` | Jujutsu (jj) |
| `HELIX_VERSION` | `25.07.1` | Helix editor |
| `RIPGREP_VERSION` | `15.2.0` | ripgrep |
| `GH_VERSION` | `2.98.0` | GitHub CLI |

`build.sh` rebuilds all four images in sequence, so build the tools image first with your overrides, then run the full script (cached layers will be reused):

```sh
container build --build-arg CRUSH_VERSION=0.92.0 -t dwmc:tools ./tools
./build.sh
```

## Contributing

Development happens on the `pre` branch; `main` is the release line.

- **Fix work and feature work land on `pre`.** Every push to `pre` triggers CI to build and publish all four images with immutable `tools-sha-<short>`-style tags plus rolling `tools-pre`-style tags, so you can pull the result of any specific commit from GHCR immediately.
- **Promote to `main` to release.** Each push to `main` publishes `:latest` plus `:main-<short>` rolling tags; these builds always run fresh in CI and are what the Quick start consumes.
- **PRs get a build gate.** Pull requests touching the Dockerfiles, `dwm.diff`, `core/st.diff`, `entrypoint.sh`, or `build.sh` run a cache-only build of all four images (nothing is published), so breakage is caught before merge.
- **Track details and acceptance criteria in `docs/issues/<n>.md`.** Issues are maintained as versioned markdown in this repo; issue 9 documents the pipeline design.

## Running

```sh
container run -d dwmc:core
```

The container is accessible on the host subnet. Find its IP with `container ls`, then connect to port 5900 with any VNC client. Set `VNC_PASSWORD` for authenticated access:

```sh
container run -d -e VNC_PASSWORD=secret dwmc:core
```

### Common use

A typical workflow: mount your project, host configs, SSH keys, and a shared clipboard directory into the container, run it detached with resource limits, then connect via VNC:

```sh
container run --rm -d \
  -v ~/.config/gcloud:/home/agent/.config/gcloud \
  -v ~/.config/crush/:/home/agent/.config/crush \
  -v ~/.agents:/home/agent/.agents \
  -v ~/.config/helix/:/home/agent/.config/helix \
  -v ~/.config/jj/:/home/agent/.config/jj \
  -v ~/.ssh:/home/agent/.ssh \
  -v ~/d/clip:/clip \
  -v "${PROJECT_PATH}:/home/agent/${PROJECT_NAME}" --name "${PROJECT_NAME}" \
  --memory 8G --cpus 8 --shm-size 2g \
  dwmc:golang
```

Connect to the container's VNC port (e.g. with TigerVNC) and you get a full desktop with access to your host gcloud credentials, SSH keys, Crush, Helix, and jj configuration, working on your project. The `--rm` flag removes the container on stop; `--shm-size 2g` gives Chromium and Firefox adequate shared memory (the default 64MB causes crashes and rendering glitches in containers); the `/clip` mount provides a shared clipboard between host and container.

### Display resolution and DPI

The framebuffer geometry and DPI are configurable via env vars, with defaults tuned for Retina-class displays:

| Variable | Default | Description |
|----------|---------|-------------|
| `GEOMETRY` | `1920x1080` | `WxH` passed to `vncserver -geometry` |
| `DEPTH` | `24` | Pixel depth in bits, passed to `vncserver -depth` |
| `DPI` | `100` | DPI passed to `vncserver -dpi` (affects font and UI scaling) |

Override at run time:

```sh
container run -e GEOMETRY=1280x720 -e DPI=96 dwmc:core
```

## Environment variables

The core image defines several additional environment variables beyond display settings:

| Variable | Default | Description |
|----------|---------|-------------|
| `VNC_PASSWORD` | *(empty)* | VNC authentication password. When empty, VNC runs with `SecurityTypes None` (no authentication). |
| `LITELLM_HOST` | `192.168.65.1` | IP address injected into `/etc/hosts` alongside `LITELLM_HOSTNAME` at container startup. |
| `LITELLM_HOSTNAME` | `litellm.test` | Hostname mapped to `LITELLM_HOST` in `/etc/hosts` at container startup. Override both to point at your own LLM proxy. |
| `EDITOR` | `hx` | Default editor for tools that respect `$EDITOR` (e.g., git, crush). |
| `SHELL` | `/usr/bin/bash` | Default shell for the agent user. |
| `DISPLAY` | `:0` | X11 display identifier. The VNC server always starts on `:0`. |

## Troubleshooting

### Build fails with "Temporary failure resolving" DNS errors

**Symptom:** `apt-get update` fails during a non-cached build layer with:

```
Temporary failure resolving 'deb.debian.org'
E: Package 'gnupg' has no installation candidate
```

Cached layers resolve fine because they are not re-executed. Only new (non-cached) layers that need network access fail.

**Cause:** The macOS Container framework's build environment (`container build`) does not inherit DNS from the host by default. The default resolver (`192.168.65.1`) may not be reachable from the build sandbox.

**Fix:** Configure DNS servers in the container runtime config:

```sh
mkdir -p ~/.config/container
cat > ~/.config/container/config.toml << 'EOF'
[dns]
servers = ["8.8.8.8", "8.8.4.4"]
EOF
```

Then restart the container runtime for the change to take effect:

```sh
container system stop
container system start
```

Note: `/etc/resolv.conf` is read-only inside build layers, so DNS cannot be overridden from within a `RUN` step.

## Terraform: run the desktop on a GCP VM

The desktop can run on a single GCP instance instead of (or next to) a local
`container run`. The Terraform module in `terraform/` provisions one VM that
boots the COS image and pulls the `core` image from GHCR, plus a persistent
data disk mounted at `/home` that survives `terraform destroy`.

```sh
cd terraform
cp terraform.tfvars.example terraform.tfvars   # then edit: project/region/zone
terraform init && terraform apply

# connect a VNC client through IAP (no public IP on the VM):
gcloud compute ssh dwmc --tunnel-through-iap -- -L 5900:localhost:5900
# then point your VNC client at localhost:5900
```

The data disk has `prevent_destroy` set: `terraform destroy` fails until the
guard is lifted in `terraform/main.tf` (`lifecycle { prevent_destroy = true }`
on `google_compute_disk.home`); lifting it and running `terraform destroy`
again is the deliberate tear-down step.
