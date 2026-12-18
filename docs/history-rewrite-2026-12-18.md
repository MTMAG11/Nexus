# History rewrite, 2026-12-18 (owner-approved)

Purpose: remove the automatic `Co-Authored-By: Claude ... <noreply@anthropic.com>` trailers, which made GitHub show an AI contributor badge,
while keeping honest disclosure. Done by Claude Sonnet 5.5 (Claude Code) at the owner's explicit request (limited rewrite and force-push).

What changed: only commit messages. 15 trailer lines were replaced with `AI-assisted: developed with Claude Sonnet 5.5 (Claude Code).`
The 16 commits that descend from a rewritten commit also got new hashes. Trees, authors, committers and dates are identical for all 154
commits on main and feature/v1.4.3 (verified commit by commit). `dev`, the stash, the beta ZIPs, worktrees and CI files were not touched.

Backup before the rewrite (private, outside the repository): `~/Github/Nexus-history-backup-2026-12-18/` (all-refs bundle, a copy of
`.git`, ref lists, logs and the hash map). Anyone with an old clone must re-clone or `git fetch` and reset to the new `main`.

## Old hash to new hash
| old | new |
|---|---|
| 2240fd5 | 1dc0f39 |
| ab12a0b | 4dee1f1 |
| ab52376 | 493d082 |
| 95bb6cb | dbfe12b |
| 853c91f | 6c30de0 |
| 629a21c | d79bfde |
| 6e07231 | ac3999e |
| 7ee38fd | d1bd6b2 |
| dd85f76 | 458d900 |
| 9eb3b42 | 038c460 |
| eb6f414 | cba645d |
| c862e3f | e6fa5f0 |
| e49a309 | b8153ec |
| fd6636c | 643491a |
| 5d8d04c | 5e29a23 |
| 61fc7f9 | 269b386 (before this note's own commit) |

All other commits keep their hashes. Earlier text that cites an old hash (for example in DEVELOPMENT_LOG.md) refers to the table above.
