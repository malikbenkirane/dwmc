# AGENTS.md

This repo builds container images for `dwmc`, a lightweight dwm desktop on Debian Bookworm with TigerVNC, browsers, and a pinned dev toolchain. There is no application source code here — everything is Dockerfiles, patch files, and shell scripts. Changes are made by editing Dockerfiles and rebuilds.

## Essential commands

```sh
./build.sh                                  # build all four images in order
CONTAINER_RUNTIME=docker ./build.sh         # override runtime (default: `container`, Apple macOS container framework)
container build --build-arg CRUSH_VERSION=0.92.0 -t dwmc:tools ./tools  # override pinned tool versions
container run -d dwmc:core                  # run; connect a VNC client to port 5900 on the container IP
```

There is no test suite, linter, or CI config. Verification is `./build.sh` succeeding and a VNC session working.

- Images layer in strict order: `tools` → `bookworm` (root `Dockerfile`) → `core` → `golang`. Each Dockerfile builds `FROM` the previous tag, so build them in sequence; `build.sh` does this.
- Tool versions are pinned via `ARG`s in `tools/Dockerfile` (GIT, CRUSH, JJ, HELIX, RIPGREP, GH). When changing a pin, rebuild the tools image directly first, then run `./build.sh` (cached layers are reused).
- To test an edited Dockerfile without rebuilding everything, build just that stage: e.g. `container build -t dwmc:core ./core` (requires the upstream tags to exist locally).

## Repo layout

| Path | Role |
|------|------|
| `Dockerfile` (root) | `dwmc:bookworm` — base desktop: TigerVNC, dwm (patched), kitty, Chromium, Firefox, agent user with passwordless sudo |
| `tools/Dockerfile` | `dwmc:tools` — pre-built CLI binaries downloaded as tarballs; Git compiled from source into `/opt/git` |
| `core/Dockerfile` | `dwmc:core` — fonts, gcloud CLI, SSH, patched `st`, copies binaries from the tools stage |
| `golang/Dockerfile` | `dwmc:golang` — Go, gopls, golangci-lint, dlv via three parallel builder stages |
| `entrypoint.sh` | Generates `~/.vnc/xstartup` then runs `vncserver :0 -fg` (auth via `VNC_PASSWORD`, else `SecurityTypes None`) |
| `dwm.diff`, `core/st.diff` | Suckless-style patches applied at build over `git clone` of upstream dwm 6.8 / st 0.9.2 |

## Gotchas and non-obvious patterns

- **DNS in builds**: `container build` on macOS does not inherit host DNS; new non-cached `apt-get` layers fail with "Temporary failure resolving 'deb.debian.org'". Fix by writing `~/.config/container/config.toml` with `[dns] servers = ["8.8.8.8", "8.8.4.4"]` and restarting `container system`; `/etc/resolv.conf` cannot be modified inside a `RUN` build layer.
- **`--shm-size 2g` at run time** is required for Chromium/Firefox not to crash or glitch (default 64MB is too small).
- **Chromium is a wrapper script**: `/usr/local/bin/chromium` calls `/usr/bin/chromium` with `--no-sandbox --disable-gpu --disable-dev-shm-usage --disable-software-rasterizer`; headless-container sacrifices baked into the Desktop image.
- **/tmp/.X11-unix** is pre-created with mode 1777 in the bookworm image so Xvnc can run as the non-root `agent` user.
- **Sudo is passwordless** for `agent`; the core image installs another entrypoint shim (`/usr/local/bin/entrypoint.sh`) that appends `$LITELLM_HOST $LITELLM_HOSTNAME` to `/etc/hosts` before exec'ing the real `/entrypoint.sh`. Override both env vars to redirect the LLM proxy (`litellm.test` → host gateway `192.168.65.1` by default).
- **Patching upstream sources**: the pattern is `git clone <upstream>`, `git checkout <tag>`, `git apply <diff>`, `make install`. Patches in `dwm.diff`/`st.diff` are minimal `config.def.h` edits (fonts, shell, terminal launcher, scroll keybinds). To add behavior, extend the diff, not the Dockerfile.
- **Arch naming differs per tool release artifact**: GH artifacts use `amd64`, others use `x86_64`/`aarch64`; the `$TARGETARCH` case expressions in `tools/Dockerfile` handle this — copy an existing block when adding a tool rather than assuming one mapping.
- **Helix runtime is not in `/usr/local/bin`**: `hx` needs `HELIX_RUNTIME=/usr/local/lib/helix-runtime` (set in both tools and core images) or it fails to find syntaxes/themes.
- **Pinned base images with patch versions**: `debian:12.15-slim`, `rust:1-bookworm`, `golang:1.27-bookworm` — update judiciously; the git builder compiles specific versions and toolchain mismatches can break builds.

## Conventions

- **Do not use `gh` CLI in this repo.** Issues and their updates live in versioned markdown under `docs/issues/` (e.g. `docs/issues/9.md`); edit those files instead of calling `gh issue edit`/comment.

- Config in Dockerfiles is done with `printf`/`tee` heredocs writing tiny shell or conf files, never multi-file directories; keep that style.
- `DEBIAN_FRONTEND=noninteractive` and `--no-install-recommends` on every apt install, with `rm -rf /var/lib/apt/lists/*` in the same `RUN`.
- The repo is colocated in jj (Jujutsu); `jj` describe/commit as well as git work — check `jj log` rather than assuming a clean git state.
