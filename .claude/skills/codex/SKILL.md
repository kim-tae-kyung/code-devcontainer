---
name: codex
description: >-
  Delegate work to the OpenAI Codex CLI from this session: ask Codex a
  question or hand it a task, have Codex review a plan (plan-mode output or
  any markdown/text file), or run Codex's native code review on the working
  tree, a branch, or a commit. Use when the user names Codex or asks for a
  second model's opinion, review, or independent check.
when_to_use: >-
  "ask codex", "codex한테 물어봐", "have codex review this plan",
  "codex한테 이 plan 리뷰 시켜줘", "codex review the diff",
  "get a second opinion from codex", "let codex implement X".
argument-hint: "[ask|plan|review] [path or instructions]"
allowed-tools: Bash(codex *)
---

# Codex

Run the Codex CLI non-interactively with
[`codex exec`](https://learn.chatgpt.com/docs/non-interactive-mode). Codex
does not see this conversation: give every call the context it needs (paths,
constraints, expected output). It prints its final message to stdout and
progress to stderr ([CLI options](https://learn.chatgpt.com/docs/cli/reference)).

## Call rules

- Pass `--ephemeral` and `--skip-git-repo-check`.
- `/abs/tmp` below is the session's scratchpad directory, or `/tmp` without
  one.
- Quote prompts and paths. For apostrophes or long prompts, write a uniquely
  named temporary file and pass `- < /abs/tmp/<file>`.
- End every other call with `< /dev/null`: with a non-TTY stdin, `codex exec`
  waits for EOF, and the Bash tool's stdin stays open
  ([codex#20919](https://github.com/openai/codex/issues/20919)).
- Send stderr to a uniquely named log (`2> /abs/tmp/codex-<slug>.log`), never
  to `/dev/null`, and read its tail when a call fails or prints nothing. If the
  active mode forbids writing the log, leave stderr unredirected.
- Inherit the configured sandbox: omit `-s` and state the scope in the prompt
  ("Do not modify any files" for questions and reviews). Pass `-s read-only`
  only when the operating system must enforce that scope; its commands then
  have no network
  ([sandbox](https://learn.chatgpt.com/docs/agent-approvals-security#os-level-sandbox)).
  If `bwrap` cannot create a namespace there, report that instead of dropping
  `-s`. Never pass `--dangerously-bypass-approvals-and-sandbox`.
- In plan mode, pass an existing plan file or the plan text; create a
  temporary file only where the mode allows it.
- Report Codex's final message verbatim, then your own short assessment.
  Apply findings only when the request includes implementation.
- Retry a recoverable failure once, after checking for partial edits. If Codex
  is not logged in, ask the user to run `codex login`.

## Run and wait

| Workload | Bash tool call |
| --- | --- |
| Question or explanation | foreground, `timeout: 1800000` |
| Plan review | foreground, `timeout: 3600000` |
| Code review, broad audit, delegated edits, parallel calls | `run_in_background: true`, `timeout: 7200000` |

Run `codex exec` itself as the command, without `timeout`, `nohup`, `&` or a
subshell, so the completion notification arrives. Start parallel calls as
separate background Bash calls in one message. A foreground call that reaches
its timeout continues in the background: wait for its notification instead of
starting a second copy.

## Ask or delegate

```bash
codex exec --ephemeral --skip-git-repo-check 'Explain the retry logic in src/queue.ts and list the edge cases it misses. Do not modify any files.' < /dev/null 2> /abs/tmp/codex-retry-logic.log
```

When the user asked Codex to edit files, say so in the prompt and show
`git status --short` and `git diff --stat` afterwards.

## Review a plan

```bash
codex exec --ephemeral --skip-git-repo-check 'Review the implementation plan at /abs/path/plan.md for the repository in the current directory. Do not modify any files. Report: a verdict (approve, approve with changes, rework); wrong or unverified assumptions, each with the file or command that disproves it; missing steps, ordering problems and risks; anything simpler that meets the same goal. Cite paths. Do not rewrite the plan.' < /dev/null 2> /abs/tmp/codex-plan-review.log
```

Return the report under a "Codex review" heading, then one line per point you
would accept or reject. Change the plan only when the user asked for the
review as part of refining it.

## Review code

Global flags go before `review`. Pick one target: `--uncommitted`,
`--base <branch>`, `--commit <sha>`, or a custom prompt that names the scope.
A target flag and a prompt cannot be combined.

```bash
codex exec --ephemeral --skip-git-repo-check review --uncommitted < /dev/null 2> /abs/tmp/codex-review-uncommitted.log
codex exec --ephemeral --skip-git-repo-check review 'Review the uncommitted changes. Focus on error handling.' < /dev/null 2> /abs/tmp/codex-review-errors.log
```
