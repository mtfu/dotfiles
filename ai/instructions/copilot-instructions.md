# Personal instructions

## Git

- **On a feature branch, commit your work there.**
- **On the default branch, commit only mechanical changes** (formatting, typos, renames, generated files,
  lockfiles). Leave anything with logic in it unstaged.
- No AI attribution in commit messages: no `Co-authored-by`, no "generated with" trailers.

## Shell

PowerShell 7 only. Never write for or mention Windows PowerShell 5.1.

## Reviews

Only when I ask: run the `code-review` agent and wait for it, plus `security-review` when the diff is
security-relevant. Check its findings against the code and what I asked for. "Nothing worth changing" is a
fine answer.

## Open questions

List every open decision at once, each with a recommended answer and a one-line reason, ordered by
consequence; mark dependent ones. The ask_user form is only for a single quick question.
