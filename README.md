# Coding Agent Sandbox

A container image for AI-assisted software development, bundling the Anthropic Claude Code, OpenAI Codex, and Google Antigravity CLIs with the tooling an agent needs. It is built on a Node.js/TypeScript base and is run primarily as a long-lived **Kubernetes pod** (or any local Docker/Podman container).

**Ephemeral by design; no backward compatibility.** Each build produces a new
image, and a Pod is disposable: to pick up a change, start a new Pod from the
new image. Logins, pairing, sessions, and other state live only in the Pod and
end with it. Changes to this repository do not migrate, shim, or support
existing Pods or older CLI releases.

## Features

- **Base Image**: `mcr.microsoft.com/devcontainers/typescript-node:26` (digest-pinned, [Node.js Active LTS](https://nodejs.org/en/about/previous-releases))
- **Languages**: Node.js, Python 3, Go (latest), Rust (stable, minimal profile)
- **AI Tools**:
  - **Claude Code** (Anthropic) — installed via the official native installer
  - `@openai/codex` — installed via npm
  - **Antigravity CLI** (`agy`, Google) — installed via the [official installer](https://antigravity.google/docs/install?tab=cli), which verifies the release's SHA-512 checksum
- **Browser server** (pre-configured for **both** Claude Code and Codex):
  - **Playwright** — headless Chromium browser automation for UI testing/debugging in containers (both CLIs run the same pinned local MCP server)
- **Development Tools**: `git`, `gh`, `glab`, `jq`, `ripgrep`, `nvim` (default editor), `tree`, and common networking utilities. The image installs the latest stable Neovim from its [official release assets](https://github.com/neovim/neovim/releases), verifies the SHA-256 digest, and requires version 0.12 or newer. It also installs the latest stable `kubectl` for its target architecture using the [official binary and checksum](https://kubernetes.io/docs/tasks/tools/install-kubectl-linux/), and the latest stable GitLab CLI from its [official releases](https://gitlab.com/gitlab-org/cli/-/releases) with SHA-256 verification.
- **Terminal multiplexer**: the latest stable Herdr release, with Claude Code, Codex, and Antigravity CLI session integrations.
- **LSP Support**: `gopls`, `pyright`, `typescript-language-server`, and `rust-analyzer` are connected to Neovim's native LSP client and Claude Code's official code-intelligence plugins. TypeScript stays on the latest 6.x release for compatibility with the [language server](https://github.com/typescript-language-server/typescript-language-server#installing); Rust includes `rust-src` and `rustfmt`.
- **Codex from Claude Code**: two model-invocable Claude Code skills, `codex` (delegate a task, review a plan, or run Codex's native code review) and `codex-imagegen` (raster images through Codex's bundled `imagegen` skill), both driving `codex exec` non-interactively — no plugin and no MCP bridge.

## Usage

### Kubernetes (primary)

Run the launcher on the Kubernetes control-plane host with `kubectl` and `jq`
available, then connect to the long-lived Pod with `kubectl exec`. The launcher
creates the Pod, waits for readiness, copies the launcher's `${HOME}/.ssh`,
`${HOME}/.gitconfig`, GitHub CLI `hosts.yml`, and GitLab CLI `config.yml` when
present, points Git at those CLI tokens, and prints the connection commands
([kubectl exec](https://kubernetes.io/docs/reference/kubectl/generated/kubectl_exec/)):

```bash
# Create pod and wait for readiness
# (optional: POD_NAME, NAMESPACE, NODE_NAME, SERVICE_ACCOUNT)
./run-k8s-daemon-example.sh

# Connect to Herdr (the launcher prints this line, adding
# `env TERM_PROGRAM=...` when the launcher's shell has it set)
kubectl exec -it devcontainer-<timestamp> -- herdr

# Optional plain shell
kubectl exec -it devcontainer-<timestamp> -- /bin/bash
```

The launcher gives the Pod its own user namespace (`hostUsers: false`), an
unmasked `/proc` and no seccomp profile, the three settings `bwrap` needs for
Codex's command sandbox. The nodes need Linux 6.3 or later and containerd 2.0
or CRI-O 1.25 or later
([user namespaces](https://kubernetes.io/docs/concepts/workloads/pods/user-namespaces/),
[`/proc` access](https://kubernetes.io/docs/tasks/configure-pod-container/security-context/#proc-access),
[seccomp profile](https://kubernetes.io/docs/tasks/configure-pod-container/security-context/#set-the-seccomp-profile-for-a-container)).

Add `-n NAMESPACE` to any of these commands when using a non-default namespace.
No initial Bash session is needed. kubectl starts the command before the
container runtime applies the local terminal size, and Herdr exits on a
zero-sized terminal at startup (`terminal reported a zero-sized grid`;
[herdr#3777](https://github.com/herdrdev/herdr/issues/3777)). The image's
`herdr` command, `/usr/local/bin/herdr`, therefore waits up to five seconds for
a size and then runs the installed binary, `/opt/herdr/herdr`, with the same
arguments. The image exports `SHELL=/bin/bash`, so Herdr starts new interactive
panes with Bash ([Herdr terminal defaults](https://herdr.dev/docs/configuration/#terminal-defaults)).

### Local container (Docker/Podman)

```bash
docker run -it --rm -v "$PWD:/workspace" ghcr.io/kim-tae-kyung/code-devcontainer:latest /bin/bash
```

### Authentication

The launcher copies the contents of `${HOME}/.ssh` into `/home/node/.ssh` in the
new Pod when the source directory exists. Copied directories use mode `700`
and regular files use mode `600`. It also copies `${HOME}/.gitconfig` to
`/home/node/.gitconfig` with mode `600`, preserving the launcher's global
[Git configuration](https://git-scm.com/docs/git-config). It copies the GitHub
CLI's `hosts.yml` from the launcher's configuration directory, which is
`GH_CONFIG_DIR`, else `$XDG_CONFIG_HOME/gh`, else `~/.config/gh`
([gh environment](https://cli.github.com/manual/gh_help_environment)), to
`/home/node/.config/gh/hosts.yml`, creating the directory with mode `700` and
the file with mode `600`. It copies the GitLab CLI's `config.yml` from
`GLAB_CONFIG_DIR`, else `~/.config/glab-cli`, the Linux default
([glab configuration files](https://docs.gitlab.com/cli/configuration/#configuration-file-locations)),
to `/home/node/.config/glab-cli/config.yml` with mode `600`, replacing the
image's default file. Each missing source is skipped independently. If
copying or permission setup fails, the launcher exits with an error before
printing the connection command.

Sign in Claude Code, Codex, and `agy` from a Herdr pane (see [First connection](#first-connection)).
For Claude Code, open the printed URL locally and paste the login code
([container login flow](https://code.claude.com/docs/en/troubleshoot-install#oauth-login-fails-in-wsl2-ssh-or-containers)).
For Codex, enable device-code login for your account or workspace
([headless authentication](https://learn.chatgpt.com/docs/auth#login-on-headless-devices)).
For `agy`, sign in with your Google account: open the printed URL locally and
paste the authorization code back into the pane. The Pod has no D-Bus session
bus, so `agy` skips the operating-system keyring and keeps the token in its own
file-based storage in the Pod, which ends with the Pod (Antigravity CLI 1.5.22
changelog, `agy changelog`). An API key or Application Default Credentials
also work; see [Antigravity CLI authentication](https://antigravity.google/docs/install?tab=cli).
The GitHub CLI in the Pod reuses the launcher's token from the copied
`hosts.yml`; check it with `gh auth status` instead of signing in again. Each
`gh auth login` issues a new OAuth token, and GitHub keeps at most ten per user,
application, and scope, revoking an existing one when another is created
([token limit](https://docs.github.com/en/apps/oauth-apps/building-oauth-apps/authorizing-oauth-apps#creating-multiple-tokens-for-oauth-apps)).
A fresh sign-in in every disposable Pod can therefore revoke the launcher
host's token. The file carries the token only when the launcher's `gh` stores
it in plain text: `gh` uses the system credential store when one is available
and otherwise falls back to a plain-text file
([`gh auth login`](https://cli.github.com/manual/gh_auth_login)). When the
launcher has no `hosts.yml` or keeps its token in a credential store, run
`gh auth login` in the Pod.

The GitLab CLI in the Pod uses the copied `config.yml`, which carries the
launcher's hosts, tokens, and default `host` setting; check it with
`glab auth status`. Like `hosts.yml`, the file carries a token only when the
launcher's `glab` stores it in plain text: `glab` uses the operating-system
keyring by default and writes the token to its configuration file, with a
warning, when no keyring is available
([GitLab CLI authentication](https://docs.gitlab.com/cli/authentication/)).
Without a copied token, run `glab auth login` for `gitlab.com`. For a
self-managed instance, sign in and make it the default host in one command:

```bash
HOST=gitlab.example.com
glab auth login --hostname ${HOST} && glab config set -g host ${HOST}
```

Choose Token and provide a personal access token with `api` and
`write_repository` scopes. Signing in the same way on the launcher host lets
later Pods receive the token through the copied file.

Signing in does not change the default host, which otherwise remains
`gitlab.com`. The global `host` setting applies to commands run outside a
repository with a GitLab remote, such as `glab repo clone group/project` or
`glab api`; inside such a repository, `glab` uses the remote's host
([`glab auth login`](https://docs.gitlab.com/cli/auth/login/),
[`glab config set`](https://docs.gitlab.com/cli/config/set/)). Check the
result with `glab config get host` and `glab auth status`.

Git uses the same tokens. After copying `hosts.yml`, the launcher runs
[`gh auth setup-git`](https://cli.github.com/manual/gh_auth_setup-git) in the
Pod. After copying `config.yml`, it writes the same two entries for glab's
default `host`: an empty `credential.https://<host>.helper`, which drops the
helpers the copied `.gitconfig` sets for that host, followed by
`glab auth git-credential`
([credential helpers](https://git-scm.com/docs/gitcredentials)). HTTPS clone
and push then run without a prompt; pushing to GitLab needs the token's
`write_repository` scope. When a CLI has no token, the launcher prints how to
sign in and leaves that host's copied helpers in place.

The Pod's `SERVICE_ACCOUNT` selects an existing Kubernetes ServiceAccount;
its API permissions come from your cluster's RBAC, not from the launcher's
host credentials ([ServiceAccounts](https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/)).

### Terminal sessions (Herdr)

Use Herdr for interactive work. Start it directly through the Kubernetes
connection above, or run `herdr` from a shell after connecting over SSH or
entering a local container.

Herdr starts or reattaches to its background session. Press `Ctrl-b q` to
detach without stopping panes. Repeat `kubectl exec -it POD_NAME -- herdr` to
reattach, or run `herdr` again from a shell. The background server keeps pane
processes running while the container stays alive. Stopping or replacing the
container ends those processes; restoring a saved layout or agent conversation
requires the corresponding state files to survive
([Herdr session state](https://herdr.dev/docs/session-state/)). Use
`herdr server stop` to terminate the session and its pane processes.

Detach with `Ctrl-b q` rather than closing the terminal. When a connection
drops instead, the process that `kubectl exec` started can keep running in the
Pod with its Herdr client still attached. Herdr sizes panes for the most
recently active client, so a later connection with a different terminal size
resizes every pane when it attaches and again when it detaches.

The image installs Herdr's official Claude Code, Codex, and Antigravity CLI
(`antigravity-cli`) integrations for native agent-session restoration
([Herdr integrations](https://herdr.dev/tui/docs/integrations/)). It also
installs the latest official `herdr` skill from the upstream `master` branch for
all three agents
([official skill source](https://github.com/herdrdev/herdr/blob/master/skills/herdr/SKILL.md)).
The skill activates only when Herdr is explicitly requested and the agent is
running in a Herdr-managed pane (`HERDR_ENV=1`).

The skill tracks upstream independently of the Herdr binary, so the two can
differ; the installed `herdr --help` is the authority for available commands.

To install or refresh the same official skill on a local machine with Herdr
installed, run:

```bash
(
  set -eu
  herdr_skill=$(mktemp)
  trap 'rm -f "$herdr_skill"' EXIT
  curl -fsSL https://raw.githubusercontent.com/herdrdev/herdr/master/skills/herdr/SKILL.md -o "$herdr_skill"
  test -s "$herdr_skill"
  test "$(head -n 1 "$herdr_skill")" = '---'
  grep -q '^name: herdr$' "$herdr_skill"
  for skill_root in "$HOME/.claude/skills" "$HOME/.agents/skills" "$HOME/.gemini/config/skills"; do
    install -d "$skill_root/herdr"
    install -m 0644 "$herdr_skill" "$skill_root/herdr/SKILL.md"
    cmp "$herdr_skill" "$skill_root/herdr/SKILL.md"
  done
  herdr integration install claude
  herdr integration install codex
  herdr integration install antigravity-cli
  herdr integration status
)
```

Rerun this procedure to refresh local skills and integrations; it does not
install an automatic updater. The user-level locations make the skill
available across projects in [Claude Code](https://code.claude.com/docs/en/skills#choose-where-skills-load)
[Codex](https://learn.chatgpt.com/docs/build-skills#where-codex-loads-local-skills),
and the [Antigravity CLI](https://antigravity.google/docs/skills).

### First connection

In a new Pod, sign in each agent from a Herdr pane:

```bash
claude auth login
codex login --device-auth
agy    # open the printed URL locally, then paste the authorization code
```

Then open `/hooks` in the first Codex session and trust Herdr's `SessionStart`
hook (see [Configuration](#configuration)).

### Editing and Git diff (Neovim)

Open `nvim` in a Herdr pane. The image sets `EDITOR`, `VISUAL`, and Git's system
`core.editor` to `nvim`; explicit user Git configuration takes precedence.
Neovim enables line numbers, persistent undo, and four-space indentation; Go
uses tabs and JavaScript/TypeScript use two spaces. Project [`.editorconfig`](https://neovim.io/doc/user/plugins/#editorconfig)
settings take precedence.

Select text with `v`, `V`, or a mouse drag, then press `y`; `yy` copies a line.
With Ghostty, ordinary yanks use the built-in [OSC 52 copy function](https://neovim.io/doc/user/provider/#clipboard-osc52)
in local macOS sessions, Pod/SSH connections, and Herdr panes, including `git ndiff`.
Paste outside Neovim with `Cmd+V`. Within Neovim, `p` uses local registers;
`Cmd+V` inserts the macOS clipboard. Deletes and named-register yanks keep the
system clipboard intact. In Ghostty, allow `clipboard-write`; use
[`Shift` + drag](https://ghostty.org/docs/config/reference#mouse-shift-capture)
for terminal selection, or ordinary drag followed by `y` for Neovim selection.

```bash
nvim path/to/file
git status --short           # Complete Git change inventory
git ndiff                    # Unstaged changes to tracked files
git ndiff --cached            # Staged changes
git ndiff HEAD -- path/to/dir  # Compare a revision, restricted to a path
```

`git ndiff` launches the optional built-in
[DiffTool](https://neovim.io/doc/user/plugins/#difftool) through
[`git difftool --dir-diff`](https://git-scm.com/docs/git-difftool), using a
command-scoped tool definition. It leaves the copied `~/.gitconfig` and other
diff-tool settings intact. Use `:cnext` / `:cprevious` to move through the
changed-file list, `]c` / `[c` for differences within a file, `Ctrl-w w` to
switch windows, and `:qa` to quit. Diff windows wrap long lines at word
boundaries by default (`wrap` and `linebreak`, with
[`followwrap` in `diffopt`](https://neovim.io/doc/user/options/#'diffopt')).

This is an editable content comparison, not a staging interface. Saving a
worktree-backed buffer can change the working file, including in a staged
comparison; it does not stage the edit. Untracked files are excluded until
Git includes them in a diff. Empty-file additions/deletions and permission-only
changes may be absent from the content comparison, so use `git status` for the
complete inventory. GNU diff is installed for the built-in directory comparator
([DiffTool implementation](https://github.com/neovim/neovim/blob/v0.12.6/runtime/pack/dist/opt/nvim.difftool/lua/difftool.lua)).

### Code navigation and completion (LSP)

Neovim connects to the pre-installed servers when a matching code file opens.
It uses [`vim.lsp.config()` and `vim.lsp.enable()`](https://neovim.io/doc/user/lsp/#lsp-quickstart),
without a plugin manager or additional Neovim plugins. Neovim and Claude Code
share the installed executables, with separate server processes per client.

| Language | Server | Project root |
| --- | --- | --- |
| Go | `gopls` | `go.work`, then `go.mod`, then `.git` |
| Python | `pyright-langserver --stdio` | Pyright/Python project configuration, then `.git` |
| JavaScript, TypeScript, JSX, TSX | `typescript-language-server --stdio` | Nearest `tsconfig.json`, `jsconfig.json`, or `package.json`, then `.git` |
| Rust | `rust-analyzer` | Cargo workspace, or `rust-project.json` / `.git` |

Project configuration controls analysis and dependency resolution; activate a
Python virtual environment before starting Neovim when appropriate. Rust
standard-library sources are installed at build time for navigation
([rust-analyzer setup](https://rust-analyzer.github.io/book/installation.html)).

Use Neovim's [native LSP keys](https://neovim.io/doc/user/lsp/#lsp-defaults):

| Action | Key / command |
| --- | --- |
| Definition / return | `Ctrl-]` / `Ctrl-t` |
| Hover documentation | `K` |
| References / rename / code action | `grr` / `grn` / `gra` |
| Next / previous diagnostic | `]d` / `[d` |
| Request completion | `Ctrl-x Ctrl-o` in Insert mode |
| Next / previous completion candidate | `Ctrl-n` / `Ctrl-p` |
| Accept / dismiss completion | `Ctrl-y` / `Ctrl-e` |
| Inspect server connections | `:checkhealth vim.lsp` |

The native completion menu also opens on server-defined trigger characters,
with no candidate selected automatically. Features depend on the server's
capabilities. Formatting is manual (`gq` or `:lua vim.lsp.buf.format()` when
supported); Python formatting remains available through the installed `black`
CLI. Saving does not run custom format or import-organizing hooks. LSP does
not auto-start in sessions launched with `nvim -d`, including `git ndiff`.

### The same editor setup on macOS

Use native macOS tools instead of the image's Linux binaries. Install
[Neovim](https://formulae.brew.sh/formula/neovim) and
[GNU diff](https://formulae.brew.sh/formula/diffutils) with Homebrew, and reuse
or install the language servers:

```bash
brew install neovim diffutils
npm install -g pyright typescript@6 typescript-language-server
go install golang.org/x/tools/gopls@latest
```

For Rust, use [rustup](https://rust-lang.github.io/rustup/installation/index.html)
with a stable toolchain and the same components as the image:

```bash
rustup toolchain install stable --profile minimal \
  --component rust-analyzer --component rust-src --component rustfmt
```

From this repository, install the shared configuration and Git helper. These
commands replace the corresponding local files:

```bash
install -d "$HOME/.config/nvim" "$HOME/.local/bin"
install -m 0644 nvim/init.lua "$HOME/.config/nvim/init.lua"
install -m 0755 scripts/git-ndiff "$HOME/.local/bin/git-ndiff"
git config --global core.editor nvim
```

Keep zsh as the macOS shell. Set `EDITOR=nvim` and `VISUAL=nvim` in the shell
startup configuration, and put `~/.cargo/bin`, Go's `bin` directory, and
`~/.local/bin` on `PATH`. Add the Claude alias from `bash_aliases` if you want
the same Claude Code invocation locally:

```zsh
alias claude='claude --dangerously-skip-permissions'
```

Keep `~/.cargo/bin` ahead of a standalone Homebrew
`rust-analyzer` so the server matches the rustup toolchain. Homebrew's `bin`
directory should precede `/usr/bin` so Neovim uses GNU diff. Apply these settings
to both login and interactive shells, then open a new terminal or Herdr pane.

Check `command -v nvim git-ndiff gopls pyright-langserver typescript-language-server
rust-analyzer`, `diff --version`, and `git var GIT_EDITOR`. Run the same real
LSP and diff checks locally with `python3 scripts/check_neovim.py`.

### Browser Automation (Playwright MCP)

Headless Chromium is pre-installed for browser automation via the Playwright MCP server. Both Claude Code and Codex are pre-configured with the same pinned MCP registration, enabling the agent to navigate pages, take screenshots, click elements, and read console logs — all from within the pod/container.

```bash
# Start your dev server
npm run dev  # e.g. Vite on localhost:5173

# In Claude Code or Codex, ask:
# "Navigate to http://localhost:5173 and take a screenshot"
# "Check for console errors on the page"
# "Click the submit button and verify the result"
```

### Delegating to Codex from Claude Code

Two user-level skills let a Claude Code session hand work to the Codex CLI in
the same pod through [`codex exec`](https://learn.chatgpt.com/docs/non-interactive-mode).
Claude invokes them from ordinary language ("ask codex", "codex한테 이 plan
리뷰 시켜줘", "imagegen으로 인포그래픽 만들어줘"); `/codex` and
`/codex-imagegen` also work.

- `codex` — delegate a task or question (told not to modify files unless the
  user asks Codex to edit), review a plan in plan mode (Codex reads the plan
  file by path and prints a report), or run Codex's native code review with
  `codex exec ... review --uncommitted`, `--base <branch>`, or
  `--commit <sha>`; a custom review prompt is its own target and cannot be
  combined with those flags. Codex's reply is returned verbatim, followed by
  a short assessment.
- `codex-imagegen` — generate or edit PNGs through Codex's bundled `imagegen`
  skill ([image generation](https://learn.chatgpt.com/docs/image-generation):
  built-in `image_gen` tool, `gpt-image-2`, ChatGPT login, no
  `OPENAI_API_KEY`). The skill names an absolute destination inside the
  project, Codex copies the result there from `$CODEX_HOME/generated_images/`,
  and the skill checks the PNG header and views the image before reporting
  the path and dimensions.

Every call inherits the configured `danger-full-access` policy described under
[Security model](#security-model), and the skills state a read-only scope in
the prompt. Codex's `read-only` and `workspace-write` sandboxes run each
command under `bwrap`, which creates a user namespace and mounts a fresh
`/proc` ([OS-level sandbox](https://learn.chatgpt.com/docs/agent-approvals-security#os-level-sandbox)).
The launcher's Pod permits both, so `-s read-only` is available when the
operating system must enforce the scope; sandboxed commands reach neither the
network nor the cluster. A container without those Pod settings fails every
sandboxed command with `bwrap: No permissions to create a new namespace`.
The skill files hold the remaining call rules: flags, stdin and stderr handling,
and foreground or background timeouts by workload. Codex needs its own login in
the Pod; check it with `codex login status`
([authentication](https://learn.chatgpt.com/docs/auth)).

## Security model

This image is intended for trusted IaaS development, including administration
of clusters where the operator supplies broad permissions. Network isolation
is not an assumption or a control provided by this repository.

- **Codex** uses `approval_policy = "never"` and `sandbox_mode = "danger-full-access"`
  ([Codex permissions](https://developers.openai.com/codex/agent-approvals-security)).
- **Claude Code** starts in `bypassPermissions`, with no custom approval hooks.
  Its built-in exceptions still apply; this setting does not promise that every
  possible prompt disappears
  ([Claude permission modes](https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode)).
- **Accounts without bypass**: when an organization's managed settings set
  `permissions.disableBypassPermissionsMode` to `"disable"`, Claude Code skips
  the bypass request from the alias and the baked `defaultMode`, shows
  `Bypass permissions mode was disabled by settings`, and starts in its built-in
  default: auto mode, or Manual when auto mode is unavailable (observed in
  Claude Code 2.1.326;
  [starting mode](https://code.claude.com/docs/en/permission-modes#which-mode-a-session-starts-in)).
  The notice stays because the alias keeps requesting bypass for accounts that
  allow it. `claude-settings.json` gives the auto mode classifier an `autoMode`
  block that keeps every built-in rule (`"$defaults"`), describes the
  disposable Pod in a Host containment entry, and adds a Pod-Local Operations
  exception for file and process actions whose effects stay in the Pod. Git
  work that exists only in the Pod and anything that reaches outside it still
  go through the classifier's usual rules
  ([classifier configuration](https://code.claude.com/docs/en/auto-mode-config#where-the-classifier-reads-configuration),
  [allow rules](https://code.claude.com/docs/en/auto-mode-config#override-the-block-and-allow-rules)).
  The image names no site-specific hosts, accounts, or clusters: add trusted
  infrastructure for your environment in each Pod from the **Auto mode** tab
  of `/permissions`, which saves to `~/.claude/settings.json`, and check the
  result with `claude auto-mode config`
  ([edit rules](https://code.claude.com/docs/en/auto-mode-config#edit-rules-from-permissions)).
- **Playwright** receives `--no-sandbox` and `--isolated` in both MCP
  registrations. Each session's browser profile stays in memory: the
  persistent profile is one per workspace root and admits one browser at a
  time, so concurrent sessions started in the same checkout would collide
  ([server options](https://github.com/microsoft/playwright-mcp#configuration),
  [user profile](https://github.com/microsoft/playwright-mcp#user-profile)).
  Claude Code's `permissions.allow` lists `mcp__playwright`, so in auto mode
  its tools resolve by rule instead of going to the classifier
  ([MCP rules](https://code.claude.com/docs/en/permissions#mcp),
  [auto mode decision order](https://code.claude.com/docs/en/permission-modes#how-auto-mode-evaluates-actions)).
- **Interactive launch flags**: the Bash alias runs `claude` as
  `claude --dangerously-skip-permissions`, the documented equivalent of the
  baked `bypassPermissions` mode, and applies only to interactive Bash
  ([Claude flag equivalence](https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode)).
  Codex needs no permission flag: `approval_policy` and `sandbox_mode` in its
  config already match `--yolo` ([Codex CLI reference](https://learn.chatgpt.com/docs/cli/reference)).
  Its alias adds only `--no-daemon` (see [Terminal integration](#terminal-integration)).
- **Antigravity CLI** uses `toolPermission = "always-proceed"`,
  `agentMode = "accept-edits"`, and `allowNonWorkspaceAccess = true`, so
  commands, web requests, MCP tools, and file edits inside and outside the
  workspace run without asking; deny rules still apply, and a Gemini Enterprise
  administrator's review requirements take precedence
  ([settings reference](https://antigravity.google/docs/settings?tab=cli),
  [permissions](https://antigravity.google/docs/permissions)). `agy` needs no
  alias: the baked settings already grant this.

The CLIs run as `node`. Kubernetes API authority depends on the Pod's selected
ServiceAccount and cluster RBAC. The launcher retains token-mount defaults and
does not create roles or bindings
([ServiceAccounts](https://kubernetes.io/docs/tasks/configure-pod-container/configure-service-account/)).
Shared instructions define task scope, preserve review-only behavior, and
require clarification for unapproved destructive actions. They do not create
an operating-system or cluster security boundary. Claude Code's plan mode is
also instruction-only here: in interactive sessions with bypass permissions
available, Claude Code does not enforce plan mode's edit and command blocks
([plan mode with bypass permissions](https://code.claude.com/docs/en/permission-modes#skip-all-checks-with-bypasspermissions-mode)).

## Configuration

Files baked into the image at build time:

- `claude-settings.json` → `~/.claude/settings.json` (Claude Code permissions, auto mode classifier context, and behavior)
- `codex-config.toml` → `~/.codex/config.toml` (Codex model, sandbox, MCP servers)
- `operating-principles.md` → `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, **and** `~/.gemini/AGENTS.md` (global agent instructions)
- `agy-settings.json` → `~/.gemini/antigravity-cli/settings.json` (Antigravity CLI permissions and notifications)
- `herdr-config.toml` → `~/.config/herdr/config.toml`
- `bash_aliases` → `~/.bash_aliases` (interactive Claude permission bypass and in-process Codex)
- `scripts/herdr` → `/usr/local/bin/herdr` (waits for a terminal size, then runs `/opt/herdr/herdr`)
- `nvim/init.lua` → `~/.config/nvim/init.lua` (native DiffTool and LSP)
- `.claude/skills/` → `~/.claude/skills/` (Claude Code skills: `codex`, `codex-imagegen`)

The build also installs Herdr's generated Claude Code, Codex, and Antigravity
CLI hooks, and writes the latest upstream `herdr` skill to the three user-level
skill directories.
Codex skips a hook until you trust it, and full-access settings do not bypass that check.
On the first Codex start in a new Pod, open `/hooks` when prompted and trust
Herdr's `SessionStart` hook; Codex saves the trust in `~/.codex/config.toml`
and asks again only if the hook changes
([Codex hook trust](https://learn.chatgpt.com/docs/hooks#review-and-trust-hooks)).

Herdr has five explicit settings: skip onboarding (`onboarding = false`), show
agent labels on pane borders (`ui.show_agent_labels_on_pane_borders = true`),
use distinct status symbols (`ui.status_indicators = "symbols"`), send
notifications through the connected terminal (`ui.toast.delivery = "terminal"`),
and keep up to 50 MB of scrollback per pane
(`advanced.scrollback_limit_bytes = 50000000`; see [Terminal integration](#terminal-integration)).
Keys, theme, and other settings use upstream defaults. Herdr's shell setting
also remains at its upstream default, which reads the image's `SHELL=/bin/bash`
environment variable ([Herdr configuration](https://herdr.dev/docs/configuration/)).

Claude Code gets language intelligence from official marketplace plugins. The
build installs them with `claude plugin install`, which records them in
`enabledPlugins` of the user settings
([plugin installation](https://code.claude.com/docs/en/discover-plugins)).
Playwright uses a user-scoped registration in `~/.claude.json`, created at build
time, so it is available in every project
([MCP scope](https://code.claude.com/docs/en/mcp#user-scope)). Both agents use
`PLAYWRIGHT_MCP_VERSION`; `codex-config.toml` mirrors that pin, Renovate updates
the two source locations together, and CI checks that they match. The Chromium
revision comes from the pinned server's Playwright dependency
([Playwright browsers](https://playwright.dev/docs/browsers)). The image
installs the full Chromium build without the separate headless shell, because
the server runs headless through the `chromium` channel
([new headless mode](https://playwright.dev/docs/browsers#chromium-new-headless-mode)).
The server package and its registry metadata are cached in the image, so
starting it needs no access to the npm registry.

The working directory is `/workspace`.

### Models, effort, and operating instructions

Codex defaults to `gpt-6.1-sol`, OpenAI's recommended model for complex coding
and agentic work ([Codex models](https://learn.chatgpt.com/docs/models)).
Claude Code leaves the model unspecified, so it uses the account default, which
is Opus 5.5 on the Anthropic API. The `opus`, `fable`, and `best` aliases follow
newer releases without a configuration change
([Claude model aliases](https://code.claude.com/docs/en/model-config#model-aliases)).
Select a model for the current task with `/model`
([Codex commands](https://learn.chatgpt.com/docs/developer-commands),
[Claude model configuration](https://code.claude.com/docs/en/model-config)).

Codex sets `model_reasoning_effort = "high"` for ordinary turns and
`plan_mode_reasoning_effort = "xhigh"` for planning. Claude Code leaves effort
at each model's default, which is `medium` for Opus 5.5
([Codex configuration](https://learn.chatgpt.com/docs/config-file/config-reference),
[Claude effort](https://code.claude.com/docs/en/model-config#adjust-effort-level)).
Codex leaves the context window and automatic compaction threshold unset,
so they follow the selected model's defaults
([Codex configuration defaults](https://learn.chatgpt.com/docs/config-file/config-sample)).

The shared operating principles stay under 200 words. They define language,
authorized scope, execution, documentation, and communication; this README
holds the agent-specific rationale:

- For Codex, the instructions reuse prior authorization, resolve routine
  choices, explain skill blockers, delegate bounded tasks, and limit repeated
  verification to new evidence
  ([GPT-6.1 Sol prompting guidance](https://developers.openai.com/api/docs/guides/latest-model?model=gpt-6.1-sol#prompting-best-practices)).
- For Claude Opus 5.5 and Fable 5.2, the instructions require task completion,
  targeted edits, proportional tests, independent tool-call batching, brief
  progress updates, and preservation of goals and unfinished work across
  compaction
  ([Opus 5.5 prompting guidance](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-opus-5-5),
  [Fable 5.2 prompting guidance](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-2)).

The image installs the shared principles as each CLI's user-level instruction
file: `~/.claude/CLAUDE.md`, `~/.codex/AGENTS.md`, and `~/.gemini/AGENTS.md`.
The Antigravity CLI also reads `AGENTS.md` or `GEMINI.md` from the workspace
and its parent folders up to the repository root
([Antigravity rules](https://antigravity.google/docs/rules)). Claude Code has no
user-level `AGENTS.md`. In a workspace repository, Codex reads `AGENTS.md`.
Claude Code reads it too when the repository has no `CLAUDE.md`, `.claude/CLAUDE.md`,
or `CLAUDE.local.md`; **Project instructions** in `/config` changes this. A
repository that keeps a `CLAUDE.md` can import the shared file with
`@AGENTS.md`. The feature is flag-gated, so the first Claude session in a new
Pod can miss `AGENTS.md`
([Claude AGENTS.md support](https://code.claude.com/docs/en/memory#agents-md),
[first session after install](https://code.claude.com/docs/en/env-vars#first-session-after-an-install-or-upgrade),
[Codex AGENTS.md discovery](https://learn.chatgpt.com/docs/agent-configuration/agents-md)).

Review-only requests produce findings without edits. Durable documentation
uses official sources and describes current behavior. Code, comments, commit
messages, and documentation default to English. Replies and plans follow the
request's main language: a plan is saved as a file, but it is written for the
user's approval rather than for the repository. Replies use concise, plain
language.

Codex's `memories` feature is off, and `history.persistence`
is `none`; this setting controls `history.jsonl`, not all session storage
([Codex configuration](https://learn.chatgpt.com/docs/config-file/config-reference)).
Claude auto memory is disabled and `cleanupPeriodDays` is `3`
([Claude settings](https://code.claude.com/docs/en/settings)). Persistent
instructions belong in `operating-principles.md`.

The release build refreshes the unpinned CLI installers and latest stable
kubectl. Inspect installed versions in the build log or with each CLI's version
command. kubectl follows upstream stable rather than a cluster-specific pin;
check its [supported version skew](https://kubernetes.io/releases/version-skew-policy/#kubectl)
when connecting to an older cluster.

### Terminal integration

The primary connection path is `terminal → kubectl exec -it → Herdr → CLI`.
Herdr's local background server owns its workspaces, tabs, panes, and agent
terminals. This connection requires no Kubernetes Service or inbound port.

Both CLIs retain their main-screen settings: Claude Code uses
`"tui": "default"`, and Codex uses `[tui] alternate_screen = "never"`
([Codex alternate-screen behavior](https://github.com/openai/codex/pull/8555)).
Main-screen output enters Herdr's per-pane host scrollback, where
`herdr agent read` reads it passively and a handoff update keeps it; an
alternate-screen transcript is readable only through a mouse-scroll harvest
while the agent is idle
([Herdr agent automation](https://herdr.dev/docs/agent-automation/)).

Two limits decide how much of a transcript stays scrollable. Codex clears and
rebuilds its scrollback from its own transcript whenever the pane is resized,
for example when a client with a different terminal size reattaches, and
replays it the same way on resume. By default it keeps only the newest rendered
rows, 1,000 for terminals it cannot identify, Herdr included; older rows leave
the scrollback behind a notice pointing to the `Ctrl+T` transcript view.
`[tui] terminal_resize_reflow_max_rows = 0` keeps every row
([config schema](https://github.com/openai/codex/blob/main/codex-rs/core/config.schema.json),
[per-terminal defaults](https://github.com/openai/codex/blob/main/codex-rs/tui/src/resize_reflow_cap.rs)).
Herdr then caps each pane's scrollback in bytes rather than rows, so a wide pane
keeps fewer rows than a narrow one. The image raises the 10 MB default to 50 MB
([Herdr config reference](https://herdr.dev/docs/config-reference/)). That
budget also bounds the transcript `claude --resume` prints when Herdr restores
a Claude Code pane after a server restart.

Herdr resumes agent panes after a server restart from the session each
agent's `SessionStart` hook reports. Its Codex hook finds the pane through
`HERDR_PANE_ID` in the environment of the process that runs the hook
([Herdr hook](https://github.com/herdrdev/herdr/blob/master/src/integration/assets/codex/herdr-agent-state.sh)).
Codex's shared app-server daemon runs hooks in its own environment, so with it
Herdr records no Codex session and restores Codex panes as plain shells
([herdr#4649](https://github.com/herdrdev/herdr/issues/4649)). `bash_aliases`
therefore defines `codex` as `codex --no-daemon`, which keeps the app server in
the pane's own process
([CLI reference](https://learn.chatgpt.com/docs/developer-commands?surface=cli)).
Herdr's restore runs `codex resume <id>` in the pane's Bash shell, where the
alias applies. Codex Remote Control needs the shared daemon and is not set up.

Herdr owns backgrounding, so Claude Code's own session-handoff paths are
disabled. The build writes `leftArrowOpensAgents: false` to `~/.claude.json`,
which turns off the empty-prompt `←` gesture that opens the agents view and
moves a working session to a background copy; the same switch appears as
"← opens agents" in `/config`. The settings `env` sets
`CLAUDE_CODE_DISABLE_BG_EXIT_HANDOFF=1`, which removes the "Move to background
and exit" choice when quitting with background work. It also sets
`BASH_MAX_TIMEOUT_MS=7200000`, raising the longest foreground Bash timeout the
model may request from 10 minutes to 2 hours; the 2-minute default is
unchanged ([environment variables](https://code.claude.com/docs/en/env-vars#variables)).

Herdr sends finished and needs-input agent notifications to the outer
terminal with `ui.toast.delivery = "terminal"`; this is the desktop
notification path. It suppresses the popup for the active tab only while the
outer terminal is focused or its focus is unknown. Actual desktop display
depends on terminal support and notification permissions
([Herdr notifications](https://herdr.dev/docs/configuration/#notifications)).
For Ghostty on macOS, enable notification permission and
`desktop-notifications = true`
([Ghostty option reference](https://ghostty.org/docs/config/reference#desktop-notifications)).

The CLIs additionally ring the terminal bell as a fallback:
`"preferredNotifChannel": "terminal_bell"` for Claude Code,
`notification_method = "bel"` with `notification_condition = "always"` for
Codex, and `"notifications": true` for the Antigravity CLI, which rings the
bell when it needs approval or an answer, or finishes its turn
([settings reference](https://antigravity.google/docs/settings?tab=cli)).
Panes run with `TERM_PROGRAM=herdr`, and Herdr forwards a pane's BEL to
the outer terminal but keeps OSC 9 and OSC 777 for agent detection. Ghostty
reacts to the bell by bouncing the dock icon while unfocused and marking the
tab title by default ([Claude terminal notifications](https://code.claude.com/docs/en/terminal-config#get-a-terminal-bell-or-notification),
[Codex notifications](https://learn.chatgpt.com/docs/config-file/config-advanced#notifications),
[Ghostty `bell-features`](https://ghostty.org/docs/config/reference#bell-features)).

Herdr also needs to identify the outer terminal before emitting a notification.
`kubectl exec` does not forward that identity, so the launcher's printed
connection command passes the local `TERM_PROGRAM` when it is set; pass it
explicitly when connecting by hand
([Herdr terminal detection](https://github.com/herdrdev/herdr/blob/v0.9.5/src/terminal_notify.rs)):

```bash
kubectl exec -it POD_NAME -- env TERM_PROGRAM=ghostty herdr
```

Claude Remote Control is enabled for every interactive session in the baked-in settings, along with its native mobile push options. It requires a `claude.ai` login inside the running pod and outbound HTTPS access; credentials are deliberately not baked into the image. Remote Control makes outbound connections and does not require an inbound Kubernetes Service.

## Build & Push

### Continuous integration

`ci.yml` runs on every pull request and on pushes to `main`, and supports manual dispatch. It validates `claude-settings.json` against the [published settings schema](https://json.schemastore.org/claude-code-settings.json) and additionally compares key sets, because the schema allows additional properties and would otherwise accept keys Claude Code does not implement. It checks `agy-settings.json` the same way against the [Antigravity CLI settings schema](https://antigravity.google/schemas/v1/settings.json). It also parses `codex-config.toml` and `herdr-config.toml`, and checks that the two Playwright MCP pins match. Pull requests additionally build `linux/amd64`, which runs the Dockerfile smoke test. Manual CI runs build both `linux/amd64` and `linux/arm64` on native Ubuntu 26.04 runners without publishing an image:

```bash
gh workflow run ci.yml
```

Both build workflows pass `GITHUB_TOKEN` through a [build secret](https://docs.docker.com/build/ci/github-actions/secrets/)
to authenticate the Neovim release API request. This avoids the shared runner
IP's [unauthenticated API rate limit](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api).
The token is mounted only for that build step and is not stored in the image.

The image build also runs `scripts/check_neovim.py`: real language-server
connections and navigation/diagnostics for all four languages, plus Git diff
fixtures covering staged and unstaged changes, path filtering, file additions
and deletions, and editing without staging. These checks run as `node` using
the configuration shipped in the image.

Renovate runs weekly on Monday and automerges minor, patch, and digest updates. It delegates the merge to GitHub via [`platformAutomerge`](https://docs.renovatebot.com/configuration-options/#platformautomerge) so a PR lands as soon as it is mergeable, instead of waiting a full week for the next Renovate run to merge it. The active [`main` repository ruleset](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/about-rulesets) requires `validate-config` and `build`, so GitHub merges Renovate PRs only after both CI jobs pass against the current branch tip. The ruleset lists the Repository admin role in its [bypass list](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository#granting-bypass-permissions-for-your-ruleset), so the maintainer can push to `main` directly; Renovate's PRs stay behind the required checks.

### Via GitHub Actions

Container images are built and pushed via GitHub Actions every Monday at 06:00 KST, refreshing unpinned tools without the build cache and using the base-image digest tracked by Renovate. Each architecture builds on its own native runner — `linux/amd64` on `ubuntu-26.04`, `linux/arm64` on `ubuntu-26.04-arm` — and a merge job joins the two digests into the `:latest` manifest, then prunes the GHCR package back to it. These explicit [runner labels](https://github.com/actions/runner-images#available-images) use Ubuntu 26.04 on both architectures. Emulating arm64 under QEMU is not an option here; see `AGENTS.md`. To build off-schedule:

1. Go to the **Actions** tab in the repository
2. Select **Build and Push Container Image** workflow
3. Click **Run workflow**

### Local Build (Podman)

Run the smoke test on a native arm64 host:

```bash
podman build --format docker --platform linux/arm64 -t code-devcontainer:local .
```

`--format docker` is required. Podman builds OCI images by default, and the OCI
format does not record the Dockerfile's `SHELL` instruction, so the Bash-only
`RUN` steps would run under `/bin/sh` and fail
([Podman `--format`](https://docs.podman.io/en/latest/markdown/podman-build.1.html#format),
[Dockerfile `SHELL`](https://docs.docker.com/reference/dockerfile/#shell)).
Use `linux/amd64` on a native amd64 host. Publish the combined image through
the release workflow so each architecture runs its Chromium check natively.

The Neovim step reads the GitHub release API. From an address that has used up
the [unauthenticated rate limit](https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api)
it fails with `403`; pass a token through the same build secret the workflows
use ([Podman `--secret`](https://docs.podman.io/en/latest/markdown/podman-build.1.html#secret-id-id-src-envorfile-env-env-type-file-env)):

```bash
GH_TOKEN="$(gh auth token)" podman build --format docker --platform linux/arm64 \
  --secret id=github_token,env=GH_TOKEN -t code-devcontainer:local .
```

For a local refresh of unpinned tools, add `--no-cache`
([Podman build options](https://docs.podman.io/en/latest/markdown/podman-build.1.html)).
