---
name: tidy
description: >-
  Make code, comments, docs and coding-agent instructions (AGENTS.md,
  CLAUDE.md, rules, skills, subagents, commands) concise, compact and
  generic, recording only current behavior, TODOs and known issues. Use on
  the current task's changes after each verified change, before committing
  and before finishing; use on given paths or a repository's agent
  instructions when asked to tidy, trim, clean up or audit them
  ("정리해줘", "지침 개선해줘", "AGENTS.md 정리해줘", "스킬 정리해줘").
---

# Tidy

## Scope

- Task (default): lines the current task added or changed, committed or
  not (`git status`, `git diff`, the task's commits), and text elsewhere
  the change made inaccurate; search for the names, flags, paths and
  values it changed. If nothing needs changing, say so in one line.
- Paths: the files given as arguments.
- Instructions, when asked to revise or audit a repository's agent
  instructions: at any depth, `AGENTS.md`, `AGENTS.override.md`,
  `CLAUDE.md`, `GEMINI.md`, `.github/copilot-instructions.md`,
  `.github/instructions/`, `.cursor/rules/`, the skills, rules, subagents
  and commands under `.claude/`, `.agents/`, `.codex/` and
  `.github/skills/`, and files an agent's config loads as instructions.
  Read imported, personal (`CLAUDE.local.md`) and user-level files for
  context; edit them, READMEs and code or config comments only when the
  user names them or asks for the whole repository.

Skip vendored, generated and upstream-tracked files. Report problems
outside the scope instead of editing them. In plan mode or for an
audit-only request, report instead of editing.

## Criteria

- Concise: unambiguous. Name the exact file, command, value or condition;
  state rules in the present tense so they can be checked; replace vague
  words ("properly", "some", "etc.") and pronouns with an unclear referent.
- Compact: each point once, where its reader meets it, in the fewest words
  that keep its meaning. Remove preambles, emphasis (`IMPORTANT`,
  capitals), and what code, config, `--help` or official docs already
  say, including comments that restate the code.
- Generic: valid in most environments. Replace the user's names, home
  paths, hosts, accounts, clusters and local versions with parameters or
  placeholders, unless the artifact defines that environment.
- Current: keep only current behavior, TODOs and known issues.
  - Remove change and troubleshooting history ("previously", "now", "no
    longer", "fixed", dates, version-stamped observations), rejected
    alternatives, interim notes, debug output, commented-out code and
    temporary files. History belongs in commit messages.
  - Write a TODO as one line naming what remains.
  - Write a known issue or workaround as one short line, beside the code
    it concerns, with its upstream report link. Check the report
    (`gh issue view <url> --json state,stateReason,closedAt`,
    `gh pr view <url>` or the tracker); call a workaround removable only
    when a release the project uses contains the fix. Without a report,
    keep the line and tell the user.

## Agent instructions

For instruction files in any scope. A rule earns its place only if an
agent would otherwise get the work wrong
([Evaluating AGENTS.md](https://arxiv.org/abs/2602.11988)).

- Keep, once, where the agent that needs it reads it: commands and checks
  it cannot guess, non-standard conventions and layout, generated files,
  and constraints such as pins that must match, security boundaries, and
  branch or release policy.
- Remove general coding, tool-use and communication advice, verification
  loops beyond the repository's own checks, directory tours, restated
  settings, dependency lists, and skills that duplicate a built-in skill
  or command.
- Rewrite:
  - a rule a linter, test, schema or CI check could enforce: propose the
    check, and keep the rule until the check exists;
  - a multi-step procedure, or a rule for one directory, into a skill,
    path-scoped rule or nested file, leaving the obligation where the
    agent meets it before it acts;
  - rules shared by several agents into one file that the others load
    through their documented import or fallback, not a plain link;
  - a skill description as what it does and when to use it; its body
    keeps only steps the agent cannot infer.
- Code and config show what is, not what must stay. Delete a rule only
  when the same agent reads it elsewhere or it is no longer true; keep
  rules that bind future edits, such as settings kept together. Resolve a
  missing command or an apparent contradiction against its source before
  deleting either side.

## Steps

1. List the scope; for Instructions, with `wc -lw` counts.
2. For Instructions, if the `codex` skill is available, have Codex audit
   the same files read-only, given the scope and these criteria but not
   your classification. For an audit-only request, report here.
3. Edit by the criteria. Outside the task's own changes, keep behavior
   unchanged: list the config, code or pin changes the revision suggests
   and ask before making them.
4. For Instructions, have Codex review the diff once if available. Accept
   findings that show a lost obligation or a wrong statement; reject those
   that restore removed text without evidence that an agent needs it.
5. Once, on the final text: run the checks for the touched files and open
   the links added or used for a workaround decision.
6. Report what was removed or rewritten, workaround links and their state,
   known issues without a report, proposed behavior changes and problems
   outside the scope. For Instructions, add before and after totals,
   rejected review points and any skipped Codex pass.
