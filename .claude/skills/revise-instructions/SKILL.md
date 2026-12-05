---
name: revise-instructions
description: >-
  Revise a repository's coding-agent instructions (AGENTS.md, CLAUDE.md,
  rules, skills, subagents, commands) to be compact, concise and generic. Use
  when the user asks to improve, trim, clean up or audit agent instructions
  or skills, or the docs and comments they rely on.
when_to_use: >-
  "지침 개선해줘", "AGENTS.md 정리해줘", "CLAUDE.md 줄여줘", "스킬 정리해줘",
  "trim our agent instructions", "clean up this repo's skills".
argument-hint: "[path or scope]"
---

# Revise instructions

A rule earns its place only if an agent would otherwise get the work wrong.
Context files add cost; what helps is the minimal, non-standard requirements
an agent cannot infer ([Evaluating AGENTS.md](https://arxiv.org/abs/2602.11988)).

## Scope

- Edit agent instruction text at any depth: `AGENTS.md`,
  `AGENTS.override.md`, `CLAUDE.md`, `GEMINI.md`,
  `.github/copilot-instructions.md`, `.github/instructions/`,
  `.cursor/rules/`, the skills, rules, subagents and commands under
  `.claude/`, `.agents/`, `.codex/` and `.github/skills/`, and files an
  agent's config loads as instructions.
- Read imported, personal (`CLAUDE.local.md`) and user-level files for
  context. Edit them, READMEs and code or config comments only when the user
  names them or asks for the whole repository.
- Skip vendored, generated and upstream-tracked files.

## Criteria

Keep, once, where the agent that needs it reads it: commands and checks the
agent cannot guess, non-standard conventions and layout, generated files, and
constraints such as pins that must match, security boundaries, and branch or
release policy.

Remove:

- general coding, tool-use and communication advice; emphasis (`IMPORTANT`,
  capitals); verification loops beyond the repository's own checks;
- what code, config, `--help` or official docs already say: directory tours,
  restated settings, dependency lists, comments that restate the code;
- history: troubleshooting narratives, version-stamped observations, dated
  notes, rejected alternatives;
- duplicates, and details of one machine, user or site unless the file
  defines them;
- skills that duplicate a built-in skill or command.

Rewrite:

- a vague rule as a concrete, checkable one in the present tense;
- a workaround as one line beside the code with its upstream report link.
  Check the report (`gh issue view <url> --json state,stateReason,closedAt`,
  `gh pr view <url>`, or the tracker); call the workaround removable only
  when a release the repository uses contains the fix;
- a rule a linter, test, schema or CI check could enforce: propose the
  check, and keep the rule until the check exists;
- a multi-step procedure, or a rule for one directory, into a skill,
  path-scoped rule or nested file, leaving the obligation where the agent
  meets it before it acts;
- rules shared by several agents into one file that the others load through
  their documented import or fallback, not a plain link;
- a skill description as what it does and when to use it; its body keeps
  only steps the agent cannot infer.

Code and config show what is, not what must stay. Delete a rule only when
the same agent reads it elsewhere or it is no longer true; keep rules that
bind future edits, such as settings kept together. Resolve a missing command
or an apparent contradiction against its source before deleting either side.
Keep behavior unchanged: list the config, code or pin changes the revision
suggests and ask before making them.

## Steps

1. List the in-scope files, hidden directories included, with `wc -lw`
   counts.
2. Classify each rule as keep, remove or rewrite. If the `codex` skill is
   available, have Codex audit the same files read-only, given the scope and
   these criteria but not your classification. For an audit-only request,
   report here.
3. Edit, then have Codex review the diff once if available. Accept findings
   that show a lost obligation or a wrong statement; reject those that
   restore removed text without evidence that an agent needs it.
4. Once, on the final text: run the repository's checks for the touched
   files and open the links you added or used for a workaround decision.
5. Report before and after totals, what was removed by category, workaround
   links with their state, proposed behavior changes, rejected review points,
   and any Codex pass that was skipped.
