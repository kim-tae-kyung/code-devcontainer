# Coding Agent Development Container

A container image for AI-assisted development with Claude Code, Codex and the
Antigravity CLI (`agy`). Run it as a long-lived Kubernetes Pod or a local
Docker/Podman container.

Each build produces a new image. To update, replace the Pod; logins, sessions
and other state end with it. Changes do not migrate or support existing Pods
or older CLI releases.

## Contents

- Base: `mcr.microsoft.com/devcontainers/typescript-node:26`, digest-pinned
- Languages: Node.js, Python 3, Go, Rust (stable, minimal profile)
- Agents: Claude Code, Codex, Antigravity CLI
- Browser: [Playwright MCP](https://github.com/microsoft/playwright-mcp) with
  headless Chromium, registered for Claude Code and Codex
- Language servers: `gopls`, `pyright`, `typescript-language-server`
  (TypeScript 6), `rust-analyzer`, used by Neovim and Claude Code's
  code-intelligence plugins; formatters `black`, `isort`, `rustfmt`
- Tools: `git`, `gh`, `glab`, `kubectl`, `jq`, `yq`, `ripgrep`, `tree`,
  Neovim 0.13+ (default editor), networking utilities
- Terminal: [Herdr](https://herdr.dev) with Claude Code, Codex and agy session
  integrations
- Claude Code skills: `codex` and `codex-imagegen` delegate to Codex
- Skills for all three agents: `tidy` keeps a task's changes and a
  repository's agent instructions concise, compact and generic; the
  operating principles run it during each task

## Usage

### Kubernetes

Run the launcher from a machine with `kubectl`, `jq` and access to the
cluster. It creates the Pod, waits until it is ready, copies your
[credentials](#credentials) and prints the connection command:

```bash
# Optional: POD_NAME, IMAGE, NAMESPACE, NODE_NAME, SERVICE_ACCOUNT
./run-k8s-daemon-example.sh
kubectl exec -it devcontainer-<timestamp> -- herdr   # as printed
```

The Pod gets its own user namespace (`hostUsers: false`), an unmasked `/proc`
and unconfined seccomp, which Codex's `bwrap` sandbox needs. The nodes need
[user namespace support](https://kubernetes.io/docs/concepts/workloads/pods/user-namespaces/).
`SERVICE_ACCOUNT` selects an existing ServiceAccount; cluster RBAC decides
what it can do.

### Local container

```bash
docker run -it --rm -v "$PWD:/workspace" ghcr.io/kim-tae-kyung/code-devcontainer:latest /bin/bash
```

The auto mode entries in `claude-settings.json` describe the launcher's Pod,
which mounts nothing. With a bind mount, their Pod-local file exception also
covers the mounted host files.

### First connection

Sign in each agent from a Herdr pane and open the printed URLs locally:

```bash
claude auth login
codex login --device-auth   # needs device-code login enabled for the account
agy                         # paste the authorization code back into the pane
```

On the first Codex start, open `/hooks` and trust Herdr's `SessionStart` hook
([hook trust](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks),
[headless login](https://learn.chatgpt.com/docs/auth#login-on-headless-devices)).

### Credentials

The launcher copies these files into the Pod when they exist, readable only by
`node`:

| Launcher host | Pod |
| --- | --- |
| `~/.ssh/` | `/home/node/.ssh/` |
| `~/.gitconfig` | `/home/node/.gitconfig` |
| `hosts.yml` from `GH_CONFIG_DIR`, `$XDG_CONFIG_HOME/gh` or `~/.config/gh` | `/home/node/.config/gh/hosts.yml` |
| `config.yml` from `GLAB_CONFIG_DIR` or `~/.config/glab-cli` | `/home/node/.config/glab-cli/config.yml` |

A copied file carries a token only when the launcher host stores it in plain
text rather than a keyring. When it does, the launcher makes `gh` and `glab`
(for glab's default host) Git's HTTPS credential helpers. Otherwise sign in
inside the Pod with `gh auth login` and `gh auth setup-git`, or
`glab auth login`. Check with `gh auth status` and `glab auth status`. Prefer
the copied `gh` token: each `gh auth login` issues a new one, and GitHub keeps
at most ten per user, app and scope
([token limit](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#creating-multiple-tokens-for-oauth-apps)).

For a self-managed GitLab instance, sign in with a token that has `api` and
`write_repository` scopes and make it the default host. Doing the same on the
launcher host lets later Pods inherit it:

```bash
HOST=gitlab.example.com
glab auth login --hostname "$HOST" && glab config set -g host "$HOST"
```

### Herdr

`herdr` starts or reattaches to the session. Detach with `Ctrl-b q` rather
than closing the terminal; `herdr server stop` ends the session and its panes.
Herdr resumes agent panes after a server restart
([session state](https://herdr.dev/docs/session-state/)).

The launcher's printed command passes your `TERM_PROGRAM`, which Herdr needs
for desktop notifications; add `env TERM_PROGRAM=<terminal>` before `herdr`
when connecting by hand.

The official [`herdr` skill](https://github.com/herdrdev/herdr/blob/master/skills/herdr/SKILL.md)
from upstream `master` is installed for all three agents; the installed
`herdr --help` is the authority for commands. To install it with the
integrations on another machine:

```bash
skill=$(mktemp)
if curl -fsSL https://raw.githubusercontent.com/herdrdev/herdr/master/skills/herdr/SKILL.md -o "$skill" &&
  grep -q '^name: herdr$' "$skill"; then
  for dir in ~/.claude/skills ~/.agents/skills ~/.gemini/config/skills; do
    install -d "$dir/herdr" && install -m 0644 "$skill" "$dir/herdr/SKILL.md"
  done
  for agent in claude codex antigravity-cli; do herdr integration install "$agent"; done
fi
rm "$skill"
```

### Neovim

Neovim is the default editor (`EDITOR`, `VISUAL` and Git's system
`core.editor`). It indents with four spaces, two for JavaScript and
TypeScript, and tabs for Go; a project's
[`.editorconfig`](https://neovim.io/doc/user/plugins/#editorconfig) takes
precedence. Plain yanks copy to the system clipboard through
[OSC 52](https://neovim.io/doc/user/provider/#clipboard-osc52) where the
terminal allows it; deletes and named-register yanks stay local.

`git ndiff` opens changes in Neovim's built-in
[DiffTool](https://neovim.io/doc/user/plugins/#difftool):

```bash
git ndiff                      # unstaged changes
git ndiff --cached             # staged changes
git ndiff HEAD -- path/to/dir  # against a revision, limited to a path
```

Saving a worktree buffer edits the working file without staging it. Untracked
files, empty-file additions or deletions, and mode-only changes may not
appear; `git status` lists everything.

Opening a Go, Python, JavaScript/TypeScript or Rust file starts its language
server, rooted at the language's project or workspace file (`go.work`,
`pyproject.toml`, `tsconfig.json`, the Cargo workspace, ...) or `.git`; diff
sessions skip LSP.
Keys follow Neovim's [LSP defaults](https://neovim.io/doc/user/lsp/#lsp-defaults);
completion opens on trigger characters and `Ctrl-y` accepts. Check clients
with `:checkhealth vim.lsp`.

The same editor setup on macOS, from this repository:

```bash
brew install neovim diffutils
npm install -g pyright typescript@6 typescript-language-server
go install golang.org/x/tools/gopls@latest
rustup toolchain install stable --profile minimal \
  --component rust-analyzer --component rust-src --component rustfmt
install -d ~/.config/nvim ~/.local/bin
install -m 0644 nvim/init.lua ~/.config/nvim/init.lua
install -m 0755 scripts/git-ndiff ~/.local/bin/git-ndiff
git config --global core.editor nvim
```

Set `EDITOR=nvim` and `VISUAL=nvim`. On `PATH`, put `~/.cargo/bin`, Go's
`bin` and `~/.local/bin` first, and Homebrew's `bin` ahead of `/usr/bin` for
GNU diff. `python3 scripts/check_neovim.py` runs the image's LSP and diff
checks.

### Browser automation

Claude Code and Codex share the pinned Playwright MCP server: ask either agent
to open a local dev server, take screenshots or read console errors. Each
session gets its own in-memory browser profile (`--isolated`).

### Codex from Claude Code

The `codex` skill asks Codex a question, delegates a task, reviews a plan or
runs Codex's code review; `codex-imagegen` creates or edits PNGs through
Codex's [`imagegen`](https://learn.chatgpt.com/docs/image-generation) skill.
Both run [`codex exec`](https://learn.chatgpt.com/docs/non-interactive-mode)
and need a Codex login (`codex login status`). Use `/codex` or plain language
("ask codex to review this plan").

## Security model

The image is for trusted development, including cluster administration with
operator-provided access. It does not isolate the network.

- Codex: `approval_policy = "never"`, `sandbox_mode = "danger-full-access"`
  ([permissions](https://developers.openai.com/codex/agent-approvals-security)).
- Claude Code: `bypassPermissions`, also requested by the `claude` alias
  ([permission modes](https://code.claude.com/docs/en/permission-modes)).
  When managed settings disable bypass, Claude Code starts in auto mode, or
  Manual if auto mode is unavailable. The `autoMode` block keeps the built-in
  rules and describes the disposable
  Pod ([auto mode config](https://code.claude.com/docs/en/auto-mode-config)).
  Add your trusted infrastructure in each Pod under `/permissions` →
  **Auto mode** and check it with `claude auto-mode config`.
- agy: `toolPermission = "always-proceed"`, `agentMode = "accept-edits"`,
  `allowNonWorkspaceAccess = true`
  ([settings](https://antigravity.google/docs/settings?tab=cli)); the `agy`
  alias adds `--dangerously-skip-permissions`
  ([CLI reference](https://antigravity.google/docs/cli/reference)).
- Playwright MCP runs Chromium with `--no-sandbox`; Claude Code allows
  `mcp__playwright` tools by rule.

The CLIs run as `node`. The operating principles scope each task and keep
review-only requests read-only, but they are instructions, not a security
boundary; with bypass available, Claude Code does not enforce plan mode
([bypass mode](https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode)).

## Configuration

| Repository | Image |
| --- | --- |
| `operating-principles.md` | `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/AGENTS.md` |
| `claude-settings.json` | `~/.claude/settings.json` |
| `codex-config.toml` | `~/.codex/config.toml` |
| `agy-settings.json` | `~/.gemini/antigravity-cli/settings.json` |
| `herdr-config.toml` | `~/.config/herdr/config.toml` |
| `bash_aliases` | `~/.bash_aliases` |
| `nvim/init.lua` | `~/.config/nvim/init.lua` |
| `.claude/skills/` | `~/.claude/skills/` |
| `.agents/skills/` | `~/.claude/skills/`, `~/.agents/skills/`, `~/.gemini/config/skills/` |
| `scripts/git-ndiff` | `/usr/local/bin/git-ndiff` |
| `scripts/herdr` | `/usr/local/bin/herdr`, which runs `/opt/herdr/herdr` |

The build also installs Claude Code's code-intelligence plugins, registers
Playwright MCP at user scope, installs Herdr's agent integrations and skill,
and turns off Claude Code's left-arrow agents view so Herdr owns
backgrounding. The working directory is `/workspace`.

The image sets no model: each CLI uses the one chosen with `/model`. Codex
uses `high` reasoning effort and `xhigh` in plan mode. Codex memories and
`history.jsonl` are off; Claude Code auto memory is off and its transcripts
are kept three days.

Agents stay on the terminal's main screen, so their output lands in Herdr's
scrollback (50 MB per pane) for `herdr agent read`. Notifications reach the
outer terminal through Herdr and the terminal bell. The `codex` alias adds
`--no-daemon` so Herdr can resume Codex panes; Codex Remote Control is
therefore not available. Claude Remote Control starts with every interactive
session and needs a `claude.ai` login.

## Build

CI validates the settings files against their published schemas, parses the
TOML files and checks that the two Playwright MCP pins match. Pull requests
also build `linux/amd64`, which runs the image smoke test;
`gh workflow run ci.yml` builds both architectures. Renovate runs weekly and
automerges non-major updates after the required `validate-config` and `build`
checks pass.

The release workflow publishes `:latest` weekly or on manual dispatch,
building each architecture on a native runner without cache.

To build locally, use the native architecture (`linux/arm64` or
`linux/amd64`). `--format docker` keeps the Dockerfile's `SHELL`
([Podman `--format`](https://docs.podman.io/en/latest/markdown/podman-build.1.html#format));
the optional secret authenticates the Neovim release lookup; `--no-cache`
refreshes unpinned tools:

```bash
GH_TOKEN="$(gh auth token)" podman build --format docker --platform linux/arm64 \
  --secret id=github_token,env=GH_TOKEN -t code-devcontainer:local .
```
