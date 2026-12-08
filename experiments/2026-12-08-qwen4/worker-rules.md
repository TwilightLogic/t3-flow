
## Rules (same for every ticket)
- First run `pnpm install --frozen-lockfile` at the repository root (this is a fresh git worktree with no node_modules).
- Read CLAUDE.md and the AGENTS.md of the app you touch before editing.
- Change only the paths listed under "Allowed paths". Do not touch any other file, and no shared docs (README, GLOSSARY, CHANGELOG, docs/).
- Commit your work on the current branch. The pre-commit hook must pass. Never use --no-verify.
- Do not add lint/type/test suppressions (eslint-disable, @ts-ignore, @ts-expect-error, .skip, etc.) and do not weaken existing assertions or configs.
- Before you finish, run every command under "Verification". If any of them fails, return outcome "failed" with the reason. Do not return "succeeded" with a caveat.
- In `claims`, list each fact your change relies on and where it can be checked (file:line or a command). Do not state as fact anything you did not check.
- Do not push, do not open a pull request.
