FROM mcr.microsoft.com/devcontainers/typescript-node:26@sha256:fa6520fb01b8971e78312715c39672e7299f6abdb040e4b444b42ea0b7cd44d9

ARG TARGETARCH
ARG TZ="Asia/Seoul"

SHELL ["/bin/bash", "-o", "pipefail", "-c"]

# The base image does not set HOME in ENV, so ${HOME} would not expand below.
ENV HOME=/home/node

ENV TZ=${TZ} \
    SHELL=/bin/bash \
    DEBIAN_FRONTEND=noninteractive \
    EDITOR=nvim \
    VISUAL=nvim \
    LANG=en_US.UTF-8 \
    GOPATH=${HOME}/go \
    CARGO_HOME=${HOME}/.cargo \
    RUSTUP_HOME=${HOME}/.rustup \
    PATH=/usr/local/go/bin:${HOME}/go/bin:${HOME}/.cargo/bin:${HOME}/.local/bin:${PATH}

LABEL org.opencontainers.image.source="https://github.com/kim-tae-kyung/code-devcontainer"
LABEL org.opencontainers.image.description="Development container with Claude Code, Codex CLI and Antigravity CLI"

USER node

RUN sudo apt-get update && \
  sudo apt-get -y install --no-install-recommends \
    git gh jq ripgrep curl tini diffutils \
    iproute2 dnsutils iputils-ping net-tools \
    tree \
    python3 python3-pip python3-venv && \
  sudo apt-get clean && \
  sudo rm -rf /var/lib/apt/lists/*

# Latest stable Neovim, checked against the release asset digest. The optional
# github_token secret raises the GitHub API rate limit.
RUN --mount=type=secret,id=github_token,uid=1000 \
  case "${TARGETARCH}" in \
      amd64) NVIM_ARCH=x86_64 ;; \
      arm64) NVIM_ARCH=arm64 ;; \
      *) echo "unsupported arch: ${TARGETARCH}" >&2; exit 1 ;; \
    esac && \
  NVIM_API_HEADERS=() && \
  if [ -f /run/secrets/github_token ]; then \
    NVIM_API_HEADERS=(-H "Authorization: Bearer $(cat /run/secrets/github_token)"); \
  fi && \
  NVIM_RELEASE="$(curl -fsSL "${NVIM_API_HEADERS[@]}" https://api.github.com/repos/neovim/neovim/releases/latest)" && \
  NVIM_ASSET="$(jq -ce --arg name "nvim-linux-${NVIM_ARCH}.tar.gz" \
    '.assets[] | select(.name == $name)' <<< "${NVIM_RELEASE}")" && \
  NVIM_URL="$(jq -er '.browser_download_url' <<< "${NVIM_ASSET}")" && \
  NVIM_SHA256="$(jq -er '.digest | select(test("^sha256:[0-9a-f]{64}$")) | ltrimstr("sha256:")' <<< "${NVIM_ASSET}")" && \
  curl -fsSL "${NVIM_URL}" -o /tmp/nvim.tar.gz && \
  echo "${NVIM_SHA256}  /tmp/nvim.tar.gz" | sha256sum --check && \
  sudo install -d /opt/nvim && \
  sudo tar -xzf /tmp/nvim.tar.gz -C /opt/nvim --strip-components=1 && \
  sudo ln -s /opt/nvim/bin/nvim /usr/local/bin/nvim && \
  rm /tmp/nvim.tar.gz && \
  nvim --version && \
  nvim --clean --headless -c 'lua if vim.fn.has("nvim-0.13") == 0 then vim.cmd.cquit() end' -c qa && \
  sudo git config --system core.editor nvim

RUN GO_VERSION_STR=$(curl -sSL "https://go.dev/VERSION?m=text" | head -n 1) && \
  GO_VERSION=${GO_VERSION_STR#go} && \
  echo "Installing Go version: ${GO_VERSION}" && \
  curl -fsSL "https://go.dev/dl/go${GO_VERSION}.linux-${TARGETARCH}.tar.gz" -o /tmp/go.tar.gz && \
  sudo rm -rf /usr/local/go && \
  sudo tar -C /usr/local -xzf /tmp/go.tar.gz && \
  rm /tmp/go.tar.gz

RUN curl --proto '=https' --tlsv1.2 -fsSL https://sh.rustup.rs | \
  sh -s -- -y --no-modify-path --profile minimal --default-toolchain stable \
    -c rust-analyzer -c rust-src -c rustfmt

# Chromium for the pinned Playwright MCP server's own Playwright. The server runs
# the full build headless, so the headless shell is skipped.
# https://playwright.dev/docs/browsers#chromium-new-headless-mode
ARG PLAYWRIGHT_MCP_VERSION=0.0.87
RUN set -e; \
  PLAYWRIGHT_CORE="$(npm view "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" dependencies.playwright)"; \
  if ! echo "${PLAYWRIGHT_CORE}" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$'; then \
    echo "playwright dependency is not an exact version: '${PLAYWRIGHT_CORE}'" >&2; \
    exit 1; \
  fi; \
  echo "Installing Chromium for playwright ${PLAYWRIGHT_CORE}"; \
  npx -y "playwright@${PLAYWRIGHT_CORE}" install --with-deps --no-shell chromium; \
  npx -y "playwright@${PLAYWRIGHT_CORE}" screenshot --browser=chromium --channel=chromium about:blank /tmp/launch-check.png; \
  rm -rf /tmp/launch-check.png "${HOME}/.npm"; \
  sudo apt-get clean; \
  sudo rm -rf /var/lib/apt/lists/*

# Login shells reset PATH through /etc/profile.
RUN echo "export PATH=\"/usr/local/go/bin:${HOME}/go/bin:${HOME}/.cargo/bin:${HOME}/.local/bin:\$PATH\"" | sudo tee /etc/profile.d/golang.sh

RUN sudo install -d -o node -g node /workspace

RUN go install golang.org/x/tools/gopls@latest && \
  go install github.com/mikefarah/yq/v4@latest && \
  go clean -cache -modcache
# typescript-language-server, which Claude Code's typescript-lsp plugin runs,
# needs the JavaScript tsserver of TypeScript 6.
# https://github.com/typescript-language-server/typescript-language-server#installing
# https://github.com/anthropics/claude-plugins-official/issues/4492
RUN npm install -g pyright typescript@6 typescript-language-server && \
  npm cache clean --force
RUN pip3 install --user --break-system-packages black isort

COPY --chown=node:node claude-settings.json   ${HOME}/.claude/settings.json
COPY --chown=node:node codex-config.toml      ${HOME}/.codex/config.toml
COPY --chown=node:node operating-principles.md ${HOME}/.claude/CLAUDE.md
COPY --chown=node:node operating-principles.md ${HOME}/.codex/AGENTS.md
COPY --chown=node:node operating-principles.md ${HOME}/.gemini/AGENTS.md
COPY --chown=node:node agy-settings.json      ${HOME}/.gemini/antigravity-cli/settings.json
COPY --chown=node:node herdr-config.toml      ${HOME}/.config/herdr/config.toml
COPY --chown=node:node bash_aliases           ${HOME}/.bash_aliases
COPY --chown=node:node nvim/                  ${HOME}/.config/nvim/
COPY --chmod=0755 scripts/git-ndiff           /usr/local/bin/git-ndiff
COPY --chmod=0755 scripts/herdr               /usr/local/bin/herdr

COPY --chown=node:node .claude/skills/ ${HOME}/.claude/skills/
COPY --chown=node:node .agents/skills/ ${HOME}/.claude/skills/
COPY --chown=node:node .agents/skills/ ${HOME}/.agents/skills/
COPY --chown=node:node .agents/skills/ ${HOME}/.gemini/config/skills/

RUN KUBECTL_VERSION="$(curl -fsSL https://dl.k8s.io/release/stable.txt)" && \
  curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl" -o /tmp/kubectl && \
  curl -fsSL "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/${TARGETARCH}/kubectl.sha256" -o /tmp/kubectl.sha256 && \
  echo "$(cat /tmp/kubectl.sha256)  /tmp/kubectl" | sha256sum --check && \
  sudo install -m 0755 /tmp/kubectl /usr/local/bin/kubectl && \
  rm /tmp/kubectl /tmp/kubectl.sha256

RUN GLAB_RELEASE="$(curl -fsSL https://gitlab.com/api/v4/projects/gitlab-org%2Fcli/releases/permalink/latest)" && \
  GLAB_VERSION="$(jq -er '.tag_name | ltrimstr("v")' <<< "${GLAB_RELEASE}")" && \
  GLAB_ARCHIVE="glab_${GLAB_VERSION}_linux_${TARGETARCH}.tar.gz" && \
  GLAB_URL="$(jq -er --arg name "${GLAB_ARCHIVE}" '.assets.links[] | select(.name == $name) | .direct_asset_url' <<< "${GLAB_RELEASE}")" && \
  GLAB_CHECKSUMS_URL="$(jq -er '.assets.links[] | select(.name == "checksums.txt") | .direct_asset_url' <<< "${GLAB_RELEASE}")" && \
  mkdir /tmp/glab && \
  curl -fsSL "${GLAB_URL}" -o "/tmp/glab/${GLAB_ARCHIVE}" && \
  curl -fsSL "${GLAB_CHECKSUMS_URL}" -o /tmp/glab/checksums.txt && \
  GLAB_SHA256="$(awk -v name="${GLAB_ARCHIVE}" '$2 == name {print $1}' /tmp/glab/checksums.txt)" && \
  echo "${GLAB_SHA256}  /tmp/glab/${GLAB_ARCHIVE}" | sha256sum --check && \
  tar -xzf "/tmp/glab/${GLAB_ARCHIVE}" -C /tmp/glab bin/glab && \
  sudo install -m 0755 /tmp/glab/bin/glab /usr/local/bin/glab && \
  rm -rf /tmp/glab

RUN curl -fsSL https://claude.ai/install.sh | bash

RUN npm install -g @openai/codex && npm cache clean --force

# Herdr's agy integration needs the config directory agy creates on first start.
RUN curl -fsSL https://antigravity.google/cli/install.sh | bash && \
  test -x ${HOME}/.local/bin/agy && \
  install -d ${HOME}/.gemini/config && \
  rm -rf ${HOME}/.cache/antigravity

RUN claude plugin marketplace add anthropics/claude-plugins-official && \
  claude plugin install gopls-lsp@claude-plugins-official && \
  claude plugin install pyright-lsp@claude-plugins-official && \
  claude plugin install typescript-lsp@claude-plugins-official && \
  claude plugin install rust-analyzer-lsp@claude-plugins-official

RUN claude mcp add --transport stdio --scope user playwright -- \
  npx -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" \
  --headless --browser=chromium --no-sandbox --isolated

# Herdr owns backgrounding. This key lives in ~/.claude.json, not settings.json.
RUN jq '. + {leftArrowOpensAgents: false}' ${HOME}/.claude.json > /tmp/claude.json && \
  mv /tmp/claude.json ${HOME}/.claude.json

# scripts/herdr, installed as /usr/local/bin/herdr, runs the binary in /opt/herdr.
RUN sudo install -d -o node -g node /opt/herdr && \
  curl -fsSL https://herdr.dev/install.sh | HERDR_INSTALL_DIR=/opt/herdr sh && \
  test ! -e ${HOME}/.local/bin/herdr

# Install the integrations after the agent configuration is final.
RUN herdr integration install claude && \
  herdr integration install codex && \
  herdr integration install antigravity-cli

# Track the upstream skill independently of the binary; a remote ADD
# invalidates the cache when the file changes.
ADD --chown=node:node https://raw.githubusercontent.com/herdrdev/herdr/master/skills/herdr/SKILL.md /tmp/herdr-SKILL.md
RUN test -s /tmp/herdr-SKILL.md && \
  test "$(head -n 1 /tmp/herdr-SKILL.md)" = '---' && \
  grep -q '^name: herdr$' /tmp/herdr-SKILL.md && \
  install -d ${HOME}/.claude/skills/herdr ${HOME}/.agents/skills/herdr \
    ${HOME}/.gemini/config/skills/herdr && \
  install -m 0644 /tmp/herdr-SKILL.md ${HOME}/.claude/skills/herdr/SKILL.md && \
  install -m 0644 /tmp/herdr-SKILL.md ${HOME}/.agents/skills/herdr/SKILL.md && \
  install -m 0644 /tmp/herdr-SKILL.md ${HOME}/.gemini/config/skills/herdr/SKILL.md && \
  sha256sum /tmp/herdr-SKILL.md && \
  rm /tmp/herdr-SKILL.md

# Cache the pinned server so npx resolves it offline. npx reads registry metadata
# even for a cached exact version (https://github.com/npm/cli/issues/10324), so a
# second run caches the metadata after the tarballs are dropped.
RUN npx -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --version && \
  npm cache clean --force && \
  npx -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --version && \
  npx --offline -y "@playwright/mcp@${PLAYWRIGHT_MCP_VERSION}" --version

# Smoke test: installed tools, the CLI interfaces the skills and integrations
# use, auto mode entries on top of the built-in rules, and no logins.
RUN test "$(printenv SHELL)" = /bin/bash && \
  claude --version && codex --version && codex --strict-config app-server </dev/null >/dev/null && \
  codex exec --help >/dev/null && codex exec review --help >/dev/null && \
  codex features list | grep -E '^image_generation +stable +true' >/dev/null && \
  herdr --version && herdr --help >/dev/null && herdr config check && \
  herdr integration status | grep '^claude: current ' >/dev/null && \
  herdr integration status | grep '^codex: current ' >/dev/null && \
  herdr integration status | grep '^antigravity-cli: current ' >/dev/null && \
  AGY_CLI_DISABLE_AUTO_UPDATE=true agy --version && \
  jq -e '.toolPermission == "always-proceed" and .agentMode == "accept-edits"' \
    ${HOME}/.gemini/antigravity-cli/settings.json >/dev/null && \
  cmp ${HOME}/.gemini/AGENTS.md ${HOME}/.codex/AGENTS.md && \
  jq -e '.hooks.SessionStart' ${HOME}/.claude/settings.json >/dev/null && \
  AUTO_MODE="$(claude auto-mode config)" && \
  jq -e '.environment | any(startswith("**Trusted repo**"))' <<< "${AUTO_MODE}" >/dev/null && \
  jq -e '.environment | any(startswith("**Host containment**") and contains("code-devcontainer"))' <<< "${AUTO_MODE}" >/dev/null && \
  jq -e '.allow | any(startswith("Local Operations:")) and any(startswith("Pod-Local Operations:"))' <<< "${AUTO_MODE}" >/dev/null && \
  jq -e '.hard_deny | length > 0' <<< "${AUTO_MODE}" >/dev/null && \
  test "$(bash -ic 'alias claude' 2>/dev/null)" = "alias claude='claude --dangerously-skip-permissions'" && \
  test "$(bash -ic 'alias agy' 2>/dev/null)" = "alias agy='agy --dangerously-skip-permissions'" && \
  test "$(bash -ic 'alias codex' 2>/dev/null)" = "alias codex='codex --no-daemon'" && \
  ! codex login status >/dev/null 2>&1 && \
  ! claude auth status >/dev/null 2>&1 && \
  glab --version && kubectl version --client && \
  go version && gopls version && yq --version && \
  cargo --version && rustc --version && rust-analyzer --version && \
  test -d ${HOME}/.claude/plugins/cache/claude-plugins-official/gopls-lsp && \
  test -d ${HOME}/.claude/plugins/cache/claude-plugins-official/pyright-lsp && \
  test -d ${HOME}/.claude/plugins/cache/claude-plugins-official/typescript-lsp && \
  test -d ${HOME}/.claude/plugins/cache/claude-plugins-official/rust-analyzer-lsp && \
  command -v pyright-langserver && \
  node --version && python3 --version && \
  black --version && isort --version && \
  typescript-language-server --version && pyright --version

COPY --chown=node:node scripts/check_neovim.py /tmp/check_neovim.py
RUN test "${EDITOR}" = nvim && test "${VISUAL}" = nvim && \
  test "$(git var GIT_EDITOR)" = nvim && \
  rustfmt --version && \
  test -f "$(rustc --print sysroot)/lib/rustlib/src/rust/library/std/src/lib.rs" && \
  python3 /tmp/check_neovim.py && rm /tmp/check_neovim.py

COPY --chown=node:node scripts/check_herdr_launch.py /tmp/check_herdr_launch.py
RUN python3 /tmp/check_herdr_launch.py && rm /tmp/check_herdr_launch.py

WORKDIR /workspace

# -s: reap as a subreaper when the Pod shares its PID namespace.
ENTRYPOINT ["/usr/bin/tini", "-s", "--"]

# ENTRYPOINT clears the base image CMD; keep the Pod running by default.
CMD ["sleep", "infinity"]
