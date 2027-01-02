# Coding Agent Development Environment

Sets up a Linux node for AI-assisted development with Claude Code, Codex and
the Antigravity CLI (`agy`) in [Herdr](https://herdr.dev), and publishes a
runtime image with the same toolchains at the same paths for running project
processes in Pods on that node.

## Contents

- `toolchains.sh`: Node.js 26 with Yarn Classic in `/opt/node`, Go in
  `/usr/local/go`, [uv](https://docs.astral.sh/uv/) and
  [watchfiles](https://watchfiles.helpmanual.io/) in `/usr/local/bin`,
  CPython 3.14 in `/opt/python`, a C toolchain and Git, usable by any user.
  The node installer and the runtime image both run it as root.
- `install.sh`, on the node:
  - Rust (stable, minimal profile) for the user
  - Agents: Claude Code, Codex, Antigravity CLI, Herdr with their session
    integrations
  - Browser: [Playwright MCP](https://github.com/microsoft/playwright-mcp)
    with headless Chromium, registered for Claude Code and Codex
  - Language servers: `gopls`, `pyright`, `typescript-language-server`
    (TypeScript 6), `rust-analyzer`, used by Neovim and Claude Code's
    code-intelligence plugins; formatters `black`, `isort`, `rustfmt`
  - Tools: Neovim 0.13+ (default editor), `gh`, `glab`, `jq`, `yq`,
    `ripgrep`, `tree`, Podman, Skopeo, networking utilities
  - Terminal recording: `tmux`, `asciinema`, `agg` (GIF) and ImageMagick 7
    (`magick`)
  - Claude Code skills: `codex` and `codex-imagegen` delegate to Codex
  - Skills for all three agents: `tidy` keeps a task's changes and a
    repository's agent instructions concise, compact and generic; the
    operating principles run it during each task
- `Dockerfile`: the runtime image, `ghcr.io/kim-tae-kyung/code-devcontainer`.

## Node

### Install

Supported: Rocky Linux 9 and 10, Ubuntu 24.04 and 26.04, on x86_64 or
aarch64. Run as the user who works on the node, with `sudo`:

```bash
git clone https://github.com/kim-tae-kyung/code-devcontainer.git ~/code-devcontainer
~/code-devcontainer/install.sh
```

Keep the clone: the installed instructions, skills, Neovim and shell setup
link into it. To update, `git pull` and run `install.sh` again; it updates
every tool and applies the repository's configuration. `kubectl` and `helm`
come from the cluster's own installer.

### Connect

From a machine with Herdr and SSH access to the node, attach to the node's
Herdr server
([remote attach](https://herdr.dev/tui/docs/persistence-remote/#remote-attach-over-ssh)):

```bash
herdr --remote <node>   # an SSH config host or ssh://user@host:port
```

The node runs the panes and agents. Your local Herdr draws the UI with its own
keybindings and presentation settings
([configuration](https://herdr.dev/tui/docs/configuration/#reload-config));
for desktop notifications, set `[ui.toast] delivery = "terminal"` in its
config (default `off`). It finds the node's `~/.local/bin/herdr`; compatible
versions need not match.

Detach with `Ctrl-b q`; the node's session keeps running. `herdr server stop`
on the node ends the session and its panes; after a restart, Herdr resumes the
agent sessions its integrations reported
([session state](https://herdr.dev/tui/docs/session-state/#native-agent-session-restore)).

### First login

Sign in each agent from a Herdr pane and open the printed URLs locally:

```bash
claude auth login
codex login --device-auth   # needs device-code login enabled for the account
agy                         # paste the authorization code back into the pane
```

On the first Codex start, open `/hooks` and trust Herdr's `SessionStart` hook
([hook trust](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks),
[headless login](https://learn.chatgpt.com/docs/auth#login-on-headless-devices)).

Sign in to GitHub and make `gh` Git's HTTPS credential helper:

```bash
gh auth login && gh auth setup-git
```

For a self-managed GitLab instance, sign in with a token that has `api` and
`write_repository` scopes and make it the default host:

```bash
HOST=gitlab.example.com
glab auth login --hostname "$HOST" && glab config set -g host "$HOST"
```

### Neovim

Neovim is the default editor (`EDITOR`, `VISUAL` and Git's global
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
GNU diff. `python3 scripts/check_neovim.py` runs the installer's LSP and diff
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

## Runtime image

The image holds `toolchains.sh`'s toolchains on Ubuntu 26.04 at the node's
paths, without agents or configuration. It runs as any uid; give it a writable
`HOME`. A project environment created on the node works in the image when
mounted at the same path: `node_modules`, or a venv made from
`/usr/local/bin/python3.14` (`uv venv --no-managed-python --python 3.14`),
which links the interpreter through uv's minor-version link
(`/opt/python/cpython-3.14-*`) and so survives patch upgrades. Run it as your
own uid so files it writes to a mount belong to you, for example in a Pod
with `runAsUser`, `runAsGroup` and `HOME` on an `emptyDir`, or with rootless
Podman:

```bash
podman run --rm -it --init --userns keep-id -e HOME=/tmp \
  -v "$PWD:$PWD" -w "$PWD" ghcr.io/kim-tae-kyung/code-devcontainer:latest bash
```

On an SELinux host in enforcing mode, add `--security-opt label=disable` or
relabel the mount with `:z`
([Podman volumes](https://docs.podman.io/en/latest/markdown/podman-run.1.html#volume-v-source-volume-host-dir-container-dir-options)).

## Security model

The node is for trusted development, including cluster administration. No
container or sandbox separates the agents from your account: they run as you,
with your `sudo`, SSH keys and kubeconfig.

- Codex: `approval_policy = "never"`, `sandbox_mode = "danger-full-access"`
  ([permissions](https://developers.openai.com/codex/agent-approvals-security)).
- Claude Code: `bypassPermissions`, also requested by the `claude` alias
  ([permission modes](https://code.claude.com/docs/en/permission-modes)).
  When managed settings disable bypass, Claude Code starts in auto mode with
  its built-in rules, or Manual if auto mode is unavailable
  ([auto mode config](https://code.claude.com/docs/en/auto-mode-config)).
  `bashrc.sh` also turns off the prompt that bypass keeps for dangerous `rm`
  commands, so even `rm -rf ~` can run unasked
  ([removal prompt](https://code.claude.com/docs/en/permission-modes#turn-off-the-critical-path-removal-prompt-in-bypasspermissions-mode)).
- agy: `toolPermission = "always-proceed"`, `agentMode = "accept-edits"`,
  `allowNonWorkspaceAccess = true`
  ([settings](https://antigravity.google/docs/settings?tab=cli)); the `agy`
  alias adds `--dangerously-skip-permissions`
  ([CLI reference](https://antigravity.google/docs/cli/reference)).
- Playwright MCP runs Chromium with `--no-sandbox`; Claude Code allows
  `mcp__playwright` tools by rule.

The operating principles scope each task and keep review-only requests
read-only, but they are instructions, not a security boundary; with bypass
available, Claude Code does not enforce plan mode
([bypass mode](https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode)).

## Configuration

`install.sh` links the files it alone writes and merges the ones the tools
also write:

| Repository | Node | How |
| --- | --- | --- |
| `operating-principles.md` | `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, `~/.gemini/AGENTS.md` | link |
| `.claude/skills/<name>/` | `~/.claude/skills/<name>` | link |
| `.agents/skills/<name>/` | the same name under `~/.claude/skills/`, `~/.agents/skills/`, `~/.gemini/config/skills/` | link |
| `nvim/init.lua` | `~/.config/nvim/init.lua` | link |
| `bashrc.sh` | `~/.bashrc.d/code-devcontainer.sh` | link |
| `claude-settings.json` | `~/.claude/settings.json` | merge |
| `codex-config.toml` | `~/.codex/config.toml` | merge |
| `agy-settings.json` | `~/.gemini/antigravity-cli/settings.json` | merge |
| `herdr-config.toml` | `~/.config/herdr/config.toml` | merge |
| `scripts/git-ndiff` | `/usr/local/bin/git-ndiff` | copy |

A merge (`scripts/merge_config.py`) sets the repository's keys and keeps
every other key, comment and layout, such as a chosen model, hooks or trusted
projects. Tables merge deeply; arrays keep their entries and gain the
repository's; each `mcp_servers.<name>` entry is replaced whole. A symlinked
file's target is updated. A key removed from the repository stays on nodes
that already have it. A link replaces whatever is in its place. On Ubuntu,
`install.sh` adds a loop to `~/.bashrc` that loads `~/.bashrc.d`.

The installer also installs Claude Code's code-intelligence plugins,
registers Playwright MCP at user scope, installs Herdr's agent integrations
and the [`herdr` skill](https://github.com/herdrdev/herdr/blob/master/skills/herdr/SKILL.md)
from upstream `master`, and turns off Claude Code's left-arrow agents view so
Herdr owns backgrounding.

The repository sets no model: each CLI uses the one chosen with `/model`.
Codex uses `high` reasoning effort and `xhigh` in plan mode. Codex memories
and `history.jsonl` are off; Claude Code auto memory is off and its
transcripts are kept three days.

Claude Code, Codex and agy run on the terminal's alternate screen and scroll
their own transcripts: Herdr's scrolled view of main-screen output can drop
rows ([herdr#5750](https://github.com/herdrdev/herdr/issues/5750)).
`herdr agent read` pages through an idle agent's transcript
([alternate-screen history reads](https://herdr.dev/tui/docs/agent-automation/#alternate-screen-history-reads)).
Herdr's notifications follow the attached client's `[ui.toast]` setting;
agents also ring the terminal bell. The `codex` alias adds `--no-daemon` so
Herdr can resume Codex panes; Codex Remote Control is therefore not available.
Claude Remote Control starts with every interactive session and needs a
`claude.ai` login.

## CI

CI validates the settings files against their published schemas, parses the
TOML files and checks that the two Playwright MCP pins match. Pull requests
also build the runtime image for `linux/amd64` and run `install.sh` twice in
Rocky Linux 9 and 10 and Ubuntu 24.04 and 26.04 containers;
`gh workflow run ci.yml` does both on amd64 and arm64. The required `build`
check passes when both succeed. Renovate runs weekly and automerges non-major
updates after the required `validate-config` and `build` checks pass.

The release workflow publishes the image's `:latest` weekly or on manual
dispatch, building each architecture on a native runner without cache.
To build it locally, `--format docker` keeps the Dockerfile's `SHELL`
([Podman `--format`](https://docs.podman.io/en/latest/markdown/podman-build.1.html#format)):

```bash
podman build --format docker -t code-devcontainer:local .
```
