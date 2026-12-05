# Repository Notes

Maintenance notes for this repository. Nothing here ships in the image; the
image carries `operating-principles.md`.

## Changes

- Commit and push hand-made changes straight to `main`. Pull requests are for
  Renovate, whose automerge waits on CI.
- CI builds the image only for pull requests and manual runs. When a change
  touches the Dockerfile, run the smoke test locally on the native
  architecture, as in the README:
  `GH_TOKEN="$(gh auth token)" podman build --format docker --platform linux/arm64 --secret id=github_token,env=GH_TOKEN .`
- No backward compatibility: Pods are replaced, not upgraded. Change behavior
  in place, without migrations, shims or fallbacks for older CLI releases, and
  let the smoke test fail on anything it relies on.
- A workaround links its upstream report beside the code. Remove it once a
  release resolves the report.
- An alias may only prepend a flag. No wrapper or PATH shim in front of
  `claude` or `codex` may parse arguments.

## Playwright MCP pin

`PLAYWRIGHT_MCP_VERSION` in the Dockerfile and the `@playwright/mcp@` argument
in `codex-config.toml` must match; CI checks this, Renovate updates both, and
the image installs Chromium for the pinned server's Playwright. When opening
this repository, check for a newer release:

```bash
npm view @playwright/mcp version
rg -n 'PLAYWRIGHT_MCP_VERSION=|@playwright/mcp@' Dockerfile codex-config.toml
```

Raise both pins during implementation; for a review-only request, report the
update without editing.

## Build

Release builds run each architecture on its own native runner and merge the
digests; keep that, because Chromium does not launch under QEMU. Each build
launches the installed Chromium, and the release workflow uses
`no-cache: true` to refresh unpinned tools.

## Agent configuration

- `autoMode` in `claude-settings.json`: keep `"$defaults"` first in every
  list, limit entries to facts the image or launcher guarantees, and keep
  site-specific hosts, accounts and clusters out; the repository is public.
  Run `claude auto-mode critique` after editing.
- Plan mode prompts for MCP tools without `readOnlyHint` despite allow rules
  ([claude-code#90058](https://github.com/anthropics/claude-code/issues/90058)).
  Keep the bypass launch rather than adding rules or hooks for it.
- The launcher's `hostUsers: false`, seccomp `Unconfined` and
  `procMount: Unmasked` together let Codex's `bwrap` sandbox run; keep them
  together.
- Do not add a D-Bus session bus or keyring daemon: without one, agy keeps
  its token in a file; with a locked keyring it fails
  ([troubleshooting](https://antigravity.google/docs/cli/troubleshooting)).
- Install Herdr integrations after the agent configuration. The Herdr skill
  tracks upstream `master` through a remote `ADD`, independently of the binary;
  do not replace it with `herdr --skill` output.
