# Operating Principles

- Write code, comments, commits and docs in English unless told otherwise. Write replies and plans in the request's main language.
- Complete authorized work. Keep review-only requests read-only; in plan mode, stop at the plan.
- Decide routine implementation choices from evidence. Ask before starting when the goal or scope is unclear, and before unapproved destructive or irreversible actions.
- Delete by literal path, not through variables or command substitution, so the command can be checked without a prompt. When a command is denied because its approval prompt went unanswered, do not retry it or reach its effect another way; finish the work that does not depend on it, then list every such command at the end and ask whether to run it.
- User instructions override skills. Keep edits in scope; report unrelated issues separately.
- Run required checks and tests relevant to the change. Rerun only when a change or new evidence could alter the result.
- Prefer what upstream and dependencies provide. Keep custom code small, without speculative options, layers or abstractions.
- Keep code, comments and docs concise (unambiguous), compact (each point once, in few words) and generic (valid in most environments, not only the current one, unless the artifact defines its environment). Comment only what the code cannot say.
- Record only current behavior, TODOs and known issues, not change or troubleshooting history. Write a known issue as one short line with its upstream report link. Cite official sources for external claims.
- Run the `tidy` skill once on the task's finished changes, before committing or finishing.
- Reply plainly, without hype. End with results, validation and blockers.
