# Repository Notes

Maintenance notes for this repository. Nothing here is installed; nodes get
`operating-principles.md`.

## Changes

- Commit and push hand-made changes straight to `main`. Pull requests are for
  Renovate, whose automerge waits on CI.
- CI builds the image and runs the installer only for pull requests and manual
  runs. When a change touches `toolchains.sh` or `install.sh`, run
  `install.sh` twice, as a user with `sudo`, in fresh Rocky Linux 9/10 and
  Ubuntu 24.04/26.04 containers (`podman run --pids-limit -1` on many-core
  hosts), then once on a real node: containers skip the AppArmor profile and
  the Codex sandbox check. When a change touches `toolchains.sh` or the
  Dockerfile, build the image on the native architecture:
  `podman build --format docker .`
- No backward compatibility: `install.sh` brings a node to the repository's
  current state. Change behavior in place, without migrations, shims or
  fallbacks for older CLI releases or earlier installs, and let the checks
  fail on anything they rely on.
- A workaround links its upstream report beside the code. Remove it once a
  release resolves the report.
- An alias may only prepend a flag. No wrapper or PATH shim in front of
  `claude` or `codex` may parse arguments.
- The repository is public: keep site-specific hosts, accounts and clusters
  out of it.

## Playwright MCP pin

`PLAYWRIGHT_MCP_VERSION` in `install.sh` and the `@playwright/mcp@` argument
in `codex-config.toml` must match; CI checks this, Renovate updates both, and
`install.sh` installs Chromium for the pinned server's Playwright. When
opening this repository, check for a newer release:

```bash
npm view @playwright/mcp version
rg -n 'PLAYWRIGHT_MCP_VERSION=|@playwright/mcp@' install.sh codex-config.toml
```

Raise both pins during implementation; for a review-only request, report the
update without editing.

## Build

Release builds run each architecture on its own native runner and merge the
digests; the release workflow uses `no-cache: true` to refresh unpinned tools.

## Agent configuration

- `install.sh` merges the settings files into the node's own, so a key
  removed here stays on installed nodes; remove it there by hand when it
  matters.
- Plan mode prompts for MCP tools without `readOnlyHint` despite allow rules
  ([claude-code#90058](https://github.com/anthropics/claude-code/issues/90058)).
  Keep the bypass launch rather than adding rules or hooks for it.
- Do not add a D-Bus session bus or keyring daemon: without one, agy keeps
  its token in a file; with a locked keyring it fails
  ([troubleshooting](https://antigravity.google/docs/cli/troubleshooting)).
- Install Herdr integrations after the agent configuration. `install.sh`
  installs the Herdr skill from upstream `master`, independently of the
  binary; do not replace it with `herdr --skill` output.
