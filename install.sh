#!/bin/bash
# Installs the coding-agent environment on a Rocky Linux 9/10 or Ubuntu 24.04/26.04 node:
# toolchains.sh, Rust, editor and CLI tools, Claude Code, Codex, agy, Herdr and this repository's
# configuration, then checks the result. Run it as the user who works on the node, with sudo;
# rerun it after a pull to apply the repository again.
set -euo pipefail

REPO="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
# Keep equal to the @playwright/mcp argument in codex-config.toml.
PLAYWRIGHT_MCP_VERSION=0.0.88
# PATH for the installed tools, also when sudo resets it.
. "$REPO/bashrc.sh"

sudo "$REPO/toolchains.sh"
if [ -x "$HOME/.cargo/bin/rustup" ]; then
  rustup update stable
else
  curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs |
    sh -s -- -y --no-modify-path --profile minimal --default-toolchain stable
fi
# Global packages go to ~/.local, so npm install -g needs no sudo.
npm config set prefix "$HOME/.local"

. /etc/os-release
case "$(uname -m)" in
  # agg's x86_64 glibc build needs glibc 2.38, newer than Rocky Linux 9's; its musl build is static.
  x86_64) ARCH=amd64 NVIM_ARCH=x86_64 MAGICK_ARCH=x64 AGG_TARGET=x86_64-unknown-linux-musl ;;
  aarch64) ARCH=arm64 NVIM_ARCH=arm64 MAGICK_ARCH=arm64 AGG_TARGET=aarch64-unknown-linux-gnu ;;
esac
# A container cannot load AppArmor profiles or nest the Codex sandbox.
CONTAINER=
if [ -e /run/.containerenv ] || [ -e /.dockerenv ]; then CONTAINER=1; fi
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# --- Packages -------------------------------------------------------------------------------------
if [ "$ID" = rocky ]; then
  sudo dnf install -y epel-release
  sudo dnf install -y ripgrep tree diffutils bind-utils iproute iputils net-tools \
    podman skopeo bubblewrap tmux
  # Playwright installs Chromium's libraries only on Debian and Ubuntu. Weak dependencies would
  # add a desktop stack (PipeWire, Tracker, portals).
  sudo dnf install -y --setopt=install_weak_deps=False \
    alsa-lib atk at-spi2-atk at-spi2-core cairo cups-libs dbus-libs glib2 gtk3 libdrm libX11 \
    libxcb libXcomposite libXdamage libXext libXfixes libXrandr libxkbcommon mesa-libgbm nspr nss \
    pango liberation-fonts
else
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    ripgrep tree diffutils bind9-dnsutils iproute2 iputils-ping net-tools skopeo bubblewrap tmux
  # Rootless Podman needs its recommended packages (uidmap, a network helper, catatonit).
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y podman
  # Codex's sandbox needs this profile under Ubuntu 24.04's user namespace restriction; 26.04
  # ships it. https://developers.openai.com/codex/concepts/sandboxing
  if [ "$VERSION_ID" = 24.04 ] && [ -z "$CONTAINER" ]; then
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y apparmor-profiles apparmor-utils
    sudo install -m 0644 /usr/share/apparmor/extra-profiles/bwrap-userns-restrict /etc/apparmor.d/
    sudo apparmor_parser -r /etc/apparmor.d/bwrap-userns-restrict
  fi
fi

# --- Releases -------------------------------------------------------------------------------------
# GITHUB_TOKEN, when set, raises the GitHub API rate limit.
github_auth=()
if [ -n "${GITHUB_TOKEN:-}" ]; then github_auth=(-H "Authorization: Bearer $GITHUB_TOKEN"); fi
# github_asset REPO NAME_REGEX FILE: the latest release's one matching asset, checked against its digest.
github_asset() {
  local asset
  asset="$(curl -fsSL "${github_auth[@]}" "https://api.github.com/repos/$1/releases/latest" |
    jq -ce --arg re "$2" '[.assets[] | select(.name | test($re))] | if length == 1 then .[0] else error("assets matching \($re): \(length)") end')"
  curl -fsSL "$(jq -r .browser_download_url <<<"$asset")" -o "$3"
  echo "$(jq -er '.digest | select(test("^sha256:[0-9a-f]{64}$")) | ltrimstr("sha256:")' <<<"$asset")  $3" |
    sha256sum --check --quiet
}

github_asset neovim/neovim "^nvim-linux-${NVIM_ARCH}\\.tar\\.gz\$" "$tmp/nvim.tar.gz"
sudo rm -rf /opt/nvim
sudo install -d /opt/nvim
sudo tar --no-same-owner -xzf "$tmp/nvim.tar.gz" -C /opt/nvim --strip-components=1
sudo ln -sfn /opt/nvim/bin/nvim /usr/local/bin/nvim
nvim --clean --headless -c 'lua if vim.fn.has("nvim-0.13") == 0 then vim.cmd.cquit() end' -c qa

github_asset cli/cli "^gh_[0-9.]+_linux_${ARCH}\\.tar\\.gz\$" "$tmp/gh.tar.gz"
tar -xzf "$tmp/gh.tar.gz" -C "$tmp" --strip-components=1
sudo install -m 0755 "$tmp/bin/gh" /usr/local/bin/gh

glab_release="$(curl -fsSL https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases/permalink/latest)"
glab_archive="glab_$(jq -er '.tag_name | ltrimstr("v")' <<<"$glab_release")_linux_${ARCH}.tar.gz"
glab_link() { jq -er --arg name "$1" '.assets.links[] | select(.name == $name) | .direct_asset_url' <<<"$glab_release"; }
curl -fsSL "$(glab_link "$glab_archive")" -o "$tmp/$glab_archive"
curl -fsSL "$(glab_link checksums.txt)" | awk -v name="$glab_archive" '$2 == name' >"$tmp/glab.sha256"
(cd "$tmp" && test -s glab.sha256 && sha256sum --check --quiet glab.sha256)
tar -xzf "$tmp/$glab_archive" -C "$tmp" bin/glab
sudo install -m 0755 "$tmp/bin/glab" /usr/local/bin/glab

# Terminal recordings as GIFs: asciinema records, agg renders, ImageMagick 7 (`magick`) checks the
# result. Upstream's portable build is the same ImageMagick on every supported OS.
github_asset asciinema/asciinema "^asciinema-$(uname -m)-unknown-linux-gnu\$" "$tmp/asciinema"
sudo install -m 0755 "$tmp/asciinema" /usr/local/bin/asciinema
github_asset asciinema/agg "^agg-${AGG_TARGET}\$" "$tmp/agg"
sudo install -m 0755 "$tmp/agg" /usr/local/bin/agg
github_asset ImageMagick/ImageMagick \
  "^ImageMagick-[0-9.-]+-portable-Q16-HDRI-linux-${MAGICK_ARCH}\\.tar\\.xz\$" "$tmp/magick.tar.xz"
sudo rm -rf /opt/imagemagick
sudo install -d /opt/imagemagick
sudo tar --no-same-owner -xJf "$tmp/magick.tar.xz" -C /opt/imagemagick --strip-components=1
sudo ln -sfn /opt/imagemagick/bin/magick /usr/local/bin/magick

sudo install -m 0755 "$REPO/scripts/git-ndiff" /usr/local/bin/git-ndiff

# --- Language servers and formatters --------------------------------------------------------------
# A GOPATH of the caller's own must not move the binaries off PATH.
export GOBIN="$HOME/go/bin"
go install golang.org/x/tools/gopls@latest
go install github.com/mikefarah/yq/v4@latest
rustup component add rust-analyzer rust-src rustfmt
# typescript-language-server, which Claude Code's typescript-lsp plugin runs, needs the
# JavaScript tsserver of TypeScript 6.
# https://github.com/typescript-language-server/typescript-language-server#installing
# https://github.com/anthropics/claude-plugins-official/issues/4492
npm install -g pyright typescript@6 typescript-language-server
# --force replaces same-named scripts that another installer left in ~/.local/bin.
uv tool install --force black
uv tool install --force isort

# --- Agents ---------------------------------------------------------------------------------------
curl -fsSL https://claude.ai/install.sh | bash
npm install -g @openai/codex
# agy's bootstrapper exits when the binary exists.
if [ -x "$HOME/.local/bin/agy" ]; then
  agy update
else
  curl -fsSL https://antigravity.google/cli/install.sh | bash
fi
# Herdr's agy integration needs the config directory agy creates on first start.
mkdir -p "$HOME/.gemini/config"
curl -fsSL https://herdr.dev/install.sh | sh

# Chromium for the pinned Playwright MCP server's own Playwright. The server runs the full build
# headless, so the headless shell is skipped.
# https://playwright.dev/docs/browsers#chromium-new-headless-mode
playwright="$(npm view "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" dependencies.playwright)"
if ! [[ $playwright =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$ ]]; then
  echo "playwright dependency is not an exact version: '$playwright'" >&2
  exit 1
fi
with_deps=()
if [ "$ID" = ubuntu ]; then with_deps=(--with-deps); fi
npx -y "playwright@$playwright" install "${with_deps[@]}" --no-shell chromium
npx -y "playwright@$playwright" screenshot --browser=chromium --channel=chromium about:blank "$tmp/launch.png"

# --- Configuration --------------------------------------------------------------------------------
# link SRC DEST: DEST becomes a link to the repository's SRC, replacing whatever is there.
link() {
  local src="$REPO/$1" dest=$2
  # Also true when a parent directory of DEST links into the repository.
  if [ "$src" -ef "$dest" ]; then return; fi
  rm -rf -- "$dest"
  mkdir -p -- "$(dirname -- "$dest")"
  ln -s -- "$src" "$dest"
}

link operating-principles.md "$HOME/.claude/CLAUDE.md"
link operating-principles.md "$HOME/.codex/AGENTS.md"
link operating-principles.md "$HOME/.gemini/AGENTS.md"
for skill in "$REPO"/.claude/skills/*/; do
  link ".claude/skills/$(basename "$skill")" "$HOME/.claude/skills/$(basename "$skill")"
done
for skill in "$REPO"/.agents/skills/*/; do
  for dir in .claude/skills .agents/skills .gemini/config/skills; do
    link ".agents/skills/$(basename "$skill")" "$HOME/$dir/$(basename "$skill")"
  done
done
link nvim/init.lua "$HOME/.config/nvim/init.lua"
link bashrc.sh "$HOME/.bashrc.d/code-devcontainer.sh"
if ! grep -qs 'bashrc\.d' "$HOME/.bashrc"; then
  printf '\n# Added by code-devcontainer install.sh.\nfor rc in ~/.bashrc.d/*; do [ -f "$rc" ] && . "$rc"; done\nunset rc\n' >>"$HOME/.bashrc"
fi

merge() { uv run --quiet --script "$REPO/scripts/merge_config.py" "$REPO/$1" "$2"; }
merge claude-settings.json "$HOME/.claude/settings.json"
merge codex-config.toml "$HOME/.codex/config.toml"
merge agy-settings.json "$HOME/.gemini/antigravity-cli/settings.json"
merge herdr-config.toml "$HOME/.config/herdr/config.toml"

if ! grep -q 'claude-plugins-official$' <<<"$(claude plugin marketplace list)"; then
  claude plugin marketplace add anthropics/claude-plugins-official
fi
for plugin in gopls-lsp pyright-lsp typescript-lsp rust-analyzer-lsp; do
  claude plugin install "$plugin@claude-plugins-official"
done
claude mcp remove --scope user playwright >/dev/null 2>&1 || true
claude mcp add --transport stdio --scope user playwright -- \
  npx -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --headless --browser=chromium --no-sandbox --isolated
# Cache the pinned server so it also starts offline.
npx -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --version

# Herdr owns backgrounding. This key lives in ~/.claude.json, not settings.json.
jq '. + {leftArrowOpensAgents: false}' "$HOME/.claude.json" >"$tmp/claude.json"
cat "$tmp/claude.json" >"$HOME/.claude.json"

# The integrations edit the agent configuration, so they come after it.
herdr integration install claude
herdr integration install codex
herdr integration install antigravity-cli
# Herdr's skill from upstream master, independent of the binary's version.
curl -fsSL https://raw.githubusercontent.com/herdrdev/herdr/master/skills/herdr/SKILL.md -o "$tmp/herdr-SKILL.md"
test "$(head -n 1 "$tmp/herdr-SKILL.md")" = '---'
grep -q '^name: herdr$' "$tmp/herdr-SKILL.md"
for dir in .claude/skills .agents/skills .gemini/config/skills; do
  if [ -L "$HOME/$dir/herdr" ]; then rm -- "$HOME/$dir/herdr"; fi
  install -D -m 0644 "$tmp/herdr-SKILL.md" "$HOME/$dir/herdr/SKILL.md"
done

git config --global core.editor nvim

# --- Checks ---------------------------------------------------------------------------------------
claude --version
codex --version
codex --strict-config app-server </dev/null >/dev/null
codex exec --help >/dev/null
codex exec review --help >/dev/null
codex features list | grep -E '^image_generation +stable +true' >/dev/null
if [ -z "$CONTAINER" ]; then codex sandbox -- true; fi
herdr --version
herdr config check
for agent in claude codex antigravity-cli; do
  herdr integration status | grep "^$agent: current " >/dev/null
done
AGY_CLI_DISABLE_AUTO_UPDATE=true agy --version
jq -e '.toolPermission == "always-proceed" and .agentMode == "accept-edits"' \
  "$HOME/.gemini/antigravity-cli/settings.json" >/dev/null
jq -e '.hooks.SessionStart and .permissions.defaultMode == "bypassPermissions"' "$HOME/.claude/settings.json" >/dev/null
for plugin in gopls-lsp pyright-lsp typescript-lsp rust-analyzer-lsp; do
  test -d "$HOME/.claude/plugins/cache/claude-plugins-official/$plugin"
done
npx --offline -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --version
test "$(bash -ic 'alias claude' 2>/dev/null)" = "alias claude='claude --dangerously-skip-permissions'"
test "$(bash -ic 'alias agy' 2>/dev/null)" = "alias agy='agy --dangerously-skip-permissions'"
test "$(bash -ic 'alias codex' 2>/dev/null)" = "alias codex='codex --no-daemon'"
test "$(bash -ic 'echo "$EDITOR $VISUAL"' 2>/dev/null)" = 'nvim nvim'
test "$(git config --global core.editor)" = nvim
gh --version
glab --version
go version
gopls version
yq --version
cargo --version
rustc --version
rust-analyzer --version
rustfmt --version
test -f "$(rustc --print sysroot)/lib/rustlib/src/rust/library/std/src/lib.rs"
node --version
yarn --version
uv --version
watchfiles --version
"python$(sed -n 's/^PYTHON_VERSION=//p' "$REPO/toolchains.sh")" --version
black --version
isort --version
pyright --version
command -v pyright-langserver >/dev/null
typescript-language-server --version
podman --version
skopeo --version
tmux -V
asciinema --version
agg --version
magick -size 2x2 xc:red xc:blue gif:- | magick identify - >/dev/null
python3 "$REPO/scripts/check_neovim.py"
for tool in kubectl helm; do
  command -v "$tool" >/dev/null || echo "warning: $tool is not installed; the cluster's installer provides it"
done
echo "Installed. Open a new shell, or run: . ~/.bashrc"
